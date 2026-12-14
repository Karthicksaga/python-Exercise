extends SceneTree
## Pictures of the places (G-550) in the real game: starts `main.tscn` straight into play, puts the
## player at a place, waits until the streets, the place and its people are in, and photographs it
## from the street and from where the player stands at a good (the label and the ACTION button).
## Needs a display (Compatibility renderer); not a test; output is not committed.
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 1830x824 --script res://tests/tools/places_shot.gd -- \
##       --out=<folder>/places --kinds=tea_kadai,coffee_mess,market_shed [--hour=10]
##
## For each kind the site nearest the start is used. Prints the draw calls of each picture.

const MAIN := "res://src/app/main.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


## World metres to the scene through the `WorldOrigin` autoload (a tool script cannot name it).
func _scene(p: Vector2, y: float) -> Vector3:
	return root.get_node("/root/WorldOrigin").call("to_scene", p, y) as Vector3


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var out := _arg("out", "user://places")
	var kinds := _arg("kinds", "tea_kadai,coffee_mess,market_shed,beach_stalls,bus_stand,park").split(",")
	var hour := float(_arg("hour", "10.0"))
	await process_frame
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 900:
		var st: StringName = main.get("state")
		if st == &"title" or st == &"play" or st == &"failed":
			break
		await physics_frame
	if main.get("state") == &"failed":
		printerr("places_shot: loading failed")
		quit(1)
		return
	if main.get("state") == &"title":
		main.call("play")
	await _frames(30)
	var game_loop: Node = root.get_node_or_null("/root/GameLoop")
	if game_loop != null and game_loop.get("clock") != null:
		(game_loop.get("clock") as RefCounted).set("hour", hour)
	var layer: Object = main.get("places")
	var world: Node3D = main.get("world")
	var rig: Node3D = main.get("rig")
	if layer == null or layer.get("catalog") == null:
		printerr("places_shot: no places layer")
		quit(1)
		return
	var camera := Camera3D.new()
	camera.fov = 62.0
	world.add_child(camera)
	var start: Vector2 = (world.get("spawn") as Dictionary)["point"]
	var catalog: RefCounted = layer.get("catalog")
	var sites: Array = catalog.get("sites")
	for kind: String in kinds:
		var best: PlaceCatalog.Site = null
		for s: PlaceCatalog.Site in sites:
			if s.kind.id == kind and (best == null or s.centre().distance_to(start) < best.centre().distance_to(start)):
				best = s
		if best == null:
			print("places_shot: no %s" % kind)
			continue
		# The player on the pavement in front of the place, facing it.
		var r := best.kind.rect
		var front := best.to_world(Vector3(r.get_center().x, 0, -r.position.y + 2.0))
		var inward := best.to_world(Vector3(r.get_center().x, 0, -r.get_center().y)) - front
		rig.call("place", _scene(front, 0.3), atan2(-inward.x, -inward.y))
		await world.call("wait_ready_around", front)
		var ok := false
		for i in 60 * 60:
			var views: Dictionary = layer.get("views")
			if views.has(best.id) and int((views[best.id] as Node).call("figure_count")) >= mini(best.kind.people.size(), 6):
				ok = true
				break
			await physics_frame
		await _frames(90)
		var view: Node = (layer.get("views") as Dictionary).get(best.id)
		print("places_shot: %s %d at %s (%s / %s) shown %s, %d figures" % [kind, best.id, best.origin, best.name_en, best.name_ta, ok, int(view.call("figure_count")) if view != null else 0])
		# 1. From across the street, eye height, the whole front.
		var back := clampf(r.size.x * 0.75, 9.0, 30.0)
		var eye := best.to_world(Vector3(r.get_center().x + r.size.x * 0.18, 0, -r.position.y + back))
		var at := best.to_world(Vector3(r.get_center().x, 0, -r.get_center().y))
		await _shot(world, camera, eye, 1.7, at, 1.4, "%s_%s_street.png" % [out, kind])
		# 2. Inside or at the counter, looking at the people and the goods.
		var mid := best.to_world(Vector3(r.get_center().x, 0, -(r.position.y + r.size.y * 0.25)))
		var deep := best.to_world(Vector3(r.get_center().x - r.size.x * 0.2, 0, -(r.position.y + r.size.y * 0.75)))
		await _shot(world, camera, mid, 1.6, deep, 1.0, "%s_%s_inside.png" % [out, kind])
		# 3. The player at the first good: the label and the button.
		if not best.kind.goods.is_empty():
			var g := best.kind.goods[0]
			# The buyer's side of the counter: away from the sellers.
			var stand := best.to_world(g.at + Vector3(0.3, 0, 1.1))
			var other := best.to_world(g.at + Vector3(0.3, 0, -1.1))
			var gap_a := INF
			var gap_b := INF
			for p: PlaceCatalog.Person in best.kind.people:
				if p.role == &"vendor":
					gap_a = minf(gap_a, best.to_world(p.at).distance_to(stand))
					gap_b = minf(gap_b, best.to_world(p.at).distance_to(other))
			if gap_b > gap_a:
				stand = other
			var gw := best.to_world(g.at)
			rig.call("place", _scene(stand, 0.3), atan2(-(gw - stand).x, -(gw - stand).y))
			await _frames(40)
			camera.current = false
			((rig.get("camera") as Node).get("camera") as Camera3D).make_current()
			await _frames(30)
			await _save("%s_%s_buy.png" % [out, kind])
			var good: PlaceCatalog.Good = layer.get("good")
			var context: ActionContext = (rig.get("controls") as Node).get("action_context")
			print("places_shot: at the good: %s, button '%s'" % [good.item if good != null else "-", context.label()])
		# 4. A ride: the player buys it at the ticket spot and is photographed from the follow camera.
		if best.kind.ride != null and view != null:
			var ride: PlaceCatalog.Ride = best.kind.ride
			var entry := best.to_world(ride.entry)
			rig.call("place", _scene(entry, 0.3), best.yaw + ride.entry_yaw)
			await _frames(30)
			# A new game has no money: give the player enough for the ride (a picture tool, not play).
			var missions: Node = main.find_child("MissionsLayer", false, false)
			if missions != null and missions.get("session") != null:
				((missions.get("session") as RefCounted).get("runner") as RefCounted).call("earn", 500.0)
			var started: bool = layer.call("start_ride", view)
			await _frames(60 * 6)
			((rig.get("camera") as Node).get("camera") as Camera3D).make_current()
			await _frames(10)
			await _save("%s_%s_riding.png" % [out, kind])
			print("places_shot: ride started %s, riders %d" % [started, (view.get("riders") as PackedInt32Array).size()])
			await _frames(60 * int(ride.seconds))
			print("places_shot: ride over, riding = %s" % [layer.get("riding")])
		var animals: Node = main.get("animals")
		if animals != null:
			print("places_shot: animals %s" % [animals.get("stats")])
			# 5. The nearest dog and pony up close, if any are out on this sand.
			for want: String in ["Dog", "Horse"]:
				for c in animals.get_children():
					if c.get_child_count() > 0 and String(c.get_child(0).name) == want:
						var beast := c as Node3D
						var fwd := -beast.global_basis.z
						var side := beast.global_basis.x
						camera.global_position = beast.global_position + fwd * 3.2 + side * 2.0 + Vector3(0, 1.1 if want == "Dog" else 1.8, 0)
						camera.look_at(beast.global_position + Vector3(0, 0.35 if want == "Dog" else 1.0, 0), Vector3.UP)
						camera.make_current()
						await _frames(15)
						await _save("%s_%s_%s.png" % [out, kind, want.to_lower()])
						break
	quit(0)


func _shot(world: Node3D, camera: Camera3D, eye: Vector2, eye_y: float, at: Vector2, at_y: float, path: String) -> void:
	var ground := float(world.call("drawn_ground_y", _scene(eye, 0.5)))
	camera.global_position = _scene(eye, ground + eye_y)
	camera.look_at(_scene(at, ground + at_y), Vector3.UP)
	camera.make_current()
	await _frames(20)
	await _save(path)


func _save(path: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	print("places_shot %s: %s, %d draw calls" % [path, error_string(img.save_png(path)), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
