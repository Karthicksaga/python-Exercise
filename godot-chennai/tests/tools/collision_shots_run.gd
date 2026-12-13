extends Node
## The work of `collision_shots.gd`.

const StationSites := preload("res://src/rail/station_sites.gd")
const EdgeDrops := preload("res://src/game_world/city/edge_drops.gd")

var main: Node
var world: Node3D
var rig: Node3D
var camera: Camera3D
var out: String = "user://collision"


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	if args.has("--before"):
		StationSites.off = true
		EdgeDrops.off = true
	main = (load("res://src/app/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 900:
		var st: StringName = main.get("state")
		if st == &"title" or st == &"play" or st == &"failed":
			break
		await get_tree().physics_frame
	if main.get("state") == &"title":
		main.call("play")
	await _frames(40)
	world = main.get("world")
	rig = main.get("rig")
	camera = Camera3D.new()
	camera.fov = 62.0
	world.add_child(camera)
	var cases_path := ""
	for a in args:
		if a.begins_with("--cases="):
			cases_path = a.trim_prefix("--cases=")
	if cases_path != "":
		await _cases(cases_path)
		return
	# A bus stand's back wall: the player runs into it from behind.
	var catalog: PlaceCatalog = (main.get("places") as Object).get("catalog")
	for s in catalog.sites:
		if s.kind.id == "bus_stand" and s.origin.distance_to(Vector2(3594, -1497)) < 60.0:
			var from := s.to_world(Vector3(17.5, 0, -24.0))
			var to := s.to_world(Vector3(17.5, 0, -16.0))
			await _push(from, to, s.to_world(Vector3(24.0, 0, -27.0)), 2.0, "bus_stand_wall")
	for p in StationLayout.platforms(RailNetwork.load_file()):
		if p.key == "metro-blue-north:20":
			await _look(p.world(0.0, p.middle()), p.world(75.0, p.middle() + 30.0), p.base() + 10.0, p.base(), p.world(10.0, 0.0), "station_toll_gate")
		if p.station.name == "Chetpet" and not p.elevated() and not p.shares_fob:
			var half := RailRules.PLATFORM_LENGTH / 2.0
			var lo := minf(p.near, p.far)
			await _push(p.world(half + 2.0, lo - 1.5), p.world(half - 8.0, p.middle()), p.world(half + 9.0, lo - 4.0), 2.2, "platform_ramp_side")
			await _look(p.world(p.fob_u, p.middle()), p.world(p.fob_u + 45.0, p.fob_to + 18.0), 16.0, 3.0, p.world(p.fob_u, (p.fob_from + p.fob_to) / 2.0), "station_chetpet_stairs")
	await _look(Vector2(-3962.9, 10668.1), Vector2(-3992.0, 10690.0), 18.0, 3.0, Vector2(-3962.9, 10668.1), "chunk_edge_building")
	await _look(Vector2(200, -20), Vector2(40, 60), 1.8, 4.0, Vector2(120, 20), "start_street")


## The sweep's finds (`world_sweep.gd`) tried in the game: [{kind: "car"|"walk", x, z, name}]. A car
## drives along the road through the point; the player walks along the footpath through it.
func _cases(path: String) -> void:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	for item: Variant in list as Array:
		var c: Dictionary = item
		var at := Vector2(float(c["x"]), float(c["z"]))
		var hit: Dictionary = world.call("nearest_road_point", at)
		var heading := float(hit.get("heading", 0.0))
		var dir := Vector2(-sin(heading), -cos(heading))
		var side := Vector2(-dir.y, dir.x)
		var eye := at - dir * 14.0 + side * 9.0
		if String(c["kind"]) == "walk":
			# Along the crowd's footpath line, 1.65 m beyond the kerb point the sweep gave.
			var centre: Vector2 = hit.get("point", at)
			if at.distance_to(centre) > 0.5:
				at += (at - centre).normalized() * 1.65
			await _push(at - dir * 8.0, at + dir * 8.0, at - dir * 14.0 + side * 3.0, 3.0, String(c["name"]))
			continue
		var start := at - dir * 25.0
		rig.call("place", WorldOrigin.to_scene(start + side * 6.0, 0.3), heading)
		await world.call("wait_ready_around", at)
		await _frames(120)
		var v := Vehicle.create(&"hatchback", &"sweep_probe")
		world.add_child(v)
		var down := PhysicsRayQueryParameters3D.create(WorldOrigin.to_scene(start, 8.0), WorldOrigin.to_scene(start, -2.0), PhysicsLayers.WORLD)
		var under := world.get_world_3d().direct_space_state.intersect_ray(down)
		var y := (under["position"] as Vector3).y if not under.is_empty() else 0.0
		v.place(Vector3(WorldOrigin.to_scene(start).x, y, WorldOrigin.to_scene(start).z), heading)
		v.take_controls()
		var slowest_after := INF
		for i in 60 * 6:
			var here := WorldOrigin.to_world(v.global_position)
			var goal := at + dir * 30.0
			var want := atan2(-(goal.x - here.x), -(goal.y - here.y))
			var err := wrapf(want - v.yaw(), -PI, PI)
			v.set_controls(1.0 if v.forward_speed() < 9.0 else 0.0, clampf(-err * 2.5, -1.0, 1.0), 0.0)
			await get_tree().physics_frame
			if (here - start).length() > 15.0:
				slowest_after = minf(slowest_after, v.forward_speed())
		var p := WorldOrigin.to_world(v.global_position)
		print("[shots] %s: car from %s through %s: %.1f m along, now %.1f m/s, slowest past 15 m %.1f m/s, y %.2f" % [c["name"], start, at, (p - start).dot(dir), v.forward_speed(), slowest_after, v.global_position.y])
		# What the car's body touches where it ended (a box a little larger than the car).
		var probe := BoxShape3D.new()
		probe.size = v.type.spec.half_extents * 2.0 + Vector3(0.3, -0.2, 0.3)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = probe
		q.collision_mask = PhysicsLayers.WORLD
		q.exclude = [v.get_rid()]
		q.transform = v.global_transform
		for r in world.get_world_3d().direct_space_state.intersect_shape(q, 6):
			var n := r["collider"] as Node
			print("[shots]   touching %s (%s)" % [n.name if n != null else "?", n.get_parent().name if n != null and n.get_parent() != null else ""])
		var ahead := Vector2(-sin(v.yaw()), -cos(v.yaw()))
		await _shot(p - ahead * 9.0 + Vector2(-ahead.y, ahead.x) * 4.0, v.global_position.y + 4.0, p, v.global_position.y + 0.8, String(c["name"]))
		v.queue_free()
		await _frames(2)


## The player placed at `at`, looked at from `eye`.
func _look(at: Vector2, eye: Vector2, up: float, target_y: float, target: Vector2, name_: String) -> void:
	rig.call("place", WorldOrigin.to_scene(at, target_y + 1.2), 0.0)
	await world.call("wait_ready_around", at)
	await _frames(240)
	await _shot(eye, up, target, target_y, name_)


## The player runs from `at` towards `goal` for two seconds.
func _push(at: Vector2, goal: Vector2, eye: Vector2, up: float, name_: String) -> void:
	rig.call("place", WorldOrigin.to_scene(at, 0.3), 0.0)
	await world.call("wait_ready_around", at)
	await _frames(240)
	var d := (goal - at).normalized()
	var body: PlayerController = rig.get("body")
	rig.set("reads_devices", false)
	rig.call("place", WorldOrigin.to_scene(at, 0.3), atan2(-d.x, -d.y))
	for i in 120:
		body.input = PlayerInput.make(Vector2(0, 1), atan2(-d.x, -d.y), false, true)
		await get_tree().physics_frame
	body.input = PlayerInput.new()
	var p := WorldOrigin.to_world(body.global_position)
	print("[shots] %s: started %s, aimed %s, stopped at %s (%.2f m on), y %.2f" % [name_, at, goal, p, at.distance_to(p), body.global_position.y])
	await _shot(eye, up, p, 1.0, name_)
	rig.set("reads_devices", true)


func _shot(eye: Vector2, up: float, target: Vector2, target_y: float, name_: String) -> void:
	camera.global_position = WorldOrigin.to_scene(eye, up)
	camera.look_at(WorldOrigin.to_scene(target, target_y))
	camera.make_current()
	await _frames(30)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name_])
	print("[shots] %s" % name_)
