class_name PullPairCheck
extends RefCounted
## The theft pull with both bodies (12 Dec 2026, `tools/blender/author_carjack.py`): the carjacker
## playing `player_pull*` where `assets/animations/pull_paths.json` stands him, the driver playing
## `driver_pulled*`/`bike_pulled*` with his hips on the file's path. While the carjacker's grip is
## full his palms must be on the driver's collar and near upper arm (within `GRIP`), and no limb of
## his but his arms may go into the driver's body (`DEEP`, capsules round the bones, as the Blender
## check). Placed as authored (metres of the clip rig): the game's own placement and grip correction
## are the vehicles' (`src/vehicles/pull_out.gd`).

const PATHS_FILE := "res://assets/animations/pull_paths.json"
const DT := 1.0 / 30.0
const GRIP := 0.03
const DEEP := 0.035
## The collar and upper-arm points stand this far off the bones towards the carjacker, metres.
const SURFACE := 0.06
## Bone pairs (PoseRig indices) and their radii, metres, like the Blender check.
const SEGMENTS: Array[Vector2i] = [Vector2i(0, 3), Vector2i(3, 4), Vector2i(4, 5), Vector2i(14, 15), Vector2i(15, 16),
	Vector2i(18, 19), Vector2i(19, 20), Vector2i(7, 8), Vector2i(11, 12), Vector2i(8, 9), Vector2i(12, 13)]
const RADIUS: Dictionary[int, float] = {0: 0.14, 3: 0.14, 4: 0.07, 14: 0.08, 18: 0.08, 15: 0.06, 19: 0.06, 7: 0.05, 11: 0.05, 8: 0.045, 12: 0.045}
## His segments that may touch the driver (his arms hold him).
const ARMS: Array[int] = [7, 8, 11, 12]
## The lie at the end (`lying`), metres and degrees.
const LIE_GROUND := 0.08
const LIE_BACK := 0.09
const LIE_HEEL := 0.05
const LIE_HAND := 0.025
const LIE_KNEE := Vector2(5.0, 40.0)


## The file, or {} without it.
static func layout() -> Dictionary:
	if not FileAccess.file_exists(PATHS_FILE):
		return {}
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATHS_FILE))
	return doc as Dictionary if doc is Dictionary else {}


## Faults of pull `driver_clip` ("" none) and the numbers, metres: `hand` the worst palm off its grip
## while the grip is full, held on as the game holds on (`CombatFigure.apply_grip`); `raw` the same on
## the clip alone; `elbow` the highest elbow over its shoulder then; `deep` the deepest of his limbs in
## the driver. Both figures are posed here, on the caller's clock.
static func run(carjacker: HumanFigure, driver: HumanFigure, driver_clip: String) -> Dictionary:
	var doc := layout()
	var pulls: Dictionary = doc.get("pulls", {})
	if not pulls.has(driver_clip):
		return {"why": "no layout for %s" % driver_clip, "hand": INF, "deep": INF}
	var pull: Dictionary = pulls[driver_clip]
	var player_clip := StringName(str(pull["carjacker"]))
	if not carjacker.has_action(player_clip) or not driver.has_action(StringName(driver_clip)):
		return {"why": "does not play", "hand": INF, "deep": INF}
	var hh: float = doc["hip_height"]
	var beats: Dictionary = doc["beats"]
	var full_from: float = beats["grip_full"]
	var full_to: float = (beats["throw"] as Array)[0]
	var end: float = beats["end"]
	var stand: Array = pull["stand"]
	carjacker.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(pull["yaw"]))), Vector3(stand[0], stand[1], stand[2]) * hh)
	var rows: Array = pull["hips"]
	var near := 0 if driver_clip.ends_with("_l") else 1
	var grab: float = beats["grab"]
	var throw_end: float = (beats["throw"] as Array)[1]
	var worst_hand := 0.0
	var worst_raw := 0.0
	var worst_elbow := -INF
	var worst_deep := 0.0
	var where := ""
	var lie := {}
	var toward := carjacker.global_transform * Vector3(0, 1.25, 0)
	var t := 0.0
	while t <= end:
		driver.pose_action_at(StringName(driver_clip), t)
		driver.advance(DT, 0.0, true)
		var hips := _path(rows, t) * hh
		driver.global_position += hips - driver.global_transform * driver.poser.at(PoseRig.HIPS)
		var d := _joints(driver)
		var grips := _grips(d, near, toward)
		# The clip alone, then held on as the game holds on (`apply_grip`, the weight over the beats).
		carjacker.release_grip()
		carjacker.pose_action_at(player_clip, t)
		carjacker.advance(DT, 0.0, true)
		var w := clampf((t - grab) / (full_from - grab), 0.0, 1.0) * (1.0 - clampf((t - full_to) / (throw_end - full_to), 0.0, 1.0))
		var full := t >= full_from and t <= full_to
		if full:
			worst_raw = maxf(worst_raw, _off(carjacker, near, grips))
		if w > 0.0:
			carjacker.grip_palms[near] = grips[0]
			carjacker.grip_palms[1 - near] = grips[1]
			carjacker.grip_weight = w
			carjacker.advance(0.0001, 0.0, true)
		var p := _joints(carjacker)
		toward = p[PoseRig.SPINE2]
		if full:
			worst_hand = maxf(worst_hand, _off(carjacker, near, grips))
			for side in 2:
				worst_elbow = maxf(worst_elbow, p[PoseRig.FOREARM[side]].y - p[PoseRig.ARM[side]].y)
		for a in SEGMENTS:
			if ARMS.has(a.x):
				continue
			for b in SEGMENTS:
				var gap := _segments(p[a.x], p[a.y], d[b.x], d[b.y]) - RADIUS[a.x] - RADIUS[b.x]
				if -gap > worst_deep:
					worst_deep = -gap
					where = "%.2f s his %s in the driver's %s" % [t, PoseRig.BONES[a.x], PoseRig.BONES[b.x]]
		if t + DT > end:
			lie = lying(d)
		t += DT
	carjacker.release_grip()
	carjacker.release_action()
	driver.release_action()
	var why := PackedStringArray()
	if worst_hand > GRIP:
		why.append("palm %.1f cm off the driver (%.1f cm on the clip alone)" % [worst_hand * 100.0, worst_raw * 100.0])
	if worst_elbow > 0.0:
		why.append("elbow %.1f cm over the shoulder" % (worst_elbow * 100.0))
	if not lie.is_empty() and str(lie["why"]) != "":
		why.append("lying: %s" % lie["why"])
	if worst_deep > DEEP:
		why.append("%.1f cm into the driver (%s)" % [worst_deep * 100.0, where])
	return {"why": ", ".join(why), "hand": worst_hand, "raw": worst_raw, "elbow": worst_elbow, "deep": worst_deep}


## How the thrown man lies at the end (the owner, 12 Dec 2026: "frozen mid-fall, not lying"): hips,
## heels and hands within LIE_GROUND of the ground (the back LIE_BACK under the hip joints, the heel
## LIE_HEEL under the ankle, the hand LIE_HAND under the wrist), knees bent LIE_KNEE, no foot over its knee.
static func lying(d: Array[Vector3]) -> Dictionary:
	var high := d[PoseRig.HIPS].y - LIE_BACK
	var bends: Array[float] = []
	var over := -INF
	for side in 2:
		high = maxf(high, maxf(d[PoseRig.FOOT[side]].y - LIE_HEEL, d[PoseRig.HAND[side]].y - LIE_HAND))
		var thigh := d[PoseRig.LEG[side]] - d[PoseRig.UPLEG[side]]
		var shin := d[PoseRig.FOOT[side]] - d[PoseRig.LEG[side]]
		bends.append(rad_to_deg(thigh.angle_to(shin)))
		over = maxf(over, d[PoseRig.FOOT[side]].y - d[PoseRig.LEG[side]].y)
	var why := PackedStringArray()
	if high > LIE_GROUND:
		why.append("%.1f cm off the ground (hip joints %.1f, ankles %.1f and %.1f, wrists %.1f and %.1f cm up)" % [high * 100.0,
			d[PoseRig.HIPS].y * 100.0, d[PoseRig.FOOT[0]].y * 100.0, d[PoseRig.FOOT[1]].y * 100.0, d[PoseRig.HAND[0]].y * 100.0, d[PoseRig.HAND[1]].y * 100.0])
	for b in bends:
		if b < LIE_KNEE.x or b > LIE_KNEE.y:
			why.append("knee bent %.0f deg" % b)
	if over > 0.0:
		why.append("a foot %.1f cm over its knee" % (over * 100.0))
	return {"why": ", ".join(why), "high": high, "over": over}


## The worse of the carjacker's palms off its grip (the lead hand on the collar, the other on the arm).
static func _off(carjacker: HumanFigure, near: int, grips: Array[Vector3]) -> float:
	var lead := carjacker.global_transform * carjacker.poser.palm(near)
	var back := carjacker.global_transform * carjacker.poser.palm(1 - near)
	return maxf(lead.distance_to(grips[0]), back.distance_to(grips[1]))


## The driver's hips at `t` in the seated frame (hip heights): the file's rows (t, x, z, height), 0.1 s apart.
static func _path(rows: Array, t: float) -> Vector3:
	var i := 0
	while i < rows.size() - 2 and float((rows[i + 1] as Array)[0]) <= t:
		i += 1
	var a: Array = rows[i]
	var b: Array = rows[mini(i + 1, rows.size() - 1)]
	var span := float(b[0]) - float(a[0])
	var w := clampf((t - float(a[0])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return Vector3(a[1], a[3], a[2]).lerp(Vector3(b[1], b[3], b[2]), w)


static func _joints(f: HumanFigure) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in PoseRig.BONES.size():
		out.append(f.global_transform * f.poser.at(i))
	return out


## The collar on the near side and the near upper arm, on the side facing `toward`.
static func _grips(d: Array[Vector3], near: int, toward: Vector3) -> Array[Vector3]:
	var neck := d[PoseRig.NECK]
	var shoulder := d[PoseRig.ARM[near]]
	var up := (neck - d[PoseRig.HIPS]).normalized()
	var fwd := toward - neck
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var collar := neck + (shoulder - neck) * 0.45 - up * 0.04 + fwd * SURFACE
	var upper := shoulder + (d[PoseRig.FOREARM[near]] - shoulder) * 0.45 + fwd * SURFACE * 0.8
	return [collar, upper]


static func _segments(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> float:
	var pts := Geometry3D.get_closest_points_between_segments(a, b, c, d)
	return pts[0].distance_to(pts[1])
