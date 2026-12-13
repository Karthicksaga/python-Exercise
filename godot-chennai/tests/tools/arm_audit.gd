extends SceneTree
## How far every person's hands and forearms are inside their body in each gait, and how far out their
## arms must be held to clear it; `--write` saves that as `assets/people/arm_room.json`
## (`ArmRoom`: the retarget holds each person's arms that much further out). Headless:
##
##   godot --headless --audio-driver Dummy --path . --script res://tests/tools/arm_audit.gd -- [--ids=a,b] [--write|--refine]
##
## `--refine`: measured with the file's room applied, each gait's room moves by what is still missing (or
## to spare), so a bent arm (the sprint's) ends with its CLEAR of air, not the straight-arm estimate.

const CLIPS: Array[StringName] = [&"idle", &"talk", &"walk", &"run"]
const FRAMES := 12
## Air kept between the arm and the body, metres; standing and walking more (coordinator, 13 Dec: palms
## at least 2 cm off the clothed thigh, or the cloth shows the hand sinking in).
const CLEAR := 0.008
const CLEAR_STILL := 0.02
## The furthest out anyone's arms are held sprinting, degrees.
const MOST_SPRINT := 26.0
## Standing and walking, arms held further out than the body needs come in by at most this, degrees.
const CLOSER := 5.0
const SPEEDS: Dictionary[String, float] = {"idle": 0.0, "walk": 1.4, "run": 4.0, "sprint": PlayerController.RUN_SPEED}
const STEP := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var ids := PeopleManifest.open(PeoplePool.MANIFEST).ids()
	var write := false
	var refine := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
		write = write or a == "--write" or a == "--refine"
		refine = refine or a == "--refine"
	if write and not refine:
		ArmRoom.off = true
	var rooms: Dictionary[String, Dictionary] = {}
	var had_rooms := JSON.parse_string(FileAccess.get_file_as_string(ArmRoom.PATH)) as Dictionary if refine else {}
	var pool := PeoplePool.new()
	root.add_child(pool)
	print(await pool.prepare(ids))
	await pool.gaits_ready(ids)
	var bad := 0
	for id in ids:
		if id == "hero":
			continue
		var v := pool.make_view(id)
		root.add_child(v)
		var line := id
		var room := {}
		var probe := BodyProbe.make(v, v.poser)
		for clip in CLIPS:
			v.play(clip, v.walk_clip_speed if clip == &"walk" else v.run_clip_speed)
			for k in 30:
				v.advance(STEP, 1.0, true)
			var worst := {"hand": 0.0, "arm": 0.0, "room": -90.0, "room 0": -90.0, "room 1": -90.0, "gap": INF, "out": 0.0, "n": 0.0}
			var length := v.player.current_animation_length / maxf(0.1, v.player.speed_scale)
			for f in FRAMES:
				v.advance(length / FRAMES, 1.0, true)
				_keep(worst, probe.arms_inside(CLEAR_STILL if clip == &"idle" or clip == &"walk" else CLEAR))
			line += "  %s %s" % [clip, _text(worst)]
			_tally(String(clip), worst)
			if maxf(float(worst["hand"]), float(worst["arm"])) > 0.01:
				bad += 1
			room[String(clip)] = _room(worst, -CLOSER if clip == &"idle" or clip == &"walk" else 0.0, 14.0 if clip == &"talk" else 30.0, _had(had_rooms, pool.manifest.model_path(id), String(clip)), clip == &"idle" or clip == &"walk")
			if ArmRoom.BEND_GAITS.has(String(clip)):
				_put_bend(room, String(clip), worst, _had_hand(had_rooms, pool.manifest.model_path(id), String(clip)), _had_bend(had_rooms, pool.manifest.model_path(id), String(clip)))
		rooms[pool.manifest.model_path(id).get_file().get_basename()] = room
		print(line)
		v.queue_free()
		await process_frame
	# The sprint (only the player's), and all of the hero's gaits.
	for c in PlayerCast.load_cast().choices:
		if not ids.has(c.id) and not (c.id == "hero" and ids.size() > 50):
			continue
		var h := HumanFigure.new()
		h.gentle_run = c.gentle
		root.add_child(h)
		if await h.load_model(c.path, c.height) != "":
			continue
		var probe := BodyProbe.make(h, h.poser)
		var key_of := c.path.get_file().get_basename()
		if not rooms.has(key_of):
			rooms[key_of] = {}
		var line := c.id + " (player)"
		for gait: String in SPEEDS:
			if c.id != "hero" and gait != "sprint":
				continue
			for k in 60:
				h.advance(STEP, SPEEDS[gait], true)
			var worst := {"hand": 0.0, "arm": 0.0, "room": -90.0, "room 0": -90.0, "room 1": -90.0, "gap": INF, "out": 0.0, "n": 0.0}
			for k in 96:
				h.advance(STEP, SPEEDS[gait], true)
				if k % 3 == 0:
					_keep(worst, probe.arms_inside(CLEAR_STILL if gait == "idle" or gait == "walk" else CLEAR))
			line += "  %s %s" % [gait, _text(worst)]
			_tally(gait, worst)
			rooms[key_of][gait] = _room(worst, -CLOSER if gait == "idle" or gait == "walk" else 0.0, MOST_SPRINT if gait == "sprint" else 30.0, _had(had_rooms, c.path, gait), gait == "idle" or gait == "walk")
			if ArmRoom.BEND_GAITS.has(gait):
				_put_bend(rooms[key_of], gait, worst, _had_hand(had_rooms, c.path, gait), _had_bend(had_rooms, c.path, gait))
		print(line)
		h.queue_free()
		await process_frame
	if write:
		# The room for picking up and kicking is set by hand from the matrix (`ActionClips.retarget`).
		var before := JSON.parse_string(FileAccess.get_file_as_string(ArmRoom.PATH)) as Dictionary
		for key: String in before:
			var had: Dictionary = before[key]
			if not rooms.has(key):
				rooms[key] = had
			for n: String in ["pick_up", "mma_kick", "roundhouse_kick"]:
				if had.has(n):
					rooms[key][n] = had[n]
		var f := FileAccess.open(ArmRoom.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify(rooms, "\t", true) + "\n")
	print("arm_audit people=%d clips inside the body by more than 1 cm=%d" % [ids.size(), bad])
	for g: String in _counts:
		var c: Dictionary = _counts[g]
		print("arm_audit %s: %d clips; hands inside the body %d; hands nearer than %.0f cm %d; arms out over %.0f deg (A) %d; mean hang out %.1f deg" % [
			g, int(c["n"]), int(c["inside"]), NEAR * 100.0, int(c["near"]), A_SHAPE, int(c["a"]), float(c["out"]) / maxf(1.0, float(c["n"]))])
	quit(0)


## A hand nearer the body's outline than this counts as touching it (metres); an arm hanging out more
## than A_SHAPE degrees on average over the cycle is an "A" (owner, 12 Dec: arms hang naturally, palms to
## the thighs).
const NEAR := 0.02
const A_SHAPE := 12.0
## Standing and walking, the mean hang `--refine` brings the arms in to at most (under A_SHAPE: the
## matrix's own limit is 12 on each side).
const A_HANG := 10.0
var _counts: Dictionary[String, Dictionary] = {}


func _keep(worst: Dictionary, m: Dictionary) -> void:
	for key: String in ["hand", "arm", "room", "room 0", "room 1"]:
		worst[key] = maxf(float(worst[key]), float(m[key]))
	worst["gap"] = minf(float(worst["gap"]), minf(float(m["gap 0"]), float(m["gap 1"])))
	for s in 2:
		worst["gap %d" % s] = minf(float(worst.get("gap %d" % s, INF)), float(m["gap %d" % s]))
	worst["out"] = float(worst["out"]) + (float(m["out 0"]) + float(m["out 1"])) * 0.5
	worst["n"] = float(worst["n"]) + 1.0


func _text(w: Dictionary) -> String:
	var gap := float(w["gap"])
	return "hand %.1f arm %.1f cm room %.1f gap %s hang %.1f deg" % [float(w["hand"]) * 100.0, float(w["arm"]) * 100.0, w["room"],
		"-" if gap == INF else "%.1f cm" % (gap * 100.0), float(w["out"]) / maxf(1.0, float(w["n"]))]


func _tally(gait: String, w: Dictionary) -> void:
	if not _counts.has(gait):
		_counts[gait] = {"n": 0, "inside": 0, "near": 0, "a": 0, "out": 0.0}
	var c := _counts[gait]
	var out := float(w["out"]) / maxf(1.0, float(w["n"]))
	c["n"] = int(c["n"]) + 1
	c["out"] = float(c["out"]) + out
	if float(w["hand"]) > 0.005:
		c["inside"] = int(c["inside"]) + 1
	elif float(w["gap"]) < NEAR:
		c["near"] = int(c["near"]) + 1
	if out > A_SHAPE:
		c["a"] = int(c["a"]) + 1


## Degrees out for the left arm and the right (`before`: the room already applied while measuring).
func _room(worst: Dictionary, least: float, most: float, before: Vector2 = Vector2.ZERO, still: bool = false) -> Array[float]:
	var x := before.x + float(worst["room 0"])
	var y := before.y + float(worst["room 1"])
	if still:
		# Standing and walking never out into an "A": the arms come in to A_HANG on average even if the hand
		# then keeps less than CLEAR_STILL of air (the coordinator: the arm close to the body first).
		var spare := A_HANG - float(worst["out"]) / maxf(1.0, float(worst["n"]))
		x = minf(x, before.x + spare)
		y = minf(y, before.y + spare)
	return [snappedf(clampf(x, least, most), 0.1), snappedf(clampf(y, least, most), 0.1)]


## Standing and walking with the arms in to A_HANG, each hand turns out (`ArmRoom.hand_degrees`) by about
## HAND_PER_CM degrees per centimetre that hand still lacks of CLEAR_STILL, and back by half that per
## centimetre to spare over one more; only a hand turned out as far as it goes (`ArmRoom.HAND_MOST`) and still
## short bends the elbows (`ArmRoom.bend_degrees`) BEND_PER_CM, else the bend eases off BEND_EASE a pass.
## Refining a few times settles it.
const HAND_PER_CM := 3.0
const BEND_PER_CM := 4.0
const BEND_EASE := 4.0


## Sets `room`'s hand turns and elbow bend for `gait` ("hand idle", "bend idle", ...) from the worst moment
## measured (`had_hand`, `had_bend`: what it was measured with).
func _put_bend(room: Dictionary, gait: String, worst: Dictionary, had_hand: Vector2, had_bend: float) -> void:
	var hang := float(worst["out"]) / maxf(1.0, float(worst["n"]))
	var hands := [had_hand.x, had_hand.y]
	var short := 0.0
	for s in 2:
		var gap := float(worst.get("gap %d" % s, INF))
		if gap == INF:
			continue
		var missing := (CLEAR_STILL - gap) * 100.0
		if missing > 0.0 and hang >= A_HANG - 0.5:
			if float(hands[s]) >= ArmRoom.HAND_MOST - 0.05:
				short = maxf(short, missing)
			hands[s] = float(hands[s]) + HAND_PER_CM * missing
		elif missing < -1.0:
			hands[s] = float(hands[s]) - HAND_PER_CM * 0.5 * (-missing - 1.0)
		hands[s] = snappedf(clampf(float(hands[s]), 0.0, ArmRoom.HAND_MOST), 0.1)
	var bend := had_bend + BEND_PER_CM * short if short > 0.0 else had_bend - BEND_EASE
	bend = snappedf(clampf(bend, 0.0, ArmRoom.BEND_MOST), 0.1)
	if float(hands[0]) > 0.0 or float(hands[1]) > 0.0:
		room["hand " + gait] = hands
	else:
		room.erase("hand " + gait)
	if bend > 0.0:
		room["bend " + gait] = bend
	else:
		room.erase("bend " + gait)


## The hand turns `gait` had for the model at `path` in `rooms` (refining), else none.
func _had_hand(rooms: Dictionary, path: String, gait: String) -> Vector2:
	var r: Variant = rooms.get(path.get_file().get_basename())
	return ArmRoom.pair((r as Dictionary).get("hand " + gait, 0.0)) if r is Dictionary else Vector2.ZERO


## The elbow bend `gait` had for the model at `path` in `rooms` (refining), else none.
func _had_bend(rooms: Dictionary, path: String, gait: String) -> float:
	var r: Variant = rooms.get(path.get_file().get_basename())
	return float((r as Dictionary).get("bend " + gait, 0.0)) if r is Dictionary else 0.0


## The room `gait` had for the model at `path` in `rooms` (refining), else none.
func _had(rooms: Dictionary, path: String, gait: String) -> Vector2:
	var r: Variant = rooms.get(path.get_file().get_basename())
	if not (r is Dictionary) or not (r as Dictionary).has(gait):
		return Vector2.ZERO
	return ArmRoom.pair((r as Dictionary)[gait])
