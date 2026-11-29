extends SceneTree
## Rides a route bus in the real game as a passenger and measures what the bus passes through
## (G-700): every physics step the bus's box is tested against the world's solid bodies (building
## walls, tree trunks, poles and props, mapped solids), and the seconds inside each kind are
## counted, with the places. Headless is enough (physics and streaming run without a picture):
##
##     godot --headless --fixed-fps 60 --audio-driver Dummy --path . --script res://tests/tools/bus_ride_probe.gd \
##       -- --start=play [--seconds=150] [--no-clear-ways] [--out=file.json]
##
## Prints `bus_ride_probe …` lines. `--no-clear-ways` runs the game as it was before the rule.

const MAIN := "res://src/app/main.tscn"
## The bus's box, half sizes in metres (a little inside the body, so brushing a kerb does not count).
const HALF := Vector3(1.05, 1.1, 5.0)

var main: Node


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call() == true:
			return true
		await physics_frame
	return false


func _run() -> void:
	var seconds := float(_arg("seconds", "150"))
	await process_frame
	Engine.max_physics_steps_per_frame = 30
	main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 60 * 20:
		if main.get("state") == &"play":
			break
		if main.get("state") == &"title":
			main.call("play")
		if main.get("state") == &"failed":
			print("bus_ride_probe: loading failed")
			quit(1)
			return
		await physics_frame
	print("bus_ride_probe: play")
	var transit: Object = main.get("transit")
	var world: Object = main.get("world")
	var rig: Object = main.get("rig")
	var origin: Object = root.get_node("/root/WorldOrigin")
	var missions: Object = transit.get("missions")
	if missions != null and missions.get("session") != null:
		((missions.get("session") as Object).get("runner") as Object).call("earn", 500.0)
	var spawn: Dictionary = world.get("spawn")
	var here: Vector2 = spawn["point"]
	# --at=x,z: ride from the served stop nearest that place instead of the start.
	var at_arg := _arg("at", "")
	if at_arg != "":
		here = Vector2(float(at_arg.split(",")[0]), float(at_arg.split(",")[1]))
	var best: Object = null
	var bd := INF
	for s: Object in (transit.get("network") as Object).get("stops") as Array:
		var routes: PackedInt32Array = s.get("routes")
		var pos: Vector2 = s.get("position")
		if not routes.is_empty() and pos.distance_to(here) < bd:
			bd = pos.distance_to(here)
			best = s
	if best == null:
		print("bus_ride_probe: no served stop")
		quit(1)
		return
	var stop_at: Vector2 = best.get("position")
	origin.call("recentre", stop_at.x, stop_at.y)
	rig.call("place", origin.call("to_scene", stop_at + Vector2(6, 3), 0.3), 0.0)
	await _until(func() -> bool: return world.call("world_ready_around", stop_at, 80.0) == true, 60 * 240)
	rig.call("place", origin.call("to_scene", stop_at + Vector2(6, 3), 0.3), 0.0)
	if not await _until(func() -> bool: return int(transit.call("bus_to_board")) >= 0, 60 * 400):
		print("bus_ride_probe: no bus came to the stop at %s" % stop_at)
		quit(1)
		return
	var id := int(transit.call("bus_to_board"))
	transit.call("board", id)
	await _until(func() -> bool: return transit.call("boarding") != true, 60 * 60)
	var views: Array = (main.get("life") as Object).get("views")
	var bus := views[id] as Node3D
	print("bus_ride_probe: aboard bus %d at %s" % [id, stop_at])
	var shape := BoxShape3D.new()
	shape.size = HALF * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	var inside: Dictionary = {}
	var places: Array[Dictionary] = []
	var ridden := 0.0
	var moved := 0.0
	var last := bus.global_position
	var dt := 1.0 / 60.0
	for step in int(seconds * 60.0):
		await physics_frame
		if not is_instance_valid(bus):
			break
		ridden += dt
		moved += bus.global_position.distance_to(last)
		last = bus.global_position
		query.transform = Transform3D(bus.global_basis.orthonormalized(), bus.global_position + Vector3(0, HALF.y + 0.5, 0))
		var kinds: Dictionary = {}
		for hit: Dictionary in root.world_3d.direct_space_state.intersect_shape(query, 24):
			var body := hit["collider"] as Node
			if body == null:
				continue
			var label := String(body.name).rstrip("0123456789")
			if label == "Ground" or label == "Decks":
				continue
			kinds[label] = true
		for label: String in kinds:
			inside[label] = float(inside.get(label, 0.0)) + dt
			var at: Vector2 = origin.call("to_world", bus.global_position)
			if places.size() < 200 and (places.is_empty() or (places[places.size() - 1]["kind"] != label or Vector2(float(places[places.size() - 1]["x"]), float(places[places.size() - 1]["z"])).distance_to(at) > 15.0)):
				places.append({"kind": label, "x": snappedf(at.x, 0.1), "z": snappedf(at.y, 0.1), "t": snappedf(ridden, 0.1)})
	print("bus_ride_probe: rode %.0f s, %.0f m; seconds with the bus's box inside: %s" % [ridden, moved, JSON.stringify(inside)])
	for p: Dictionary in places.slice(0, 30):
		print("bus_ride_probe: %s at %s, %s (t %.0f s)" % [p["kind"], p["x"], p["z"], float(p["t"])])
	var out := _arg("out", "")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify({"seconds": ridden, "metres": moved, "inside": inside, "places": places}, " "))
		f.close()
	quit(0)
