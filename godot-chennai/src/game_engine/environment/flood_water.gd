class_name FloodWater
extends Node3D
## Draws the monsoon flood (decision G-1430): a square of water round the focus whose height is
## the flood datum minus the ground's lift at each vertex (`FloodGround`, worked out on a worker
## when the focus has moved REBUILD_AT metres), and the water standing in the subways (covered
## roads near the focus, from `roads_near`). Rising and falling only change a shader parameter, so
## the water moves smoothly without rebuilding. Two draw calls; in `WorldOrigin.GROUP`.
## Holds no gameplay: the depth rules are `FloodGround.depth_at`.

const SHADER := preload("res://src/game_engine/environment/flood_water.gdshader")
## Metres between vertices, and vertices from the centre to each edge (a 576 m square).
const SPACING := 8.0
const HALF_CELLS := 36
## Rebuild when the focus is this far from the square's centre.
const REBUILD_AT := 64.0
## Subways (covered roads) this near the focus get water.
const SUBWAY_REACH := 600.0
## Narrowest subway ribbon, metres.
const SUBWAY_MIN_WIDTH := 6.0

var ground: FloodGround
## (focus: Vector2, radius: float) -> Array[Road], thread-safe (`WorldSource.roads_near`).
var roads_near: Callable = Callable()
var street: MeshInstance3D
var subways: MeshInstance3D
var street_material: ShaderMaterial
var subway_material: ShaderMaterial
## World point the meshes are built round (INF: never built).
var centre: Vector2 = Vector2(INF, INF)
## Lowest lift in the built square: below it there is no street water to draw.
var lowest_lift: float = INF
## The covered roads' water as segments in world metres: ax, az, bx, bz, half width (G-1431).
var tunnel_segments: PackedFloat32Array = PackedFloat32Array()
var _task: BackgroundTask = null
var _task_centre: Vector2 = Vector2.ZERO
var _level: float = -1.0
var _subway_depth: float = 0.0


func _ready() -> void:
	name = "FloodWater"
	add_to_group(WorldOrigin.GROUP)
	street_material = ShaderMaterial.new()
	street_material.shader = SHADER
	subway_material = ShaderMaterial.new()
	subway_material.shader = SHADER
	street = MeshInstance3D.new()
	street.name = "Street"
	street.material_override = street_material
	street.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(street)
	subways = MeshInstance3D.new()
	subways.name = "Subways"
	subways.material_override = subway_material
	subways.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(subways)
	street.visible = false
	subways.visible = false


## The flood datum and the subway water (metres), and the rain on the water (0…1).
func set_level(level: float, subway_depth: float, rain: float = 1.0) -> void:
	_level = level
	_subway_depth = subway_depth
	street_material.set_shader_parameter(&"level", level)
	subway_material.set_shader_parameter(&"level", subway_depth)
	street_material.set_shader_parameter(&"rain", rain)
	subway_material.set_shader_parameter(&"rain", rain)
	_update_visibility()


func set_animated(on: bool) -> void:
	street_material.set_shader_parameter(&"animated", on)
	subway_material.set_shader_parameter(&"animated", on)


## Forget the built square (new places came in), so the next `follow` rebuilds.
func invalidate() -> void:
	centre = Vector2(INF, INF)


## True when no rebuild is running (the ground may be changed).
func idle() -> bool:
	return _task == null


## Call every frame with the focus (world metres): applies a finished rebuild, starts one when
## the focus has moved far enough.
func follow(focus: Vector2) -> void:
	if _task != null:
		if not _task.is_done():
			return
		var built: Dictionary = _task.result()
		_task = null
		_apply(built, _task_centre)
	if ground == null or focus.distance_to(centre) < REBUILD_AT:
		return
	var at := (focus / SPACING).round() * SPACING
	_task_centre = at
	_task = BackgroundTask.start(FloodWater.build_arrays.bind(ground, at, roads_near))


## Builds the street square and the subway ribbons round a world point (worker-safe): returns
## {street: Array (mesh arrays), subways: Array (empty when none), lowest: float}.
static func build_arrays(g: FloodGround, at: Vector2, roads_source: Callable) -> Dictionary:
	var n := HALF_CELLS * 2 + 1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var lifts := PackedVector2Array()
	var normals := PackedVector3Array()
	verts.resize(n * n)
	uvs.resize(n * n)
	lifts.resize(n * n)
	normals.resize(n * n)
	var base := (at / 256.0).floor() * 256.0
	var lowest := INF
	for row in n:
		for col in n:
			var local := Vector2(col - HALF_CELLS, row - HALF_CELLS) * SPACING
			var world := at + local
			var lift := g.lift_at(world)
			lowest = minf(lowest, lift)
			var i := row * n + col
			verts[i] = Vector3(local.x, 0.0, local.y)
			uvs[i] = (world - base) / 8.0
			lifts[i] = Vector2(lift, 0.0)
			normals[i] = Vector3.UP
	var indices := PackedInt32Array()
	for row in n - 1:
		for col in n - 1:
			var a := row * n + col
			indices.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var street_arrays := []
	street_arrays.resize(Mesh.ARRAY_MAX)
	street_arrays[Mesh.ARRAY_VERTEX] = verts
	street_arrays[Mesh.ARRAY_NORMAL] = normals
	street_arrays[Mesh.ARRAY_TEX_UV] = uvs
	street_arrays[Mesh.ARRAY_TEX_UV2] = lifts
	street_arrays[Mesh.ARRAY_INDEX] = indices
	var roads: Array = roads_source.call(at, SUBWAY_REACH) if roads_source.is_valid() else []
	return {"street": street_arrays, "subways": subway_arrays(roads, at), "lowest": lowest, "tunnels": tunnel_list(roads)}


## The covered roads (not footways) as segments: ax, az, bx, bz, half width, in world metres.
static func tunnel_list(roads: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for r: Variant in roads:
		var road := r as Road
		if road == null or not road.tunnel or road.kind == &"footway" or road.points.size() < 2:
			continue
		var half := maxf(road.width, SUBWAY_MIN_WIDTH) * 0.5
		for i in road.points.size() - 1:
			out.append_array([road.points[i].x, road.points[i].y, road.points[i + 1].x, road.points[i + 1].y, half])
	return out


## True when a world point is on a covered road with water drawn (the built square's).
func in_subway(at: Vector2) -> bool:
	for i in range(0, tunnel_segments.size(), 5):
		var a := Vector2(tunnel_segments[i], tunnel_segments[i + 1])
		var b := Vector2(tunnel_segments[i + 2], tunnel_segments[i + 3])
		var half := tunnel_segments[i + 4]
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_squared_to(at) <= half * half:
			return true
	return false


## Flat ribbons along the covered roads (subways and underpasses; not footways), relative to a
## world point; empty when there are none. Their lift is 0, so they stand `level` deep.
static func subway_arrays(roads: Array, at: Vector2) -> Array:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var lifts := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var base := (at / 256.0).floor() * 256.0
	for r: Variant in roads:
		var road := r as Road
		if road == null or not road.tunnel or road.kind == &"footway" or road.points.size() < 2:
			continue
		var half := maxf(road.width, SUBWAY_MIN_WIDTH) * 0.5
		for i in road.points.size() - 1:
			var a := road.points[i]
			var b := road.points[i + 1]
			if a.distance_squared_to(b) < 0.01:
				continue
			var side := (b - a).normalized().orthogonal() * half
			var start := verts.size()
			for p: Vector2 in [a - side, a + side, b - side, b + side]:
				var local := p - at
				verts.append(Vector3(local.x, 0.0, local.y))
				uvs.append((p - base) / 8.0)
				lifts.append(Vector2.ZERO)
				normals.append(Vector3.UP)
			indices.append_array([start, start + 2, start + 1, start + 1, start + 2, start + 3])
	if verts.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = lifts
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func _apply(built: Dictionary, at: Vector2) -> void:
	centre = at
	lowest_lift = float(built.get("lowest", INF))
	tunnel_segments = built.get("tunnels", PackedFloat32Array())
	position = WorldOrigin.to_scene(at)
	street.mesh = _mesh(built.get("street", []))
	subways.mesh = _mesh(built.get("subways", []))
	_update_visibility()


static func _mesh(arrays: Array) -> ArrayMesh:
	if arrays.is_empty():
		return null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The shader lifts the surface up to a few metres: keep it from being culled early.
	var e := SUBWAY_REACH + 100.0
	m.custom_aabb = AABB(Vector3(-e, -2.0, -e), Vector3(e * 2.0, 6.0, e * 2.0))
	return m


func _update_visibility() -> void:
	street.visible = street.mesh != null and _level > lowest_lift + 0.02
	subways.visible = subways.mesh != null and _subway_depth > 0.02
