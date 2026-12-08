class_name PoliceAirWiring
extends Node3D
## The police helicopter in play (decision G-1500): `PoliceAir`'s rules drawn and heard.
## - The model is `HeliModel` in police blue, drawn from LOD 1 (2.2k triangles; LOD 2 beyond 250 m)
##   on every preset: it is always tens of metres off, so LOD 0 would never show anyway.
## - The searchlight is a faint soft beam and a soft spot on the ground, each one unshaded additive
##   mesh (`searchlight_beam.gdshader`, `searchlight_spot.gdshader`: no light source, no shadow pass,
##   cheap on the Mobile renderer). Stronger at night; the spot fills red while the marksman aims
##   (the fair warning, with the HUD's line). A real `SpotLight3D` joins only on High, at night.
## - The rotor loop (`heli.rotor`, a CC0 recording, `assets/audio/manifest.json`) plays from the
##   helicopter in 3D on the Vehicles bus; silent with the sound off or the tree paused.
## - Rounds: `GunFx` tracers and flashes, `HitPuffs` where a miss strikes; a hit hurts the player
##   through `hurt_player` (the combat wiring turns it into the usual hurt, knock-out and HUD flash).
## Children are never targets: the rules aim at the player only and a miss hurts nobody.
## `clear()` (via `PoliceWiring.stood_down`) takes it away at once: title, pause to title,
## knock-out, arrest, NEW GAME.

signal warned
signal arrived
signal left

## The real light on High at night (metres, degrees).
const LIGHT_RANGE := 140.0
const LIGHT_ANGLE := 7.0
## Searchlight colours: warm white, and the warning's red.
const LIGHT_COLOUR := Color(1.0, 0.93, 0.78)
const WARN_COLOUR := Color(1.0, 0.16, 0.1)
## The beam's peak alpha by day and by night; the spot's. Additive light adds in linear space, so a
## night sky takes very little of it before the beam reads as a solid wedge.
const CONE_DAY := 0.012
const CONE_NIGHT := 0.045
const SPOT_DAY := 0.12
const SPOT_NIGHT := 0.35
const BEAM_SHADER := preload("res://src/app/combat_wiring/searchlight_beam.gdshader")
const SPOT_SHADER := preload("res://src/app/combat_wiring/searchlight_spot.gdshader")
const SPOT_RADIUS := 7.0
## The cone is invisible nearer the camera than this and full beyond the second, metres.
const CONE_FADE_NEAR := 8.0
const CONE_FADE_FULL := 40.0
## The rotor loop's loudness and reach.
const ROTOR_GAIN_DB := 2.0
const ROTOR_UNIT := 22.0
const ROTOR_MAX := 520.0

var air := PoliceAir.new()
## (from: Vector3, to: Vector3) -> bool in world metres: nothing solid between (the world layer).
var sight: Callable = Callable()
## (damage: float) -> void: a round hit the player.
var hurt_player: Callable = Callable()
## Where a round ends, scene points: (from: Vector3, to: Vector3) -> Vector3 (the first hit, or `to`).
var impact: Callable = Callable()
## Ground height under a world point (world x, z) -> scene y; invalid: the player's feet height.
var ground_y: Callable = Callable()
var fx: GunFx = null
var puffs: HitPuffs = null
## False: no model, light or sound (headless rules tests).
var load_models := true
var model: HeliModel = null
var _cone: MeshInstance3D = null
var _spot: MeshInstance3D = null
var _cone_mat: ShaderMaterial = null
var _spot_mat: ShaderMaterial = null
var _lamp: SpotLight3D = null
var _rotor: AudioStreamPlayer3D = null
var _warn_shown := false
## Events of the last step (tests).
var last_events: Array[Dictionary] = []


static func make() -> PoliceAirWiring:
	var w := PoliceAirWiring.new()
	w.name = "PoliceAir"
	w.process_mode = Node.PROCESS_MODE_PAUSABLE
	return w


## Loading work: the model's scenes (LOD 1 and 2) on worker threads, the light meshes, the sound
## player. "" or the error.
func prepare() -> String:
	if not load_models:
		return ""
	var err := await HeliModel.load_scenes(get_tree(), 1)
	if err != "":
		return err
	model = HeliModel.make(1, HeliModel.POLICE_BLUE)
	if model != null:
		add_child(model)
	_build_light()
	_rotor = AudioStreamPlayer3D.new()
	_rotor.name = "Rotor"
	_rotor.bus = &"Vehicles"
	_rotor.unit_size = ROTOR_UNIT
	_rotor.max_distance = ROTOR_MAX
	_rotor.attenuation_filter_cutoff_hz = 3500.0
	_rotor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	_rotor.volume_db = ROTOR_GAIN_DB
	add_child(_rotor)
	visible = false
	return ""


func _build_light() -> void:
	_cone = _beam_mesh()
	_cone.name = "Cone"
	_cone_mat = (_cone.mesh as CylinderMesh).material as ShaderMaterial
	_cone.top_level = true
	add_child(_cone)
	_spot = _spot_mesh()
	_spot.name = "Spot"
	_spot_mat = (_spot.mesh as PlaneMesh).material as ShaderMaterial
	_spot.top_level = true
	add_child(_spot)


static func _beam_mesh() -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter(&"fade_near", CONE_FADE_NEAR)
	mat.set_shader_parameter(&"fade_full", CONE_FADE_FULL)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.25
	cone.bottom_radius = SPOT_RADIUS * 0.8
	cone.height = 1.0
	cone.radial_segments = 18
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = mat
	return _unshadowed(cone)


static func _spot_mesh() -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SPOT_SHADER
	var quad := PlaneMesh.new()
	quad.size = Vector2(SPOT_RADIUS, SPOT_RADIUS) * 2.0
	quad.material = mat
	return _unshadowed(quad)


static func _unshadowed(mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Tiny copies of the beam and spot for `ShaderWarmup` (the first five-star night must not hitch).
static func warmup_light() -> Array[Node3D]:
	var out: Array[Node3D] = [_beam_mesh(), _spot_mesh()]
	for m in out:
		m.scale = Vector3.ONE * 0.02
	return out


## Gone at once (title, respawn, arrest, NEW GAME).
func clear() -> void:
	air.clear()
	_warn_shown = false
	visible = false
	if _rotor != null and _rotor.playing:
		_rotor.stop()
	if _lamp != null:
		_lamp.visible = false


## The player is in its searchlight and in plain view (the police's sight, `PoliceWiring.extra_sight`).
func sees_player() -> bool:
	return air.active() and air.sees


## One fixed step: `player` the feet in world metres (x, height, z), `hint` where the ground police
## last saw them.
func step(dt: float, stars: int, player: Vector3, speed: float, in_vehicle: bool, hint: Vector2) -> void:
	var was := air.active()
	last_events = air.step(dt, stars, player, speed, in_vehicle, hint, sight)
	for ev in last_events:
		match str(ev["type"]):
			"warn":
				warned.emit()
			"arrived":
				arrived.emit()
			"left":
				left.emit()
			"shot":
				_shot(ev)
	if was and not air.active():
		clear()


func _shot(ev: Dictionary) -> void:
	var from_w: Vector3 = ev["from"]
	var to_w: Vector3 = ev["to"]
	var from := WorldOrigin.to_scene(Vector2(from_w.x, from_w.z), from_w.y)
	var to := WorldOrigin.to_scene(Vector2(to_w.x, to_w.z), to_w.y)
	if not bool(ev["hit"]) and impact.is_valid():
		to = impact.call(from, to + (to - from).normalized() * 2.0)
	if fx != null:
		fx.flash(from, (to - from).normalized(), 0.8)
		fx.tracer(from, to)
	if not bool(ev["hit"]) and puffs != null:
		puffs.spawn(to, (from - to).normalized(), 0.6)
	if load_models:
		Sound.cue("shot")
	if bool(ev["hit"]) and hurt_player.is_valid():
		hurt_player.call(PoliceAir.DAMAGE)


## How dark it is, 0 (day) to 1 (night), from the game clock (dusk and dawn ramps).
static func night_amount(hour: float) -> float:
	if hour >= 19.0 or hour < 5.0:
		return 1.0
	if hour >= 17.5:
		return (hour - 17.5) / 1.5
	if hour < 6.5:
		return 1.0 - (hour - 5.0) / 1.5
	return 0.0


func _process(dt: float) -> void:
	if not load_models:
		return
	var on := air.active()
	visible = on
	if not on:
		if _rotor != null and _rotor.playing:
			_rotor.stop()
		return
	var at := WorldOrigin.to_scene(Vector2(air.position.x, air.position.z), air.position.y)
	global_transform = Transform3D(Basis(Vector3.UP, air.heading) * Basis(Vector3.FORWARD, air.bank) * Basis(Vector3.RIGHT, _nose(air)), at)
	if model != null:
		model.spin(dt)
	_draw_light(at)
	_sound()


## The nose down with speed (a helicopter tilts into its flight), radians.
static func _nose(a: PoliceAir) -> float:
	var flat := Vector2(a.velocity.x, a.velocity.z)
	var fwd := Vector2(-sin(a.heading), -cos(a.heading))
	return -clampf(flat.dot(fwd) / PoliceAir.CRUISE, -1.0, 1.0) * 0.18


func _draw_light(at: Vector3) -> void:
	if _cone == null:
		return
	var night := night_amount(GameLoop.clock.hour if GameLoop.clock != null else 12.0)
	var warn := air.aiming()
	var colour := LIGHT_COLOUR.lerp(WARN_COLOUR, warn)
	var gy := air.light.y
	if ground_y.is_valid():
		gy = float(ground_y.call(air.light.x, air.light.z))
	var spot := WorldOrigin.to_scene(Vector2(air.light.x, air.light.z), gy + 0.12)
	var from := at + Basis(Vector3.UP, air.heading) * Vector3(0.0, -0.3, -1.9)
	var axis := from - spot
	var length := axis.length()
	if length < 1.0:
		_cone.visible = false
		_spot.visible = false
		return
	_cone.visible = true
	_spot.visible = true
	var y := axis / length
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_cone.global_transform = Transform3D(Basis(x, y * length, z), (from + spot) * 0.5)
	_cone_mat.set_shader_parameter(&"colour", colour)
	_cone_mat.set_shader_parameter(&"strength", lerpf(CONE_DAY, CONE_NIGHT, night) * (1.0 + warn))
	_spot.global_transform = Transform3D(Basis.IDENTITY, spot)
	# The warning shows in daylight too: the spot is at least this bright while it aims.
	_spot_mat.set_shader_parameter(&"colour", colour)
	_spot_mat.set_shader_parameter(&"strength", maxf(lerpf(SPOT_DAY, SPOT_NIGHT, night), 0.45 * warn))
	var high := QualitySettings.shared().preset == QualitySettings.HIGH
	if high and night > 0.3:
		if _lamp == null:
			_lamp = SpotLight3D.new()
			_lamp.name = "Lamp"
			_lamp.spot_range = LIGHT_RANGE
			_lamp.spot_angle = LIGHT_ANGLE
			_lamp.light_energy = 6.0
			_lamp.shadow_enabled = false
			_lamp.top_level = true
			add_child(_lamp)
		_lamp.visible = true
		_lamp.light_color = colour
		_lamp.global_transform = Transform3D.IDENTITY.looking_at(spot - from, Vector3.UP if absf(y.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD).translated(from)
	elif _lamp != null:
		_lamp.visible = false


func _sound() -> void:
	if _rotor == null or Sound.library == null:
		return
	if _rotor.stream == null:
		_rotor.stream = Sound.library.stream("heli.rotor")
		if _rotor.stream == null:
			return
	var on := Sound.enabled and not get_tree().paused
	if on and not _rotor.playing:
		_rotor.play()
	elif not on and _rotor.playing:
		_rotor.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and _rotor != null:
		_rotor.stream_paused = true
	elif what == NOTIFICATION_UNPAUSED and _rotor != null:
		_rotor.stream_paused = false
