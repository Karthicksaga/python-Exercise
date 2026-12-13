class_name HeliModel
extends Node3D
## The helicopter's look (decision G-1502): the original light utility helicopter of
## `assets/aircraft/helicopter.json` (Blender by script, `tools/blender/vehicles/aircraft.py`),
## its LOD GLBs one above the other with visibility ranges, the paint, and the rotors turning.
## Frame: metres, +Y up, nose towards -Z, skids on y = 0, origin under the main rotor mast.
##
## Phones use the lower LODs (the owner's rule of 8 Dec 2026): `near_lod` picks the GLB drawn
## nearest (1 on Low, so the 5.6k-triangle model is never drawn on a phone), the next beyond
## `LOD_FAR`. Scenes are loaded on worker threads through `ThreadedLoads` (G-1153) by `load_scenes`
## before a model is made; nothing loads in play.
##
## **The rotors read as turning (owner, 13 Dec 2026: "the wings seem static, I need to see them
## rotate"):** they turn in `_process`, once per drawn frame (not per physics step, so 30 Hz physics
## under 60 FPS never doubles the step), with physics interpolation off on the turning nodes. Each
## frame turns a rotor by its rate times `power`, but never more than `MAX_FRAME_SHARE` of the angle
## between two blades (`frame_step`): a 3-blade rotor that turns half that angle a frame looks still
## or flickers, and more turns it backwards (the wagon-wheel effect; at 26 rad/s a phone's 30 FPS
## was 0.41 of it and the tail 0.64). At speed a translucent blur disc (`rotor_disc.gdshader`, one
## per rotor, turning with the blades, a faint smear behind each) fades in with `power`, as in
## driving games. Nothing is allocated per frame. `break_rotor` throws the main rotor off in a
## crash; `scorch` blackens the wreck; `restore` undoes both.

const DIR := "res://assets/aircraft/"
const FILES: Array[String] = ["helicopter.glb", "helicopter_lod1.glb", "helicopter_lod2.glb"]
## The near GLB is drawn up to this far (the manifest's 40 m for LOD 0); LOD 1 up to `LOD_FAR`.
const LOD_NEAR := 40.0
const LOD_FAR := 250.0
const DRAW_FAR := 2000.0
## Paint colours from the manifest's list (sRGB).
const POLICE_BLUE := Color(0.0999, 0.2209, 0.4366)
const WHITE_RED := Color(0.9063, 0.9063, 0.8962)
const RESCUE_YELLOW := Color(0.8808, 0.7014, 0.0999)
## Rotor speeds at full power (rad/s; the manifest's 400 and 2100 rpm are far too fast for a 30 fps
## frame: they would strobe, so the eye gets a slower, steady turn), and blades per rotor.
const MAIN_SPIN := 26.0
const TAIL_SPIN := 60.0
const MAIN_BLADES := 3
const TAIL_BLADES := 2
## The most a rotor turns in one drawn frame, as a share of the angle between two blades (0.5 looks
## still; under 0.3 reads clearly as forwards at 24-144 FPS).
const MAX_FRAME_SHARE := 0.27
## The blur discs: the main rotor's (the manifest's 10.7 m) and the tail's, centres in the model's
## frame (just above the blades, the tail's just outside its blades).
const MAIN_RADIUS := 5.35
const TAIL_RADIUS := 0.86
const MAIN_DISC_AT := Vector3(0.0, 2.8, 0.0)
const TAIL_DISC_AT := Vector3(-0.3, 2.12, 7.02)
## The blur shows from this power and is full at the second.
const BLUR_FROM := 0.45
const BLUR_FULL := 0.95
const DISC_SHADER := preload("res://src/vehicles/aircraft/rotor_disc.gdshader")
## A burned-out wreck: soot over scorched metal (as `VehicleModel.CHARRED`, not pure black).
const CHARRED := Color(0.11, 0.095, 0.085)
## The thrown rotor: its launch (m/s, up and away from the crash), its spin (rad/s) and how fast
## the spin dies, and the gravity it falls with.
const THROW_UP := 7.0
const THROW_AWAY := 9.0
const THROW_SPIN := 14.0
const THROW_SPIN_DECAY := 0.6
const GRAVITY := 9.81

static var _scenes: Dictionary[String, PackedScene] = {}

var _rotors: Array[Node3D] = []
var _rotor_axes: Array[Vector3] = []
var _rotor_rates: PackedFloat32Array = PackedFloat32Array()
var _rotor_blades: PackedInt32Array = PackedInt32Array()
## 1 for a main-rotor node (thrown off by `break_rotor`), 0 for the tail's.
var _rotor_main: PackedByteArray = PackedByteArray()
## 0..1: the rotors' power (spooling up on the pad, full in flight).
var power: float = 1.0
var paint: Color = WHITE_RED
var _discs: Array[MeshInstance3D] = []
var _disc_mats: Array[ShaderMaterial] = []
var _blur := -1.0
## Turned in total by the main rotor, radians (tests: it advances).
var main_turned := 0.0
## The last frame's turn of the main rotor, radians (tests: no strobing).
var main_step := 0.0
var rotor_broken := false
var charred := false
var _thrown: MeshInstance3D = null
var _throw_from := Vector3.ZERO
var _throw_v := Vector3.ZERO
var _throw_axis := Vector3.UP
var _throw_t := -1.0
var _throw_floor := 0.0
var _throw_spin := 0.0
var _throw_basis := Basis.IDENTITY


## Loads the LOD scenes on worker threads (awaitable during loading); `from_lod` skips the nearer
## ones nobody will draw. "" or the error.
static func load_scenes(tree: SceneTree, from_lod: int = 0) -> String:
	var wanted: Array[String] = []
	for i in range(clampi(from_lod, 0, FILES.size() - 1), FILES.size()):
		var p := DIR + FILES[i]
		if _scenes.has(p):
			continue
		if ThreadedLoads.request(p) != OK:
			return "Could not start loading %s." % p
		wanted.append(p)
	for p in wanted:
		while ThreadedLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var s := ThreadedLoads.take(p) as PackedScene
		if s == null:
			return "Could not load %s." % p
		_scenes[p] = s
	return ""


static func loaded(lod: int) -> bool:
	return _scenes.has(DIR + FILES[clampi(lod, 0, FILES.size() - 1)])


## A model drawn with `near_lod` up close, the coarser ones farther; `paint` on the `paint`
## material. Null when the scenes are not loaded.
static func make(near_lod: int, paint: Color) -> HeliModel:
	var first := clampi(near_lod, 0, FILES.size() - 1)
	if not loaded(first):
		return null
	var m := HeliModel.new()
	m.name = "HeliModel"
	m.paint = paint
	# Its own frames even when the body's physics is off (parked, or a wreck): the rotor spinning
	# down, the thrown rotor landing. Paused with the game.
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	var begin := 0.0
	for i in range(first, FILES.size()):
		var p := DIR + FILES[i]
		if not _scenes.has(p):
			continue
		var end := LOD_NEAR if i == 0 else (LOD_FAR if i == 1 else DRAW_FAR)
		if i == FILES.size() - 1:
			end = DRAW_FAR
		var inst := _scenes[p].instantiate() as Node3D
		inst.name = "Lod%d" % i
		m.add_child(inst)
		m._style(inst, paint, begin, end, i == first)
		m._find_rotors(inst)
		begin = end
	m._add_discs()
	return m


func _style(root: Node, paint: Color, begin: float, end: float, nearest: bool) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.visibility_range_begin = begin
		mi.visibility_range_end = end
		if not nearest:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and mat.resource_name == "paint":
				mi.set_surface_override_material(s, _painted(mat, paint))


static var _paint_cache: Dictionary[String, StandardMaterial3D] = {}


static func _painted(base: StandardMaterial3D, paint: Color) -> StandardMaterial3D:
	var key := "%d:%s" % [base.get_instance_id(), paint.to_html()]
	if not _paint_cache.has(key):
		var m := base.duplicate() as StandardMaterial3D
		m.albedo_color = paint
		_paint_cache[key] = m
	return _paint_cache[key]


func _find_rotors(root: Node) -> void:
	for main: bool in [true, false]:
		var r := root.find_child("rotor_main" if main else "rotor_tail", true, false) as Node3D
		if r != null:
			_add_rotor(r, main)


func _add_rotor(r: Node3D, main: bool) -> void:
	# Turned once per drawn frame: interpolating it between physics steps would blend two frames'
	# angles (and take the short way round past half a turn).
	r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rotors.append(r)
	_rotor_axes.append(Vector3.UP if main else Vector3.RIGHT)
	_rotor_rates.append(MAIN_SPIN if main else TAIL_SPIN)
	_rotor_blades.append(MAIN_BLADES if main else TAIL_BLADES)
	_rotor_main.append(1 if main else 0)


## The blur discs (main and tail), drawn as far as LOD 1 is; they turn with the blades.
func _add_discs() -> void:
	for main: bool in [true, false]:
		var mat := disc_material(MAIN_BLADES if main else TAIL_BLADES)
		var quad := PlaneMesh.new()
		var r := MAIN_RADIUS if main else TAIL_RADIUS
		quad.size = Vector2(r, r) * 2.0
		if not main:
			quad.orientation = PlaneMesh.FACE_X
		quad.material = mat
		var mi := MeshInstance3D.new()
		mi.name = "RotorDisc" if main else "TailDisc"
		mi.mesh = quad
		mi.position = MAIN_DISC_AT if main else TAIL_DISC_AT
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = LOD_FAR
		mi.visible = false
		add_child(mi)
		_discs.append(mi)
		_disc_mats.append(mat)
		_add_rotor(mi, main)


## The disc's material (one per model and rotor: its blur follows that model's power).
static func disc_material(blades: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = DISC_SHADER
	mat.set_shader_parameter(&"blades", float(blades))
	mat.set_shader_parameter(&"tip_from", 0.9 if blades == MAIN_BLADES else 0.82)
	return mat


## A tiny disc for `ShaderWarmup` (the first take-off must not hitch on the shader compile).
static func warmup_disc() -> MeshInstance3D:
	var mat := disc_material(MAIN_BLADES)
	mat.set_shader_parameter(&"blur", 1.0)
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.05, 0.05)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Rotor nodes this model turns, blur discs included (tests).
func rotor_count() -> int:
	return _rotors.size()


## How far a rotor of `blades` blades turning `rate` rad/s at `power` turns in a frame of `dt`
## seconds: never more than `MAX_FRAME_SHARE` of the angle between two blades (no strobing).
static func frame_step(rate: float, power_: float, dt: float, blades: int) -> float:
	return minf(rate * clampf(power_, 0.0, 1.0) * maxf(dt, 0.0), MAX_FRAME_SHARE * TAU / maxi(blades, 1))


## The blur's strength at `power_` (0 below `BLUR_FROM`, 1 from `BLUR_FULL`).
static func blur_for(power_: float) -> float:
	return smoothstep(BLUR_FROM, BLUR_FULL, power_)


func _process(dt: float) -> void:
	spin(dt)
	if _throw_t >= 0.0:
		_fly_thrown(dt)


## Turns the rotors by `power` (0..1) for one drawn frame of `dt` seconds (`_process` calls it);
## only the visible LOD's matter, all are cheap.
func spin(dt: float) -> void:
	var blur := 0.0 if rotor_broken else blur_for(power)
	if absf(blur - _blur) > 0.01 or (blur == 0.0) != (_blur == 0.0):
		_blur = blur
		for i in _discs.size():
			_disc_mats[i].set_shader_parameter(&"blur", blur)
			_discs[i].visible = blur > 0.0 and not (rotor_broken and i == 0)
	main_step = 0.0
	if power <= 0.001:
		return
	for i in _rotors.size():
		if rotor_broken and _rotor_main[i] == 1:
			continue
		var step := frame_step(_rotor_rates[i], power, dt, _rotor_blades[i])
		_rotors[i].rotate_object_local(_rotor_axes[i], step)
		if _rotor_main[i] == 1:
			main_step = step
	if main_step > 0.0:
		main_turned += main_step


## The crash: the main rotor comes off (every LOD's and its blur) and is thrown up and `away`
## (scene, flat), tumbling down to `floor_y` (scene) where it lies. The tail rotor stops with power.
func break_rotor(away: Vector3, floor_y: float) -> void:
	if rotor_broken:
		return
	rotor_broken = true
	power = 0.0
	var source: MeshInstance3D = null
	for i in _rotors.size():
		if _rotor_main[i] == 1:
			if source == null and _rotors[i] is MeshInstance3D and _rotors[i] != _discs[0] and _rotors[i].is_visible_in_tree():
				source = _rotors[i] as MeshInstance3D
			_rotors[i].visible = false
	_discs[0].visible = false
	if source == null or not is_inside_tree():
		return
	_thrown = MeshInstance3D.new()
	_thrown.name = "ThrownRotor"
	_thrown.mesh = source.mesh
	for s in source.get_surface_override_material_count():
		_thrown.set_surface_override_material(s, source.get_surface_override_material(s))
	_thrown.top_level = true
	_thrown.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_thrown)
	_thrown.global_transform = source.global_transform
	_throw_from = source.global_position
	_throw_basis = source.global_basis.orthonormalized()
	var flat := Vector3(away.x, 0.0, away.z)
	flat = flat.normalized() if flat.length() > 0.01 else global_basis.x
	_throw_v = flat * THROW_AWAY + Vector3.UP * THROW_UP
	_throw_axis = Vector3.UP.lerp(flat.cross(Vector3.UP), 0.35).normalized()
	_throw_spin = 0.0
	_throw_floor = floor_y
	_throw_t = 0.0


## The thrown rotor's flight (closed form under gravity), then lying where it landed.
func _fly_thrown(dt: float) -> void:
	if _thrown == null:
		_throw_t = -1.0
		return
	_throw_t += dt
	var t := _throw_t
	var at := _throw_from + _throw_v * t + Vector3.DOWN * 0.5 * GRAVITY * t * t
	var rate := THROW_SPIN * exp(-THROW_SPIN_DECAY * t)
	_throw_spin += rate * dt
	var landed := at.y <= _throw_floor + 0.15 and _throw_v.y - GRAVITY * t < 0.0
	if landed:
		at.y = _throw_floor + 0.15
		# Lies flat-ish where it fell, a little tipped.
		_thrown.global_transform = Transform3D(Basis(Vector3.UP, _throw_spin) * Basis(Vector3.RIGHT, 0.12), at)
		_throw_t = -1.0
		return
	_thrown.global_transform = Transform3D(Basis(_throw_axis, _throw_spin) * _throw_basis, at)


## Where the thrown rotor is (scene; tests), or INF without one.
func thrown_at() -> Vector3:
	return _thrown.global_position if _thrown != null else Vector3.INF


## The thrown rotor is on the ground (or there is none).
func thrown_landed() -> bool:
	return _thrown == null or _throw_t < 0.0


static var _charred_mat: StandardMaterial3D = null


## A burned-out wreck: every part soot-dark (one shared material; `restore` takes it off).
func scorch() -> void:
	if charred:
		return
	charred = true
	if _charred_mat == null:
		_charred_mat = StandardMaterial3D.new()
		_charred_mat.albedo_color = CHARRED
		_charred_mat.roughness = 0.95
		_charred_mat.metallic = 0.15
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi in _discs:
			continue
		mi.material_override = _charred_mat


## Back as new (parked again on its pad): paint, rotor on, nothing thrown.
func restore() -> void:
	if charred:
		charred = false
		for n in find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = null
	if rotor_broken:
		rotor_broken = false
		for i in _rotors.size():
			if _rotor_main[i] == 1 and not (_rotors[i] in _discs):
				_rotors[i].visible = true
		if _thrown != null:
			_thrown.queue_free()
			_thrown = null
		_throw_t = -1.0
	_blur = -1.0
