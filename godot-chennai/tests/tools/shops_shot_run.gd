extends Node
## The body of `shops_shot.gd`, loaded at run time so the autoloads exist when it compiles.

const MAIN := "res://src/app/main.tscn"


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _scene(p: Vector2, y: float) -> Vector3:
	return get_tree().root.get_node("/root/WorldOrigin").call("to_scene", p, y) as Vector3


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	var out := _arg("out", "user://shops")
	var wanted := _arg("kinds", "fruit,tea,juice,vegetables,snacks,grocery,medical,mobile,fish,carrom").split(",")
	var hour := float(_arg("hour", "11.0"))
	await get_tree().process_frame
	var q: String = _arg("quality", "")
	if q != "":
		var qs: Object = QualitySettings.shared()
		qs.call("set_preset", int(q))
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 900:
		var st: StringName = main.get("state")
		if st == &"title" or st == &"play" or st == &"failed":
			break
		await get_tree().physics_frame
	if main.get("state") == &"failed":
		printerr("shops_shot: loading failed")
		get_tree().quit(1)
		return
	if main.get("state") == &"title":
		main.call("play")
	await _frames(30)
	var game_loop: Node = get_tree().root.get_node_or_null("/root/GameLoop")
	if game_loop != null and game_loop.get("clock") != null:
		(game_loop.get("clock") as RefCounted).set("hour", hour)
	var world: Node3D = main.get("world")
	var rig: Node3D = main.get("rig")
	var shops := world.find_child("ShopsLayer", false, false) as ShopsLayer
	if shops == null:
		printerr("shops_shot: no shops layer")
		get_tree().quit(1)
		return
	var missions: Node = main.find_child("MissionsLayer", false, false)
	if missions != null and missions.get("session") != null:
		((missions.get("session") as RefCounted).get("runner") as RefCounted).call("earn", 2000.0)
	var data := JSON.parse_string(FileAccess.get_file_as_string("res://data/shops/start_shops.json")) as Dictionary
	var rows: Array = data.get("shops", []) if data != null else []
	var cam_node: Camera3D = (rig.get("camera") as Node).get("camera") as Camera3D
	for kind: String in wanted:
		var row: Dictionary = {}
		for r: Dictionary in rows:
			if str(r["kind"]) == kind:
				row = r
				break
		if row.is_empty():
			print("shops_shot: no start shop of %s" % kind)
			continue
		var at := Vector2(float(row["x"]), float(row["z"]))
		rig.call("place", _scene(at + Vector2(0, 0), 0.3), 0.0)
		await world.call("wait_ready_around", at)
		var spot: OpenFronts.Spot = null
		for i in 60 * 40:
			for s in shops.shown():
				if s.building == int(row["building"]) and s.wall == int(row["wall"]) and s.bay == int(row["bay"]):
					spot = s
			if spot != null and shops.keeper_of(spot) != null:
				break
			await get_tree().physics_frame
		if spot == null:
			print("shops_shot: %s not shown at %s" % [kind, at])
			continue
		# The player on the footpath 2.6 m out and a little to the side, facing the counter.
		var stand := spot.to_world(-0.6, 2.6)
		var face := spot.to_world(0.0, -0.5) - stand
		rig.call("place", _scene(stand, 0.3), atan2(-face.x, -face.y))
		await _frames(90)
		cam_node.make_current()
		await _frames(20)
		await _save("%s_%s_counter.png" % [out, kind], shops)
		# From across the street: the whole front with its neighbours.
		var cam := Camera3D.new()
		cam.fov = 62.0
		world.add_child(cam)
		var eye := spot.to_world(2.0, 5.5)
		cam.global_position = _scene(eye, 2.2)
		cam.look_at(_scene(spot.to_world(0.0, -0.8), 1.2), Vector3.UP)
		cam.make_current()
		await _frames(20)
		await _save("%s_%s_street.png" % [out, kind], shops)
		cam.queue_free()
		cam_node.make_current()
		if kind == wanted[0]:
			rig.call("place", _scene(spot.to_world(0.0, 1.4), 0.3), atan2(-face.x, -face.y))
			await _frames(30)
			var context: ActionContext = (rig.get("controls") as Node).get("action_context")
			print("shops_shot: ACTION says '%s'" % context.label())
			shops.pause_on_open = false
			shops.open_shop(spot)
			await _frames(10)
			await _save("%s_%s_panel.png" % [out, kind], shops)
			shops.panel.close()
	# The nearest petrol bunk.
	if shops.bunks != null and not shops.bunks.bunks.is_empty():
		var start: Vector2 = (world.get("spawn") as Dictionary)["point"]
		var b := shops.bunks.nearest(start)
		rig.call("place", _scene(b.to_world(-6.0, 12.0), 0.3), 0.0)
		await world.call("wait_ready_around", b.at)
		for i in 60 * 20:
			if shops.stats["bunks"] > 0:
				break
			await get_tree().physics_frame
		await _frames(60)
		var cam := Camera3D.new()
		cam.fov = 62.0
		world.add_child(cam)
		cam.global_position = _scene(b.to_world(-9.0, 16.0), 2.0)
		cam.look_at(_scene(b.at, 2.0), Vector3.UP)
		cam.make_current()
		await _frames(20)
		print("shops_shot: bunk %d at %s (%s, mapped %s), %.0f m from the start" % [b.id, b.at, b.size, b.mapped, b.at.distance_to(start)])
		await _save("%s_bunk.png" % out, shops)
	print("shops_shot: memory static %.0f MB, video %.0f MB" % [OS.get_static_memory_usage() / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit(0)


func _info() -> String:
	return "%d draw calls, %d k triangles" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]


func _save(path: String, shops: ShopsLayer) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var with := _info()
	var img := get_tree().root.get_texture().get_image()
	var err := img.save_png(path)
	# The same frame without the shop layer's meshes and people.
	shops.instances.visible = false
	for c in shops.get_children():
		if c is Node3D:
			(c as Node3D).visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	var without := _info()
	shops.instances.visible = true
	for c in shops.get_children():
		if c is Node3D:
			(c as Node3D).visible = true
	print("shops_shot %s: %s; with shops %s, without %s; layer %s, instances %s" % [path, error_string(err), with, without, shops.stats, shops.instances.counts()])
