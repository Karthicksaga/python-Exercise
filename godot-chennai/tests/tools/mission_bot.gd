class_name MissionBot
extends RefCounted
## Plays the game's missions, short stories and city jobs end to end the way a player does (owner,
## 10 Dec 2026: "play ALL the missions end to end"): it takes a job from the JOBS board or talks to
## the contact and presses START, gets into the vehicle the marker points at, goes to every marker
## the HUD shows in order, waits there while passengers, patients and goods change hands, and
## checks after every step that the step finished, the objective text and the marker moved on, the
## people appeared, boarded, rode and got out, and that the pay, reputation and medal arrived and
## nothing was left behind. It also plays the failures players hit: leaving the vehicle mid-job,
## the clock running out, police stars, a knock-out, a wrecked vehicle on a strict objective.
##
## It drives the real `MissionsLayer` (its own fixed step, HUD, board, briefing card, place
## dialogs), the real `Driving` and player, real `Vehicle`s and `FareFigures`, on `MissionsGround`
## (flat ground that the bot moves under the player, so markers kilometres apart can be visited).
## Getting from marker to marker is a teleport (the travel itself is not what is tested); what the
## rules cannot see on this ground is filled in through the layer's own hooks, exactly where the
## game's systems fill it: a defeat group is "cleared" (`CombatWiring` fights it in the game), an
## evade raises then drops the stars, the train cab's station is set (`RailwayWiring`).
## Not a test file and not game code: `tests/scene/test_mission_playthrough.gd` and
## `tests/tools/mission_bot_run.gd` use it. Waits in game time only.

const SAVE := "user://mission-bot.json"
## Game seconds a step may take before it counts as stuck (a bus stop with five people is ~40 s).
const STEP_TIMEOUT := 150.0
## Metres short of a stop where the bot first looks: the passenger must already wait there.
const APPROACH := 40.0
## The board's reputation for a run, so the bus jobs (55, 62) can be taken.
const REPUTATION := 70

## Counts the engine's errors (push_error, script errors) while an item plays.
class ErrorLog extends Logger:
	var mutex := Mutex.new()
	var lines: PackedStringArray = PackedStringArray()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		mutex.lock()
		lines.append("%s:%d %s %s" % [file, line, code, rationale])
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> PackedStringArray:
		mutex.lock()
		var out := lines.duplicate()
		lines.clear()
		mutex.unlock()
		return out


var tree: SceneTree
var parent: Node
var g: MissionsGround = null
var errors: ErrorLog = ErrorLog.new()
## What the game's other systems would report, filled into the status through the layer's hooks.
var cleared: Dictionary = {}
var wanted := 0
var wrecked := false
var cab_on := false
var cab_station := ""
var on_train := false

## The item being played.
var item: Dictionary = {}
var opts: Dictionary = {}
var fatal := ""
var step := ""
var steps_done: PackedStringArray = PackedStringArray()
var failed_checks: PackedStringArray = PackedStringArray()
var notes: PackedStringArray = PackedStringArray()
var _results: Array[Dictionary] = []
var _retries: Array[Dictionary] = []
var _medal := ""
var _job_events: Array[Dictionary] = []
var _seen: Dictionary = {}
var _stretcher_seen := false
var _left_done := false
var _wanted_done := false
var _timeout_done := false
var _ko_done := false
var _wreck_done := false
## The bot did something this step that moved play on without moving the cursor (got back in).
var _acted := false
## The vehicle the player last got into (a player walks back to it).
var _last_vehicle: Vehicle = null


func _init(scene_tree: SceneTree, holder: Node) -> void:
	tree = scene_tree
	parent = holder
	OS.add_logger(errors)


## Stop counting errors (call when done with the bot).
func close() -> void:
	OS.remove_logger(errors)


# --- What there is to play ------------------------------------------------------------------------

## Every mission (stages, extras, the campaign), story and city job: [{kind, id, title, vehicle}].
static func all_items(c: GameContent) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in c.missions:
		out.append({"kind": "mission", "id": m.id, "title": m.title, "group": "stage %d" % m.stage})
	for m in c.extras:
		out.append({"kind": "mission", "id": m.id, "title": m.title, "group": "extra"})
	for m in c.campaign:
		out.append({"kind": "mission", "id": m.id, "title": m.title, "group": "campaign"})
	for s in c.stories:
		out.append({"kind": "story", "id": s.id, "title": s.title, "group": "story"})
	for j in c.jobs:
		out.append({"kind": "job", "id": j.id, "title": j.title, "group": "job (%s, %s)" % [j.kind, j.vehicle]})
	return out


## One line per step of an item, for the inventory: "type mode/vehicle [fare|goods]".
static func steps_of(c: GameContent, it: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var id := str(it["id"])
	match str(it["kind"]):
		"job":
			var j := c.job(id)
			if j.share != null:
				out.append("share route %s to %s" % [j.share.from, j.share.to])
			for s in j.stops:
				out.append("stop%s%s%s" % [_fare_text(s.fare), " goods " + s.goods.action if s.goods != null else "", " wait %ds" % int(s.dwell) if s.dwell > 0.0 else ""])
		"story":
			for st in c.stories:
				if st.id == id:
					for o in st.steps:
						out.append(_objective_text(o))
		_:
			var m := c.any_mission(id)
			for o in m.objectives:
				out.append(_objective_text(o))
	return out


static func _objective_text(o: MissionData.Objective) -> String:
	var t := o.type
	if o.type == "enter":
		t += " " + o.vehicle
	elif o.mode != "":
		t += " " + o.mode
	if o.type == "activity":
		t += " " + (o as StoryRunner.Step).activity
	if o.type == "defeat":
		t += " " + o.group
	t += _fare_text(o.fare)
	if o.goods != null:
		t += " goods " + o.goods.action
	if o.if_flag != "":
		t += " (if %s)" % o.if_flag
	if o.unless_flag != "":
		t += " (unless %s)" % o.unless_flag
	return t


static func _fare_text(f: MissionData.Fare) -> String:
	if f == null:
		return ""
	var parts := PackedStringArray()
	if f.board > 0:
		parts.append("+%d" % f.board)
	if f.alight > 0:
		parts.append("-%d" % f.alight)
	return " fare %s%s%s" % [" ".join(parts), " patient" if f.patient else "", " pickup" if f.has_pickup else ""]


# --- Playing one item ---------------------------------------------------------------------------

## Play `it` ({kind, id}) from a fresh save. `options`: "leave" (get out mid-job and back in),
## "timeout" (the job's clock runs out), "wanted" (three stars mid-job), "knockout" (knocked out
## mid-job, as `CombatWiring` cancels it), "wreck" (the vehicle wrecked on a strict objective, then
## RETRY). Returns {id, kind, ok, step, error, checks, notes, steps, paid, medal, seconds}.
func play(it: Dictionary, options: Dictionary = {}) -> Dictionary:
	item = it
	opts = options
	fatal = ""
	step = "start"
	steps_done.clear()
	failed_checks.clear()
	notes.clear()
	_results.clear()
	_retries.clear()
	_job_events.clear()
	_medal = ""
	_left_done = false
	_wanted_done = false
	_timeout_done = false
	_ko_done = false
	_wreck_done = false
	_last_vehicle = null
	cleared = {}
	wanted = 0
	wrecked = false
	cab_on = false
	cab_station = ""
	on_train = false
	errors.take()
	var started := Time.get_ticks_msec()
	var game_start := GameLoop.clock.hour
	await _setup()
	var money_before := 0
	if fatal == "":
		_prepare()
		money_before = _s().runner.balance()
		await _start()
	if fatal == "":
		await _play_steps()
	var paid := _s().runner.balance() - money_before if g != null else 0
	if fatal == "" and not bool(opts.get("expect_fail", false)):
		await _finish_checks(money_before)
	for e in errors.take():
		failed_checks.append("engine error: %s" % e)
	var out := {"id": str(it["id"]), "kind": str(it["kind"]), "ok": fatal == "" and failed_checks.is_empty(),
		"step": step if fatal != "" else (failed_checks[0] if not failed_checks.is_empty() else ""), "error": fatal,
		"checks": failed_checks.duplicate(), "notes": notes.duplicate(), "steps": steps_done.duplicate(), "paid": paid,
		"medal": _medal, "seconds": (Time.get_ticks_msec() - started) / 1000.0}
	await _teardown()
	GameLoop.clock.hour = game_start
	return out


func _s() -> MissionSession:
	return g.layer.session


func _setup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	if tree.paused:
		tree.paused = false
	g = MissionsGround.make(SAVE)
	parent.add_child(g)
	await _frames(3)
	var layer := g.layer
	layer.combat_status = _fill_status
	layer.cab_status = _fill_cab
	layer.on_train = func() -> bool: return on_train or cab_on
	var s := layer.session
	s.result.connect(func(title: String, message: String, _board: bool) -> void: _results.append({"title": title, "message": message}))
	s.retry_offered.connect(func(reason: String, reason_id: String, checkpoint: int) -> void: _retries.append({"reason": reason, "id": reason_id, "checkpoint": checkpoint}))
	s.stage_result.connect(func(_t: String, medal: String, _goals: Array, _paid: int, _r: bool) -> void: _medal = medal if medal != "" else "none")


func _teardown() -> void:
	if g == null:
		return
	tree.paused = false
	g.queue_free()
	g = null
	await _frames(3)


func _fill_status(p: MissionData.PlayerStatus) -> void:
	p.cleared = cleared
	p.wanted = wanted
	p.wrecked = wrecked


func _fill_cab(p: MissionData.PlayerStatus) -> void:
	if cab_on:
		p.in_cab = true
		p.cab_station = cab_station
		p.cab_error = 0.0


## The save before the item: everything it needs done (its strand and gates, `MissionGraph.requires`),
## money, and the reputation the bus jobs ask for.
func _prepare() -> void:
	var s := _s()
	var stages: Array = []
	var extras: Array = []
	var stories: Array = []
	var gr := s.runner.graph()
	var id := str(item["id"])
	if str(item["kind"]) != "job" and gr != null and gr.entry(id) != null:
		for r in gr.requires(id):
			if gr.entry(r).kind == MissionGraph.STORY:
				stories.append(r)
			elif s.content.mission(r) != null:
				stages.append(r)
			else:
				extras.append(r)
	elif str(item["kind"]) == "job":
		# A job is taken after the prologue, as a player would.
		stages = ["morning-walk", "borrowed-wheels"]
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": stages, "money": 1000, "medals": {}, "flags": {}, "extrasDone": extras, "life": {"day": 1, "stories": stories}})
	s.store.set_section(SaveStore.JOBS, {"reputation": REPUTATION, "done": 0, "failed": 0, "best": {}})
	s.store.write()
	s.reload()
	# `reload` makes a new job runner: listen to that one.
	s.jobs.job_event.connect(func(e: Dictionary) -> void: _job_events.append(e))


func _start() -> void:
	var s := _s()
	var id := str(item["id"])
	step = "start: take it as a player"
	if str(item["kind"]) == "job":
		var j := s.content.job(id)
		GameLoop.clock.hour = float(j.hours.get("from", 10.0)) + 0.5 if not j.hours.is_empty() else 10.0
		await _go_foot(float(s.content.spawn["x"]), float(s.content.spawn["z"]))
		g.layer.hud.jobs_pressed.emit()
		if not g.layer.hud.dialog_open():
			fatal = "the JOBS button did not open the board"
			return
		if not g.layer.hud.buttons.has(id):
			fatal = "the board does not list %s" % id
			return
		if g.layer.hud.buttons[id].disabled:
			fatal = "the board refuses %s" % id
			return
		g.layer.hud.press(id)
		await _frames(2)
		if s.jobs.job() == null or s.jobs.job().id != id:
			fatal = "TAKE JOB did not start %s" % id
			return
		_check(not g.layer.hud.dialog_open() and not tree.paused, "the board closes and play goes on")
		steps_done.append("took the job from the board")
		return
	var gr := s.runner.graph()
	var e := gr.entry(id)
	if e == null:
		fatal = "%s is not in the open-world graph: no contact offers it" % id
		return
	if gr.is_auto(id):
		if s.runner.mission() == null or s.runner.mission().id != id:
			fatal = "prologue mission %s does not start by itself" % id
		else:
			steps_done.append("runs by itself (prologue)")
		return
	GameLoop.clock.hour = float(e.hours.get("from", 12.0)) + 0.5 if not e.hours.is_empty() else 12.0
	var strand := gr.strand_of(id)
	var who := gr.contact(strand.contact) if strand != null else null
	if who == null:
		fatal = "no contact for %s" % id
		return
	await _go_foot(who.x + 1.0, who.z)
	var talk_shown := await _until(func() -> bool: return g.layer.hud.talk_button.visible, 3.0)
	if not talk_shown:
		fatal = "TALK is not offered at %s (offer_near: %s)" % [who.id, str(not s.offer_near(Vector2(who.x + 1.0, who.z), GameLoop.clock.hour, s.life.day()).is_empty())]
		return
	g.layer.hud.talk_button.pressed.emit()
	if not g.layer.briefing.is_open():
		fatal = "TALK did not open the briefing card"
		return
	if not g.layer.briefing.press("start"):
		fatal = "the briefing card has no START for %s at %.1f h" % [id, GameLoop.clock.hour]
		return
	await _frames(2)
	var on := s.stories.story() != null and s.stories.story().id == id or s.runner.mission() != null and s.runner.mission().id == id
	if not on:
		fatal = "START did not start %s" % id
		return
	_check(not tree.paused, "the card closes and play goes on")
	steps_done.append("TALK %s, START" % who.id)


# --- The step loop ------------------------------------------------------------------------------

func _cursor() -> String:
	var s := _s()
	var j := s.jobs.job()
	if j != null:
		var sh := s.jobs.share()
		var extra := "%d:%d" % [sh.aboard(), sh.fares()] if sh != null else ""
		# Not `started`: the clock starting on the way to the first stop is not the stop being done.
		return "job:%s:%d:%s" % [j.id, s.jobs.stop_number(), extra]
	var st := s.stories.story()
	if st != null:
		return "story:%s:%d:%s" % [st.id, s.stories.step_number(), str(s.stories.fare_pickup())]
	var m := s.runner.mission()
	if m != null:
		return "mission:%s:%d" % [m.id, s.runner.objective_number()]
	return "free"


func _over() -> bool:
	var s := _s()
	var id := str(item["id"])
	match str(item["kind"]):
		"job":
			return s.jobs.job() == null
		"story":
			return s.stories.story() == null
	return s.runner.mission() == null or s.runner.mission().id != id


func _play_steps() -> void:
	var guard := 0
	while fatal == "" and guard < 80:
		guard += 1
		await _settle_dialogs()
		if fatal != "" or _over():
			return
		var before := _cursor()
		var mode_before := _mode()
		_acted = false
		await _do_current()
		if fatal != "":
			return
		if _cursor() == before and _mode() == mode_before and not _acted and not _over() and not g.layer.hud.dialog_open():
			fatal = "stuck: the step did not finish within %d game seconds" % int(STEP_TIMEOUT)
			return
	if fatal == "" and not _over():
		fatal = "too many steps (a loop)"


## Close what holds the game: a choice (the first option), a result, the medals; a retry is a failure.
func _settle_dialogs() -> void:
	for k in 6:
		await _frames(1)
		if not g.layer.hud.dialog_open():
			return
		match g.layer._dialog:
			"choice":
				var options := _s().runner.pending_choice()
				if options.is_empty():
					fatal = "a choice dialog with no options"
					return
				var id := str(options[0].get("id", ""))
				_check(g.layer.hud.press(id), "the choice's first option can be pressed")
				steps_done.append("chose %s" % id)
			"medals", "result":
				_check(g.layer.hud.press("continue"), "CONTINUE on the %s screen" % g.layer._dialog)
			"retry":
				if bool(opts.get("wreck", false)) and _wreck_done and g.layer.hud.buttons.has("retry"):
					steps_done.append("RETRY after %s" % (str(_retries[-1]["reason"]) if not _retries.is_empty() else "?"))
					wrecked = false
					g.layer.hud.press("retry")
					continue
				fatal = "failed: %s" % (str(_retries[-1]["reason"]) if not _retries.is_empty() else "retry dialog")
				return
			_:
				if not g.layer.hud.press("continue"):
					g.layer.hud.press("close")


func _do_current() -> void:
	var s := _s()
	var j := s.jobs.job()
	if j != null:
		await _do_job(j)
		return
	var o := s.objective()
	if o == null:
		await _frames(2)
		return
	step = "%s: %s" % [o.type, Tr.src(o.label)]
	var before := _cursor()
	await _check_hud(Tr.src(o.label), o.type != "choice")
	match o.type:
		"enter":
			await _do_enter(o.vehicle)
			if fatal == "" and o.vehicle != "cab":
				await _progress(before, 5.0)
		"reach", "fragile", "hazard_zone":
			await _do_reach(o)
		"activity":
			await _do_activity(o as StoryRunner.Step)
		"defeat":
			await _do_defeat(o)
		"evade":
			await _do_evade(o, before)
		"chase":
			await _do_chase(o, before)
		"tail":
			await _do_tail(o, before)
		"choice":
			await _frames(3)
			if g.layer._dialog != "choice":
				_check(false, "the choice '%s' shows its dialog" % o.label)
				s.choose(str(o.options[0].get("id", "")))
		"cab_stop":
			await _go_foot(o.x, o.z)
			cab_on = true
			cab_station = o.station
			await _progress(before, 5.0)
			if fatal == "" and _cursor() != before:
				steps_done.append("cab_stop %s (railway simulated)" % o.station)
		_:
			fatal = "unknown objective type %s" % o.type
	if fatal == "" and _cursor() != before and o.type in ["enter", "defeat", "evade", "chase", "tail", "activity"]:
		steps_done.append("%s done" % o.type)


## The HUD's objective line names the step now being played (`label`, English mission text).
func _check_hud(label: String, wanted_line: bool) -> void:
	await _frames(3)
	if not wanted_line or g.layer.hud.dialog_open():
		return
	var text := g.layer.hud.objective_label.text
	# G-1953: out of the vehicle the step needs, the line is to get back in it (it was the step's label).
	var kind := MissionSession.missing_vehicle(_s().objective(), _mode())
	if kind != "" and _s().jobs.job() == null:
		_check(text.contains(Tr.line("msn.get_back_in", [Tr.ref(str(MissionSession.VEHICLE_NOUN_KEYS[kind]))])), "the HUD asks to get back in (HUD: '%s')" % text)
		return
	_check(text.contains(label.left(24)), "the HUD names the step (HUD: '%s')" % text)


## The marker the HUD shows now (the layer's `target`), after a few frames.
func _marker() -> Dictionary:
	await _frames(3)
	return g.layer.target


func _mode() -> String:
	var v := g.layer.driven()
	return String(v.type.kind) if v != null else "foot"


func _do_enter(kind: String) -> void:
	if kind == "cab":
		# The train's cab, boarded at a station: the railway is not on this ground.
		var t := await _marker()
		_check(not t.is_empty(), "the cab's station has a marker")
		if _mode() != "foot":
			await _get_out()
		if not t.is_empty():
			await _go_foot(float(t["x"]), float(t["z"]))
		cab_on = true
		cab_station = ""
		await _progress(_cursor(), 5.0)
		steps_done.append("entered the train cab (railway simulated)")
		return
	cab_on = false
	if _mode() == kind:
		return
	if _mode() != "foot":
		await _get_out()
		if fatal != "":
			return
	var t := await _marker()
	if t.is_empty():
		fatal = "no marker leads to a %s" % kind
		return
	_check(StringName(str(t.get("kind", ""))) == MarkerKind.VEHICLE, "the marker for the %s is a vehicle marker (%s)" % [kind, str(t.get("kind", ""))])
	var v := await _vehicle_at(Vector2(float(t["x"]), float(t["z"])), kind)
	if v == null:
		fatal = "no %s where the marker points (%.0f, %.0f)" % [kind, float(t["x"]), float(t["z"])]
		return
	await _frames(3)
	var marker: Dictionary = g.layer.target
	if not marker.is_empty():
		_check(Vector2(float(marker["x"]), float(marker["z"])).distance_to(WorldOrigin.to_world(v.global_position)) < 3.5, "the marker sits on the %s" % kind)
	await _board(v)
	if fatal == "":
		steps_done.append("got into the %s %s" % [kind, String(v.id)])


## A vehicle of `kind` near `at` (the bot walks up to it; parked ones appear as the player nears).
func _vehicle_at(at: Vector2, kind: String) -> Vehicle:
	await _go_foot(at.x + 6.0, at.y)
	var found: Array[Vehicle] = [null]
	await _until(func() -> bool:
		for n in tree.get_nodes_in_group(Vehicle.GROUP):
			var v := n as Vehicle
			if v != null and String(v.type.kind) == kind and not v.is_driven() and WorldOrigin.to_world(v.global_position).distance_to(at) < 8.0:
				found[0] = v
				return true
		return false, 4.0)
	return found[0]


func _board(v: Vehicle) -> void:
	g.driving.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), 0.0)
	await _frames(2)
	if not g.driving.enter(v):
		fatal = "Driving.enter refused the %s" % String(v.type.kind)
		return
	if not await _until(func() -> bool: return g.driving.mode() == &"driving", 10.0):
		fatal = "never got into the %s" % String(v.type.kind)
		return
	_last_vehicle = v


func _get_out() -> void:
	var v := g.layer.driven()
	if v == null:
		return
	v.set_speed(0.0)
	await _frames(3)
	if not g.driving.exit():
		fatal = "cannot get out of the %s" % String(v.type.kind)
		return
	if not await _until(func() -> bool: return g.driving.mode() == &"foot" and g.driving.boarding == null, 10.0):
		fatal = "never got out of the %s" % String(v.type.kind)


## Move the flat ground under (x, z) and the player (or the vehicle they drive) there, stopped.
func _go(x: float, z: float) -> void:
	_place(x, z)
	await _frames(2)


func _place(x: float, z: float) -> void:
	var ground := g.get_node("Ground") as Node3D
	var p := WorldOrigin.to_scene_xz(x, z, 0.0)
	if ground.global_position.distance_to(Vector3(p.x, 0.0, p.z)) > 500.0:
		ground.global_position = Vector3(p.x, 0.0, p.z)
	var v := g.layer.driven()
	if v != null:
		v.teleport(Vector3(p.x, v.global_position.y, p.z), v.global_rotation.y)
		v.set_speed(0.0)
	else:
		g.rig.place(Vector3(p.x, 0.05, p.z), 0.0)


func _go_foot(x: float, z: float) -> void:
	if g.layer.driven() != null:
		await _get_out()
	await _go(x, z)


# --- Reach-like steps: places, fares and goods ----------------------------------------------------

func _aboard() -> int:
	var s := _s()
	if s.jobs.job() != null:
		return s.jobs.aboard()
	if s.stories.story() != null:
		return s.stories.aboard()
	return s.runner.aboard()


func _do_reach(o: MissionData.Objective) -> void:
	var s := _s()
	var before := _cursor()
	if bool(opts.get("wreck", false)) and o.strict and not _wreck_done and _mode() != "foot":
		# The vehicle burns out on a strict objective: the stage fails and offers RETRY.
		_wreck_done = true
		_acted = true
		wrecked = true
		await _until(func() -> bool: return not _retries.is_empty() or g.layer.hud.dialog_open(), 3.0)
		_check(not _retries.is_empty() and str(_retries[-1]["id"]) == "vehicle_destroyed", "wreck: the strict objective fails as vehicle destroyed (%s)" % (str(_retries[-1]) if not _retries.is_empty() else "no failure"))
		_check(g.layer._dialog == "retry", "wreck: the RETRY dialog is up")
		steps_done.append("vehicle wrecked on a strict objective: failed, RETRY offered")
		return
	if o.mode == "foot" and _mode() != "foot":
		cab_on = false
		await _get_out()
	elif o.mode != "" and o.mode != "foot" and _mode() != o.mode:
		if _mode() == "foot" and is_instance_valid(_last_vehicle) and String(_last_vehicle.type.kind) == o.mode:
			# Left it by the door for a step on foot: walk back to it, as a player does.
			notes.append("'%s' needs the %s again with no 'get in' step: walked back to it" % [Tr.src(o.label), o.mode])
			await _go(WorldOrigin.to_world(_last_vehicle.global_position).x + 3.0, WorldOrigin.to_world(_last_vehicle.global_position).y)
			await _board(_last_vehicle)
		else:
			_check(false, "'%s' needs a %s but the player is %s (no step gave one)" % [o.label, o.mode, _mode()])
			await _do_enter(o.mode)
	if fatal != "":
		return
	var t := await _marker()
	if _cursor() != before:
		# Already there (a foot leg that ends where the vehicle stopped): done before the bot looked.
		steps_done.append("reached at once: %s" % Tr.src(o.label))
		return
	if t.is_empty():
		fatal = "no marker for '%s'" % o.label
		return
	var story_pickup := s.stories.story() != null and s.stories.fare_pickup()
	var fare: FareStop = (s.fare_scene().get("stop") as FareStop) if not s.fare_scene().is_empty() else null
	var goods: GoodsStop = (s.goods_scene().get("stop") as GoodsStop) if not s.goods_scene().is_empty() else null
	var runner_fare := s.stories.fare() if s.stories.story() != null else s.runner.fare()
	var runner_goods := s.runner.goods() if s.stories.story() == null else null
	if runner_fare != null and fare == null:
		_check(false, "'%s': people change hands but nobody is drawn (fare_scene is empty)" % o.label)
	if runner_goods != null and goods == null:
		_check(false, "'%s': goods change hands but nobody is drawn (goods_scene is empty)" % o.label)
	var want := MarkerKind.of_objective(o)
	if story_pickup:
		want = MarkerKind.PICKUP
	elif runner_fare != null:
		want = MarkerKind.PICKUP if runner_fare.fare.board > 0 and runner_fare.fare.alight == 0 else MarkerKind.DROPOFF
	elif runner_goods != null:
		want = MarkerKind.PICKUP if runner_goods.goods.action == "load" else MarkerKind.DROPOFF
	_check(StringName(str(t.get("kind", ""))) == want, "'%s': the marker says %s, expected %s" % [o.label, str(t.get("kind", "")), want])
	await _fare_visit(t, runner_fare, runner_goods, o.label, before, o.by_train)


## Go to the marker `t` and wait for the step: first APPROACH metres short (the waiting passenger
## or sender must already stand at the kerb, a rider sit in the vehicle), then into the marker,
## stopped, until the cursor moves on. Checks who was drawn and the count aboard.
func _fare_visit(t: Dictionary, fare: FareStop, goods: GoodsStop, label: String, before: String, by_train: bool = false) -> void:
	var tx := float(t["x"])
	var tz := float(t["z"])
	var label_src := Tr.src(label)
	if fare != null or goods != null:
		var moving := (fare != null and fare.started()) or (goods != null and goods.started())
		await _go(tx, tz + APPROACH + float(t.get("radius", 0.0)))
		await _frames(4)
		if moving:
			# Already in the marker on arrival (a vehicle parked inside it): driving off, the person
			# walks back to the kerb; they must be standing there again.
			await _until(func() -> bool: return not ((fare != null and fare.started()) or (goods != null and goods.started())), 20.0)
			await _frames(2)
		var stages := g.layer.figures.stages()
		if fare != null:
			if fare.fare.board > 0:
				_check(stages.has("waiting"), "'%s': the passenger waits at the kerb before the vehicle arrives (%s)" % [label_src, ",".join(stages)])
				var kerb := Vector2(fare.fare.kerb_x, fare.fare.kerb_z)
				var near := false
				for p in g.layer.figures.people:
					var at := WorldOrigin.to_world(p["position"] as Vector3)
					near = near or (str(p["stage"]) == "waiting" and at.distance_to(kerb) < 3.0)
				_check(near, "'%s': they stand at the kerb spot" % label_src)
			if fare.fare.alight > 0 and _mode() != "foot":
				_check(stages.has("riding"), "'%s': the rider sits in the vehicle on the way (%s)" % [label_src, ",".join(stages)])
		if goods != null:
			var has_sender := false
			for p in g.layer.figures.people:
				has_sender = has_sender or str(p["kind"]) == "sender"
			_check(has_sender, "'%s': someone waits with the goods" % label_src)
	var aboard_before := _aboard()
	var cargo_before: Array = _s().goods_scene().get("cargo", []) as Array
	_seen = {}
	_stretcher_seen = false
	if by_train:
		on_train = true
	await _go(tx, tz)
	await _progress(before, STEP_TIMEOUT)
	on_train = false
	if fatal != "" or _cursor() == before:
		return
	var seen := ",".join(PackedStringArray(_seen.keys()))
	if fare != null:
		if fare.fare.board > 0:
			_check(_seen.has("walking") or _seen.has("entering"), "'%s': the passenger walked to the door and got in (%s)" % [label_src, seen])
		if fare.fare.alight > 0:
			_check(_seen.has("exiting") or _seen.has("leaving"), "'%s': the rider got out and walked off (%s)" % [label_src, seen])
		if fare.fare.patient:
			_check(_stretcher_seen, "'%s': the patient's stretcher was drawn" % label_src)
		var expect := aboard_before + fare.fare.board - fare.fare.alight
		# A story's pick-up leg: the stop's count is the drop's next.
		_check(_aboard() == maxi(0, expect), "'%s': %d aboard after the stop, expected %d" % [label_src, _aboard(), maxi(0, expect)])
		steps_done.append("%s: %s%s (aboard %d)" % [label_src, "+%d " % fare.fare.board if fare.fare.board > 0 else "", "-%d" % fare.fare.alight if fare.fare.alight > 0 else "", _aboard()])
	elif goods != null:
		_check(_seen.has("walking") or _seen.has("handing"), "'%s': the goods were handed over (%s)" % [label_src, seen])
		steps_done.append("%s: goods %s (%s -> %s)" % [label_src, goods.goods.action, ",".join(PackedStringArray(cargo_before)), ",".join(PackedStringArray(_s().goods_scene().get("cargo", []) as Array))])
	else:
		steps_done.append("reached: %s" % label_src)


## Wait until the cursor moves on (or the item ends, or a dialog opens), at most `seconds` of game
## time, sampling who is drawn every frame. `follow` (optional) runs before each frame.
func _progress(before: String, seconds: float, follow: Callable = Callable()) -> bool:
	var frames := int(seconds * Engine.physics_ticks_per_second)
	for i in frames:
		if follow.is_valid():
			follow.call()
		await tree.physics_frame
		_sample()
		if _cursor() != before or _over() or g.layer.hud.dialog_open():
			return true
	return false


func _sample() -> void:
	for st in g.layer.figures.stages():
		_seen[st] = true
	var stretcher := g.layer.figures.get_node_or_null("Stretcher") as Node3D
	if stretcher != null and stretcher.visible:
		_stretcher_seen = true


# --- The other objective types --------------------------------------------------------------------

func _do_activity(st: StoryRunner.Step) -> void:
	var before := _cursor()
	await _go_foot(st.x, st.z)
	if fatal != "":
		return
	await _frames(4)
	_check(g.layer.hud.inside_button.visible, "'%s': the place offers INSIDE" % Tr.src(st.label))
	g.layer.hud.inside_pressed.emit()
	await _frames(1)
	if not g.layer.hud.dialog_open():
		fatal = "INSIDE did not open %s" % st.place
		return
	var row := "activity:%s" % st.activity
	if not g.layer.hud.buttons.has(row):
		fatal = "%s does not offer %s" % [st.place, row]
		return
	g.layer.hud.press(row)
	if st.activity == "gym-bet":
		# The needle game: lift when the needle is in the good band, five times.
		for rep in Life.WORKOUT_REPS:
			await _until(func() -> bool: return Life.good_rep(Life.needle_at(g.layer._needle_t)), 10.0)
			g.layer.hud.lift_pressed.emit()
			await _frames(2)
	await _progress(before, 5.0)
	if g.layer.hud.dialog_open() and g.layer._dialog == "place":
		g.layer.hud.press("close")


func _do_defeat(o: MissionData.Objective) -> void:
	var s := _s()
	var before := _cursor()
	if not s.content.enemies.has(o.group):
		fatal = "defeat group '%s' has no enemies in the content: it can never be cleared" % o.group
		return
	var nearest := INF
	for spot: EnemySpot in s.content.enemies[o.group]:
		nearest = minf(nearest, Vector2(spot.x, spot.z).distance_to(Vector2(o.x, o.z)))
	_check(nearest <= maxf(80.0, o.radius + 50.0), "defeat '%s': its enemies stand %.0f m from the marker" % [o.group, nearest])
	var t := await _marker()
	_check(StringName(str(t.get("kind", ""))) == MarkerKind.FIGHT, "the fight's marker is a FIGHT marker")
	if _mode() != "foot":
		await _get_out()
	await _go(o.x, o.z)
	# The fight itself is CombatWiring's (not on this ground): the group is beaten.
	cleared[o.group] = true
	await _progress(before, 5.0)
	steps_done.append("defeated %s (fight simulated)" % o.group)


func _do_evade(o: MissionData.Objective, before: String) -> void:
	# CombatWiring raises the stars when an evade starts; losing them ends it.
	wanted = maxi(1, o.stars)
	await _game_seconds(1.0)
	wanted = 0
	await _progress(before, 5.0)
	steps_done.append("evaded %d stars (police simulated)" % maxi(1, o.stars))


func _do_chase(o: MissionData.Objective, before: String) -> void:
	if _mode() == "foot":
		_check(false, "chase '%s' started on foot (needs a vehicle)" % o.label)
		await _do_enter(o.quarry if o.quarry in ["car", "bike", "auto"] else "car")
	var runner := _s().runner
	var follow := func() -> void:
		var q: Variant = runner.quarry()
		if q is Dictionary:
			_place(float((q as Dictionary)["x"]), float((q as Dictionary)["z"]))
	var seconds := Chase.path_length(o.path) / maxf(1.0, o.speed) + 30.0
	await _progress(before, seconds, follow)


func _do_tail(o: MissionData.Objective, before: String) -> void:
	var runner := _s().runner
	var gap := (o.near + o.far) * 0.5
	var length := Chase.path_length(o.path)
	var first := Vector2(float(o.path[0]["x"]), float(o.path[0]["z"]))
	var second := Vector2(float(o.path[1]["x"]), float(o.path[1]["z"])) if o.path.size() > 1 else first + Vector2(0, -1)
	var back := (first - second).normalized()
	var follow := func() -> void:
		var travelled := minf(runner._tail_travelled, length)
		if travelled >= gap:
			var p := Chase.point_along(o.path, travelled - gap)
			_place(float(p["x"]), float(p["z"]))
		else:
			var at := first + back * (gap - travelled)
			_place(at.x, at.y)
	await _progress(before, length / maxf(1.0, o.speed) + 60.0, follow)
	if _cursor() != before:
		steps_done.append("tailed %.0f m unseen (peak suspicion %.0f)" % [length, runner.stats().suspicion_peak])


# --- City jobs ----------------------------------------------------------------------------------

func _do_job(j: JobData.Job) -> void:
	var s := _s()
	var before := _cursor()
	if _mode() != j.vehicle:
		step = "job: get in the %s" % j.vehicle
		if s.jobs.started():
			_check(g.layer.hud.objective_label.text.contains(Tr.line("msn.get_back_in", [Tr.ref(str(MissionSession.VEHICLE_NOUN_KEYS.get(j.vehicle, "veh.noun.car")))])), "the HUD asks to get back in (%s)" % g.layer.hud.objective_label.text)
		await _do_enter(j.vehicle)
		if fatal == "":
			await _until(func() -> bool: return _mode() == j.vehicle, 2.0)
		return
	if s.jobs.share() != null:
		await _do_share(j)
		return
	var stop := s.jobs.stop()
	if stop == null:
		await _frames(2)
		return
	step = "job stop %d: %s" % [s.jobs.stop_number() + 1, Tr.src(stop.label)]
	await _check_hud(Tr.src(stop.label), true)
	await _failure_paths(j)
	if fatal != "" or _over() or s.jobs.job() == null or g.layer.hud.dialog_open():
		return
	if _mode() != j.vehicle:
		return
	var t := await _marker()
	if t.is_empty():
		fatal = "no marker for the job stop"
		return
	var want := MarkerKind.of_stop(stop)
	_check(StringName(str(t.get("kind", ""))) == want, "'%s': the marker says %s, expected %s" % [Tr.src(stop.label), str(t.get("kind", "")), want])
	_check(Vector2(float(t["x"]), float(t["z"])).distance_to(Vector2(stop.x, stop.z)) < 0.5, "'%s': the marker is on the stop" % Tr.src(stop.label))
	before = _cursor()
	await _fare_visit(t, s.jobs.fare(), s.jobs.goods(), stop.label, before)
	if fatal == "" and _cursor() != before and stop.fare == null and stop.goods == null:
		steps_done.append("waited %ds at %s" % [int(stop.dwell), Tr.src(stop.label)])


## The share auto (`ShareShift`): follow the HUD's next stop (a pick-up, a drop or the route's end)
## until the shift is over; the people waiting and riding must be drawn.
func _do_share(j: JobData.Job) -> void:
	var s := _s()
	step = "share auto: %s to %s" % [j.share.from, j.share.to]
	var visits := 0
	var boarded := 0
	var dropped := 0
	var drawn_waiting := false
	_seen = {}
	while visits < 40 and s.jobs.job() != null and fatal == "":
		visits += 1
		var t := await _marker()
		if t.is_empty():
			fatal = "the share auto has no next stop"
			return
		var kind := StringName(str(t.get("kind", "")))
		if kind == MarkerKind.PICKUP and not drawn_waiting:
			await _go(float(t["x"]), float(t["z"]) + APPROACH)
			await _frames(4)
			drawn_waiting = g.layer.figures.people.size() > 0
			_check(drawn_waiting, "share auto: the passenger waiting at the kerb is drawn")
		var events_before := _job_events.size()
		var key := "%.1f,%.1f" % [float(t["x"]), float(t["z"])]
		await _go(float(t["x"]), float(t["z"]))
		await _until(func() -> bool:
			_sample()
			var now: Dictionary = g.layer.target
			return s.jobs.job() == null or now.is_empty() or "%.1f,%.1f" % [float(now["x"]), float(now["z"])] != key, 20.0)
		if kind == MarkerKind.PICKUP and s.jobs.job() != null:
			# A player pulls away only once the rider is in: give them the time to get in.
			await _until(func() -> bool:
				_sample()
				return false, 3.0)
		for e: Dictionary in _job_events.slice(events_before):
			if str(e["type"]) == "boarded":
				boarded += 1
			elif str(e["type"]) == "dropped":
				dropped += 1
	steps_done.append("share auto: %d boarded, %d dropped, %d stops" % [boarded, dropped, visits])
	_check(boarded > 0 and dropped > 0, "share auto: passengers got in (%d) and out (%d)" % [boarded, dropped])
	var seen := ",".join(PackedStringArray(_seen.keys()))
	_check(_seen.has("entering") or _seen.has("inside"), "share auto: riders are drawn getting in and riding (%s)" % seen)
	_check(_seen.has("exiting") or _seen.has("leaving"), "share auto: riders are drawn getting out (%s)" % seen)


## The failures players hit, played once per run when asked (`opts`), at the job's second stop
## (a passenger or parcel aboard).
func _failure_paths(j: JobData.Job) -> void:
	var s := _s()
	if s.jobs.stop_number() < 1:
		return
	if bool(opts.get("leave", false)) and not _left_done:
		_left_done = true
		var v := g.layer.driven()
		var aboard := s.jobs.aboard()
		await _get_out()
		await _game_seconds(2.0)
		_check(s.jobs.job() != null, "leave: the job goes on when the player gets out")
		_check(s.jobs.aboard() == aboard, "leave: the passenger count is kept (%d)" % s.jobs.aboard())
		await _frames(3)
		var t: Dictionary = g.layer.target
		_check(not t.is_empty() and StringName(str(t.get("kind", ""))) == MarkerKind.VEHICLE, "leave: the marker leads back to the %s" % j.vehicle)
		if not t.is_empty() and v != null:
			_check(Vector2(float(t["x"]), float(t["z"])).distance_to(WorldOrigin.to_world(v.global_position)) < 3.5, "leave: to the one just left")
		_check(g.layer.hud.objective_label.text.contains("back in") or g.layer.hud.objective_label.text.to_lower().contains("get"), "leave: the HUD says get back in (%s)" % g.layer.hud.objective_label.text)
		if aboard > 0:
			var riders := 0
			for p in g.layer.figures.people:
				riders += 1 if bool(p["visible"]) and str(p["stage"]) in ["riding", "inside"] else 0
			if riders == 0:
				notes.append("leave: the passenger is not drawn in the parked %s while the player is out" % j.vehicle)
		_acted = true
		steps_done.append("got out mid-job, job kept")
		if v != null:
			await _board(v)
			steps_done.append("got back in")
		return
	if bool(opts.get("wanted", false)) and not _wanted_done:
		_wanted_done = true
		wanted = 3
		_acted = true
		steps_done.append("three police stars mid-job")
		return
	if bool(opts.get("knockout", false)) and not _ko_done:
		_ko_done = true
		# What CombatWiring._ko_wake does on WAKE UP.
		s.cancel_job()
		s.runner.restart_stage()
		s.save()
		await _frames(4)
		_check(s.jobs.job() == null, "knockout: the job is cancelled")
		_check(g.layer.figures.people.is_empty(), "knockout: nobody left drawn (%s)" % ",".join(g.layer.figures.stages()))
		_check(g.layer.target.is_empty(), "knockout: no marker left")
		_check(not g.layer.hud.dialog_open(), "knockout: no result screen")
		_check(s.take_job(j.id, GameLoop.clock.hour), "knockout: the job can be taken again")
		s.quit_job()
		await _settle_dialogs()
		steps_done.append("knocked out mid-job: cancelled, can take it again")
		opts["expect_fail"] = true
		return
	if bool(opts.get("timeout", false)) and not _timeout_done:
		_timeout_done = true
		var rep := s.jobs.reputation()
		var money := s.runner.balance()
		s.jobs.extend(-99999.0)
		await _until(func() -> bool: return s.jobs.job() == null, 2.0)
		await _frames(3)
		_check(s.jobs.job() == null, "timeout: the job ends")
		_check(not _results.is_empty() and str(_results[-1]["title"]) == Tr.t("msn.job_failed"), "timeout: the failed screen (%s)" % (str(_results[-1]["title"]) if not _results.is_empty() else "none"))
		_check(s.jobs.reputation() == rep - JobRunner.FAIL_REPUTATION, "timeout: reputation down by %d" % JobRunner.FAIL_REPUTATION)
		_check(s.runner.balance() == money - mini(money, j.fine), "timeout: fined ₹%d" % j.fine)
		_check(g.layer.figures.people.is_empty(), "timeout: nobody left drawn (%s)" % ",".join(g.layer.figures.stages()))
		_check(g.layer.target.is_empty(), "timeout: no marker left")
		_check(g.layer.hud.press("continue"), "timeout: CONTINUE")
		await _frames(2)
		_check(not tree.paused, "timeout: play goes on")
		_check(s.take_job(j.id, GameLoop.clock.hour), "timeout: the job can be taken again")
		s.quit_job()
		await _settle_dialogs()
		steps_done.append("ran out of time: failed, fined, can take it again")
		opts["expect_fail"] = true


# --- After the item -------------------------------------------------------------------------------

func _finish_checks(money_before: int) -> void:
	var s := _s()
	var id := str(item["id"])
	step = "after: paid, nothing left"
	await _settle_dialogs()
	var paid := s.runner.balance() - money_before
	match str(item["kind"]):
		"job":
			var j := s.content.job(id)
			var titles := PackedStringArray()
			for r in _results:
				titles.append(str(r["title"]))
			var ok_title := titles.size() > 0 and titles[-1] != Tr.t("msn.job_failed") and titles[-1].contains(Tr.src(j.title))
			_check(ok_title, "the job's completed screen (%s)" % ", ".join(titles))
			if j.share != null:
				_check(paid > 0, "the share auto's fares were paid (₹%d)" % paid)
			else:
				_check(paid >= RulesMath.js_round_int(j.payout * 0.25), "paid at least a quarter of ₹%d (₹%d)" % [j.payout, paid])
			_check(s.jobs.jobs_done() == 1, "the job counts as done")
			_check(s.jobs.reputation() >= REPUTATION - 1, "reputation kept or gained (%d)" % s.jobs.reputation())
			if bool(opts.get("wanted", false)):
				wanted = 0
		"story":
			var reward := 0
			for st in s.content.stories:
				if st.id == id:
					reward = st.reward
			_check(s.stories.completed().has(id), "the story counts as done")
			_check(paid == reward, "the story paid ₹%d (₹%d)" % [reward, paid])
			_check(not _results.is_empty(), "the story's ending is shown")
		_:
			var m := s.content.any_mission(id)
			_check(s.runner.done_ids().has(id), "the mission counts as done")
			_check(paid >= floori(float(m.reward) * 0.5) if _wreck_done else paid >= m.reward, "the mission paid ₹%d (₹%d)" % [m.reward, paid])
			if not m.goals.is_empty():
				_check(_medal != "", "the medals screen was shown")
	await _frames(4)
	_check(not tree.paused and not g.layer.hud.dialog_open(), "nothing holds the game after it")
	_check(s.runner.aboard() == 0 and s.jobs.aboard() == 0 and s.stories.aboard() == 0, "nobody counted aboard after it (%d/%d/%d)" % [s.runner.aboard(), s.jobs.aboard(), s.stories.aboard()])
	var next_auto := s.runner.mission() != null and s.runner.graph() != null and s.runner.graph().is_auto(s.runner.mission().id)
	if not next_auto:
		_check(g.layer.figures.people.is_empty(), "nobody left drawn in or by the vehicle (%s)" % ",".join(g.layer.figures.stages()))
		_check(g.layer.target.is_empty(), "no marker left (%s)" % str(g.layer.target))
		_check(not s.busy(), "free to take the next thing")
	if g.layer.driven() != null:
		await _get_out()
		_check(fatal == "", "the player can get out afterwards")
		fatal = ""


# --- Small helpers --------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> bool:
	if not ok:
		failed_checks.append("%s: %s" % [step, label])
	return ok


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _game_seconds(seconds: float) -> void:
	await _frames(int(seconds * Engine.physics_ticks_per_second))


## Wait physics frame by frame until `cond` holds, at most `seconds` of game time.
func _until(cond: Callable, seconds: float) -> bool:
	var frames := int(seconds * Engine.physics_ticks_per_second)
	for i in frames:
		if bool(cond.call()):
			return true
		await tree.physics_frame
	return bool(cond.call())
