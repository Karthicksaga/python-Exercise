class_name AirportLayer
extends Node3D
## The airfields in the streamed city (decision G-2102, airport work part B). An airfield appears
## when the focus (the player) comes within `LOAD_RADIUS` of it and goes when it is `UNLOAD_RADIUS`
## away:
## - its geometry (`AirportBuild`: runway, taxiway and apron surfaces, paint, lights, terminals,
##   hangars, the tower, windsocks) is built on a worker thread;
## - the main thread then adds it one step per frame (one mesh or one collider body each), so a
##   frame never pays for more than one;
## - colliders are flat StaticBody3Ds on the WORLD layer: a box slab per runway (one height, top at
##   `AirportBuild.Y_RUNWAY`) and trimesh bodies of at most `ChunkBuilder.MAX_BODY_TRIANGLES`
##   triangles for taxiways, aprons, stands and buildings.
## The city leaves out what stands on the pavement (`Clearway.add_airports`) and the mapped terminals
## and hangars this layer draws instead. Holds no gameplay.

signal airport_shown(id: String)
signal airport_hidden(id: String)

## Come within this of an airfield's bounds and it is built, metres. It stays until `UNLOAD_RADIUS`.
const LOAD_RADIUS := 3000.0
const UNLOAD_RADIUS := 3600.0
## Seconds of game time between looks at the focus.
const POLL := 0.5
const LIGHTS_SHADER := "res://src/game_engine/airport/airport_lights.gdshader"

var world: CityWorld
var data: AirportData
## Where the airfields are measured from when there is no `world` (tests, tools), world metres.
var focus: Vector2 = Vector2.ZERO
## The airfield's own nodes, by id, from the first step of adding until it goes.
var views: Dictionary[String, Node3D] = {}
## Builds in progress (worker threads) and steps still to take, by id.
var _tasks: Dictionary[String, BackgroundTask] = {}
var _steps: Dictionary[String, Array] = {}
var _done: Dictionary[String, bool] = {}
var _poll_left: float = 0.0
var _detail: int = AirportBuild.DETAIL_HIGH
var _solid: StandardMaterial3D
var _lights: ShaderMaterial


static func make(city: CityWorld, airports: AirportData) -> AirportLayer:
	var l := AirportLayer.new()
	l.name = "Airports"
	l.world = city
	l.data = airports
	return l


func _ready() -> void:
	if data == null:
		data = AirportRegistry.data()
	# The phone's Low and Medium presets get the cheaper build (fewer lights and paint); High, the
	# desktop's, is the full one.
	_detail = AirportBuild.DETAIL_HIGH if QualitySettings.shared().preset >= QualitySettings.HIGH else AirportBuild.DETAIL_LOW
	_solid = StandardMaterial3D.new()
	_solid.vertex_color_use_as_albedo = true
	_solid.vertex_color_is_srgb = true
	_solid.roughness = 0.92
	_solid.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if _detail == AirportBuild.DETAIL_LOW:
		_solid.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_lights = ShaderMaterial.new()
	_lights.shader = load(LIGHTS_SHADER) as Shader


func _focus_world() -> Vector2:
	if world != null and world.focus_node != null and world.focus_node.is_inside_tree():
		return WorldOrigin.to_world(world.focus_node.global_position)
	if world != null:
		return world.focus
	return focus


func _process(delta: float) -> void:
	# One step of adding per frame, the airfield nearest the focus first.
	for id: String in _steps.keys():
		var list := _steps[id]
		if list.is_empty():
			continue
		(list.pop_front() as Callable).call()
		if list.is_empty():
			_finish(id)
		break
	for id: String in _tasks.keys():
		if _tasks[id].is_done():
			var task: BackgroundTask = _tasks[id]
			_tasks.erase(id)
			_begin(task.result() as AirportBuild)
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left = POLL
	refresh(_focus_world())


## Builds the airfields within `LOAD_RADIUS` of `at` (that are not built yet) and drops the ones
## beyond `UNLOAD_RADIUS`.
func refresh(at: Vector2) -> void:
	for a in data.airports:
		var id := str(a["id"])
		var d := AirportData.distance_to(a, at)
		if d <= LOAD_RADIUS and not views.has(id) and not _tasks.has(id):
			request(id)
		elif d > UNLOAD_RADIUS and (views.has(id) or _tasks.has(id)):
			drop(id)


## Starts building an airfield on a worker thread.
func request(id: String) -> void:
	if views.has(id) or _tasks.has(id):
		return
	var a := data.airport(id)
	if a.is_empty():
		return
	var level := _detail
	_tasks[id] = BackgroundTask.start(func() -> AirportBuild: return AirportBuild.create(a, level))


## Whether the airfield is wholly in the scene (every step taken).
func is_built(id: String) -> bool:
	return _done.get(id, false)


## Removes an airfield (or stops building it).
func drop(id: String) -> void:
	if _tasks.has(id):
		_tasks[id].result()
		_tasks.erase(id)
	_steps.erase(id)
	_done.erase(id)
	if views.has(id):
		views[id].queue_free()
		views.erase(id)
		airport_hidden.emit(id)


## Builds and adds a whole airfield at once, on this thread (tests and tools; the game never does).
func build_now(id: String) -> bool:
	var a := data.airport(id)
	if a.is_empty():
		return false
	drop(id)
	_begin(AirportBuild.create(a, _detail))
	while _steps.has(id) and not (_steps[id] as Array).is_empty():
		((_steps[id] as Array).pop_front() as Callable).call()
	_finish(id)
	return true


func _begin(build: AirportBuild) -> void:
	var id := build.id
	var root := Node3D.new()
	root.name = id
	root.position = WorldOrigin.to_scene(build.origin, 0.0)
	add_child(root)
	root.add_to_group(WorldOrigin.GROUP)
	views[id] = root
	var steps: Array[Callable] = []
	steps.append(_add_mesh.bind(root, "Surface", build.surface, _solid, false, false))
	steps.append(_add_mesh.bind(root, "Paint", build.paint, _solid, false, false))
	steps.append(_add_mesh.bind(root, "Lights", build.lights, _lights, true, false))
	steps.append(_add_mesh.bind(root, "Buildings", build.buildings, _solid, false, true))
	steps.append(_add_slabs.bind(root, build.slabs))
	steps.append_array(_body_steps(root, "Pavement", build.ground_faces))
	steps.append_array(_body_steps(root, "Structures", build.building_faces))
	_steps[id] = steps
	_done[id] = false
	var s := build.stats.duplicate()
	s["steps"] = steps.size()
	root.set_meta(&"stats", s)


func _finish(id: String) -> void:
	_steps.erase(id)
	_done[id] = true
	airport_shown.emit(id)


func _add_mesh(root: Node3D, label: String, mb: MeshBuilder, material: Material, with_uv2: bool, shadows: bool) -> void:
	var mesh := mb.commit(material, with_uv2)
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _add_slabs(root: Node3D, slabs: Array[Dictionary]) -> void:
	var body := _world_body("Runways")
	for s in slabs:
		var shape := BoxShape3D.new()
		shape.size = s["size"] as Vector3
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = s["centre"] as Vector3
		cs.rotation.y = float(s["yaw"])
		body.add_child(cs)
	root.add_child(body)


func _body_steps(root: Node3D, label: String, faces: PackedVector3Array) -> Array[Callable]:
	var out: Array[Callable] = []
	var limit := ChunkBuilder.MAX_BODY_TRIANGLES * 3
	var n := 0
	for start in range(0, faces.size(), limit):
		out.append(_add_body.bind(root, "%s%d" % [label, n], faces.slice(start, mini(start + limit, faces.size()))))
		n += 1
	return out


func _add_body(root: Node3D, label: String, faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := _world_body(label)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)


static func _world_body(label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	return body
