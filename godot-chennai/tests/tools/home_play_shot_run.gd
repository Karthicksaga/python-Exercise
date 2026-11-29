extends Node
## The body of `home_play_shot.gd` (a Node, loaded once the autoloads exist).

const MAIN := "res://src/app/main.tscn"
const SAMPLES := 240
const ALL := "shrine,lamps,kadai,mess,beach"
## view: [kind, a world point to pick the nearest site by, eye (model space), eye height,
## target (model space), target height].
const VIEWS: Dictionary[String, Array] = {
	"shrine": ["shore_shrine", Vector2(4705, 32823), Vector3(9.5, 0, -8.5), 2.6, Vector3(3.8, 0, -20.0), 1.8],
	"lamps": ["shore_shrine", Vector2(4705, 32823), Vector3(31.8, 0, -16.0), 2.0, Vector3(28.4, 0, -16.0), 1.5],
	"kadai": ["tea_kadai", Vector2(2543, 5160), Vector3(5.4, 0, 1.6), 1.5, Vector3(5.1, 0, -0.5), 0.45],
	"mess": ["coffee_mess", Vector2(2543, 5160), Vector3(5.0, 0, -2.6), 1.7, Vector3(6.3, 0, -4.7), 0.8],
	"beach": ["beach_stalls", Vector2(7751, 3634), Vector3(11.8, 0, -11.2), 1.6, Vector3(10.2, 0, -9.3), 0.1],
}

var _main: Node = null
var _camera: Camera3D = null


var root: Window:
	get:
		return get_tree().root

var paused: bool:
	set(v):
		get_tree().paused = v


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://home")
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(_main)
	for i in 60 * 600:
		if _main.get("state") == &"title":
			break
		await get_tree().physics_frame
	_main.call("play")
	for i in 60 * 600:
		if _main.get("state") == &"play":
			break
		await get_tree().physics_frame
	print("home_shot: playing")
	var clock: Object = root.get_node("GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	clock.set("hour", float(_arg("hour", "10")))
	_camera = Camera3D.new()
	_camera.far = 3000.0
	_camera.fov = 60.0
	root.add_child(_camera)
	for view: String in _arg("views", ALL).split(","):
		await _view(view, out)
	get_tree().quit(0)


func _site(kind: String, close: Vector2) -> PlaceCatalog.Site:
	var places: PlacesLayer = _main.get("places")
	var site: PlaceCatalog.Site = null
	for s in places.catalog.sites:
		if s.kind.id == kind and (site == null or s.centre().distance_to(close) < site.centre().distance_to(close)):
			site = s
	return site


## Moves the player to a world point and waits for the streets and the place round it.
func _go(stand: Vector2, site_id: int) -> void:
	paused = false
	var origin: Node = root.get_node("WorldOrigin")
	var rig: PlayerRig = _main.get("rig")
	var world: CityWorld = _main.get("world")
	var places: PlacesLayer = _main.get("places")
	rig.body.global_position = origin.call("to_scene", stand, 2.0)
	rig.body.reset_physics_interpolation()
	for i in 60 * 120:
		await get_tree().physics_frame
		if i > 60 * 6 and world.world_ready_around(stand, 140.0) and places.views.has(site_id):
			break
		if i % 30 == 0:
			var at: Vector3 = origin.call("to_scene", stand, 2.0)
			if rig.body.global_position.y < -1.0 or Vector2(rig.body.global_position.x - at.x, rig.body.global_position.z - at.z).length() > 40.0:
				rig.body.global_position = at
	for i in 60 * 6:
		await get_tree().physics_frame


func _measure() -> Array:
	for i in 40:
		await get_tree().process_frame
	var usec := Time.get_ticks_usec()
	for i in SAMPLES:
		await get_tree().process_frame
	var ms := (Time.get_ticks_usec() - usec) / 1000.0 / SAMPLES
	return [ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]


func _view(view: String, out: String) -> void:
	var spec: Array = VIEWS[view]
	var site := _site(str(spec[0]), spec[1] as Vector2)
	if site == null:
		printerr("home_shot: no %s" % spec[0])
		return
	var eye_local: Vector3 = spec[2]
	var target_local: Vector3 = spec[4]
	await _go(site.to_world(eye_local + Vector3(1.5, 0, 1.5)), site.id)
	var places: PlacesLayer = _main.get("places")
	var pv := places.views.get(site.id) as PlaceView
	if pv == null:
		printerr("home_shot: the %s view was not made" % view)
		return
	paused = true
	var origin: Node = root.get_node("WorldOrigin")
	var e := site.to_world(eye_local)
	var t := site.to_world(target_local)
	_camera.look_at_from_position(origin.call("to_scene", e, pv.ground_y + float(spec[3])), origin.call("to_scene", t, pv.ground_y + float(spec[5])))
	_camera.make_current()
	var holder := pv.find_child("HomeProps", false, false) as Node3D
	var after: Array = await _measure()
	var path := "%s/%s_after.png" % [out, view]
	print("home_shot %s: %s" % [path, error_string(root.get_texture().get_image().save_png(path))])
	if holder != null:
		holder.visible = false
	var before: Array = await _measure()
	path = "%s/%s_before.png" % [out, view]
	print("home_shot %s: %s" % [path, error_string(root.get_texture().get_image().save_png(path))])
	if holder != null:
		holder.visible = true
	print("COST %s site %d: with models %.2f ms, %d draw calls, %d primitives; hidden %.2f ms, %d draw calls, %d primitives" % [view, site.id, after[0], after[1], after[2], before[0], before[1], before[2]])
