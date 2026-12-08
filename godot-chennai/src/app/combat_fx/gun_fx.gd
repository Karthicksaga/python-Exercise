class_name GunFx
extends Node3D
## Gunfire's visuals (decision G-1031): tracers from the muzzle to where each pellet ends, and the
## muzzle flash (a camera-facing star and a short streak along the barrel). Before this the
## player's tracer started 0.7 m in front of the body at a fixed 1.36 m above sea level, whatever
## the gun, the ground or the hand did ("the bullets come from I don't know where").
##
## Everything is ONE `MultiMesh` of quads with one unshaded shader that stretches a quad between
## two points facing the camera (a tracer) or faces it whole (a flash): one draw call while any
## shot shows, none when nothing does (the node hides and stops processing). Nothing is allocated
## after `_ready`: `tracer` and `flash` write into slots the multimesh already owns, the oldest
## reused when all are busy.
##
## A tracer's head races from the muzzle to the end in the first third of its life and its tail
## follows, so it reads as a bullet's streak, not a laser line.

const TRACERS := 16
const FLASHES := 4
## Seconds a tracer and a flash last.
const TRACER_LIFE := 0.1
const FLASH_LIFE := 0.06
## Widths, metres: a tracer, and the flash streak along the barrel.
const TRACER_WIDTH := 0.03
const STREAK_WIDTH := 0.1
const KIND_TRACER := 0.0
const KIND_FLASH := 1.0

const SHADER_CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
varying vec4 data;
void vertex() {
	data = INSTANCE_CUSTOM;
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 world;
	if (data.x < 0.5) {
		vec3 seg = MODEL_MATRIX[2].xyz;
		vec3 p = a + seg * (VERTEX.y + 0.5);
		vec3 side = cross(seg, CAMERA_POSITION_WORLD - p);
		side = length(side) > 1e-5 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
		world = p + side * VERTEX.x * data.z;
	} else {
		world = a + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * data.z;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a;
	vec3 c;
	if (data.x < 0.5) {
		float core = 1.0 - abs(q.x);
		a = core * core * data.w;
		c = mix(vec3(1.0, 0.62, 0.22), vec3(1.0, 0.96, 0.82), core);
	} else {
		float r = length(q);
		float star = exp(-r * r * 9.0) + 0.85 / (1.0 + 70.0 * abs(q.x * q.y)) * (1.0 - smoothstep(0.3, 1.0, r));
		a = clamp(star, 0.0, 1.0) * data.w;
		c = mix(vec3(1.0, 0.55, 0.15), vec3(1.0, 0.97, 0.85), clamp(star, 0.0, 1.0));
	}
	ALBEDO = c;
	ALPHA = a;
}
"""

## False: the owner calls `advance(dt)` (tests); true: the node does it itself.
var auto_advance: bool = true
var view: MultiMeshInstance3D = null
var multi: MultiMesh = null
## The last tracer asked for (tests): [from, to], scene space.
var last_tracer: PackedVector3Array = PackedVector3Array()
## The last flash (tests): its place, scene space.
var last_flash: Vector3 = Vector3.INF

# Per slot: age (INF idle), life, start, end (tracers; flashes use start), width.
var _age: PackedFloat32Array = PackedFloat32Array()
var _life: PackedFloat32Array = PackedFloat32Array()
var _from: PackedVector3Array = PackedVector3Array()
var _to: PackedVector3Array = PackedVector3Array()
var _width: PackedFloat32Array = PackedFloat32Array()
var _next_tracer := 0
var _next_flash := 0
var _live := 0
static var _shader: Shader = null
static var _material: ShaderMaterial = null


func _init() -> void:
	name = "GunFx"
	top_level = true
	set_process(false)


func _ready() -> void:
	if multi == null:
		_build()
	set_process(false)


## The one material (shared; the loading warm-up draws it once so the first shot does not hitch).
static func material() -> ShaderMaterial:
	if _material == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
		_material = ShaderMaterial.new()
		_material.shader = _shader
		_material.render_priority = 3
	return _material


func _build() -> void:
	var n := TRACERS + FLASHES
	_age.resize(n)
	_age.fill(INF)
	_life.resize(n)
	_from.resize(n)
	_to.resize(n)
	_width.resize(n)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material()
	multi = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = n
	for i in n:
		_hide(i)
	view = MultiMeshInstance3D.new()
	view.name = "Shots"
	view.multimesh = multi
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Written in `_process`; physics interpolation (on project-wide) would warn on each write.
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.custom_aabb = AABB(Vector3(-4000, -4000, -4000), Vector3(8000, 8000, 8000))
	view.visible = false
	add_child(view)


## A bullet's streak from `from` (the muzzle) to `to` (where it ends), scene space.
func tracer(from: Vector3, to: Vector3) -> void:
	last_tracer = PackedVector3Array([from, to])
	if from.distance_to(to) < 0.3:
		return
	_start(_take_tracer(), TRACER_LIFE, from, to, TRACER_WIDTH)


## The muzzle flash at `at` with the barrel along `dir` (scene); `size` 1 a pistol, more for a
## shotgun.
func flash(at: Vector3, dir: Vector3, size: float = 1.0) -> void:
	last_flash = at
	var i := TRACERS + _next_flash
	_next_flash = (_next_flash + 1) % FLASHES
	_start(i, FLASH_LIFE, at, at, 0.32 * size)
	if dir.length_squared() > 1e-6:
		_start(_take_tracer(), FLASH_LIFE * 0.8, at, at + dir.normalized() * 0.28 * size, STREAK_WIDTH * size)


func _take_tracer() -> int:
	var i := _next_tracer
	_next_tracer = (_next_tracer + 1) % TRACERS
	return i


func _start(i: int, life: float, a: Vector3, b: Vector3, width: float) -> void:
	if multi == null:
		_build()
	_age[i] = 0.0
	_life[i] = life
	_from[i] = a
	_to[i] = b
	_width[i] = width
	view.visible = true
	_place(i)
	_live = _count()
	if auto_advance and is_inside_tree():
		set_process(true)


## Shots showing now: [tracers (with flash streaks), flashes].
func showing() -> Vector2i:
	var t := 0
	var f := 0
	for i in _age.size():
		if _age[i] < _life[i]:
			if i < TRACERS:
				t += 1
			else:
				f += 1
	return Vector2i(t, f)


func _count() -> int:
	var n := 0
	for i in _age.size():
		if _age[i] < _life[i]:
			n += 1
	return n


func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


func advance(dt: float) -> void:
	if _live == 0:
		return
	for i in _age.size():
		if _age[i] >= _life[i]:
			continue
		_age[i] += dt
		if _age[i] >= _life[i]:
			_age[i] = INF
			_hide(i)
		else:
			_place(i)
	_live = _count()
	if _live == 0:
		view.visible = false
		set_process(false)


func _hide(i: int) -> void:
	multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multi.set_instance_custom_data(i, Color(KIND_TRACER if i < TRACERS else KIND_FLASH, 0.0, 0.0, 0.0))


func _place(i: int) -> void:
	var t := clampf(_age[i] / maxf(1e-4, _life[i]), 0.0, 1.0)
	if i >= TRACERS:
		var grow := 0.75 + 0.5 * t
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, _from[i]))
		multi.set_instance_custom_data(i, Color(KIND_FLASH, t, _width[i] * grow, 1.0 - t * t))
		return
	# The head reaches the end at a third of the life; the tail leaves the muzzle at a third and
	# arrives at the end.
	var head := minf(1.0, t * 3.0)
	var tail := clampf(t * 1.5 - 0.5, 0.0, 1.0)
	var a := _from[i].lerp(_to[i], tail)
	var b := _from[i].lerp(_to[i], head)
	var seg := b - a
	if seg.length_squared() < 1e-8:
		seg = (_to[i] - _from[i]) * 1e-3
	var x := seg.cross(Vector3.UP)
	if x.length_squared() < 1e-8:
		x = seg.cross(Vector3.RIGHT)
	var basis := Basis(x.normalized(), x.cross(seg).normalized(), seg)
	multi.set_instance_transform(i, Transform3D(basis, a))
	multi.set_instance_custom_data(i, Color(KIND_TRACER, t, _width[i], 1.0 - t * 0.6))
