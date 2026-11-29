extends SceneTree
## Pictures of road works sites (G-635…G-640, G-644) in the real game, by day and by night: starts
## `main.tscn` straight into play, finds the lane and footpath sites nearest the start (the same
## plan the layer makes, `RoadWorks.for_chunk`), puts the player there, waits until the streets, the
## site and its people are in, and photographs each from across the road. Prints the frame's draw
## calls with the site shown and hidden (its measured cost). Needs a display (Compatibility
## renderer); not a test; output is not committed.
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 1280x720 --script res://tests/tools/works_shots.gd -- --out=<folder>/works [--lane=2 --pavement=1]
##
## The layer and Main are used untyped: this script compiles before the autoloads exist.

const MAIN := "res://src/app/main.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _scene(p: Vector2, y: float) -> Vector3:
	return root.get_node("/root/WorldOrigin").call("to_scene", p, y) as Vector3


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _set_hour(main: Node, works: Object, hour: float) -> void:
	var game_loop: Node = root.get_node_or_null("/root/GameLoop")
	if game_loop != null and game_loop.get("clock") != null:
		(game_loop.get("clock") as RefCounted).set("hour", hour)
	works.set("hour_override", hour)
	var life: Object = main.get("life")
	if life != null:
		life.set("hour_override", hour)


## The sites of the chunks round `start` (nearest first), as the layer plans them.
func _nearby(world: Node, start: Vector2, keep_out: PackedVector3Array, reach: int) -> Array[RoadWorks.Site]:
	var layouts: CityLayouts = world.get("layouts")
	var source: WorldSource = world.get("source")
	var first := layouts.layout_for(Vector2i.ZERO)
	var size := first.chunk_size if first != null else 250.0
	var origin := source.get_grid_origin()
	var c0 := Vector2i(floori((start.x - origin.x) / size), floori((start.y - origin.y) / size))
	var out: Array[RoadWorks.Site] = []
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cell := c0 + Vector2i(dx, dz)
			if not RoadWorks.chunk_chosen(cell):
				continue
			var layout := layouts.layout_for(cell)
			if layout == null:
				continue
			var square := Rect2(origin + Vector2(cell) * size, Vector2(size, size))
			out.append_array(RoadWorks.for_chunk(layout, cell, square, keep_out))
	out.sort_custom(func(a: RoadWorks.Site, b: RoadWorks.Site) -> bool: return a.centre.distance_to(start) < b.centre.distance_to(start))
	return out


func _run() -> void:
	var out := _arg("out", "user://works")
	var want_lane := int(_arg("lane", "2"))
	var want_pavement := int(_arg("pavement", "1"))
	await process_frame
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 900:
		var st: Variant = main.get("state")
		if st == null:
			printerr("works_shots: Main did not load (a parse error: run --import first)")
			quit(1)
			return
		if st == &"title" or st == &"play" or st == &"failed":
			break
		await physics_frame
	if main.get("state") == &"failed":
		printerr("works_shots: loading failed")
		quit(1)
		return
	if main.get("state") == &"title":
		main.call("play")
	await _frames(30)
	var works: Node = main.get("works")
	var world: Node3D = main.get("world")
	var rig: Node3D = main.get("rig")
	if works == null:
		printerr("works_shots: no road works layer")
		quit(1)
		return
	var start: Vector2 = (world.get("spawn") as Dictionary)["point"]
	var keep_out: PackedVector3Array = works.get("keep_out")
	var found := _nearby(world, start, keep_out, 7)
	var lanes := 0
	var paths := 0
	print("works_shots: %d sites planned round the start; models %s" % [found.size(), works.call("model_kinds")])
	var camera := Camera3D.new()
	camera.fov = 60.0
	world.add_child(camera)
	var n := 0
	for s in found:
		if lanes >= want_lane and paths >= want_pavement:
			break
		if (s.kind == &"lane" and lanes >= want_lane) or (s.kind == &"pavement" and paths >= want_pavement):
			continue
		var stand := s.point(0.0, -s.half_width + 1.0)
		rig.call("place", _scene(stand, 0.3), s.yaw())
		await world.call("wait_ready_around", s.centre)
		var shown := false
		for i in 60 * 25:
			var views: Dictionary = works.get("views")
			if views.has(s.id):
				shown = true
				break
			await physics_frame
		if not shown:
			print("works_shots: site %d (%s at %s) never shown (a building or zone check in the game removed it)" % [s.id, s.kind, s.centre])
			continue
		n += 1
		if s.kind == &"lane":
			lanes += 1
		else:
			paths += 1
		var view: Node3D = (works.get("views") as Dictionary)[s.id]
		# On the open road ahead of the site on the upstream side, eye height, looking at its middle.
		var eye := s.point(s.upstream * (s.length / 2.0 + 9.0), s.band.x - 3.2)
		var at := s.point(0.0, (s.band.x + s.band.y) * 0.5)
		for hour: float in [10.5, 21.5]:
			_set_hour(main, works, hour)
			# People come one per check: wait for them and for the light.
			await _frames(60 * 6)
			var ground := float(world.call("drawn_ground_y", _scene(eye, 0.5)))
			camera.global_position = _scene(eye, ground + 1.7)
			camera.look_at(_scene(at, ground + 0.8), Vector3.UP)
			camera.make_current()
			await _frames(20)
			var tag := "day" if hour < 12.0 else "night"
			var path := "%s_site%d_%s_%s.png" % [out, n, s.kind, tag]
			await process_frame
			await process_frame
			var with_site := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var prims_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var img := root.get_texture().get_image()
			var err := img.save_png(path)
			view.visible = false
			await process_frame
			await process_frame
			await process_frame
			var without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var prims_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			view.visible = true
			var stats: Dictionary = works.get("stats")
			# The work flood lights (G-644): the street lights' real lights lit now and the floods given.
			var env_wiring: Object = (main.get("play_wiring") as Object).get("environment")
			var street: Object = (env_wiring.get("environment") as Object).get("street_lights")
			print("works_shots %s: primitives %d with the site, %d without; floods %d; real street lights lit %d" % [tag, prims_with, prims_without, int(stats.get("floods", 0)), int(street.call("lit_lights"))])
			print("works_shots %s: %s; site %d %s road %d (%s) at %s, %.0f m from the camera; frame draw calls %d with the site, %d without; the site's own %d; figures %d" % [path, error_string(err), s.id, s.kind, s.road_id, s.road_kind, s.centre, camera.global_position.distance_to(view.global_position), with_site, without, int(works.call("draw_calls_of", view, camera.global_position.distance_to(view.global_position))), int(stats.get("figures", 0))])
			# From above the open side of the road (6 m up), looking down into the works: the closed
			# lane or footpath, the trench and the hut's front (the barriers hide them at eye height).
			var eye3 := s.point(s.upstream * (s.length / 2.0 + 2.0), s.band.x - 6.0)
			var g3 := float(world.call("drawn_ground_y", _scene(eye3, 0.5)))
			camera.global_position = _scene(eye3, g3 + 6.0)
			camera.look_at(_scene(s.point(-s.upstream * 2.0, (s.band.x + s.band.y) * 0.5), g3 + 0.3), Vector3.UP)
			await _frames(20)
			var path3 := "%s_site%d_%s_raised_%s.png" % [out, n, s.kind, tag]
			print("works_shots %s: %s" % [path3, error_string(root.get_texture().get_image().save_png(path3))])
			# At night also the work light, from the far side of the road a little downstream of it.
			if tag != "night":
				continue
			var heads: PackedVector3Array = works.call("flood_points")
			var head := Vector3.INF
			for p in heads:
				if Vector2(p.x, p.z).distance_to(s.centre) < s.length:
					head = p
			if head == Vector3.INF:
				continue
			var foot := Vector2(head.x, head.z)
			var lit := false
			for light: OmniLight3D in street.get("lights") as Array:
				if light.visible and light.position.distance_to(_scene(foot, head.y)) < 0.5:
					lit = true
			var eye2 := foot + s.dir * (-s.upstream * 7.0) + s.normal() * s.side * -(s.half_width + 1.0)
			var g2 := float(world.call("drawn_ground_y", _scene(eye2, 0.5)))
			camera.global_position = _scene(eye2, g2 + 1.7)
			camera.look_at(_scene(foot, head.y - 2.6), Vector3.UP)
			await _frames(20)
			var path2 := "%s_site%d_%s_flood_night.png" % [out, n, s.kind]
			var err2 := root.get_texture().get_image().save_png(path2)
			print("works_shots %s: %s; a real light burns at the work light: %s" % [path2, error_string(err2), lit])
	quit(0)
