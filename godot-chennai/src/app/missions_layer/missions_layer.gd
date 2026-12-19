class_name MissionsLayer
extends Node
## The missions in the city (composition glue, G-130): steps the `MissionSession` (stages, city
## jobs, stories, life places) in the fixed step from the player's real state, draws its
## marker (`MissionBeacon`), HUD (`MissionHud`), the people getting in and out (`FareFigures`),
## parks the content's vehicles (`content.parking`) as the player comes near, and saves.
## No rules here: they are in `src/missions/`.
##
## In the game: `add_child(MissionsLayer.for_main(self))` once the player is in the city (see
## `docs/handoff.md`). Tests and tools call `setup(world, rig, driving)` on their own ground.

## Cast to vehicle variants for the content's parked kinds.
const VARIANTS := {"car": &"hatchback", "auto": &"auto", "bike": &"motorbike", "ambulance": &"ambulance", "bus": &"bus"}
## Parked vehicles appear within this distance of the player and are put away beyond the next.
const PARK_NEAR := 320.0
const PARK_FAR := 520.0
## Parking content is static; poll it at 10 Hz instead of scanning every physics step.
const PARK_SCAN_STEP := 0.1
## Places you can enter show their label and ring within this many metres.
const PLACE_SHOW := 90.0

var session: MissionSession
## Frames between rebuilds of the markers and HUD lines (G-1270; quality presets set it: Low 2, else 1).
static var hud_every: int = 1
var _hud_skip: int = 0
var _hud_dt: float = 0.0
## Messages from outside the missions (the flood's alerts, G-1432), shown first in MESSAGES:
## () -> Array[Dictionary] of phone rows, () -> int unread, () -> void marks them read.
var extra_rows_source: Callable = Callable()
var extra_unread_source: Callable = Callable()
var extra_read: Callable = Callable()
var world: CityWorld = null
var rig: PlayerRig = null
var driving: Driving = null
var hud: MissionHud
var beacon: MissionBeacon
## G-595/G-596: the briefing at a contact and the phone.
var briefing: BriefingCard
var phone: PhoneScreen
## G-1453: the phone's home screen asked for the heritage journal (the app opens it).
signal journal_wanted
## CHANGE CLOTHES put on another outfit: `look` is its colour variant (`PlayerCast.TINTS` index).
signal outfit_worn(look: int)
## G-1450: the Kaipesi phone that slides in for a contact's new work or an alert (`notify`).
var notices := PhoneNotices.new()
var popup: PhonePopup
var _inbox_clock := 0.0
var _inbox_seeded := false
## Seconds between looks at the contacts' messages for new work.
const INBOX_STEP := 0.5
## The contacts' offers, refreshed a few times a second (`MissionSession.offers`).
var offers: Array[Dictionary] = []
var _offers_clock := 0.0
const OFFERS_STEP := 0.25
## How many contacts the minimap shows (the nearest; the full map shows all).
const MINIMAP_CONTACTS := 3
var _phone_held := false
var figures: FareFigures
## The fight's part of the player's status (G-418): fills `cleared`, `wanted` and `down` of the
## rules' `PlayerStatus` each step; (PlayerStatus) -> void. Unset: nobody fights.
var combat_status: Callable = Callable()
## Why the job board takes no new job now ("" when it does): () -> String (the police, G-418).
var board_refusal: Callable = Callable()
## G-618: other layers' places on the maps and their rings (the bus and train depots):
## (at: Vector2, reach: float) -> Array[Dictionary] markers; (at: Vector2) -> Array[Dictionary] entrances.
var extra_markers: Callable = Callable()
var extra_entrances: Callable = Callable()
## GO INSIDE at a place another layer shows as a room (G-2500: the starting Home is a home you walk
## into, `HomesLayer`): `func(place_id: String) -> bool`, true when it took the player in. False or
## unset: the place's dialog opens, as for every other place.
var enter_place: Callable = Callable()
## G-623: () -> bool, another layer's side job runs (a bus route or train run): the story's
## objective panel steps aside for that job's panel in the same column. Invalid: none.
var side_job: Callable = Callable()
## G-611: the full map's extra layers, () -> Array[Dictionary] markers (`MapLayerMarkers`).
var full_map_markers: Array[Callable] = []
## Called with new player health whenever a place action heals (hospital, mall snack, sleep).
var on_healed: Callable = Callable()
## False: no parked vehicles are spawned (another system parks them).
var spawn_parking := true
## Only steps and shows while true (play, not the title).
var active := true:
	set(on):
		active = on
		# The map is drawn at once when play (re)starts, then at 10 Hz.
		if on:
			_map_clock = MAP_STEP
## The game is held behind a dialog (job board, a result, a place).
var held := false
## Parked vehicles this layer spawned, by parking id.
var parked: Dictionary[String, Vehicle] = {}
var _park_elapsed := PARK_SCAN_STEP
## The marker this frame in world metres {x, z, radius}, or {} (tests read it).
var target: Dictionary = {}

## G-143/G-144: driving feel measured each step for the fragile meters, the horn this step, the
## rain the layer asked of `Weather` (and what it was before), the checkpoint retry pending.
var _prev_speed := 0.0
var _prev_yaw := 0.0
var _have_prev := false
var _decel := 0.0
var _lateral := 0.0
var _horned := false
var _asked_rain := false
var _rain_before := false
var _retry_pending := false
var _board_tab := "jobs"
var _canvas: CanvasLayer
var _impact := 0.0
var _dialog := ""
var _place_id := ""
var _needle_on := false
var _needle_t := 0.0
var _lifts := 0
var _good := 0
var _needle_for := ""
var _watched: Vehicle = null
var _save_path: String
var _since_lookup := 0.0
var _main: Node = null


func _init(save_path: String = SaveStore.DEFAULT_PATH) -> void:
	_save_path = save_path
	name = "MissionsLayer"
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the player and `Driving` (-10) in each step: their state is this step's.
	process_physics_priority = 10


## The layer for the game's composition root: reads `world`, `rig`, `title` and `driving` (when
## Integration has added one) from `Main`, follows its play/title state and its NEW GAME.
static func for_main(main: Node) -> MissionsLayer:
	var layer := MissionsLayer.new()
	layer._main = main
	# In the game `ParkedVehicles` (PlayWiring, G-110) parks the content's vehicles; this layer finds
	# them through the vehicle group, so it must not spawn a second set.
	layer.spawn_parking = false
	return layer


func _ready() -> void:
	session = MissionSession.open(_save_path)
	if session.content.error != "":
		push_error("missions: %s" % session.content.error)
	_canvas = CanvasLayer.new()
	_canvas.name = "MissionUi"
	_canvas.layer = 3
	add_child(_canvas)
	hud = MissionHud.new()
	_canvas.add_child(hud)
	beacon = MissionBeacon.new()
	figures = FareFigures.new()
	hud.jobs_pressed.connect(open_board)
	hud.inside_pressed.connect(_go_inside)
	hud.map_pressed.connect(open_map)
	hud.row_chosen.connect(_on_row)
	hud.action_chosen.connect(_on_action)
	hud.lift_pressed.connect(_on_lift)
	hud.talk_pressed.connect(talk)
	briefing = BriefingCard.new()
	_canvas.add_child(briefing)
	briefing.chosen.connect(_on_brief)
	phone = PhoneScreen.new()
	_canvas.add_child(phone)
	phone.tab_changed.connect(_on_phone_tab)
	phone.row_chosen.connect(_on_phone_row)
	phone.closed.connect(_on_phone_closed)
	popup = PhonePopup.new()
	_canvas.add_child(popup)
	popup.answered.connect(_on_notice_answered)
	popup.picked_up.connect(func(id: String) -> void: notices.pick_up(id))
	notices.missed.connect(func(n: Dictionary) -> void:
		if hud != null:
			hud.toast(Tr.t("phone.missed", [str(n["from"])]), Tr.t("phone.missed_detail"), 2.5))
	session.notice.connect(func(title: String, detail: String, seconds: float) -> void: hud.toast(title, detail, seconds))
	session.result.connect(_on_result)
	session.cue.connect(_on_cue)
	session.retry_offered.connect(_on_retry_offered)
	session.choice_asked.connect(_on_choice_asked)
	session.stage_result.connect(_on_stage_result)
	session.event_started.connect(_on_event_started)
	session.event_ended.connect(_on_event_ended)
	session.heat_raised.connect(func(stars: int) -> void: hud.toast(Tr.t("toast.heat_raised", [stars]), Tr.t("toast.heat_detail"), 3.0))
	session.meter_warning.connect(_on_meter_warning)
	if _main != null:
		_attach_main()
		# G-1163: save slots and autosaves, in the game only.
		SaveWiring.attach(self)


func _attach_main() -> void:
	var w: Variant = _main.get(&"world")
	var r: Variant = _main.get(&"rig")
	setup(w as CityWorld, r as PlayerRig, _main.get(&"driving") as Driving)
	if _main.has_signal(&"state_changed"):
		_main.connect(&"state_changed", func(s: StringName) -> void: set_active(s == &"play"))
	var t: Variant = _main.get(&"title")
	if t is TitleMenu:
		(t as TitleMenu).new_game_requested.connect(new_game)
	set_active(str(_main.get(&"state")) == "play")


## Wire the layer to the city (null: a flat test ground at y 0), the player and `Driving`.
func setup(city: CityWorld, player: PlayerRig, drive: Driving) -> void:
	world = city
	rig = player
	driving = drive
	var holder: Node = world if world != null else get_parent()
	if holder == null:
		holder = self
	if beacon.get_parent() == null:
		holder.add_child.call_deferred(beacon)
		holder.add_child.call_deferred(figures)
	_watch_driving()
	_init_navigation_services()
	session.announce_stage()


func set_active(on: bool) -> void:
	active = on
	if hud != null:
		hud.visible = on
	if not on:
		hud.hide_dialog()
		if briefing != null:
			briefing.hide_card()
		if phone != null and phone.is_open():
			phone.close()
		if popup != null:
			popup.hide_notice()
		_release()


# --- The fixed step -------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not active or held or rig == null:
		return
	_collect_auto_reroute()
	_since_lookup += dt
	if driving == null and _since_lookup > 1.0:
		_since_lookup = 0.0
		_find_driving()
	_park_elapsed += dt
	if _park_elapsed >= PARK_SCAN_STEP:
		_park_elapsed = fposmod(_park_elapsed, PARK_SCAN_STEP)
		_park_near()
	var st := status()
	_measure_feel(dt, st)
	session.step(dt, st, _impact)
	var at := Vector2(st.x, st.z)
	if _step_street_and_nav(dt, at):
		_step_turn_strip(at)
	if hud != null:
		# Flying (G-1502) uses the driving corner too: GET OUT where EXIT is, JOBS packed clear of it.
		hud.set_driving(driven() != null or (driving != null and driving.mode() == &"flying"))
		if hud.rear_mirror != null:
			# The mirror is its own setting (owner, 30 Nov 2026), not tied to the graphics quality
			# preset: off there is a deliberate player choice, not Low quality turning it off; on,
			# the quality preset still sets how often it redraws (a floor of every 3 frames so it is
			# never free on a weak phone).
			var mirror_every := int(QualitySettings.shared().current().get("mirror", 0))
			if not ControlSettings.shared().mirror_on:
				mirror_every = 0
			hud.rear_mirror.follow(driven(), mirror_every)
	_apply_hazards(st)
	_step_notices(dt, st)
	_follow_rain()
	_impact = 0.0
	_horned = false
	if driving != null and driving.mode() == &"driving" and driving.vehicle != null and driving.vehicle.type.kind == &"ambulance":
		session.by_ambulance = true


## () -> bool: whether the player is on a train now (set by `RailwayWiring`).
var on_train: Callable = Callable()
## (PlayerStatus) -> void: fills in the train cab's part of the status (G-1410, `RailwayWiring`).
var cab_status: Callable = Callable()


## Where the player is and how they travel, in world metres (the rules' `PlayerStatus`).
func status() -> MissionData.PlayerStatus:
	var v := driven()
	var at := WorldOrigin.to_world(v.global_position if v != null else rig.body.global_position)
	var speed := absf(v.forward_speed()) if v != null else Vector2(rig.body.velocity.x, rig.body.velocity.z).length()
	var p := MissionData.PlayerStatus.make(at.x, at.y, String(v.type.kind) if v != null else (MissionSession.FLYING if flying() else "foot"), speed)
	p.decel = _decel
	p.lateral = _lateral
	p.crash = clampf(_impact, 0.0, 1.0)
	p.horn = _horned
	p.rain = Weather.rain_level()
	if combat_status.is_valid():
		combat_status.call(p)
	# Stage 19's "take the train": the railway says when the player is riding or driving a train.
	if on_train.is_valid():
		p.with_train(bool(on_train.call()))
	if cab_status.is_valid():
		cab_status.call(p)
	return p


## Flying the helicopter (`FlightWiring`).
func flying() -> bool:
	return driving != null and driving.mode() == &"flying"


## The vehicle the player is driving, or null (on foot, getting in or out).
func driven() -> Vehicle:
	if driving == null or driving.mode() != &"driving":
		return null
	return driving.vehicle


func _find_driving() -> void:
	if _main != null:
		driving = _main.get(&"driving") as Driving
	if driving == null and get_tree() != null:
		var found := get_tree().root.find_children("*", "Driving", true, false)
		if not found.is_empty():
			driving = found[0] as Driving
	_watch_driving()


func _watch_driving() -> void:
	if driving != null and not driving.crashed.is_connected(_on_crash):
		driving.crashed.connect(_on_crash)
	if driving != null and not driving.horn.is_connected(_on_horn):
		driving.horn.connect(_on_horn)


func _on_horn(_v: Vehicle) -> void:
	_horned = true


## Braking and cornering of the driven vehicle this step (m/s^2, positive): what the stability
## meter of a fragile load feels. Zero on foot. Speed breakers and potholes are the objective's
## own patches (data), crossed by position in the rules.
func _measure_feel(dt: float, st: MissionData.PlayerStatus) -> void:
	var v := driven()
	if v == null or dt <= 0.0:
		_decel = 0.0
		_lateral = 0.0
		_have_prev = false
		return
	var speed := v.forward_speed()
	var yaw := v.global_rotation.y
	if _have_prev:
		_decel = maxf(0.0, (_prev_speed - speed) / dt)
		_lateral = absf(speed * wrapf(yaw - _prev_yaw, -PI, PI) / dt)
	_prev_speed = speed
	_prev_yaw = yaw
	_have_prev = true
	st.decel = _decel
	st.lateral = _lateral


## Flood water slows the driven vehicle, deep water stalls it (G-143).
func _apply_hazards(st: MissionData.PlayerStatus) -> void:
	var v := driven()
	if v == null:
		return
	var e := session.hazard_effect(st.x, st.z, Weather.rain_level())
	if not bool(e["inside"]):
		return
	var forward := v.forward_speed()
	if bool(e["stalled"]) or float(e["speed_scale"]) <= 0.0:
		if forward > 0.0:
			v.set_speed(0.0)
	elif forward > 0.0:
		v.set_speed(forward * lerpf(1.0, float(e["speed_scale"]), 0.2))


## A mission that wants rain gets it (and the weather is put back after); events can start it.
func _follow_rain() -> void:
	var m := session.runner.mission() if session.jobs.job() == null else null
	var want := m != null and m.rain > 0.0 and active
	if want and not _asked_rain:
		_asked_rain = true
		_rain_before = Weather.raining
		Weather.set_raining(true, false, false)
	elif not want and _asked_rain and not session.rain_from_event:
		_asked_rain = false
		Weather.set_raining(_rain_before, false, false)


func _on_crash(_v: Vehicle, _outcome: CrashRules.Outcome) -> void:
	_impact = 1.0


## Every vehicle in the city as the rules see them: [{kind, x, z}] in world metres.
func vehicles() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := n as Vehicle
		if v == null:
			continue
		var p := WorldOrigin.to_world(v.global_position)
		out.append({"kind": String(v.type.kind), "x": p.x, "z": p.y})
	return out


# --- Parked vehicles ------------------------------------------------------------------------

func _park_near() -> void:
	if not spawn_parking:
		return
	var at := WorldOrigin.to_world(rig.body.global_position)
	var near_sq := PARK_NEAR * PARK_NEAR
	var far_sq := PARK_FAR * PARK_FAR
	for spot in session.content.parking:
		var id := str(spot["id"])
		var where := Vector2(float(spot["x"]), float(spot["z"]))
		var v: Vehicle = parked.get(id)
		if v == null:
			if where.distance_squared_to(at) > near_sq or not _ground_ready(where):
				continue
			if not VARIANTS.has(str(spot["kind"])):
				continue
			v = Vehicle.create(VARIANTS[str(spot["kind"])], StringName(id))
			v.add_to_group(WorldOrigin.GROUP)
			_holder().add_child(v)
			v.place(WorldOrigin.to_scene(where, _ground_y()), float(spot["yaw"]))
			parked[id] = v
		elif not v.is_driven() and WorldOrigin.to_world(v.global_position).distance_squared_to(at) > far_sq:
			# Put away out of reach; it comes back where it was left.
			var left := WorldOrigin.to_world(v.global_position)
			spot["x"] = left.x
			spot["z"] = left.y
			spot["yaw"] = v.rotation.y
			parked.erase(id)
			v.queue_free()


func _holder() -> Node:
	return world if world != null else get_parent()


func _ground_ready(where: Vector2) -> bool:
	return world == null or world.world_ready_around(where)


## The street's height in the scene (the city is flat; a test ground is at 0).
func _ground_y() -> float:
	return 0.0


## Put every parked vehicle back on its content spot (NEW GAME).
func repark() -> void:
	var fresh := GameContent.load_file()
	for id in parked:
		var v := parked[id]
		if driving != null and driving.vehicle == v:
			driving.exit()
		v.queue_free()
	parked.clear()
	session.content.parking = fresh.parking


# --- What is drawn each frame ---------------------------------------------------------------

func _process(dt: float) -> void:
	if rig == null or hud == null:
		return
	if _needle_on:
		_needle_t += dt
		hud.show_needle(true, Life.needle_at(_needle_t), Vector2(Life.WORKOUT_ZONE[0], Life.WORKOUT_ZONE[1]))
	_poll_map()
	if not active:
		return
	# Low and Medium (G-1270): the markers, entrances and HUD lines are rebuilt every `hud_every`th
	# frame with the time in between carried over (the phone measured this layer at 12.7 ms a frame).
	_hud_dt += dt
	_hud_skip += 1
	if _hud_skip < hud_every:
		return
	_hud_skip = 0
	dt = _hud_dt
	_hud_dt = 0.0
	var st := status()
	var at := Vector2(st.x, st.z)
	# Phones (G-1484): what only changes now and then (the lines, the rings, the prompts, the
	# vehicles the marker may lead to) is rebuilt SLOW_STEP apart, not every update.
	var slim := lean and hud_every > 1
	_slow_left -= dt
	_slow_dt += dt
	var slow := not slim or _slow_left <= 0.0 or _slow_at.distance_squared_to(at) > SLOW_MOVE * SLOW_MOVE
	var slow_dt := _slow_dt
	if slow:
		_slow_left = SLOW_STEP
		_slow_at = at
		_slow_dt = 0.0
		_vehicles = vehicles()
	target = session.target(at, st.mode, _vehicles)
	var distance := -1.0
	var bearing := NAN
	if not target.is_empty():
		var t := Vector2(float(target["x"]), float(target["z"]))
		distance = t.distance_to(at)
		var spot := WorldOrigin.to_scene(t, _ground_y())
		# G-1410: in a blackout the marker shows only close by; no distance, no arrow.
		var blackout := bool(target.get("no_gps", false))
		if blackout and not _player_route.is_empty():
			# The blackout also takes away a route the player had set.
			_on_full_map_route({})
		if blackout and distance > MissionSession.NO_GPS_SHOW:
			beacon.clear()
		elif distance > float(target["radius"]):
			var kind := StringName(str(target.get("kind", MarkerKind.MISSION)))
			beacon.place_at(spot, float(target["radius"]), kind, MarkerKind.colour_of(kind), MarkerKind.label_of(kind), distance)
		else:
			beacon.clear()
		bearing = _bearing(spot)
		if blackout:
			distance = -1.0
			bearing = NAN
	else:
		beacon.clear()
	var side_on := side_job.is_valid() and bool(side_job.call())
	if not slow:
		# Only the distance moves between slow updates.
		if not _view.is_empty():
			_view["distance"] = distance
		hud.set_mission({} if side_on else _view, bearing)
		_show_figures(dt)
		_update_minimap(dt, at, st)
		return
	# Places you can go inside: a label and a small ring, only within a short walk (no circles from afar).
	var entrances: Array[Dictionary] = []
	for p in session.content.places:
		var where := Vector2(float(p["x"]), float(p["z"]))
		if where.distance_to(at) <= PLACE_SHOW:
			entrances.append({"position": WorldOrigin.to_scene_xz(where.x, where.y, _ground_y()), "radius": float(p["radius"]), "name": str(p["name"])})
	_offers_clock -= slow_dt
	if _offers_clock <= 0.0:
		_offers_clock = OFFERS_STEP
		offers = session.offers(GameLoop.clock.hour, session.life.day())
	# G-595: each contact with work has a ring and their name, like a door, within a short walk
	# (not while a mission, job or story is being played: TALK waits then too).
	for o in ([] as Array[Dictionary]) if session.busy() else offers:
		var cw := Vector2(float(o["x"]), float(o["z"]))
		if cw.distance_to(at) <= PLACE_SHOW:
			entrances.append({"position": WorldOrigin.to_scene_xz(cw.x, cw.y, _ground_y()), "radius": float(o["radius"]), "name": "%s · %s" % [str(o["icon"]), str(o["name"])]})
	if extra_entrances.is_valid():
		entrances.append_array(extra_entrances.call(at))
	beacon.set_entrances(entrances)
	var near := {} if held else session.offer_near(at, GameLoop.clock.hour, session.life.day())
	hud.set_talk_prompt(Tr.line("ow.talk_to", [str(near["name"])]) if not near.is_empty() else "")
	hud.set_stats(MissionSession.rupees(session.runner.balance()), session.runner.stages_done(), session.runner.stage_count(), session.jobs.reputation())
	hud.set_clock(GameLoop.clock.text())
	_view = session.view(st.mode, distance)
	hud.set_mission({} if side_on else _view, bearing)
	var place := session.place_near(at, st.mode)
	hud.set_place_prompt(Tr.src_line(str(place.get("name", ""))) if not held else "")
	_show_figures(dt)
	_update_minimap(dt, at, st)


func _show_figures(dt: float) -> void:
	figures.watch = (driven().global_position if driven() != null else rig.body.global_position)
	figures.show_scene(dt, session.fare_scene(), session.goods_scene(), driven(), _ground_y(), session.upcoming_fare(), session.share_people())


## Phones (G-1484): the slow part of the per-frame update (lines, rings, prompts, the vehicle list)
## runs this many game seconds apart, or sooner once the player has moved SLOW_MOVE metres; the
## marker, its distance, the arrow, the fare's people and the minimap still follow every update.
## `-- --no-lean-hud` (or `lean = false`) runs it every update, as before, for measurements.
const SLOW_STEP := 0.25
const SLOW_MOVE := 3.0
static var lean: bool = not OS.get_cmdline_user_args().has("--no-lean-hud")
var _slow_left: float = 0.0
var _slow_at: Vector2 = Vector2.INF
var _slow_dt: float = 0.0
var _vehicles: Array = []
## The mission panel as last built (`MissionSession.view`); its distance is kept current.
var _view: Dictionary = {}


## Radians clockwise from where the camera looks to `spot` (scene position).
func _bearing(spot: Vector3) -> float:
	var cam := rig.camera if rig != null else null
	if cam == null:
		return NAN
	var fwd := -cam.global_transform.basis.z
	# From the player (as the minimap would), in the direction the camera looks.
	var v := driven()
	var to := spot - (v.global_position if v != null else rig.body.global_position)
	var a := atan2(fwd.x, -fwd.z)
	var b := atan2(to.x, -to.z)
	return wrapf(b - a, -PI, PI)


# --- Dialogs: the job board, results, places ------------------------------------------------

func _hold() -> void:
	held = true
	get_tree().paused = true
	if rig != null and rig.controls != null:
		rig.controls.release_all()
	if _main != null:
		var pw := _main.get(&"play_wiring") as Object
		if pw != null:
			var dc := pw.get(&"driving_controls") as Object
			if dc != null and dc.has_method(&"release_all"):
				dc.call(&"release_all")


func _release() -> void:
	if held:
		held = false
		get_tree().paused = false


func open_board() -> void:
	if not active:
		return
	var refusal := str(board_refusal.call()) if board_refusal.is_valid() else ""
	if refusal != "":
		hud.toast("Job board closed", refusal, 3.0)
		return
	_hold()
	_dialog = "board"
	_show_board()


func _show_board() -> void:
	var actions: Array[Dictionary] = []
	var stages := _board_tab == "stages"
	if session.runner.graph() != null:
		# G-596: the phone's MISSIONS replaces the board's Stages tab.
		stages = false
		actions.append({"id": "phone", "label": Tr.t("phone.open"), "quiet": true})
	else:
		actions.append({"id": "tab", "label": Tr.t("dlg.jobs" if stages else "dlg.stages"), "quiet": true})
	if session.jobs.job() != null:
		actions.append({"id": "quit", "label": Tr.t("dlg.quit_job"), "quiet": true})
	actions.append({"id": "close", "label": Tr.t("dlg.close"), "quiet": true})
	if stages:
		var rows := session.stage_rows()
		for r in rows:
			r["button"] = Tr.t("dlg.play")
		hud.show_dialog(Tr.t("dlg.stages_title"), Tr.t("dlg.stages_message"), rows, actions)
	else:
		var rows := session.board_rows(GameLoop.clock.hour)
		for r in rows:
			r["button"] = Tr.t("dlg.take_job")
		hud.show_dialog(Tr.t("dlg.job_board"), session.board_message(), rows, actions)


func close_dialog() -> void:
	hud.hide_dialog()
	if briefing != null:
		briefing.hide_card()
	_needle_on = false
	_dialog = ""
	_release()


func _on_result(title: String, message: String, board: bool) -> void:
	_hold()
	_dialog = "result"
	var actions: Array[Dictionary] = [{"id": "continue", "label": Tr.t("dlg.continue")}]
	if board:
		actions.append({"id": "board", "label": Tr.t("dlg.job_board_btn"), "quiet": true})
	hud.show_dialog(title, message, [], actions)


## A stage was failed: RETRY at the checkpoint (or the stage's start), or START OVER (G-140).
func _on_retry_offered(reason: String, _reason_id: String, checkpoint: int) -> void:
	_hold()
	_dialog = "retry"
	var actions: Array[Dictionary] = [{"id": "retry", "label": Tr.t("dlg.retry")}]
	if checkpoint > 0:
		actions.append({"id": "start_over", "label": Tr.t("dlg.start_over"), "quiet": true})
	# G-593: after three failures at one checkpoint the part can be skipped (half pay, no medal).
	if session.runner.can_skip():
		actions.append({"id": "skip", "label": Tr.t("ow.skip"), "quiet": true})
	# A mission chosen at a contact can be left; its contact still offers it.
	if session.runner.graph() != null and session.runner.is_replay():
		actions.append({"id": "leave", "label": Tr.t("ow.leave"), "quiet": true})
	var m := session.runner.mission()
	var where := Tr.ref("dlg.from_checkpoint") if checkpoint > 0 else Tr.ref("dlg.from_start")
	hud.show_dialog(reason, Tr.t("dlg.try_again", [Tr.srcref(m.title) if m != null else Tr.ref("dlg.the_stage"), where]), [] as Array[Dictionary], actions)


## The retry itself: the player and their vehicle go back to where the checkpoint was reached.
func do_retry() -> void:
	var place := session.checkpoint_place()
	if place.is_empty() or rig == null:
		return
	var at := WorldOrigin.to_scene_xz(float(place["x"]), float(place["z"]), _ground_y() + 0.05)
	var v := driven()
	if v != null:
		v.teleport(Vector3(at.x, v.global_position.y, at.z), v.global_rotation.y)
		v.set_speed(0.0)
	elif str(place["mode"]) == "foot" or driving == null or driving.mode() == &"foot":
		rig.place(at, 0.0)
	_have_prev = false


## A choice: its options as rows; the game waits (G-142).
func _on_choice_asked(title: String, options: Array) -> void:
	_hold()
	_dialog = "choice"
	var rows: Array[Dictionary] = []
	for o: Dictionary in options:
		var meta := PackedStringArray()
		if int(o.get("reward", 0)) > 0:
			meta.append("+₹%s" % MissionSession.rupees(int(o["reward"])))
		if int(o.get("reputation", 0)) > 0:
			meta.append("★ +%d" % int(o["reputation"]))
		if int(o.get("wanted", 0)) > 0:
			meta.append(Tr.line("dlg.heat"))
		rows.append({"id": str(o["id"]), "title": Tr.src(str(o["label"])), "detail": Tr.src(str(o.get("detail", ""))), "meta": " · ".join(meta), "button": Tr.t("dlg.choose")})
	hud.show_dialog(title, Tr.t("dlg.choice_wait"), rows, [] as Array[Dictionary])


## The medals screen after a stage with goals (G-142).
func _on_stage_result(title: String, medal: String, goals: Array, paid: int, replay: bool) -> void:
	_hold()
	_dialog = "medals"
	var actions: Array[Dictionary] = [{"id": "continue", "label": Tr.t("dlg.continue")}, {"id": "stages", "label": Tr.t("dlg.stages"), "quiet": true}]
	if session.runner.graph() != null:
		actions[1] = {"id": "phone", "label": Tr.t("phone.open"), "quiet": true}
	hud.show_medals(title, medal, goals, paid, replay, actions)


func _on_row(id: String) -> void:
	match _dialog:
		"board":
			if _board_tab == "stages":
				close_dialog()
				session.play_stage(id)
			else:
				var hour := GameLoop.clock.hour
				close_dialog()
				session.take_job(id, hour)
		"choice":
			close_dialog()
			session.choose(id)
		"place":
			_do_place(id)


func _on_action(id: String) -> void:
	match id:
		"close", "continue":
			close_dialog()
		"board":
			close_dialog()
			_board_tab = "jobs"
			open_board()
		"stages":
			close_dialog()
			_board_tab = "stages"
			open_board()
		"tab":
			_board_tab = "jobs" if _board_tab == "stages" else "stages"
			_show_board()
		"quit":
			close_dialog()
			session.quit_job()
		"retry":
			close_dialog()
			do_retry()
		"start_over":
			close_dialog()
			session.start_over()
		"skip":
			close_dialog()
			session.skip_part()
		"leave":
			close_dialog()
			session.leave_stage()
			hud.toast(Tr.t("ow.left_title"), Tr.t("ow.left_detail"), 3.0)
		"phone":
			close_dialog()
			open_phone("missions")


func _go_inside() -> void:
	var st := status()
	var place := session.place_near(Vector2(st.x, st.z), st.mode)
	if place.is_empty():
		return
	_place_id = str(place["id"])
	if enter_place.is_valid() and bool(enter_place.call(_place_id)):
		return
	_hold()
	_show_place("")


func _show_place(message: String) -> void:
	_dialog = "place"
	var place := session.content.place(_place_id)
	var rows := session.place_actions(_place_id, GameLoop.clock.hour)
	var hospital_full := str(place.get("kind", "")) == "hospital" and session.health >= Life.MAX_HEALTH - 0.5
	for r in rows:
		r["title"] = r["label"]
		r["button"] = Tr.t("dlg.go")
		if hospital_full and str(r["id"]) in ["treat", "queue"]:
			r["disabled"] = Tr.line("life.healthy")
	hud.show_dialog(Tr.src(str(place.get("name", ""))), message if message != "" else "%s · %s · ₹%s" % [GameLoop.clock.text(), Tr.line("dlg.health_line", [roundi(session.health)]), MissionSession.rupees(session.runner.balance())], rows, [{"id": "close", "label": Tr.t("dlg.leave"), "quiet": true}])


func _do_place(id: String) -> void:
	if id == "workout" or id == "activity:gym-bet":
		_needle_for = id
		_needle_on = true
		_needle_t = 0.0
		_lifts = 0
		_good = 0
		hud.show_dialog(Tr.t("dlg.workout"), Tr.t("dlg.workout_message", [Life.WORKOUT_REPS]), [], [{"id": "close", "label": Tr.t("dlg.stop"), "quiet": true}])
		hud.show_needle(true, 0.0, Vector2(Life.WORKOUT_ZONE[0], Life.WORKOUT_ZONE[1]))
		return
	_apply_place(id, 0)


func _on_lift() -> void:
	if not _needle_on:
		return
	_lifts += 1
	if Life.good_rep(Life.needle_at(_needle_t)):
		_good += 1
	if _lifts >= Life.WORKOUT_REPS:
		_needle_on = false
		_apply_place(_needle_for, _good)


func _apply_place(id: String, good: int) -> void:
	var out := do_place_action(_place_id, id, good)
	if out.has("health") and on_healed.is_valid():
		on_healed.call(session.health)
	Sound.cue("chime" if bool(out.get("ok", false)) else "fail")
	if bool(out.get("close", false)):
		close_dialog()
		return
	var text := str(out.get("message", ""))
	var lines: Variant = out.get("lines")
	if lines is Array and not (lines as Array).is_empty():
		text = " ".join(PackedStringArray(lines as Array)) + " " + text
	_show_place(text)


## Does one action of a place (the dialog's rows, or the starting home's room, G-2500): the session's
## rules, the outfit on the player's model, the game clock moved on. Returns the session's outcome.
func do_place_action(place_id: String, id: String, good: int = 0) -> Dictionary:
	var out := session.do_place(place_id, id, GameLoop.clock.hour, good)
	if (id == "clothes" or id.begins_with("outfit:")) and bool(out.get("ok", false)):
		# The new outfit (changed at home, or bought and worn out of the shop) goes on the player's
		# own model (G-2481), not only into the save.
		outfit_worn.emit(Life.outfit_tint(str(session.life.outfit()["id"])))
	var hours := float(out.get("hours", 0.0))
	if hours > 0.0:
		GameLoop.clock.hour = GameLoop.clock.hour + hours
	return out


# --- Contacts and the briefing card (G-595) -------------------------------------------------

## TALK at the contact the player stands at: the briefing card holds the game.
func talk() -> void:
	if not active or held or rig == null:
		return
	var st := status()
	var o := session.offer_near(Vector2(st.x, st.z), GameLoop.clock.hour, session.life.day())
	if o.is_empty():
		return
	_hold()
	_dialog = "brief"
	_show_brief(o)


func _show_brief(o: Dictionary) -> void:
	var choices: Array[Dictionary] = []
	var note := ""
	if bool(o["in_window"]):
		choices.append({"id": "start", "label": Tr.t("ow.start"), "go": true})
	elif float(o["wait"]) > 0.0:
		var hours: Dictionary = o["hours"]
		choices.append({"id": "wait", "label": Tr.t("ow.wait"), "go": true})
		note = Tr.t("ow.wait_note", [str(o["name"]), Life.clock_text(float(hours.get("from", 0.0))), Life.clock_text(float(hours.get("to", 24.0)))])
	else:
		note = Tr.t("ow.season_note", [str(o["name"])])
	choices.append({"id": "later", "label": Tr.t("ow.not_now")})
	var strand := session.runner.graph().strand(str(o["strand"]))
	if strand != null and strand.adult and int(o["index"]) == 1:
		note = (note + " " if note != "" else "") + Tr.t("ow.street_note")
	briefing.show_offer(o, session.trust_of(str(o["contact"])), choices, note)


func _on_brief(action: String) -> void:
	var o := briefing.offer
	match action:
		"start":
			briefing.hide_card()
			_dialog = ""
			_release()
			session.start_offer(str(o["id"]), GameLoop.clock.hour, session.life.day())
		"wait":
			var out := session.wait_for(str(o["id"]), GameLoop.clock.hour)
			var hours := float(out.get("hours", 0.0))
			if hours > 0.0:
				GameLoop.clock.hour = GameLoop.clock.hour + hours
			hud.toast(Tr.t("ow.waited"), str(out.get("message", "")), 3.0)
			var fresh := session.offer_near(Vector2(float(o["x"]), float(o["z"])), GameLoop.clock.hour, session.life.day())
			if fresh.is_empty():
				briefing.hide_card()
				_dialog = ""
				_release()
			else:
				_show_brief(fresh)
		_:
			briefing.hide_card()
			_dialog = ""
			_release()


# --- The phone (G-596) ---------------------------------------------------------------------

## Open the phone on `tab` (from the pause menu, the job board or the medals screen).
func open_phone(tab: String = "messages") -> void:
	if phone == null or session.runner.graph() == null:
		return
	if not get_tree().paused:
		_hold()
		_phone_held = true
	phone.open(tab)


func _on_phone_tab(tab: String) -> void:
	var extra_unread := int(extra_unread_source.call()) if extra_unread_source.is_valid() else 0
	phone.set_badge("messages", session.phone_unread() + extra_unread)
	var rows := session.phone_rows(tab)
	if tab == "messages" and extra_rows_source.is_valid():
		var extra: Array[Dictionary] = extra_rows_source.call()
		extra.append_array(rows)
		rows = extra
	phone.set_rows(rows, session.phone_header(tab))
	if tab == "messages":
		session.mark_messages_read()
		if extra_read.is_valid():
			extra_read.call()


func _on_phone_row(tab: String, id: String) -> void:
	if session.jobs.job() != null and tab == "missions":
		return
	phone.close()
	session.phone_choose(tab, id)


func _on_phone_closed() -> void:
	if _phone_held:
		_phone_held = false
		_release()


# --- The Kaipesi pop-up (G-1450) ------------------------------------------------------------------

## Put a notice on the phone: it slides in when the game is free (`PhoneNotices.post`). Any layer
## can call it, e.g. the flood's alerts: `notify("alert", Tr.t("flood.phone.from"), title, body)`.
## Returns the notice id ("" when not queued).
func notify(kind: String, from: String, title: String, body: String, extra: Dictionary = {}) -> String:
	return notices.post(kind, from, title, body, extra)


## Each step: new work from the contacts becomes a task notice; the next notice slides in when
## nothing else is on screen; one whose time ran out slides away (it stays in MESSAGES).
func _step_notices(dt: float, st: MissionData.PlayerStatus) -> void:
	_inbox_clock += dt
	if _inbox_clock >= INBOX_STEP:
		_inbox_clock = 0.0
		_post_new_work()
	var busy := st.down or (briefing != null and briefing.visible) or (phone != null and phone.is_open()) or _dialog != ""
	# G-1451: nobody calls a player with two or more police stars; the call waits.
	var n := notices.step(dt, busy, st.wanted < 2)
	if not n.is_empty() and popup != null:
		popup.show_notice(n)
		Sound.cue("chime")
	elif popup != null and popup.is_showing() and notices.shown().is_empty():
		popup.hide_notice()


## The contacts' messages not seen yet this game, as task notices. The ones already there when
## play starts are only marked seen: they wait in MESSAGES, the phone does not pop for them.
func _post_new_work() -> void:
	var g := session.runner.graph()
	if g == null:
		return
	var msgs := PhoneInbox.messages(g, session.done_set(), session.read_ids())
	if not _inbox_seeded:
		_inbox_seeded = true
		var ids: Array = []
		for m in msgs:
			ids.append(str(m["id"]))
		notices.mark_seen(ids)
		return
	for m in msgs:
		var id := str(m["id"])
		if not bool(m["unread"]) or notices.was_seen(id):
			continue
		var c := g.contact(str(m["contact"]))
		var title := session.entry_title(str(m["entry"]))
		var extra := {"key": id, "icon": c.icon if c != null else "?", "colour": c.colour if c != null else Color.WHITE}
		if c != null:
			extra["target"] = {"x": c.x, "z": c.z, "name": MissionSession.contact_name(c.id)}
		# G-1451: a strand's first job comes as a call, the later ones as texts.
		var s := g.strand_of(str(m["entry"]))
		var first := s != null and not s.entries.is_empty() and s.entries[0].id == str(m["entry"])
		notify("call" if first else "task", MissionSession.contact_name(str(m["contact"])), title, MissionSession.message_text(str(m["entry"]), title), extra)


func _on_notice_answered(id: String, accepted: bool) -> void:
	var n := notices.answer(id, accepted)
	if n.is_empty():
		return
	if str(n["kind"]) == "task" or str(n["kind"]) == "call":
		var t: Dictionary = n["target"]
		if accepted and not t.is_empty():
			route_to(float(t["x"]), float(t["z"]), str(t.get("name", n["from"])))
	elif not accepted:
		open_phone("messages")


# --- The phone's home screen (G-1453) ------------------------------------------------------------

## The home screen's two read-only lines, worded now: [money, "clock · weather"] (the dialer's HOME
## page shows them; `CheatsWiring` asks when it opens).
func home_info() -> Array[String]:
	var weather := Tr.line("phone.weather_rain") if Weather.raining else Tr.line("phone.weather_clear")
	var clock := GameLoop.clock.text() if get_node_or_null(^"/root/GameLoop") != null else ""
	return [Tr.line("phone.money", [session.runner.balance()]), "%s · %s" % [clock, weather] if clock != "" else weather]


## A home-screen app opens the game's own screen for it (the dialer has closed by then).
func open_app(id: String) -> void:
	match id:
		"messages", "missions", "checklist":
			open_phone(id)
		"map":
			open_map()
		"jobs":
			open_board()
		"journal":
			journal_wanted.emit()


## A route from the player to (x, z) in world metres on the minimap, as SET ROUTE on the full map
## does; with no street data (tests) only the toast says where it is. True when a route was set.
func route_to(x: float, z: float, label: String) -> bool:
	if rig == null:
		return false
	var st := status()
	var from := Vector2(st.x, st.z)
	var to := Vector2(x, z)
	var far := MapProjection.distance_text(from.distance_to(to))
	if geo_index != null:
		var dest := {"role": "dest", "name": label, "pos": to}
		var stops: Array[Dictionary] = [{"role": "start", "name": "Current Position", "pos": from}, dest]
		var route := ChennaiRouter.compute_route(geo_index, stops)
		if bool(route.get("ok", false)):
			if street_service != null:
				street_service.set_destination(dest)
				street_service.set_route(route)
			_on_full_map_route(route)
			if hud != null:
				hud.toast(Tr.t("phone.route_set", [label]), far, 2.5)
			return true
	if hud != null:
		hud.toast(Tr.t("phone.route_none", [label]), far, 2.5)
	return false


## The cues the rules ask for go to the real `Sound` autoload (W10): "chime", "fanfare", "cash",
## "fail" and "click" are its UI tones; a warning meter plays "hurt".
func _on_cue(cue_name: StringName) -> void:
	Sound.cue(String(cue_name))


func _on_meter_warning(meter: String) -> void:
	if meter == "stability":
		hud.toast(Tr.t("toast.careful"), Tr.t("toast.load_shaking"), 2.2)
		Sound.cue("hurt")
	else:
		hud.toast(Tr.t("toast.noticing"), Tr.t("toast.drop_back"), 2.2)
		Sound.cue("click")


func _on_event_started(e: Dictionary) -> void:
	if str(e["kind"]) == "rain" and not _asked_rain:
		_asked_rain = true
		_rain_before = Weather.raining
		Weather.set_raining(true, false, false)


func _on_event_ended(_e: Dictionary) -> void:
	pass


## The corner minimap (G-281): the streets round the player, the marker with its kind, the places
## in reach and the hazards (flood, procession, strike), refreshed at 10 Hz at most (game time).
const MAP_STEP := 0.1
var _map_clock := 0.0
var _mini_roads: MapRoads = MapRoads.new()
var _map_feed := MapRoadFeed.new()
var full_map: FullMap
var _map_held := false
var geo_index: ChennaiGeoIndex = null
var street_service: StreetNameService = null
var _player_route: Dictionary = {}
## The railway as the maps draw it (G-465), given by `RailwayWiring` once the railway is loaded;
## the minimap gets the part round the player, refreshed like its roads.
var rail_map: MapRail = null
var _mini_rail: MapRail = null
## Game seconds of minimap refreshes, and when the whole city's map starts building (G-466).
var _map_played := 0.0
const MAP_CITY_AFTER := 20.0


func _update_minimap(dt: float, at: Vector2, st: MissionData.PlayerStatus) -> void:
	_map_clock += dt
	if _map_clock < MAP_STEP:
		return
	_map_clock = 0.0
	var zones: Array[Dictionary] = []
	for h in session.hazard_zones():
		var z: HazardZone = h["zone"]
		var t := float(h["t"])
		if not z.active(t):
			continue
		var c := z.centre_at(t)
		var depth := z.depth_at(c.x, c.y, t, Weather.rain_level()) / HazardZone.STALL_DEPTH if z.kind == "flood" else 0.0
		zones.append({"x": c.x, "z": c.y, "radius": z.radius_at(t), "kind": z.kind, "depth": depth, "label": z.label})
	var followed := Vector2.INF
	var q: Variant = session.runner.tail_target() if session.jobs.job() == null else null
	if q is Dictionary:
		followed = Vector2(float(q["x"]), float(q["z"]))
	if not _mini_roads.covers(at, Minimap.RANGE):
		_map_feed.world = world
		_mini_roads = _map_feed.nearby(at, Minimap.RANGE + 140.0)
	if rail_map != null and (_mini_rail == null or not _mini_rail.covers(at, Minimap.RANGE)):
		_mini_rail = rail_map.nearby(at, Minimap.RANGE + 340.0)
	hud.minimap.rail = _mini_rail
	hud.minimap.cheap = QualitySettings.shared().preset == QualitySettings.LOW
	# The full map's whole city is read in the background once the game has run a while (G-466),
	# so it is usually ready when the map is first opened.
	_map_played += MAP_STEP
	if _map_played > MAP_CITY_AFTER and _map_played < MAP_CITY_AFTER + MAP_STEP * 1.5 and world != null and world.source != null:
		MapCityFeed.shared_task(world.source, hud.minimap.cheap)
	var yaw := rig.body.global_rotation.y if driven() == null else driven().global_rotation.y
	hud.minimap.set_view(at, yaw, zones, _mini_roads, map_markers(at, Minimap.RANGE), followed)


## The markers the maps draw: the mission's first (kind, label, radius from the session), then
## the places within `reach` metres (everywhere when `reach` is INF), as PLACE markers.
func map_markers(at: Vector2, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not target.is_empty() and not bool(target.get("no_gps", false)):
		var kind := StringName(str(target.get("kind", MarkerKind.MISSION)))
		out.append({"x": float(target["x"]), "z": float(target["z"]), "radius": float(target["radius"]), "kind": kind, "label": MarkerKind.label_of(kind), "primary": true})
	for p in session.content.places:
		var where := Vector2(float(p["x"]), float(p["z"]))
		if reach == INF or where.distance_to(at) <= reach:
			out.append({"x": where.x, "z": where.y, "radius": 0.0, "kind": MarkerKind.PLACE, "label": Tr.src_line(str(p["name"])), "primary": false})
	var marina := Vector2(7737.5, 3380.4)
	if reach == INF or marina.distance_to(at) <= reach:
		out.append({"x": marina.x, "z": marina.y, "radius": 0.0, "kind": MarkerKind.PLACE, "label": Tr.line("cul.stop.marina-beach.name"), "primary": false})
	out.append_array(contact_markers(at, reach))
	if extra_markers.is_valid():
		out.append_array(extra_markers.call(at, reach))
	# The full map's own layers (G-611: homes for sale, jams), never on the minimap.
	if reach == INF:
		for source in full_map_markers:
			out.append_array(source.call() as Array[Dictionary])
	return out


## The contacts with work as map markers (G-595): their letter in their colour, named; on the
## minimap (`reach` finite) only the nearest few within reach.
func contact_markers(at: Vector2, reach: float) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for o in offers:
		var where := Vector2(float(o["x"]), float(o["z"]))
		if reach != INF and where.distance_to(at) > reach:
			continue
		list.append({"x": where.x, "z": where.y, "radius": 0.0, "kind": MarkerKind.CHARACTER if bool(o["character"]) else MarkerKind.CONTACT,
			"label": "%s · %s" % [str(o["name"]), str(o["title"])], "letter": str(o["icon"]), "colour": o["colour"], "primary": false, "id": str(o["id"])})
	if reach != INF and list.size() > MINIMAP_CONTACTS:
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(float(a["x"]), float(a["z"])).distance_to(at) < Vector2(float(b["x"]), float(b["z"])).distance_to(at))
		list.resize(MINIMAP_CONTACTS)
	return list


## The full-screen map (from the pause menu, or by tapping the minimap). Holds the game while open
## unless the game is already paused (the pause menu).
func open_map() -> void:
	if rig == null or hud == null:
		return
	if full_map == null:
		full_map = FullMap.new()
		full_map.credit = Tr.line("map.credit_estimated", [world.source.get_attribution() if world != null and world.source != null else "© OpenStreetMap contributors"])
		full_map.closed.connect(_on_map_closed)
		full_map.route_requested.connect(_on_full_map_route)
		full_map.view_moved.connect(_on_map_moved)
		add_child(full_map)
	full_map.geo_index = geo_index
	full_map.street_service = street_service
	var at := Vector2(status().x, status().z)
	var yaw := rig.body.global_rotation.y if driven() == null else driven().global_rotation.y
	if not get_tree().paused:
		_hold()
		_map_held = true
	_map_feed.world = world
	_map_feed.wide_task(at)
	var near := _mini_roads
	full_map.loading = true
	var low := QualitySettings.shared().preset == QualitySettings.LOW
	full_map.set_rail(rail_map, low)
	# The whole city with its labels (G-466): built once a game on a worker thread.
	if world != null and world.source != null:
		MapCityFeed.shared_task(world.source, low)
	full_map.set_city(MapCityFeed.shared())
	full_map.open(at, yaw, near, null, map_markers(at, INF))
	full_map.set_zoom(1)


func close_map() -> bool:
	if full_map != null and full_map.is_open():
		full_map.close()
		return true
	return false


func _exit_tree() -> void:
	# A road read on a worker must end before the game does.
	_map_feed.wait()
	MapCityFeed.wait()


## A pan or zoom of the full map ended: the streets round the new centre, when the near set does
## not reach there (read on a worker; `_poll_map` takes them in).
func _on_map_moved(centre: Vector2) -> void:
	if full_map == null or full_map.zoom > 1:
		return
	var near := full_map.near_roads
	if near != null and near.covers(centre, FullMap.ZOOMS[1] * 2.2):
		return
	_map_feed.world = world
	_map_feed.near_task(centre)


func _on_map_closed() -> void:
	if _map_held:
		_map_held = false
		_release()


## While the full map is open: take the wide road sets in as soon as the worker has them.
func _poll_map() -> void:
	if full_map == null or not full_map.is_open():
		return
	if full_map.city == null and MapCityFeed.shared() != null:
		full_map.set_city(MapCityFeed.shared())
		# The city may arrive after the road sets: the map is drawn now.
		full_map.loading = false
	if _map_feed.result.is_empty() or not _map_feed.finished():
		return
	_map_feed.wait()
	var got: Dictionary = _map_feed.result
	_map_feed.result = {}
	full_map.loading = full_map.city == null
	var wide: Variant = got.get("wide", null)
	full_map.set_roads(got["near"], wide as MapRoads if wide != null else full_map.wide_roads)


## NEW GAME: forget the progress, park everything back and put the player at the start.
func new_game() -> void:
	close_dialog()
	if session.jobs.job() != null:
		session.jobs.reset()
	session.new_game()
	notices.clear()
	_inbox_seeded = false
	if popup != null:
		popup.hide_notice()
	repark()
	var s := session.content.spawn
	if rig != null and not s.is_empty():
		if driving != null and driving.mode() != &"foot":
			driving.cancel_boarding()
		rig.place(WorldOrigin.to_scene_xz(float(s["x"]), float(s["z"]), _ground_y() + 0.05), float(s["yaw"]))
	session.announce_stage()


func _init_navigation_services() -> void:
	if world == null or world.source == null or geo_index != null:
		return
	geo_index = ChennaiGeoIndex.new()
	geo_index.open(world.source as RegionalWorldSource if world.source is RegionalWorldSource else null)
	street_service = StreetNameService.new()
	street_service.geo = geo_index
	street_service.async_tile_load = true
	street_service.on_street_entered.connect(func(sname: String, _loc_name: String, _loc_ta: String) -> void:
		if hud != null:
			var s_ta := street_service.current_street_ta
			var title_txt := "%s · %s" % [sname.to_upper(), s_ta] if s_ta != "" else sname.to_upper()
			# One line (owner 19 Dec 2026: the banner was too big): the locality has its own banner.
			hud.show_street_banner("ENTERING STREET", title_txt, "", 2.8)
	)
	street_service.on_locality_entered.connect(func(loc_name: String, loc_ta: String) -> void:
		if hud != null:
			var title_txt := "%s · %s" % [loc_name.to_upper(), loc_ta] if loc_ta != "" else loc_name.to_upper()
			hud.show_street_banner("ENTERING LOCALITY", title_txt, "", 3.0)
	)


func _on_full_map_route(route: Dictionary, auto_owned: bool = false) -> void:
	# Never wipe a valid active route on a transient failed auto-reroute; empty dict explicitly clears.
	if not route.is_empty() and not bool(route.get("ok", false)):
		return
	_auto_route_owned = auto_owned if not route.is_empty() else false
	_route_generation += 1
	_player_route = route
	_turn_index = -1
	_turn_street = ""
	_route_progress_m = 0.0
	_reroute_cooldown = 0.0
	var poly: PackedVector2Array = route.get("polyline", PackedVector2Array()) if bool(route.get("ok", false)) else PackedVector2Array()
	_route_total_m = NextTurn.total_length(poly)
	_nav_elapsed = NAV_STEP
	var dest := poly[poly.size() - 1] if poly.size() >= 2 else Vector2.INF
	if hud != null and hud.minimap != null:
		hud.minimap.set_route(poly, dest)
		if poly.size() < 2:
			_nav_left = ""
	if full_map != null:
		full_map.sync_nav_state(_player_route, poly)


## G-608: the minimap's turn strip (next turn's arrow, distance along the route, the street Tamil
## first) while a route is set; the Tamil name is looked up once per turn.
var _turn_index := -1
var _turn_street := ""
## The route's distance left and minutes for the strip's third line ("" with no route).
var _nav_left := ""
## Farther than this from the route's line (m) asks for a new one.
const OFF_ROUTE_M := 30.0
## Monotonic distance driven along the active route (m) and reroute throttle (s).
var _route_progress_m := 0.0
var _reroute_cooldown := 0.0
var _route_generation := 0
var _reroute_generation := -1
var _reroute_task: BackgroundTask = null
var _auto_route_target := Vector2.INF
var _auto_route_label := ""
var _auto_route_owned := false
var _auto_route_gen := 0
var _auto_route_task: BackgroundTask = null
## Route projection and map redraws are visual navigation work: 10 Hz is responsive and avoids
## rescanning and rebuilding a long route polyline at the 60 Hz physics rate.
const NAV_STEP := 0.1
var _nav_elapsed := NAV_STEP
var _route_total_m := 0.0


func _step_turn_strip(at: Vector2) -> void:
	if hud == null or hud.minimap == null:
		return
	var poly: PackedVector2Array = _player_route.get("polyline", PackedVector2Array()) if bool(_player_route.get("ok", false)) and not flying() else PackedVector2Array()
	var turn := NextTurn.find_at_progress(_player_route.get("steps", []) as Array, poly, at, _route_progress_m) if poly.size() >= 2 else {}
	if turn.is_empty():
		if hud.minimap.turn_arrow != &"":
			hud.minimap.clear_turn()
		_turn_index = -1
		return
	var index := int(turn["index"])
	var road := str(turn["road"])
	if index != _turn_index:
		_turn_index = index
		var tamil := ""
		if geo_index != null and geo_index.loaded and str(turn["maneuver"]) != "ARRIVE":
			var after := NextTurn.point_along(poly, NextTurn.progress_along(poly, at, _route_progress_m) + float(turn["distance"]) + 15.0)
			var found := geo_index.identify_street(after, road)
			if str(found.get("name", "")) == road:
				tamil = str(found.get("name_ta", ""))
		_turn_street = NextTurn.tamil_first(road, tamil)
		if str(turn["maneuver"]) == "ARRIVE":
			# The last step: "Arrive" and the destination's name.
			_turn_street = Tr.line("nav.arrive") + (" · " + road if road != "" else "")
	hud.minimap.set_turn(Minimap.arrow_for(str(turn["maneuver"])), MapProjection.distance_text(float(turn["distance"])), _turn_street, _nav_left, float(turn["distance"]))


## How fast the player covers a route, m/s, for the strip's minutes: walking, a two-wheeler, a bus,
## or any other vehicle in city traffic (game-design estimates; the old card used 9.5 m/s for all).
func _route_speed() -> float:
	if driving == null or driving.mode() == &"foot" or driving.vehicle == null:
		return 1.4
	match str(driving.vehicle.type.kind):
		"bike", "handlebar":
			return 8.0
		"bus":
			return 5.5
	return 7.0


func _step_street_and_nav(dt: float, at: Vector2) -> bool:
	# In the air (G-1954): no street names over the view, no turns, no arriving; they come back on the ground.
	var in_air := flying()
	if street_service != null and not in_air:
		street_service.update_player(dt, at, false)
	_nav_elapsed += dt
	if _nav_elapsed < NAV_STEP:
		return false
	var nav_dt := _nav_elapsed
	_nav_elapsed = 0.0
	_reroute_cooldown = maxf(0.0, _reroute_cooldown - nav_dt)
	if _player_route.is_empty() or not bool(_player_route.get("ok", false)) or hud == null:
		_auto_route_step(at)
		return true
	_auto_route_step(at)
	if in_air:
		return true
	var poly: PackedVector2Array = _player_route.get("polyline", PackedVector2Array())
	if poly.size() < 2:
		return true
	var dest: Vector2 = poly[poly.size() - 1]
	if at.distance_to(dest) <= 22.0:
		hud.show_street_banner(Tr.t("nav.arrived_tag"), Tr.t("nav.arrived_title"), Tr.t("nav.arrived_detail"), 3.0)
		_on_full_map_route({})
		return true
	var proj := NextTurn.project(poly, at, _route_progress_m)
	_route_progress_m = float(proj["along"])
	# Off-route check, throttled to avoid per-frame A* spikes. 30 m clears the widest road but not a
	# parallel street, which 65 m often did (owner, 8 Dec: another road never redirected).
	if float(proj["dist"]) > OFF_ROUTE_M and _reroute_cooldown <= 0.0 and geo_index != null and _reroute_task == null:
		var stops: Array = _player_route.get("stops", [])
		if stops.size() >= 2:
			var new_stops: Array[Dictionary] = [{"role": "start", "name": "Current Position", "pos": at}]
			for i in range(1, stops.size()):
				new_stops.append(stops[i] as Dictionary)
			var mode := str(_player_route.get("mode", "fastest"))
			_reroute_cooldown = 2.0
			_reroute_generation = _route_generation
			_reroute_task = BackgroundTask.start(ChennaiRouter.compute_route_background.bind(geo_index, new_stops, mode))
	# Google Maps-style trail trimming: draw only remaining ahead path on both Minimap & FullMap
	var rem := NextTurn.remaining_polyline_from(poly, proj)
	if hud.minimap != null:
		hud.minimap.set_route(rem, dest)
	if full_map != null:
		full_map.sync_nav_state(_player_route, rem)
	var left := maxf(0.0, _route_total_m - _route_progress_m)
	var minutes := maxi(1, roundi(left / _route_speed() / 60.0))
	_nav_left = Tr.line("nav.left", [MapProjection.distance_text(left), minutes])
	return true


func _collect_auto_reroute() -> void:
	if _reroute_task == null or not _reroute_task.is_done():
		return
	var generation := _reroute_generation
	var rerouted := _reroute_task.result() as Dictionary
	_reroute_task = null
	_reroute_generation = -1
	if generation != _route_generation:
		return
	if bool(rerouted.get("ok", false)):
		_on_full_map_route(rerouted, _auto_route_owned)
	else:
		# Keep the current route and avoid retrying a failed search on the very next frame.
		_reroute_cooldown = maxf(_reroute_cooldown, 2.0)
		print("[nav] automatic reroute failed: %s" % str(rerouted.get("reason", "unknown")))


func _auto_route_step(at: Vector2) -> void:
	if _auto_route_task != null and _auto_route_task.is_done():
		var gen := _auto_route_gen
		var route := _auto_route_task.result() as Dictionary
		var dest_pos := _auto_route_target
		var dest_label := _auto_route_label
		_auto_route_task = null
		if gen == _route_generation and bool(route.get("ok", false)):
			if street_service != null:
				street_service.set_destination({"role": "dest", "name": dest_label, "pos": dest_pos})
				street_service.set_route(route)
			_on_full_map_route(route, true)
	if target.is_empty() or bool(target.get("no_gps", false)):
		if _auto_route_target != Vector2.INF:
			_auto_route_target = Vector2.INF
			if _auto_route_owned:
				_on_full_map_route({})
		return
	var goal := Vector2(float(target["x"]), float(target["z"]))
	if _auto_route_target != Vector2.INF and goal.distance_to(_auto_route_target) <= 6.0:
		return
	_auto_route_target = goal
	_auto_route_label = str(_view.get("mission", _view.get("label", MarkerKind.label_of(StringName(str(target.get("kind", MarkerKind.MISSION)))))))
	if geo_index == null or at.distance_to(goal) <= 35.0:
		if _auto_route_owned and at.distance_to(goal) <= 35.0:
			_on_full_map_route({})
		return
	_auto_route_gen = _route_generation
	var stops: Array[Dictionary] = [
		{"role": "start", "name": "Current Position", "pos": at},
		{"role": "dest", "name": _auto_route_label, "pos": goal},
	]
	_auto_route_task = BackgroundTask.start(ChennaiRouter.compute_route_background.bind(geo_index, stops, "fastest"))
