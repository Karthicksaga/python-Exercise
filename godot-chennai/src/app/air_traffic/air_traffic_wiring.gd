class_name AirTrafficWiring
extends Node3D
## AI air traffic and the tower at Chennai Airport (decisions G-2301…G-2305), the scene side of
## Part C: one `Tower` and one `AiTraffic` run while the player (the focus: the rig or the camera)
## is within `WAKE_RADIUS` of the airfield, and are dropped, with every aeroplane, beyond
## `SLEEP_RADIUS`.
## - **Traffic**: `AiTraffic` commands spawn and remove `AiAircraft` (a model, its own flight model
##   and autopilot) that follow the tower's clearances: from the gate by taxiway to the holding point,
##   line up, take off, climb away; arrivals fly the approach, land, vacate, taxi to a gate, wait and
##   go out again.
## - **Tower**: fed every physics step with the AI aircraft and, through `player_aircraft`, the
##   player's plane (or whoever is on the runway). The radio lines come out as `radio(text, from)`,
##   in `take_radio()` for the HUD, and as sound (`radio.atc.crackle`, then `radio.atc.voice`) when
##   the speaker is within `RADIO_RANGE` and the sound is on. `request(kind)` is the player's call.
## - **Wind**: the `Weather` autoload's if it has one (`wind_from()` returning [degrees, m/s]),
##   else a fixed light wind from 70 degrees.
## Phone budget: the near model is LOD 1 on Low and Medium (0 on High), no shadows below High,
## drawn only within the preset's draw distance, 30 Hz steps for far aeroplanes, at most 3 aircraft
## on Low (`AiTraffic.cap_for`). Nothing exists while asleep.

## The radio line the HUD and the log show: `from` is "tower" or a callsign.
signal radio(text: String, from: String)
signal woke
signal slept

const AIRPORT_ID := "MAA"
const WAKE_RADIUS := 7000.0
## Asleep again beyond this (a little more than waking, so the edge does not flicker).
const SLEEP_RADIUS := 7400.0
## Seconds of game time between looks at the player's distance.
const POLL := 0.5
## Fixed light wind: from this direction (degrees), m/s.
const WIND_FROM := 70.0
const WIND_SPEED := 4.0
## Aeroplanes farther than this from the player step at 30 Hz (m).
const FAR_DISTANCE := 1500.0
## Draw distance by quality preset (Low, Medium, High), m; beyond it the aeroplane is hidden.
const DRAW: Array[float] = [2500.0, 3500.0, 6000.0]
## A radio line is heard (sound, HUD) when its speaker is this near, m.
const RADIO_RANGE := 5000.0
const PLAYER_ID := &"player"
const SEED := 2301
## Gates the player-flyable aircraft stand on: the tower and the traffic never use them (G-2303).
const RESERVED_GATES: Array[String] = ["Bay 95", "Bay 97", "Bay 98"]
const PAINTS: Array[Color] = [
	Color(0.90, 0.90, 0.88), Color(0.86, 0.80, 0.30), Color(0.78, 0.22, 0.20),
	Color(0.25, 0.45, 0.72), Color(0.30, 0.60, 0.42),
]

var world: CityWorld
## () -> Vector3: the player's scene position (the rig or the camera); default the world's focus.
var focus: Callable = Callable()
## () -> Dictionary: the player's plane {pos: Vector3 (scene), heading_deg, speed, on_ground, callsign},
## or {} when the player is not in a plane (it may also be on the runway on foot or in a car).
var player_aircraft: Callable = Callable()
## False: no models (tests without the GLBs).
var load_models := true
## False: no physics step of its own (tests call `step`).
var auto_step := true
## Play (true) or a menu.
var active := true
var data: AirportData
var airport: Dictionary = {}
var surface: AirportSurface
var tower: Tower = null
var traffic: AiTraffic = null
var player_session: PlayerAtcSession = null
var planes: Dictionary[StringName, AiAircraft] = {}
var awake := false
var sound: SoundSystem = null
## The sound ids played for radio lines, newest last (tests).
var radio_played: Array[String] = []
## Lines heard and not yet taken by the HUD.
var _heard: Array[Dictionary] = []
var _player: AtcAircraft = null
var _poll_left := 0.0
var _focus_world := Vector2.INF
var _focus_scene := Vector3.INF
var _models_ready := false
var _loading := false
var _wakes := 0
var _radio_player: AudioStreamPlayer = null
var _voice_next: AudioStream = null
var _preset := QualitySettings.LOW
## Main-thread cost of the last step, µs (the most).
var usec := 0
var usec_max := 0


static func make(w: CityWorld, p_focus: Callable = Callable()) -> AirTrafficWiring:
	var a := AirTrafficWiring.new()
	a.name = "AirTraffic"
	a.world = w
	a.focus = p_focus
	a.process_mode = Node.PROCESS_MODE_PAUSABLE
	return a


## Adds the air traffic to the game (`Main`): one call from the composition root. "" or the error.
static func add(main: Main) -> String:
	if main.world == null:
		return ""
	var rig := main.rig
	var f := func() -> Vector3:
		if main.world.focus_node != null and main.world.focus_node.is_inside_tree():
			return main.world.focus_node.global_position
		if rig != null and rig.body != null:
			return rig.body.global_position
		return Vector3.INF
	var a := AirTrafficWiring.make(main.world, f)
	main.world.add_child(a)
	a.active = main.state == &"play"
	main.state_changed.connect(func(s: StringName) -> void:
		a.active = s == &"play")
	_connect_player(main, a)
	return ""


## The player's plane is the tower's "player" aircraft; the RADIO button on the plane controls
## sends the tower's suggested request (taxi, take off, land, ...) and the lines come as toasts
## while the player is flying.
static func _connect_player(main: Main, a: AirTrafficWiring) -> void:
	var pw: PlaneWiring = null
	for n in main.world.get_children():
		if n is PlaneWiring:
			pw = n as PlaneWiring
	if pw == null or pw.controls == null:
		return
	a.player_aircraft = pw.aircraft_record
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	a.radio.connect(func(text: String, from: String) -> void:
		if pw.flying() and layer != null and layer.hud != null:
			layer.hud.toast(from.capitalize(), text, 4.5))
	pw.controls.radio_pressed.connect(func() -> void:
		var o := a.options()
		if o.size() > 0:
			a.request(o[0]["request"] as StringName))
	var t := Timer.new()
	t.wait_time = 0.5
	t.timeout.connect(func() -> void:
		var o := a.options() if pw.flying() else ([] as Array[Dictionary])
		pw.controls.set_radio(str(o[0]["label"]) if o.size() > 0 else ""))
	a.add_child(t)
	t.start()


func _ready() -> void:
	if data == null:
		data = AirportRegistry.data()
	airport = data.airport(AIRPORT_ID)
	if sound == null:
		sound = get_node_or_null(^"/root/Sound") as SoundSystem
	_preset = QualitySettings.shared().preset
	set_physics_process(auto_step)


func _exit_tree() -> void:
	_drop()


func _physics_process(dt: float) -> void:
	step(dt)


## One step of game time: look at the player's distance, and while awake run the tower, the
## traffic and every aeroplane.
func step(dt: float) -> void:
	if not active or airport.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	_read_focus()
	_poll_left -= dt
	if _poll_left <= 0.0:
		_poll_left = POLL
		_look()
	if awake and _models_ready:
		_run(dt)
	usec = Time.get_ticks_usec() - t0
	usec_max = maxi(usec_max, usec)


func _read_focus() -> void:
	_focus_scene = Vector3.INF
	if focus.is_valid():
		_focus_scene = focus.call() as Vector3
	elif world != null and world.focus_node != null and world.focus_node.is_inside_tree():
		_focus_scene = world.focus_node.global_position
	_focus_world = Vector2.INF if _focus_scene == Vector3.INF else WorldOrigin.to_world(_focus_scene)


## The player's distance to the airfield (m), INF when there is no focus.
func distance() -> float:
	return INF if _focus_world == Vector2.INF else AirportData.distance_to(airport, _focus_world)


func _look() -> void:
	var d := distance()
	if not awake and d <= WAKE_RADIUS:
		_wake()
	elif awake and d > SLEEP_RADIUS:
		_sleep()


# --- waking and sleeping ---


func _wake() -> void:
	if awake:
		return
	awake = true
	_wakes += 1
	_preset = QualitySettings.shared().preset
	surface = AirportSurface.for_airport(airport)
	var field := airport.duplicate()
	var gates: Array[Dictionary] = []
	for g: Dictionary in airport["gates"]:
		if not RESERVED_GATES.has(str(g.get("ref", ""))):
			gates.append(g)
	field["gates"] = gates
	tower = Tower.new(field)
	var d := data
	tower.set_router(func(a: Vector2, b: Vector2) -> Array[Vector2]: return d.route(a, b, AIRPORT_ID))
	var w := _wind()
	tower.set_wind(w.x, w.y)
	var mobile := OS.has_feature("android") or OS.has_feature("mobile")
	var cap := AiTraffic.cap_for(&"high" if _preset >= QualitySettings.HIGH else (&"medium" if _preset == QualitySettings.MEDIUM else &"low"), mobile)
	traffic = AiTraffic.new(field, SEED + _wakes, cap)
	player_session = PlayerAtcSession.new(tower, PLAYER_ID, "VT-PLY")
	_player = null
	if load_models:
		_load_models()
	else:
		_models_ready = true
	woke.emit()


func _sleep() -> void:
	if not awake:
		return
	_drop()
	slept.emit()


func _drop() -> void:
	awake = false
	for id in planes:
		planes[id].queue_free()
	planes.clear()
	tower = null
	traffic = null
	player_session = null
	surface = null
	_player = null
	_heard.clear()
	_voice_next = null


func _load_models() -> void:
	if _models_ready or _loading:
		return
	_loading = true
	var near := _near_lod()
	for t: StringName in [&"light", &"airliner"]:
		var err := await PlaneModel.load_scenes(get_tree(), t, near)
		if err != "":
			push_warning("[air traffic] %s" % err)
			_loading = false
			return
	_models_ready = true
	_loading = false


func _near_lod() -> int:
	return 0 if _preset >= QualitySettings.HIGH else 1


## The wind the tower uses: [from degrees, m/s].
func _wind() -> Vector2:
	var weather := get_node_or_null(^"/root/Weather")
	if weather != null and weather.has_method(&"wind_from"):
		var v: Variant = weather.call(&"wind_from")
		if v is Array and (v as Array).size() >= 2:
			return Vector2(float((v as Array)[0]), float((v as Array)[1]))
	return Vector2(WIND_FROM, WIND_SPEED)


# --- the step ---


func _run(dt: float) -> void:
	var list: Array[AtcAircraft] = []
	for id in planes:
		list.append(planes[id].record)
	_player = _read_player()
	if _player != null:
		list.append(_player)
	tower.update(dt, list)
	for cmd in traffic.update(dt, tower):
		_execute(cmd)
	var draw := DRAW[clampi(_preset, 0, DRAW.size() - 1)]
	for id in planes:
		var p := planes[id]
		var dist := INF
		if _focus_scene != Vector3.INF:
			dist = p.position.distance_to(_focus_scene)
		p.far = dist > FAR_DISTANCE
		p.visible = dist <= draw
		p.advance(dt, tower)
		p.animate(dt)
	for m in tower.take_messages():
		_hear(m)


func _read_player() -> AtcAircraft:
	if not player_aircraft.is_valid():
		return null
	var d := player_aircraft.call() as Dictionary
	if d == null or d.is_empty():
		return null
	var scene := d["pos"] as Vector3
	var w := WorldOrigin.to_world(scene)
	if _player == null:
		_player = AtcAircraft.make(PLAYER_ID, str(d.get("callsign", "VT-PLY")), &"player", Vector3.ZERO)
	_player.type = d.get("type", &"light") as StringName
	_player.pos = Vector3(w.x, scene.y, w.y)
	_player.heading_deg = float(d.get("heading_deg", 0.0))
	_player.speed = float(d.get("speed", 0.0))
	_player.on_ground = bool(d.get("on_ground", true))
	_player.callsign = str(d.get("callsign", _player.callsign))
	if player_session != null:
		player_session.callsign = _player.callsign
	return _player


func _execute(cmd: Dictionary) -> void:
	var id := cmd["id"] as StringName
	if cmd["op"] == &"despawn":
		if planes.has(id):
			planes[id].queue_free()
			planes.erase(id)
		return
	var type := cmd["type"] as StringName
	var model: PlaneModel = null
	if load_models:
		model = PlaneModel.make(type, _near_lod(), PAINTS[(id.hash() & 0x7fffffff) % PAINTS.size()])
		if model != null and _preset < QualitySettings.HIGH:
			_no_shadows(model)
	var ac := AiAircraft.create(id, type, str(cmd["callsign"]), model, surface)
	ac.data = data
	add_child(ac)
	planes[id] = ac
	var route := cmd["route"] as Array
	var start := route[0] as Vector3
	if cmd["phase"] == &"inbound":
		var ident := tower.active_runway
		ac.fly_in(start, float(cmd["heading_deg"]), data.runway(ident, AIRPORT_ID), ident)
	else:
		ac.park_at(Vector2(start.x, start.z), float(cmd["heading_deg"]))
	ac.visible = false


static func _no_shadows(n: Node) -> void:
	var gi := n as GeometryInstance3D
	if gi != null:
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadows(c)


# --- radio ---


## Where a line was said from, world (x, z): the aircraft it is to or from (INF when unknown).
func _speaker_at(m: Dictionary) -> Vector2:
	var to := m.get("to", &"") as StringName
	if to == PLAYER_ID:
		return _focus_world
	if planes.has(to):
		var w := planes[to].wpos
		return Vector2(w.x, w.z)
	return Vector2.INF


func _hear(m: Dictionary) -> void:
	var at := _speaker_at(m)
	var near := at == Vector2.INF or _focus_world == Vector2.INF or at.distance_to(_focus_world) <= RADIO_RANGE
	if not near:
		return
	_heard.append(m)
	radio.emit(str(m.get("text", "")), str(m.get("from", "")))
	_play_radio()


## The lines for the HUD since the last call: `{from, to, key, args, text, kind}`.
func take_radio() -> Array[Dictionary]:
	var out := _heard
	_heard = []
	return out


## The player's request to the tower (`&"taxi"`, `&"takeoff"`, `&"landing"`, ...): says it, and the
## tower answers (through `radio` and `take_radio`). `{said, reply, next, clearance}`, {} when the
## tower is asleep or the player is not in a plane.
func request(kind: StringName) -> Dictionary:
	if player_session == null or _player == null:
		return {}
	return player_session.choose(kind, _player)


## The requests worth offering the player now (`PlayerAtcSession.options`).
func options() -> Array[Dictionary]:
	if player_session == null or _player == null:
		return []
	return player_session.options(_player)


func _play_radio() -> void:
	if sound == null or not sound.enabled or sound.library == null:
		return
	if _radio_player == null:
		_radio_player = AudioStreamPlayer.new()
		_radio_player.name = "Radio"
		_radio_player.bus = &"Vehicles"
		_radio_player.volume_db = -6.0
		_radio_player.finished.connect(_on_radio_finished)
		add_child(_radio_player)
	if _radio_player.playing or _voice_next != null:
		return
	var crackle := sound.library.stream("radio.atc.crackle")
	var voice := sound.library.stream("radio.atc.voice")
	if crackle == null:
		return
	_voice_next = voice
	_radio_player.stream = crackle
	_radio_player.play()
	_note("radio.atc.crackle")


func _on_radio_finished() -> void:
	if _voice_next == null:
		return
	var v := _voice_next
	_voice_next = null
	_radio_player.stream = v
	_radio_player.play()
	_note("radio.atc.voice")


func _note(id: String) -> void:
	radio_played.append(id)
	if radio_played.size() > 40:
		radio_played.remove_at(0)
