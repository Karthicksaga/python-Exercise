class_name VehicleLights
extends Node3D
## Headlights, tail lamps and brake lamps at night and in heavy rain (decision G-1801), cheap on a
## phone: every lit vehicle is one instance of one additive MultiMesh (`vehicle_beams.gdshader`:
## head lamp glows, a pool of light on the road ahead, tail glows), so the whole street is one draw
## call and no light. Only the player's own vehicle also gets one real SpotLight3D (no shadow),
## which lights people and vehicles ahead; the city's merged chunk meshes are left out (G-259), so
## the road ahead is lit by the pool. Lit: the driven vehicle, and traffic near the camera.
## Parked, toppled and wrecked vehicles are dark.

## The group traffic views join (`TrafficVehicleView.make`).
const TRAFFIC_GROUP := &"traffic_views"
## Lamps on from this night level (`Lighting.Look.night`) or from this much rain.
const NIGHT_FROM := 0.35
const RAIN_FROM := 0.45
## How strong the lamps are drawn in heavy rain by day.
const RAIN_LEVEL := 0.6
## Traffic further than this (metres) from the camera is not drawn; its road pool nearer still
## (the pool is the only large see-through surface).
const TRAFFIC_REACH := 90.0
const POOL_REACH := 45.0
const MOST := 40
## The road pool's length and far width in metres, by kind: the player's and the traffic's.
const BEAM_PLAYER := Vector2(18.0, 7.5)
const BEAM_PLAYER_BIKE := Vector2(16.0, 5.5)
const BEAM_TRAFFIC := Vector2(10.0, 5.0)
## Traffic slowing faster than this (m/s²) shows its brake lamps, this long at least (seconds).
const BRAKING := 0.8
const BRAKE_HOLD := 0.4
## The player's real headlight.
const SPOT_ENERGY := 2.2
const SPOT_RANGE := 20.0
const SPOT_ANGLE := 34.0
## Floats per instance in the MultiMesh buffer: 3x4 transform, colour, custom data.
const STRIDE := 20

## Shared lamp places per variant: x front z, y rear z, z half spacing (see the shader), w head height.
static var _shape_cache: Dictionary[StringName, Vector4] = {}

var spot: SpotLight3D
## 0 off … 1 night (tests).
var level: float = 0.0
var _mesh: MultiMeshInstance3D
var _material: ShaderMaterial
var _count: int = 0
## All instances, uploaded whole once a frame: one server call, and the headless renderer keeps
## only the whole buffer (its per-instance setters do nothing).
var _buffer := PackedFloat32Array()
## Traffic view instance id -> [last speed, brake seconds left].
var _speeds: Dictionary[int, Vector2] = {}


func _init() -> void:
	name = "VehicleLights"
	_material = ShaderMaterial.new()
	_material.shader = preload("res://src/vehicles/lamps/vehicle_beams.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _build_mesh(_material)
	mm.instance_count = MOST
	mm.visible_instance_count = 0
	_buffer.resize(MOST * STRIDE)
	_mesh = MultiMeshInstance3D.new()
	_mesh.name = "Beams"
	_mesh.multimesh = mm
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# The shader places every vertex: never culled by a box.
	_mesh.custom_aabb = AABB(Vector3(-20000, -500, -20000), Vector3(40000, 1000, 40000))
	_mesh.visible = false
	add_child(_mesh)
	spot = SpotLight3D.new()
	spot.name = "Headlight"
	spot.light_color = Color(1.0, 0.9, 0.7)
	spot.light_energy = SPOT_ENERGY
	spot.spot_range = SPOT_RANGE
	spot.spot_angle = SPOT_ANGLE
	spot.spot_attenuation = 1.2
	spot.shadow_enabled = false
	spot.light_cull_mask = 0xFFFFF & ~ChunkBuilder.RENDER_LAYER
	spot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spot.visible = false
	add_child(spot)


## Five quads: two head glows, the road pool, two tail glows (UV2: part, side).
static func _build_mesh(material: Material) -> ArrayMesh:
	var b := MeshBuilder.new()
	for q: Vector2 in [Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(2, -1), Vector2(2, 1)]:
		b.uv2 = q
		var i0 := b.vertex(Vector3.ZERO, Vector3.UP, Vector2(0, 0), Color.WHITE)
		var i1 := b.vertex(Vector3.ZERO, Vector3.UP, Vector2(1, 0), Color.WHITE)
		var i2 := b.vertex(Vector3.ZERO, Vector3.UP, Vector2(1, 1), Color.WHITE)
		var i3 := b.vertex(Vector3.ZERO, Vector3.UP, Vector2(0, 1), Color.WHITE)
		b.quad(i0, i1, i2, i3)
	return b.commit(material, true)


## The lamps' strength for a night level and rain level.
static func level_for(night: float, rain: float) -> float:
	var dark := clampf((night - NIGHT_FROM) / 0.3, 0.0, 1.0)
	var wet := clampf((rain - RAIN_FROM) / 0.15, 0.0, 1.0) * RAIN_LEVEL
	return maxf(dark, wet)


## Where a vehicle's lamps are, from its model's size (front is -Z, y above the road).
static func lamp_shape(t: VehicleType) -> Vector4:
	if _shape_cache.has(t.model):
		return _shape_cache[t.model]
	var length := t.spec.half_extents.z * 2.0
	var width := t.spec.half_extents.x * 2.0
	var manifest := VehicleCatalog.manifest_for(t)
	if manifest != null and manifest.id == t.model:
		var size: Dictionary = manifest.data.get("size_m", {})
		length = float(size.get("length", length))
		width = float(size.get("width", width))
	var half_x := width * 0.34
	var head_y := 0.7
	if t.leans:
		half_x = 0.0
		head_y = 0.9
	elif t.kind == &"auto":
		# One head lamp, two tail lamps.
		half_x = -width * 0.36
		head_y = 0.75
	elif t.kind == &"bus" or width > 2.2:
		head_y = 1.0
	var out := Vector4(-length * 0.5, length * 0.5, half_x, head_y)
	_shape_cache[t.model] = out
	return out


static func tail_height(t: VehicleType) -> float:
	if t.leans:
		return 0.75
	if t.kind == &"auto":
		return 0.6
	return 1.1 if t.kind == &"bus" else 0.85


## One drawn copy of the lamps and of the headlight for the loading warm-up (G-346): loading
## ends by day, so neither pipeline would otherwise be made before the first night.
func warmup_beams() -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _mesh.multimesh.mesh
	mm.instance_count = 1
	var copy := MultiMeshInstance3D.new()
	copy.multimesh = mm
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return copy


func warmup_light() -> SpotLight3D:
	var copy := spot.duplicate() as SpotLight3D
	copy.visible = true
	# Wide enough to reach the whole row of copies.
	copy.spot_angle = 75.0
	return copy


## Vehicles lit now (tests).
func lit_count() -> int:
	return _count


## The instance data of lit vehicle `i` (tests): [custom, colour].
func instance_data(i: int) -> Array[Color]:
	var at := i * STRIDE + 12
	return [Color(_buffer[at + 4], _buffer[at + 5], _buffer[at + 6], _buffer[at + 7]), Color(_buffer[at], _buffer[at + 1], _buffer[at + 2], _buffer[at + 3])]


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var at := cam.global_position if cam != null else Vector3.ZERO
	step(dt, at, CityEnvironment.night_level, Weather.rain_level())


## One frame: the lamps for the vehicles round `camera_position`.
func step(dt: float, camera_position: Vector3, night: float, rain: float) -> void:
	level = level_for(night, rain)
	_count = 0
	var player_lit := false
	if level > 0.01 and is_inside_tree():
		_material.set_shader_parameter(&"level", level)
		for n in get_tree().get_nodes_in_group(Vehicle.GROUP):
			var v := n as Vehicle
			if v == null or not v.is_visible_in_tree() or not v.is_driven() or v.toppled() or v.wrecked():
				continue
			var xf := v.get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, Vector3(0.0, v.model.position.y, 0.0))
			var braking := 1.0 if v.handbrake or v.brake > 0.1 else 0.0
			_add(v.type, xf, braking, BEAM_PLAYER_BIKE if v.type.leans else BEAM_PLAYER)
			if not player_lit:
				player_lit = true
				var shape := lamp_shape(v.type)
				var from := xf * Vector3(0.0, shape.w + 0.1, shape.x - 0.15)
				# Aimed a little down the road.
				spot.global_transform = Transform3D(xf.basis.orthonormalized() * Basis(Vector3.RIGHT, -0.09), from)
		var reach2 := TRAFFIC_REACH * TRAFFIC_REACH
		for n in get_tree().get_nodes_in_group(TRAFFIC_GROUP):
			if _count >= MOST:
				break
			var view := n as TrafficVehicleView
			if view == null or not view.is_visible_in_tree() or view.disabled():
				continue
			var d2 := view.global_position.distance_squared_to(camera_position)
			if d2 > reach2:
				continue
			var braking := _braking(view, dt)
			var xf := view.get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, Vector3(0.0, view.model.position.y, 0.0))
			_add(view.variant.type, xf, braking, BEAM_TRAFFIC if d2 < POOL_REACH * POOL_REACH else Vector2.ZERO)
	spot.visible = player_lit
	spot.light_energy = SPOT_ENERGY * level
	if _count > 0:
		_mesh.multimesh.buffer = _buffer
	_mesh.multimesh.visible_instance_count = _count
	_mesh.visible = _count > 0
	if _speeds.size() > 96:
		_speeds.clear()


## 1 while a traffic vehicle is stopping or stands at a stop.
func _braking(view: TrafficVehicleView, dt: float) -> float:
	var id := view.get_instance_id()
	var was: Vector2 = _speeds.get(id, Vector2(view.moving, 0.0))
	var hold := maxf(0.0, was.y - dt)
	if dt > 0.0 and (was.x - view.moving) / dt > BRAKING:
		hold = BRAKE_HOLD
	_speeds[id] = Vector2(view.moving, hold)
	return 1.0 if hold > 0.0 or absf(view.moving) < 0.2 else 0.0


func _add(t: VehicleType, xf: Transform3D, braking: float, beam: Vector2) -> void:
	if _count >= MOST:
		return
	var shape := lamp_shape(t)
	var at := _count * STRIDE
	var b := xf.basis
	for row in 3:
		_buffer[at + row * 4] = b.x[row]
		_buffer[at + row * 4 + 1] = b.y[row]
		_buffer[at + row * 4 + 2] = b.z[row]
		_buffer[at + row * 4 + 3] = xf.origin[row]
	# The colour (beam, brake, far width, tail height), then the custom data (the lamps' places).
	_buffer[at + 12] = beam.x
	_buffer[at + 13] = braking
	_buffer[at + 14] = beam.y
	_buffer[at + 15] = tail_height(t)
	_buffer[at + 16] = shape.x
	_buffer[at + 17] = shape.y
	_buffer[at + 18] = shape.z
	_buffer[at + 19] = shape.w
	_count += 1
