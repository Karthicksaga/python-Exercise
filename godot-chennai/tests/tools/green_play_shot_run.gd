extends Node
## The body of `green_play_shot.gd` (a Node, loaded once the autoloads exist).

const MAIN := "res://src/app/main.tscn"
const SAMPLES := 240
const ALL := "coconut,peepal,banana,bougainvillea,hibiscus,beach_stalls,park,shrine,kadai,breakwater"
## Where to look for a planted model, world metres.
const HUNT: Dictionary[String, Array] = {
	"coconut": [&"coconut_palms_twin", Vector2(6295, 9486)],
	"peepal": [&"peepal_tree", Vector2(2543, 5160)],
	"banana": [&"banana_tree", Vector2(2543, 5160)],
	"bougainvillea": [&"bougainvillea_wall", Vector2(2543, 5160)],
	"hibiscus": [&"hibiscus_clump", Vector2(2543, 5160)],
}

var _main: Node = null
var _camera: Camera3D = null
var _cameras: Dictionary = {}
var _after := true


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
	var out := _arg("out", "user://green")
	_after = not OS.get_cmdline_user_args().has("--no-green")
	DirAccess.make_dir_recursive_absolute(out)
	if not _after:
		RealPlants.enabled = false
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(out + "/cameras.json"))
		if parsed is Dictionary:
			_cameras = parsed
	await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(_main)
	for i in 60 * 600:
		var state: StringName = _main.get("state")
		if state == &"title":
			break
		await get_tree().physics_frame
	_main.call("play")
	for i in 60 * 600:
		var state: StringName = _main.get("state")
		if state == &"play":
			break
		await get_tree().physics_frame
	print("green_shot: playing")
	var clock: Object = root.get_node("GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	clock.set("hour", float(_arg("hour", "10")))
	_camera = Camera3D.new()
	_camera.far = 3000.0
	_camera.fov = 60.0
	root.add_child(_camera)
	for view: String in _arg("views", ALL).split(","):
		await _view(view, out)
	if _after:
		var f := FileAccess.open(out + "/cameras.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(_cameras))
		f.close()
	get_tree().quit(0)


## Moves the player to a world point and waits for the streets round it.
func _go(stand: Vector2) -> void:
	paused = false
	var origin: Node = root.get_node("WorldOrigin")
	var rig: PlayerRig = _main.get("rig")
	var world: CityWorld = _main.get("world")
	rig.body.global_position = origin.call("to_scene", stand, 2.0)
	rig.body.reset_physics_interpolation()
	for i in 60 * 90:
		await get_tree().physics_frame
		if i > 60 * 6 and world.world_ready_around(stand, 140.0):
			break
		if i % 30 == 0:
			var at: Vector3 = origin.call("to_scene", stand, 2.0)
			if rig.body.global_position.y < -1.0 or Vector2(rig.body.global_position.x - at.x, rig.body.global_position.z - at.z).length() > 40.0:
				rig.body.global_position = at
	for i in 60 * 8:
		await get_tree().physics_frame


## [player point, eye x, eye z, eye height, target x, target z, target height], world metres.
func _plan(view: String) -> Array:
	var world: CityWorld = _main.get("world")
	if HUNT.has(view):
		var id: StringName = HUNT[view][0]
		var near: Vector2 = HUNT[view][1]
		await _go(near)
		var found: Array[Vector2] = []
		for b in world.streamer.shown_builds():
			if b.tree_batch == null:
				continue
			for g in b.tree_batch.groups:
				if g.real == null or g.real.id != id:
					continue
				for i in g.count:
					found.append(b.centre + Vector2(g.local[i].x, g.local[i].z))
		if found.is_empty():
			printerr("green_shot: no %s near %s" % [id, near])
			return []
		found.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.distance_to(near) < q.distance_to(near))
		var model := RealPlants.find(id)
		var height := model.size.y * model.game_scale
		var back := maxf(5.0, height * 1.5)
		var high := maxf(2.2, height * 0.35)
		var origin: Node = root.get_node("WorldOrigin")
		var best := found[0]
		var eye := best + Vector2(back, 0)
		var from := Vector2(1, 0)
		# The first of them with a side that has open sky over the camera and a clear sight line.
		var done := false
		for candidate in found:
			await _go(candidate + Vector2(back + 2.0, 0))
			var space := (_main.get("world") as Node3D).get_world_3d().direct_space_state
			for turn in 8:
				var dir := Vector2.from_angle(TAU * turn / 8.0)
				var at: Vector3 = origin.call("to_scene", candidate + dir * back, high)
				var roof := PhysicsRayQueryParameters3D.create(at + Vector3(0, 60, 0), at)
				var line := PhysicsRayQueryParameters3D.create(at, origin.call("to_scene", candidate + dir * 2.5, height * 0.6))
				if space.intersect_ray(roof).is_empty() and space.intersect_ray(line).is_empty():
					best = candidate
					from = dir
					eye = candidate + dir * back
					done = true
					break
			if done:
				break
		return [eye + from * 2.0, eye.x, eye.y, maxf(2.2, height * 0.35), best.x, best.y, height * 0.45]
	var catalog := PlaceCatalog.load_files()
	var kind := ""
	var close := Vector2.ZERO
	match view:
		"beach_stalls":
			kind = "beach_stalls"
			close = Vector2(7751, 3634)
		"corn":
			kind = "marina_corn"
			close = Vector2(7751, 3634)
		"park":
			kind = "park"
			close = Vector2(2543, 5160)
		"shrine":
			kind = "shore_shrine"
			close = Vector2(4705, 32823)
		"kadai":
			kind = "tea_kadai"
			close = Vector2(2543, 5160)
		"groyne_end":
			# Eye height on the beach, ten metres inland of an arm's land end.
			var arms := Breakwaters.places(world.source.get_sea().coast)
			var arm: Array = arms[arms.size() / 2]
			var foot: Vector2 = arm[0]
			var seaward: Vector2 = arm[1]
			var from_land := foot - seaward * 14.0 + Vector2(-seaward.y, seaward.x) * 6.0
			var at_end := foot - seaward * 3.0
			return [foot - seaward * 18.0 + Vector2(-seaward.y, seaward.x) * 9.0, from_land.x, from_land.y, 1.9, at_end.x, at_end.y, 0.7]
		"breakwater":
			var spots := Breakwaters.places(world.source.get_sea().coast)
			var s: Array = spots[spots.size() / 2]
			var at: Vector2 = s[0]
			var sea: Vector2 = s[1]
			var side := Vector2(-sea.y, sea.x)
			var eye := at - sea * 6.0 + side * 24.0
			var target := at + sea * 12.0
			return [at - sea * 9.0 + side * 8.0, eye.x, eye.y, 7.0, target.x, target.y, 0.5]
	var site: PlaceCatalog.Site = null
	for s in catalog.sites:
		if s.kind.id != kind or (kind == "tea_kadai" and s.id % PlaceGreenery.GARLAND_EVERY != 0):
			continue
		if site == null or s.centre().distance_to(close) < site.centre().distance_to(close):
			site = s
	if site == null:
		return []
	var r := site.kind.rect
	var eye_local := Vector3(-7.0, 0, 5.0)
	var target_local := Vector3(r.size.x * 0.4, 0, -r.size.y * 0.35)
	var high := 5.0
	if kind == "tea_kadai":
		eye_local = Vector3(0.2, 0, 4.2)
		target_local = Vector3(2.0, 0, 0.0)
		high = 1.9
	elif kind == "park" or kind == "shore_shrine":
		eye_local = Vector3(-1.0, 0, 1.0)
		target_local = Vector3(6.0, 0, -5.0)
		high = 3.2
	var e := site.to_world(eye_local)
	var t := site.to_world(target_local)
	return [site.to_world(Vector3(eye_local.x - 2.0, 0, eye_local.z + 2.0)), e.x, e.y, high, t.x, t.y, 1.2 if kind != "tea_kadai" else 1.6]


func _view(view: String, out: String) -> void:
	var plan: Array = []
	if _after:
		plan = await _plan(view)
		if plan.is_empty():
			return
		var stand: Vector2 = plan[0]
		_cameras[view] = [stand.x, stand.y, plan[1], plan[2], plan[3], plan[4], plan[5], plan[6]]
	else:
		if not _cameras.has(view):
			return
		var c: Array = _cameras[view]
		plan = [Vector2(float(c[0]), float(c[1])), c[2], c[3], c[4], c[5], c[6], c[7]]
	await _go(plan[0] as Vector2)
	paused = true
	var origin: Node = root.get_node("WorldOrigin")
	var eye: Vector3 = origin.call("to_scene", Vector2(float(plan[1]), float(plan[2])), float(plan[3]))
	var target: Vector3 = origin.call("to_scene", Vector2(float(plan[4]), float(plan[5])), float(plan[6]))
	_camera.look_at_from_position(eye, target)
	_camera.make_current()
	var world: CityWorld = _main.get("world")
	var worn: Dictionary = {}
	var tree_draws := 0
	for b in world.streamer.shown_builds():
		if b.tree_batch == null:
			continue
		b.tree_batch.refresh(b.tree_batch.to_local(_camera.global_position))
		tree_draws += b.tree_batch.surface_draws()
		var counts := b.tree_batch.model_counts()
		for id: StringName in counts:
			worn[id] = int(worn.get(id, 0)) + counts[id]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for i in 40:
		await get_tree().process_frame
	var usec := Time.get_ticks_usec()
	for i in SAMPLES:
		await get_tree().process_frame
	var ms := (Time.get_ticks_usec() - usec) / 1000.0 / SAMPLES
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var label := "after" if _after else "before"
	print("COST %s %s: %.2f ms/frame, %d draw calls, %d primitives, tree surfaces in loaded chunks %d, models in loaded chunks %s" % [view, label, ms, calls, tris, tree_draws, worn])
	var path := "%s/%s_%s.png" % [out, view, label]
	print("green_shot %s: %s" % [path, error_string(root.get_texture().get_image().save_png(path))])
