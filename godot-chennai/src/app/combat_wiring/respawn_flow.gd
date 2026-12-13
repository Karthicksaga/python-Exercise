class_name RespawnFlow
extends Node
## The knock-out, arrest and wake-up sequences (owner, 6 Dec 2026: "when I die I need some motion
## like you are died, how GTA would do ... if I die I start from the hospital, if I am arrested I
## start from the police station", and an animation at the start of a game; G-1170). Composition
## glue owned by `CombatWiring`: the rules (bill, fine, weapons, wanted, the stage) stay there;
## this node runs the screens (`KnockedOutScreen`, `BustedScreen`, `WakeOverlay`), the slow
## motion, the camera, the figure's fall and get-up, the move across the city, the stingers
## (`Sound.stinger`) and the haptics (`RespawnHaptics`).
##
## **Knocked out**: 1.2 s of slow motion (`Engine.time_scale` 0.3; none under reduced motion) while
## the player falls and the camera pulls up and back, KNOCKED OUT drops in, a 0.6 s fade to black;
## behind the black the fight and the police are cleared and the player is moved to the nearest
## hospital (`RespawnPlaces`), held still until the streets there are in; the panel waits for WAKE
## UP; then the bill, the stage again, an autosave, and the player lies there and gets up as the
## eyes open over 1.5 s with the camera rising from bed height.
## **Busted**: the frame freezes (the tree is paused), the BUSTED panel; WALK OUT moves the player
## outside the police station behind the black and fades in.
## **Opening**: on NEW GAME's first frame of play the eyes open and the first message shows;
## skippable; plain under reduced motion or the short Opening setting.
##
## Safe by construction: the time scale is put back when the slow motion ends, when the flow is
## cut short and when this node leaves the tree; a pause this node made is undone the same way.
## The player cannot be hurt during a flow (`Combat.invulnerable`), nor hit, shoot or move.

## The slow motion: time scale and length (real seconds).
const SLOW_SCALE := 0.3
const SLOW_TIME := 1.2
## The camera's pull up and back while falling (pitch radians, distance metres).
const FALL_PITCH := 0.85
const FALL_REACH := 7.5
## The camera at bed height when the eyes open (the follow camera's lowest pitch, close in).
const BED_PITCH := -0.2
const BED_REACH := 2.0
## The eyes open over this many seconds; the figure starts to get up at this share of it.
const WAKE_TIME := 1.5
const GETUP_AT := 0.35
## The opening's wake-up (seconds) and the plain fade (reduced motion, short opening, walking out).
const OPENING_TIME := 1.5
const PLAIN_TIME := 0.6
## Built hospitals that are no content place have a name of their own on their boards
## (`sites.json`, G-1350): site id -> its text key.
const SITE_NAMES: Dictionary[String, String] = {"hospital-start": "ko.hospital_government"}
## The knock-out's title for a cause of death other than a beating (G-2453).
const CAUSE_TITLES: Dictionary[StringName, String] = {&"drowned": "ko.title_drowned"}
## The longest the player is held still for the streets round a respawn point (game frames).
const READY_FRAMES := 60 * 60
## A ray hit counts as the ground (not a roof) within this of the drawn ground, metres.
const ROOF_TOLERANCE := 0.6

## Fires once a respawn is complete: &"knocked_out", &"busted" or &"opening".
signal finished(kind: StringName)

var cw: CombatWiring
var reduced_motion: bool = TitleMenu.platform_reduces_motion()
var ko_screen: KnockedOutScreen
var busted_screen: BustedScreen
var wake: WakeOverlay
## () -> void: opens the saves screen (another layer's); invalid: LOAD SAVE is not shown.
var open_saves: Callable = Callable()

## &"" idle, then the steps of each flow (see `_process`).
var state: StringName = &""
## Where the player is being moved: world x, z and yaw; the place's words for the panel.
var target: Vector3 = Vector3.INF
var place_text: String = ""
## The same place as words inside the wake-up toast's sentence ("Woke up at ...").
var toast_place: String = ""
var bill_text: String = ""
## The knock-out's title key: "ko.title", or the cause's ("ko.title_drowned", G-2453).
var title_key: String = "ko.title"
## The last respawn spot found on open ground (world metres; tests read it).
var placed_at: Vector2 = Vector2.INF

## The target's yaw stands even when the spot moved a little (a built hospital: face the street).
var _keep_yaw: bool = false
var _t: float = 0.0
var _scaled: bool = false
var _scale_before: float = 1.0
var _paused_by_us: bool = false
var _control_taken: bool = false
var _reads_before: bool = true
var _controls_before: bool = true
var _invulnerable_before: bool = false
var _hud_before: bool = true
var _frozen: bool = false
var _phys_before: bool = true
var _camera_saved: bool = false
var _pitch_before: float = 0.32
var _reach_before: float = 5.6
var _move: StringName = &""
var _ready_frames: int = 0
var _wake_pressed: bool = false
var _getup_started: bool = false
var _opening_armed: bool = false
var _main: Node = null
var _last_health: float = -1.0
var _last_stars: int = 0
var _second_buzz: float = -1.0


static func make(wiring: CombatWiring) -> RespawnFlow:
	var f := RespawnFlow.new()
	f.name = "RespawnFlow"
	f.cw = wiring
	f.process_mode = Node.PROCESS_MODE_ALWAYS
	return f


func _ready() -> void:
	ko_screen = KnockedOutScreen.new()
	ko_screen.name = "KnockedOutScreen"
	ko_screen.reduced_motion = reduced_motion
	add_child(ko_screen)
	busted_screen = BustedScreen.new()
	busted_screen.name = "BustedScreen"
	busted_screen.reduced_motion = reduced_motion
	add_child(busted_screen)
	wake = WakeOverlay.new()
	wake.name = "WakeOverlay"
	wake.reduced_motion = reduced_motion
	add_child(wake)
	ko_screen.wake_pressed.connect(_on_wake_pressed)
	ko_screen.load_pressed.connect(_on_load_pressed)
	busted_screen.walk_pressed.connect(_on_walk_pressed)
	wake.finished.connect(_on_wake_finished)
	_hook_main()


func _exit_tree() -> void:
	_restore_time()
	if _paused_by_us and is_inside_tree():
		get_tree().paused = false
	_paused_by_us = false
	_release_control()


## The game's root (`Main`), found up the tree: its state changes start the opening and cut a flow
## short when the game leaves play. Tests have none.
func _hook_main() -> void:
	var n := get_parent()
	while n != null:
		if n.has_signal(&"state_changed") and n.has_method(&"play"):
			_main = n
			n.connect(&"state_changed", _on_main_state)
			if not open_saves.is_valid() and n.has_method(&"open_saves"):
				open_saves = Callable(n, &"open_saves")
			return
		n = n.get_parent()


func busy() -> bool:
	return state != &""


# --- Knocked out -------------------------------------------------------------------------------

## Health reached 0. `hospital`: {x, z, name, source} from `RespawnPlaces.hospital_for`; `cause`
## names the title (&"drowned": DROWNED), else KNOCKED OUT.
func knocked_out(hospital: Dictionary, cause: StringName = &"") -> void:
	if state == &"opening":
		wake.finish()
	if state != &"":
		return
	title_key = str(CAUSE_TITLES.get(cause, "ko.title"))
	ko_screen.set_title(title_key)
	state = &"ko_fall"
	_t = 0.0
	_keep_yaw = hospital.has("yaw")
	target = Vector3(float(hospital["x"]), float(hospital["z"]), float(hospital.get("yaw", 0.0)))
	var words := place_words(hospital)
	place_text = words[0]
	toast_place = words[1]
	_take_control()
	var fig := _figure()
	if cw._on_foot() and fig != null:
		_freeze()
		var back := cw.rig.body.yaw
		fig.play_fall(Vector3(sin(back), 0.0, cos(back)) * 1.6 + Vector3(0.0, 0.6, 0.0))
	if not reduced_motion:
		_scale_before = Engine.time_scale
		Engine.time_scale = SLOW_SCALE
		_scaled = true
	_save_camera()
	ko_screen.fall()
	Sound.stinger("knocked")
	RespawnHaptics.play(RespawnHaptics.knocked_out())


## [the panel's line, the words for the toast] for a hospital of `RespawnPlaces.hospital_for`. The
## game's own hospitals are named; a mapped one has no name on screen (TD-18, no real names): the
## panel says "Nearest hospital · <neighbourhood>" and the toast "the hospital in <neighbourhood>".
static func place_words(hospital: Dictionary) -> PackedStringArray:
	var where := str(hospital.get("name", ""))
	if where != "" and (str(hospital.get("source", "")) == "content" or bool(hospital.get("own", false))):
		return PackedStringArray([where, where])
	var site := str(hospital.get("id", "")) if str(hospital.get("source", "")) == "built" else ""
	if SITE_NAMES.has(site):
		var own := Tr.t(SITE_NAMES[site])
		return PackedStringArray([own, own])
	if where == "":
		return PackedStringArray([Tr.t("ko.hospital"), Tr.t("toast.ko_place_nearest")])
	return PackedStringArray([Tr.t("ko.hospital_at", [where]), Tr.t("toast.ko_place_in", [where])])


func _on_wake_pressed() -> void:
	if state == &"ko_panel":
		_wake_pressed = true
		if not _spot_ready():
			ko_screen.set_waiting(true)


## LOAD SAVE: the wake-up's rules run (the bill: a save loaded next replaces the purse anyway),
## without the animation, then the saves screen opens.
func _on_load_pressed() -> void:
	if state != &"ko_panel" or not open_saves.is_valid():
		return
	cw._ko_wake(toast_place, false)
	_finish(&"knocked_out")
	open_saves.call()


# --- Busted ------------------------------------------------------------------------------------

## The police made the arrest (the fine and the weapons are already taken): the frozen frame and
## the panel; WALK OUT lets the player go at `at` (world metres) facing `yaw`.
func busted(stars: int, fine_text: String, at: Vector2, yaw: float, place: String) -> void:
	if state == &"opening":
		wake.finish()
	if state != &"":
		return
	state = &"busted_panel"
	_t = 0.0
	_keep_yaw = false
	target = Vector3(at.x, at.y, yaw)
	place_text = place
	_take_control()
	if not get_tree().paused:
		get_tree().paused = true
		_paused_by_us = true
	busted_screen.show_busted(stars, fine_text, place)
	Sound.stinger("busted")
	RespawnHaptics.play(RespawnHaptics.busted())
	_second_buzz = RespawnHaptics.TWICE_GAP


func _on_walk_pressed() -> void:
	if state != &"busted_panel":
		return
	busted_screen.hide_all()
	wake.hold_black()
	if _paused_by_us:
		get_tree().paused = false
		_paused_by_us = false
	state = &"busted_move"
	_begin_move()


# --- Opening -----------------------------------------------------------------------------------

## NEW GAME: the next start of play opens with the wake-up.
func arm_opening() -> void:
	_opening_armed = true


func _on_main_state(s: StringName) -> void:
	if s == &"play":
		if _opening_armed and state == &"":
			_opening_armed = false
			opening()
		elif state == &"busted_panel" and not get_tree().paused:
			# The pause menu came and went over the panel: the frame is frozen again.
			get_tree().paused = true
			_paused_by_us = true
	elif s == &"title" or s == &"failed":
		# Left play (quit to the title): no screen, slow motion or hold survives it. What the
		# hold hid in play stays hidden: giving it back would draw the HUD over the title.
		_controls_before = false
		_hud_before = false
		_abort()


## The wake-up at the start of a game: eyes opening and the camera rising (plain under reduced
## motion or the short Opening setting), the first message as a toast. Any press skips it.
func opening() -> void:
	if state != &"":
		return
	state = &"opening"
	_t = 0.0
	var plain := reduced_motion or not IntroSettings.shared().full
	_ensure_open_ground()
	_take_control()
	wake.accept_skip = true
	if plain:
		wake.plain(PLAIN_TIME)
	else:
		_save_camera()
		_set_camera(BED_PITCH, BED_REACH)
		wake.eyes(OPENING_TIME)
	cw._opening_toast()


# --- Each frame --------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.01)
	_watch_feedback(dt)
	if state == &"":
		return
	_t += dt
	match state:
		&"ko_fall":
			if not reduced_motion:
				var e := clampf(_t / SLOW_TIME, 0.0, 1.0)
				_ease_camera(Vector2(_pitch_before, _reach_before), Vector2(FALL_PITCH, FALL_REACH), e)
			if _t >= SLOW_TIME or reduced_motion:
				_restore_time()
				ko_screen.fade_out()
				state = &"ko_fade"
		&"ko_fade":
			if ko_screen.fade_done():
				cw._ko_blackout()
				ko_screen.show_panel(place_text, Tr.t("ko.bill_amount", [MissionSession.rupees(mini(CombatWiring.HOSPITAL_BILL, cw.layer.session.runner.balance()))]), Tr.t("ko.keep_list"), open_saves.is_valid())
				state = &"ko_panel"
				_wake_pressed = false
				_begin_move()
		&"ko_panel":
			_step_move()
			if _wake_pressed and _spot_ready():
				_start_wake()
		&"ko_wake":
			_step_wake()
		&"busted_move":
			_step_move()
			if _spot_ready():
				state = &"walk_out"
				_t = 0.0
				wake.plain(PLAIN_TIME)
				Sound.stinger("walkout")
				RespawnHaptics.play(RespawnHaptics.tap())
				cw._walk_out_toast()
		&"walk_out":
			if not wake.playing():
				_finish(&"busted")
		&"opening":
			if wake.playing() and _camera_saved:
				_ease_camera(Vector2(BED_PITCH, BED_REACH), Vector2(_pitch_before, _reach_before), _smooth(wake.progress()))


func _physics_process(delta: float) -> void:
	if not _frozen or get_tree().paused:
		return
	var fig := _figure()
	if fig != null:
		fig.advance(delta, 0.0, true)
		if state == &"ko_fall" and fig.knockdown_state() == &"falling" and _t > 0.5:
			fig.play_landed()


## A hit taken (strong buzz) and a new wanted star (two rising blips and a tap), whatever the flow.
func _watch_feedback(dt: float) -> void:
	if _second_buzz >= 0.0:
		_second_buzz -= dt
		if _second_buzz < 0.0:
			RespawnHaptics.play(RespawnHaptics.busted())
	if cw == null or cw.combat == null:
		return
	var health := cw.combat.health
	if _last_health >= 0.0 and health < _last_health - 0.5 and health > 0.0 and state == &"":
		RespawnHaptics.play(RespawnHaptics.hit())
	_last_health = health
	var stars := cw.police.wanted.stars if cw.police != null else 0
	if stars > _last_stars and state == &"":
		Sound.stinger("star")
		RespawnHaptics.play(RespawnHaptics.tap())
	_last_stars = stars


# --- The wake-up -------------------------------------------------------------------------------

func _start_wake() -> void:
	state = &"ko_wake"
	_t = 0.0
	_getup_started = false
	cw._ko_wake(toast_place, true)
	ko_screen.hide_all()
	if reduced_motion:
		wake.plain(PLAIN_TIME)
	else:
		_set_camera(BED_PITCH, BED_REACH)
		wake.eyes(WAKE_TIME)
	Sound.stinger("wake")


func _step_wake() -> void:
	var p := wake.progress()
	if not reduced_motion and _camera_saved:
		_ease_camera(Vector2(BED_PITCH, BED_REACH), Vector2(_pitch_before, _reach_before), _smooth(p))
	var fig := _figure()
	if not _getup_started and (p >= GETUP_AT or not wake.playing()):
		_getup_started = true
		if fig != null:
			fig.play_getup()
	var up := fig == null or fig.knockdown_state() == &""
	if _getup_started and up and not wake.playing():
		_finish(&"knocked_out")


func _on_wake_finished() -> void:
	if state == &"opening":
		_finish(&"opening")


# --- Moving the player -------------------------------------------------------------------------

## Behind the black: out of any vehicle, then across the city to `target`, held still until the
## streets there are in, then onto open ground (`_find_spot`), lying down after a knock-out.
func _begin_move() -> void:
	_move = &"exit"
	_ready_frames = 0
	placed_at = Vector2.INF
	var d := cw.driving
	if d != null and not cw._on_foot():
		d.cancel_boarding()
		if d.mode() == &"driving":
			d.exit()
	_step_move()


func _step_move() -> void:
	match _move:
		&"exit":
			if not cw._on_foot():
				# Behind the black a moving vehicle is stopped so getting out is never refused.
				var d := cw.driving
				if d != null and d.mode() == &"driving" and d.vehicle != null:
					d.vehicle.linear_velocity = Vector3.ZERO
					d.vehicle.angular_velocity = Vector3.ZERO
					d.exit()
				return
			WorldOrigin.recentre(target.x, target.y)
			_freeze()
			cw.rig.place(WorldOrigin.to_scene_xz(target.x, target.y, 0.05), target.z)
			_move = &"loading"
		&"loading":
			_ready_frames += 1
			var world := cw.world
			if world != null and not world.world_ready_around(Vector2(target.x, target.y)) and _ready_frames < READY_FRAMES:
				return
			if state == &"busted_move":
				var release := cw.station_release_spot(Vector2(target.x, target.y))
				if not release.is_empty():
					var gate_at := release["at"] as Vector2
					target = Vector3(gate_at.x, gate_at.y, float(release.get("yaw", target.z)))
					_keep_yaw = true
					WorldOrigin.recentre(target.x, target.y)
			_place_on_ground()
			_move = &"placed"


func _spot_ready() -> bool:
	return _move == &"placed"


func _place_on_ground() -> void:
	var at := Vector2(target.x, target.y)
	var spot := _find_spot(at)
	placed_at = Vector2(spot.x, spot.z)
	var yaw := target.z
	var away := placed_at - at
	if away.length() > 1.0 and not _keep_yaw:
		yaw = atan2(-away.x, -away.y)
	cw.rig.place(WorldOrigin.to_scene_xz(spot.x, spot.z, spot.y + 0.05), yaw)
	var fig := _figure()
	if state.begins_with("ko") and fig != null:
		# Lying where they were brought, still, before the eyes open.
		fig.play_fall(Vector3(0.0, 0.2, 0.0))
		fig.play_landed()
		for i in 40:
			fig.advance(1.0 / 30.0, 0.0, true)
	if cw.rig.camera != null:
		cw.rig.camera.yaw = yaw
		cw.rig.camera.snap()


## Open ground near `at` (world metres) a person can leave (`WakeSpot`, G-1351): out of every
## mapped building, on the drawn ground (not a roof), room for a body, and a walk from there to a
## road. Returns (x, ground y, z) in world metres and height. When nothing near qualifies, the
## footpath of the nearest road: never inside a building.
func _find_spot(at: Vector2) -> Vector3:
	var buildings := _footprints(at)
	var layout: CityLayout = null
	var goal := Vector2.INF
	var road_half := 0.0
	if cw.world != null and cw.world.layouts != null:
		layout = cw.world.layouts.layout_for(cw.world.source.cell_at(at))
		var hit := layout.nearest_road_point(at)
		if hit.is_empty():
			layout = null
		else:
			goal = hit["point"]
			road_half = layout.roads[int(hit["road_index"])].width / 2.0
	var space := cw.rig.body.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = capsule
	body.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
	body.exclude = [cw.rig.body.get_rid()]
	# A step of the walk: only what is fixed (a parked car boxes nobody in), above a kerb's height.
	var step_shape := CapsuleShape3D.new()
	step_shape.radius = 0.4
	step_shape.height = 1.3
	var step := PhysicsShapeQueryParameters3D.new()
	step.shape = step_shape
	step.collision_mask = PhysicsLayers.WORLD
	step.exclude = [cw.rig.body.get_rid()]
	var heights: Dictionary[Vector2, float] = {}
	var stands := func(p: Vector2) -> bool:
		var y := _ground_under(space, p)
		if is_nan(y):
			return false
		heights[p] = y
		var top := WorldOrigin.to_scene_xz(p.x, p.y, y + 0.05 + 0.9)
		body.transform = Transform3D(Basis.IDENTITY, top)
		return space.intersect_shape(body, 1).is_empty()
	var blocked := func(p: Vector2) -> bool:
		var y := 0.0
		if cw.world != null:
			y = cw.world.drawn_ground_y(WorldOrigin.to_scene_xz(p.x, p.y, 0.0))
		step.transform = Transform3D(Basis.IDENTITY, WorldOrigin.to_scene_xz(p.x, p.y, y + 0.4 + 0.65))
		return not space.intersect_shape(step, 1).is_empty()
	var arrived := func(p: Vector2) -> bool:
		if layout == null:
			return p.distance_to(at) > WakeSpot.FREE_RUN
		return layout.on_carriageway(p, WakeSpot.ROAD_MARGIN)
	var found := WakeSpot.find(at, buildings, stands, blocked, goal, arrived)
	if found.is_finite():
		return Vector3(found.x, heights.get(found, 0.0), found.y)
	var spot := at
	if goal.is_finite():
		var side := (at - goal).normalized() if at.distance_to(goal) > 0.5 else Vector2(1.0, 0.0)
		spot = goal + side * (road_half + 1.0)
		if WakeSpot.in_building(buildings, StreetFurniture.building_boxes(buildings), spot):
			spot = goal
	var ground := 0.0
	if cw.world != null:
		ground = cw.world.drawn_ground_y(WorldOrigin.to_scene_xz(spot.x, spot.y, 0.0))
	return Vector3(spot.x, ground, spot.y)


## The footprints of the streamed chunks round `at`, as the city built them (no city: none).
func _footprints(at: Vector2) -> Array[Building]:
	var out: Array[Building] = []
	if cw.world == null or cw.world.streamer == null or cw.world.source == null:
		return out
	var cell := cw.world.source.cell_at(at)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var b := cw.world.streamer.build_of(cell + Vector2i(dx, dz))
			if b != null and b.chunk != null:
				out.append_array(WakeSpot.standing(b.chunk.buildings))
	return out


## The height of the ground at `p` (world metres), NAN when there is none or only a roof.
func _ground_under(space: PhysicsDirectSpaceState3D, p: Vector2) -> float:
	var top := WorldOrigin.to_scene_xz(p.x, p.y, 80.0)
	var q := PhysicsRayQueryParameters3D.create(top, top - Vector3(0.0, 160.0, 0.0), PhysicsLayers.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var y := (hit["position"] as Vector3).y
	if cw.world != null:
		var drawn := cw.world.drawn_ground_y(Vector3(top.x, y, top.z))
		if absf(y - drawn) > ROOF_TOLERANCE:
			return NAN
	return y


## The start of a game (and a loaded one): a player standing inside a building or boxed in is
## moved to open ground before the eyes open.
func _ensure_open_ground() -> void:
	if cw.world == null or cw.rig == null or not cw._on_foot():
		return
	var at := WorldOrigin.to_world(cw.rig.body.global_position)
	if not cw.world.world_ready_around(at):
		return
	var spot := _find_spot(at)
	placed_at = Vector2(spot.x, spot.z)
	if placed_at.distance_to(at) > 1.0:
		cw.rig.place(WorldOrigin.to_scene_xz(spot.x, spot.z, spot.y + 0.05), cw.rig.body.yaw)
		if cw.rig.camera != null:
			cw.rig.camera.snap()


# --- Control, time, camera ---------------------------------------------------------------------

func _figure() -> HumanFigure:
	if not _rig_alive() or not is_instance_valid(cw.rig.body):
		return null
	return cw.rig.body.figure


## The mission HUD, or null (tests without one, or while the scene is freed).
func _hud() -> Control:
	if not is_instance_valid(cw) or cw.layer == null or not is_instance_valid(cw.layer) or not is_instance_valid(cw.layer.hud):
		return null
	return cw.layer.hud


## The wiring and the player's rig are still there (not while the scene is being freed).
func _rig_alive() -> bool:
	return is_instance_valid(cw) and is_instance_valid(cw.rig)


func _take_control() -> void:
	if _control_taken:
		return
	_control_taken = true
	var rig := cw.rig
	_reads_before = rig.reads_devices
	rig.reads_devices = false
	if rig.controls != null:
		_controls_before = rig.controls.visible
		rig.controls.fire_held = false
		rig.controls.visible = false
	_invulnerable_before = cw.combat.invulnerable
	cw.combat.invulnerable = true
	# The HUD (mission column, minimap, toasts) steps aside, as GTA's does (it crowded the title).
	var hud := _hud()
	if hud != null:
		_hud_before = hud.visible
		hud.visible = false


func _release_control() -> void:
	_unfreeze()
	if not _control_taken or not _rig_alive():
		_control_taken = false
		return
	_control_taken = false
	var rig := cw.rig
	rig.reads_devices = _reads_before
	if is_instance_valid(rig.controls):
		rig.controls.visible = _controls_before
	if cw.combat != null:
		cw.combat.invulnerable = _invulnerable_before
	var hud := _hud()
	if hud != null:
		hud.visible = _hud_before


## The body is held where it is (no gravity, no stick) and the figure is advanced here.
func _freeze() -> void:
	if _frozen:
		return
	var body := cw.rig.body
	_phys_before = body.is_physics_processing()
	body.set_physics_process(false)
	body.controls_enabled = false
	body.velocity = Vector3.ZERO
	_frozen = true


func _unfreeze() -> void:
	if not _frozen:
		return
	_frozen = false
	if not _rig_alive() or not is_instance_valid(cw.rig.body):
		return
	var body := cw.rig.body
	body.velocity = Vector3.ZERO
	body.controls_enabled = true
	body.set_physics_process(_phys_before)


func _restore_time() -> void:
	if _scaled:
		Engine.time_scale = _scale_before
		_scaled = false


func _save_camera() -> void:
	var cam := cw.rig.camera if cw.rig != null else null
	if cam == null:
		return
	if not _camera_saved:
		_pitch_before = cam.pitch
		_reach_before = cam.reach
		_camera_saved = true


func _set_camera(pitch: float, reach: float) -> void:
	_save_camera()
	var cam := cw.rig.camera
	if cam != null:
		cam.pitch = pitch
		cam.reach = reach


func _ease_camera(from: Vector2, to: Vector2, k: float) -> void:
	var cam := cw.rig.camera
	if cam == null:
		return
	var e := _smooth(k)
	cam.pitch = lerpf(from.x, to.x, e)
	cam.reach = lerpf(from.y, to.y, e)


func _restore_camera() -> void:
	if not _camera_saved:
		return
	_camera_saved = false
	var cam := cw.rig.camera if _rig_alive() else null
	if is_instance_valid(cam):
		cam.pitch = _pitch_before
		cam.reach = _reach_before


static func _smooth(k: float) -> float:
	var x := clampf(k, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _finish(kind: StringName) -> void:
	_restore_time()
	_restore_camera()
	if _paused_by_us:
		get_tree().paused = false
		_paused_by_us = false
	ko_screen.hide_all()
	busted_screen.hide_all()
	if wake.playing() or wake.visible:
		wake.finish()
	wake.visible = false
	_release_control()
	_move = &""
	state = &""
	finished.emit(kind)


## Cut short (the game left play): everything put back, no rules run.
func _abort() -> void:
	if state == &"":
		return
	_restore_time()
	_restore_camera()
	if _paused_by_us:
		get_tree().paused = false
		_paused_by_us = false
	ko_screen.hide_all()
	busted_screen.hide_all()
	wake.finish()
	wake.visible = false
	_release_control()
	_move = &""
	state = &""
