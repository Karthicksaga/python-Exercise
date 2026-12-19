class_name CheatsWiring
extends Node
## Cheat codes (decision G-940, G-941): joins the pure `CheatRunner` to the game's real systems and
## the in-game phone's dialer. It registers one handler per cheat of `assets/cheats/cheats.json`; a handler asks for
## its system when it runs, so a system that is missing (or not built yet) gives "not available"
## and changes nothing. A cheat with no handler here shows "not available" in the list.
##
## - The pause menu's Dialer row opens the phone (a desktop's backtick or F1 key too). Cheats are
##   dialled as numbers or as words on the keypad; the phone lists none. The master switch and
##   "Show cheat hints" (default off) rows are on the pause menu and the title's SETTINGS.
## - Opening it pauses the game; a cheat that works hangs up, resumes and shows the toast.
## - Per-frame cheats (godmode, endless ammo, no police, fly, nitro) run in `_physics_process`.
## - Every cheat that works marks the save (`CheatState`): `CheatState.counts_for_stats()`.
## - The phone's home screen (G-1453): HOME on the dialer, or P on a keyboard, shows the apps for the
##   game's own screens; an app closes the phone and opens its screen (`MissionsLayer.open_app`).
## - The Kaipesi phone branch's codes live on here as table cheats: LOWGRAV (its Moon Jump) and KAAPI
##   (its Kaapi Rush, timed) drive the player's `gravity_scale` and `power_scale`.
## No network; nothing here spawns or hurts a person other than the player.

const TOAST_SECONDS := 2.4
## Vehicles spawned by cheats stay at most this many (the oldest unused goes).
const SPAWN_CAP := 6
const SPAWN_GAP := 3.0
const FLY_SPEED := 22.0
const FLY_RUN := 2.2
const FLY_PITCH_REST := 0.32
const TELEPORT_WAIT_FRAMES := 60 * 90
const TELEPORT_SKY := 400.0
## LOWGRAV: the player's gravity times this (G-1452).
const LOW_GRAVITY := 0.35

var main: Main
var runner: CheatRunner
var phone: PhoneDialer
var state: CheatState

# Switches the per-frame step reads (also read by the scene tests).
var godmode := false
var unbreakable := false
var endless_ammo := false
var no_police := false
var fast_car := false
var slowmo := false
var flying := false
var nitro_left := 0.0
var low_gravity := false
## KAAPI: seconds of the faster run left, and how much faster (from the table's args).
var kaapi_left := 0.0
var kaapi_scale := 1.0

var _fly_pos := Vector3.ZERO
var _boosted: Array[Vehicle] = []
var _spawned: Array[Vehicle] = []
var _toast: PanelContainer
var _toast_title: Label
var _toast_line: Label
var _toast_tween: Tween = null
var _paused_here := false
var _teleporting := false


## Builds the cheats for `main` (the pause menu and the title already exist) and joins them to it.
static func attach(game: Main) -> CheatsWiring:
	var w := CheatsWiring.new()
	w.name = "CheatsWiring"
	w.main = game
	w.process_mode = Node.PROCESS_MODE_ALWAYS
	w.process_physics_priority = 100  # after the player and the vehicles have stepped
	game.add_child(w)
	return w


func _ready() -> void:
	state = CheatState.shared()
	runner = CheatRunner.new(null, state)
	_register()
	phone = PhoneDialer.new()
	phone.setup(runner)
	phone.executed.connect(_on_executed)
	phone.closed.connect(_on_console_closed)
	phone.app_chosen.connect(_on_app)
	add_child(phone)
	_build_toast()
	_add_rows()


func _exit_tree() -> void:
	if slowmo:
		Engine.time_scale = 1.0


# --- The menus ---------------------------------------------------------------------------------

func _add_rows() -> void:
	var master := func() -> String: return Tr.t("cheat.toggle", [Tr.t("cheat.on" if state.enabled else "cheat.off")])
	var flip := func() -> void: state.set_enabled(not state.enabled)
	var hints := func() -> String: return Tr.t("cheat.hints", [Tr.t("cheat.on" if state.hints else "cheat.off")])
	var hints_flip := func() -> void: state.set_hints(not state.hints)
	var dialer := func() -> String: return Tr.t("cheat.row", [Tr.t("cheat.row_open")])
	if main.pause_menu != null:
		# Settings' Cheat codes row opens the phone with every code listed to tap (owner, 19 Dec 2026).
		main.pause_menu.add_setting(&"PhoneDialer", dialer, open_console.bind(true))
		main.pause_menu.add_setting(&"CheatsEnabled", master, flip)
		main.pause_menu.add_setting(&"CheatHints", hints, hints_flip)
	if main.title != null:
		main.title.add_setting(&"CheatsEnabled", master, flip)
		main.title.add_setting(&"CheatHints", hints, hints_flip)
	state.changed.connect(func() -> void:
		if main.pause_menu != null:
			main.pause_menu.refresh())


func _build_toast() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "CheatToast"
	canvas.layer = 10
	canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(canvas)
	_toast = PanelContainer.new()
	_toast.name = "Toast"
	_toast.theme = UiTheme.get_theme()
	_toast.add_theme_stylebox_override("panel", UiTheme.glass_plate(0.8, 14))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 12
	_toast.visible = false
	canvas.add_child(_toast)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	_toast.add_child(box)
	_toast_title = UiTheme.label("", 16, UiTheme.AMBER)
	_toast_title.name = "Title"
	_toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_toast_title)
	_toast_line = UiTheme.label("", 14, UiTheme.TEXT)
	_toast_line.name = "Line"
	_toast_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_toast_line)


## "Cheat activated" and what it was, for a moment.
func show_toast(title: String, line: String) -> void:
	_toast_title.text = title
	_toast_line.text = line
	_toast_line.visible = line != ""
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast.reset_size()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_toast_tween.tween_interval(TOAST_SECONDS)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func() -> void: _toast.visible = false)


func toast_text() -> String:
	return "%s %s" % [_toast_title.text, _toast_line.text] if _toast.visible else ""


# --- The console -------------------------------------------------------------------------------

func open_console(with_list: bool = false) -> void:
	if phone.is_open() or main.state not in [&"play", &"paused"]:
		return
	if main.state == &"play":
		get_tree().paused = true
		_paused_here = true
	phone.open(with_list)


## P (G-1453): the phone on its home screen, or away again when the home screen is up.
func toggle_home() -> void:
	if phone.is_open():
		if phone.is_home():
			phone.close()
		else:
			_show_home()
		return
	open_console()
	if phone.is_open():
		_show_home()


func _show_home() -> void:
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null and layer.session != null:
		var info := layer.home_info()
		phone.set_info(info[0], info[1])
	phone.show_home()


## A home-screen app: the phone has closed (the game runs again if it paused it); out of the pause
## menu too, then the app's own screen.
func _on_app(id: String) -> void:
	if main.state == &"paused":
		main.resume()
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null:
		layer.open_app(id)


## Closes the console if it is open (Back and Escape go through `Main.go_back`). True if it was.
func close_console() -> bool:
	if not phone.is_open():
		return false
	phone.close()
	return true


func _on_console_closed() -> void:
	if _paused_here:
		_paused_here = false
		get_tree().paused = false


func _on_executed(result: CheatResult) -> void:
	if not result.ok():
		return
	var line := result.entry.display_name()
	if result.detail != "":
		line = "%s: %s" % [line, result.detail]
	show_toast(Tr.t("cheat.activated"), line)
	phone.close()
	if main.state == &"paused":
		main.resume()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode != KEY_QUOTELEFT and key.keycode != KEY_F1:
		return
	if main.state not in [&"play", &"paused"]:
		return
	get_viewport().set_input_as_handled()
	if phone.is_open():
		phone.close()
	else:
		open_console()


# --- Handlers ----------------------------------------------------------------------------------

func _register() -> void:
	var a := CheatRunner.UNAVAILABLE
	runner.handle("health", func(_e: CheatEntry) -> String:
		var c := _combat()
		if c == null:
			return a
		CheatEffects.heal(c)
		return "")
	runner.handle("godmode", func(_e: CheatEntry) -> String:
		var c := _combat()
		if c == null:
			return a
		godmode = not godmode
		CheatEffects.set_godmode(c, godmode)
		return _toggled(godmode))
	runner.handle("lowgrav", func(_e: CheatEntry) -> String:
		if main.rig == null or main.rig.body == null:
			return a
		low_gravity = not low_gravity
		return _toggled(low_gravity))
	runner.handle("kaapi", func(e: CheatEntry) -> String:
		if main.rig == null or main.rig.body == null:
			return a
		kaapi_scale = float(e.args.get("scale", 2.0))
		kaapi_left = float(e.args.get("seconds", 60.0))
		return "")
	runner.handle("suicide", func(_e: CheatEntry) -> String:
		var c := _combat()
		if c == null:
			return a
		CheatEffects.knock_out(c)
		return "")
	for id: String in ["money", "rich"]:
		runner.handle(id, func(e: CheatEntry) -> String:
			var s := _session()
			if s == null:
				return a
			CheatEffects.add_money(s.runner, float(e.args.get("amount", 0)))
			return "")
	for n in range(1, 6):
		runner.handle("wanted_%d" % n, func(e: CheatEntry) -> String:
			var p := _police()
			if p == null:
				return a
			CheatEffects.set_wanted(p, int(e.args.get("stars", 1)))
			return "")
	runner.handle("nowanted", func(_e: CheatEntry) -> String:
		var p := _police()
		if p == null:
			return a
		CheatEffects.set_wanted(p, 0)
		return "")
	runner.handle("nopolice", func(_e: CheatEntry) -> String:
		var p := _police()
		if p == null:
			return a
		no_police = not no_police
		if no_police:
			CheatEffects.set_wanted(p, 0)
		return _toggled(no_police))
	runner.handle("guns", func(_e: CheatEntry) -> String:
		var c := _combat()
		if c == null:
			return a
		CheatEffects.give_all_weapons(c.arsenal)
		return "")
	runner.handle("ammo", func(_e: CheatEntry) -> String:
		var c := _combat()
		if c == null:
			return a
		CheatEffects.refill_ammo(c.arsenal)
		return "")
	runner.handle("firepower", func(_e: CheatEntry) -> String:
		if _combat() == null:
			return a
		endless_ammo = not endless_ammo
		return _toggled(endless_ammo))
	runner.handle("unlockall", func(_e: CheatEntry) -> String:
		var c := _combat()
		var s := _session()
		if c == null or s == null:
			return a
		CheatEffects.give_all_weapons(c.arsenal)
		CheatEffects.heal(c)
		CheatEffects.add_money(s.runner, 100000.0)
		return "")
	runner.handle("fastcar", func(_e: CheatEntry) -> String:
		if _driving() == null:
			return a
		fast_car = not fast_car
		if not fast_car:
			_unboost_all()
		return _toggled(fast_car))
	runner.handle("nitro", func(_e: CheatEntry) -> String:
		var v := _driven()
		if _driving() == null:
			return a
		if v == null:
			return "cheat.need_vehicle"
		nitro_left = CheatEffects.NITRO_SECONDS
		_track(v)
		CheatEffects.boost(v, CheatEffects.NITRO_FORCE, CheatEffects.NITRO_SPEED)
		return "")
	runner.handle("unbreakable", func(_e: CheatEntry) -> String:
		if _driving() == null:
			return a
		unbreakable = not unbreakable
		return _toggled(unbreakable))
	runner.handle("explode_nearby", func(e: CheatEntry) -> String:
		if main.world == null or main.rig == null:
			return a
		CheatEffects.explode_near(get_tree().get_nodes_in_group(Vehicle.GROUP), main.rig.body.global_position, float(e.args.get("reach", 40.0)), _driven())
		return "")
	runner.handle("repaircar", func(_e: CheatEntry) -> String:
		var v := _driven()
		if _driving() == null:
			return a
		if v == null:
			return "cheat.need_vehicle"
		CheatEffects.repair(v)
		return "")
	runner.handle("explodecar", func(_e: CheatEntry) -> String:
		var v := _driven()
		if _driving() == null:
			return a
		if v == null:
			return "cheat.need_vehicle"
		CheatEffects.wreck(v)
		return "")
	runner.handle("flipcar", func(_e: CheatEntry) -> String:
		var v := _driven()
		if _driving() == null:
			return a
		if v == null:
			return "cheat.need_vehicle"
		CheatEffects.flip_upright(v)
		return "")
	for e in runner.table.in_category("spawn"):
		runner.handle(e.id, func(entry: CheatEntry) -> String: return _spawn(StringName(str(entry.args.get("variant", "")))))
	for e in runner.table.in_category("time"):
		if e.args.has("hour"):
			runner.handle(e.id, func(entry: CheatEntry) -> String:
				CheatEffects.set_hour(GameLoop.clock, float(entry.args["hour"]))
				return "")
		elif e.args.has("rate"):
			runner.handle(e.id, func(entry: CheatEntry) -> String:
				CheatEffects.set_clock_rate(GameLoop.clock, float(entry.args["rate"]))
				return "")
	runner.handle("rain", func(_e: CheatEntry) -> String:
		Weather.set_raining(true, false, false)
		return "")
	runner.handle("clear", func(_e: CheatEntry) -> String:
		Weather.set_raining(false, false, false)
		return "")
	for id: String in ["traffic_high", "traffic_low", "traffic_none"]:
		runner.handle(id, func(e: CheatEntry) -> String:
			if main.life == null:
				return a
			CheatEffects.set_traffic(main.life, int(e.args.get("cap", -1)))
			return "")
	for id: String in ["peds_none", "peds_normal"]:
		runner.handle(id, func(e: CheatEntry) -> String:
			if main.life == null:
				return a
			CheatEffects.set_walkers(main.life, int(e.args.get("walkers", -1)))
			return "")
	runner.handle("slowmo", func(e: CheatEntry) -> String:
		slowmo = not slowmo
		Engine.time_scale = float(e.args.get("scale", 0.3)) if slowmo else 1.0
		return _toggled(slowmo))
	runner.handle("fly", func(_e: CheatEntry) -> String:
		if main.rig == null:
			return a
		return _set_flying(not flying))
	runner.handle("skipmission", func(_e: CheatEntry) -> String:
		var s := _session()
		if s == null:
			return a
		return "" if s.cheat_skip_part() else "cheat.failed")
	for e in runner.table.in_category("teleport"):
		if not e.args.has("x"):
			continue  # the train spawner is not in the game yet
		runner.handle(e.id, func(entry: CheatEntry) -> String:
			if main.rig == null or main.world == null:
				return a
			return teleport(float(entry.args["x"]), float(entry.args["z"]), float(entry.args.get("yaw", 0.0))))


## Leaves the toggle's new state for the toast ("on" / "off") and gives "" (it worked).
func _toggled(on: bool) -> String:
	runner.detail = Tr.t("cheat.on" if on else "cheat.off")
	return ""


# --- The systems (looked up when a cheat runs) ---------------------------------------------------

func _combat() -> Combat:
	return main.combat.combat if main.combat != null else null


func _police() -> PoliceWiring:
	return main.combat.police if main.combat != null else null


func _session() -> MissionSession:
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	return layer.session if layer != null else null


func _driving() -> Driving:
	return main.play_wiring.driving if main.play_wiring != null else null


## The vehicle the player is in (driving or getting in), or null.
func _driven() -> Vehicle:
	var d := _driving()
	if d == null or d.vehicle == null or d.mode() == &"foot":
		return null
	return d.vehicle


# --- Spawning a vehicle ----------------------------------------------------------------------------

## Parks a vehicle of `variant` in front of the player, facing the way the player faces.
func _spawn(variant: StringName) -> String:
	if main.world == null or main.rig == null or not VehicleCatalog.variant_ids().has(variant):
		return CheatRunner.UNAVAILABLE
	var feet := main.rig.body.global_position
	var d := _driving()
	if d != null and d.rider != null:
		feet = d.rider.position()
	var yaw := main.rig.camera.yaw
	var spec := VehicleCatalog.variant(variant).type.spec
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw)) * (spec.half_extents.z + SPAWN_GAP)
	var v := Vehicle.create(variant, StringName("cheat_%s_%d" % [variant, Time.get_ticks_msec()]))
	v.add_to_group(WorldOrigin.GROUP)
	main.world.add_child(v)
	v.place(Vector3(feet.x + ahead.x, feet.y, feet.z + ahead.z), yaw)
	_spawned.append(v)
	while _spawned.size() > SPAWN_CAP:
		var old := _spawned.pop_front() as Vehicle
		if is_instance_valid(old) and not old.is_driven() and (d == null or d.vehicle != old):
			old.queue_free()
	return ""


# --- Teleport ------------------------------------------------------------------------------------

## Moves the player (and the vehicle being driven) to a world point and waits, frozen, for the
## streets there to load; then stands on the ground. "" when it began.
func teleport(x: float, z: float, yaw: float) -> String:
	if _teleporting:
		return "cheat.failed"
	var d := _driving()
	if d != null:
		d.cancel_boarding()
	var v := _driven()
	WorldOrigin.recentre(x, z)
	var at := WorldOrigin.to_scene_xz(x, z, TELEPORT_SKY)
	_teleporting = true
	_place(v, at, yaw)
	_settle(Vector2(x, z), v, yaw)
	return ""


func _place(v: Vehicle, at: Vector3, yaw: float) -> void:
	if v != null:
		v.teleport(at, yaw)
	else:
		main.rig.place(at, yaw)
	_fly_pos = at


## Frozen in the air until the ground round `point` is in, then onto it.
func _settle(point: Vector2, v: Vehicle, yaw: float) -> void:
	var rig := main.rig
	var rig_mode := rig.process_mode
	if v != null:
		v.freeze = true
	else:
		rig.process_mode = Node.PROCESS_MODE_DISABLED
	await main.world.wait_ready_around(point, -1.0, TELEPORT_WAIT_FRAMES)
	var here := WorldOrigin.to_scene(point)
	var ground := _ground_at(here)
	var rest := ground if not is_nan(ground) else 1.0
	if v != null:
		v.freeze = false
		_place(v, Vector3(here.x, rest + v.type.ride_height + 0.1, here.z), yaw)
	else:
		rig.process_mode = rig_mode
		_place(null, Vector3(here.x, rest + 0.1, here.z), yaw)
	_teleporting = false


## Height of the solid world under a scene point, or NAN.
func _ground_at(scene: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(scene.x, TELEPORT_SKY + 50.0, scene.z), Vector3(scene.x, -50.0, scene.z), PhysicsLayers.WORLD)
	var hit := main.world.get_world_3d().direct_space_state.intersect_ray(q)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func is_teleporting() -> bool:
	return _teleporting


# --- Fly (no clip) -------------------------------------------------------------------------------

func _set_flying(on: bool) -> String:
	var body := main.rig.body
	if on:
		if _driven() != null:
			return "cheat.need_foot"
		flying = true
		_fly_pos = body.global_position
		body.collision_layer = 0
		body.collision_mask = 0
	else:
		flying = false
		body.collision_layer = PlayerController.LAYER_PLAYER
		body.collision_mask = PlayerController.LAYER_WORLD | PlayerController.LAYER_PEOPLE | PlayerController.LAYER_VEHICLES
		body.velocity = Vector3.ZERO
	return _toggled(flying)


func _fly_step(dt: float) -> void:
	var rig := main.rig
	var body := rig.body
	var keys := Input.get_vector(&"player_left", &"player_right", &"player_back", &"player_forward")
	var raw := rig.controls.move if rig.controls != null else Vector2.ZERO
	var move := raw if raw != Vector2.ZERO else keys
	var yaw := rig.camera.yaw
	var dir := Vector3(move.x * cos(yaw) - move.y * sin(yaw), 0.0, -move.x * sin(yaw) - move.y * cos(yaw))
	# Looking up climbs and looking down dives, as far as the chase camera's resting tilt.
	var climb := clampf((FLY_PITCH_REST - rig.camera.pitch) * 2.5, -1.0, 1.0) * minf(1.0, move.length())
	if Input.is_action_pressed(&"player_jump"):
		climb += 1.0
	if Input.is_action_pressed(&"player_crouch"):
		climb -= 1.0
	var speed := FLY_SPEED * (FLY_RUN if Input.is_action_pressed(&"player_run") else 1.0)
	_fly_pos += (dir + Vector3.UP * clampf(climb, -1.0, 1.0)) * speed * dt
	body.global_position = _fly_pos
	body.velocity = Vector3.ZERO


# --- Each step -----------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	var c := _combat()
	if c != null:
		if godmode:
			c.invulnerable = true
		if endless_ammo:
			CheatEffects.refill_ammo(c.arsenal)
	if no_police:
		var p := _police()
		if p != null and p.wanted.stars > 0:
			p.clear()
	if godmode or unbreakable:
		var driven := _driven()
		if driven != null and driven.body.health < VehicleHealth.MAX:
			driven.repair()
	if flying and main.rig != null:
		if _driven() != null:
			_set_flying(false)
		else:
			_fly_step(dt)
	_step_boost(dt)
	_step_player_powers(dt)


## LOWGRAV and KAAPI on the player's body; KAAPI wears off with a toast.
func _step_player_powers(dt: float) -> void:
	if main.rig == null or main.rig.body == null:
		return
	var body := main.rig.body
	body.gravity_scale = LOW_GRAVITY if low_gravity else 1.0
	if kaapi_left > 0.0:
		kaapi_left = maxf(0.0, kaapi_left - dt)
		if kaapi_left == 0.0:
			var e := runner.table.entry("kaapi")
			show_toast(Tr.t("phone.cheat_off", [e.display_name() if e != null else "KAAPI"]), "")
	body.power_scale = kaapi_scale if kaapi_left > 0.0 else 1.0


## FASTCAR keeps the vehicle in hand stronger; NITRO adds a burst for a few seconds.
func _step_boost(dt: float) -> void:
	var v := _driven()
	if nitro_left > 0.0:
		nitro_left = maxf(0.0, nitro_left - dt)
		if nitro_left == 0.0 and v != null:
			if fast_car:
				CheatEffects.boost(v, CheatEffects.FAST_FORCE, CheatEffects.FAST_SPEED)
			else:
				CheatEffects.restore_spec(v)
		return
	if fast_car and v != null and not CheatEffects.is_boosted(v):
		_track(v)
		CheatEffects.boost(v, CheatEffects.FAST_FORCE, CheatEffects.FAST_SPEED)


func _track(v: Vehicle) -> void:
	if not _boosted.has(v):
		_boosted.append(v)


func _unboost_all() -> void:
	for v in _boosted:
		if is_instance_valid(v):
			CheatEffects.restore_spec(v)
	_boosted.clear()
