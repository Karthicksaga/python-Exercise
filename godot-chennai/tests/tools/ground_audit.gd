extends SceneTree
## Measures the foot-to-ground error of everyone drawn in the streamed city round a place: the
## streets (`CityWorld`), their life (`CityLife`: walkers, crowd people, the realistic NPCs) and a
## player body, against the triangles actually drawn (`MeshProbe`), not against any height rule.
## For each figure: error_now = figure origin y - drawn ground top under it; and error_old, the
## error the placement before G-530 would have had (walkers and crowd lifted 12 cm beside any
## main road, else 0; NPCs and the player on the physics plane). Traffic vehicles too: the road
## point under each view, old = without its lift onto the drawn carriageway (G-913).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/ground_audit.gd \
##       -- [--at=x,z] [--hour=18] [--samples=5] [--every=3] [--out=path.png]
##
## With a display (not headless) and --out, saves a screenshot of the place at the end.
## Prints `ground_audit …` lines: counts, mean and worst errors by kind, and the worst cases.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"
## Tolerance a foot can be off the surface before it reads as floating or sinking, metres.
const TOL := 0.03


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


var _tris: Dictionary[int, PackedVector3Array] = {}


func _run() -> void:
	await process_frame
	var hour := float(_arg("hour", "18"))
	var samples := int(_arg("samples", "5"))
	var every := float(_arg("every", "3"))
	var out := _arg("out", "")
	var source: WorldSource = FileWorldSource.new()
	if RegionalWorldSource.available() and _arg("world", "v2") != "v1":
		source = RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
	root.add_child(city)
	await city.call("setup", source)
	var spawn: Dictionary = city.get("spawn")
	var point: Vector2 = spawn["point"]
	var heading: float = spawn["heading"]
	var at_arg := _arg("at", "")
	if at_arg != "":
		var parts := at_arg.split(",")
		point = Vector2(float(parts[0]), float(parts[1]))
		heading = float((city.call("nearest_road_point", point) as Dictionary).get("heading", 0.0))
	city.call("look_at_world", point, heading, 11.0, 3.6)
	(city.get("streamer") as Node).call("fill_now")
	await city.call("wait_ready_around", point)
	var origin: Node = root.get_node("/root/WorldOrigin")
	# A player body standing at the place, its figure lifted as in the game.
	var body: Node = (load("res://src/player/player_controller.gd") as GDScript).new()
	body.set("input", (load("res://src/player/player_input.gd") as GDScript).new())
	city.add_child(body)
	(body as Node3D).global_position = origin.call("to_scene", point, 0.1)
	body.set("ground_lift", Callable(city, "drawn_ground_y"))
	await body.call("load_figure")
	var life: Node3D = (load("res://src/app/city_life/city_life.gd") as GDScript).call("make", city, body)
	life.set("hour_override", hour)
	city.add_child(life)
	var e: String = await life.call("prepare", point)
	if e != "":
		printerr(e)
		quit(1)
		return
	print("ground_audit: life ready at %s, drawn-ground patches %d" % [point, (city.get("drawn_ground") as RefCounted).get("patch_count")])
	for i in 60 * 15:
		await physics_frame
	var heights: RefCounted = (load("res://src/game_world/infra/road_heights.gd") as GDScript).call("create", city.get("layouts"))
	var streamer: Node = city.get("streamer")
	var rows: Array[Dictionary] = []
	for s in samples:
		var pool: Node3D = life.get("pool")
		var by_key: Dictionary = pool.get("_by_key")
		for key: int in by_key:
			var fig: Node3D = by_key[key]
			if not fig.visible or key < -100000 - 100000 or (key < 0 and key > -100000):
				continue  # drivers sit in vehicles; railway passengers are the railway's
			var kind := "walker" if key < 0 else "crowd"
			var p := fig.global_position
			var top := _top(streamer, source, origin, p)
			if top == -INF:
				continue
			var world: Vector2 = origin.call("to_world", p)
			var old_y := float(heights.call("footpath_height_at", world)) if p.y < 0.05 + float(heights.call("footpath_height_at", world)) + 0.2 else p.y
			rows.append({"kind": kind, "key": key, "pos": world, "y": p.y, "top": top, "now": p.y - top, "old": old_y - top})
		for npc: Node3D in life.get("npcs") as Array:
			var model: Node3D = npc.get("model_root")
			if model == null:
				continue
			var p := model.global_position
			var top := _top(streamer, source, origin, p)
			if top == -INF:
				continue
			rows.append({"kind": "npc", "key": npc.get_instance_id(), "pos": origin.call("to_world", p), "y": p.y, "top": top, "now": p.y - top, "old": npc.global_position.y - top})
		# Traffic vehicles: the road point under the view (its origin less its ride height), against
		# the drawn carriageway; old = without the lift onto the drawn surface (G-913).
		var lifts: Dictionary = life.get("_lift_cache") if life.get("_lift_cache") != null else {}
		var vi := 0
		for v: Node3D in life.get("views") as Array:
			vi += 1
			if not v.visible or not v.is_inside_tree():
				continue
			var contact := v.global_position.y - float(v.call("ride_height"))
			var p := Vector3(v.global_position.x, contact, v.global_position.z)
			var top := _top(streamer, source, origin, p)
			if top == -INF:
				continue
			var lift := (lifts.get(vi - 1, Vector3.ZERO) as Vector3).z
			rows.append({"kind": "vehicle", "key": vi - 1, "pos": origin.call("to_world", p), "y": contact, "top": top, "now": contact - top, "old": contact - lift - top})
		var figure: Node3D = body.get("figure")
		if figure != null:
			var p := figure.global_position
			var top := _top(streamer, source, origin, p)
			if top != -INF:
				rows.append({"kind": "player", "key": 0, "pos": origin.call("to_world", p), "y": p.y, "top": top, "now": p.y - top, "old": (body as Node3D).global_position.y - top})
		for k in int(every * 60.0):
			await physics_frame
	_report(rows)
	if out != "" and DisplayServer.get_name() != "headless":
		await process_frame
		root.get_texture().get_image().save_png(out)
		print("ground_audit screenshot %s" % out)
	quit(0)


## Top of the drawn ground under a scene point: the chunk under it and its neighbours.
func _top(streamer: Node, source: WorldSource, origin: Node, p: Vector3) -> float:
	var world: Vector2 = origin.call("to_world", p)
	var cell: Vector2i = source.cell_at(world)
	var best := -INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			var b: RefCounted = streamer.call("build_of", c)
			if b == null:
				continue
			var view: Node3D = b.get("view")
			if view == null or not view.is_inside_tree():
				continue
			var id := view.get_instance_id()
			if not _tris.has(id):
				_tris[id] = MeshProbe.flat_triangles_under(view)
			best = maxf(best, MeshProbe.top_of_flat(_tris[id], Vector2(p.x, p.z), p.y - 1.5, p.y + 0.6))
	return best


func _report(rows: Array[Dictionary]) -> void:
	var kinds: Array[String] = ["walker", "crowd", "npc", "player", "vehicle"]
	for kind in kinds:
		var n := 0
		var sum_now := 0.0
		var sum_old := 0.0
		var worst_now := 0.0
		var worst_old := 0.0
		var off_now := 0
		var off_old := 0
		for r: Dictionary in rows:
			if String(r["kind"]) != kind:
				continue
			n += 1
			var now := float(r["now"])
			var old := float(r["old"])
			sum_now += absf(now)
			sum_old += absf(old)
			if absf(now) > absf(worst_now):
				worst_now = now
			if absf(old) > absf(worst_old):
				worst_old = old
			if absf(now) > TOL:
				off_now += 1
			if absf(old) > TOL:
				off_old += 1
		if n == 0:
			print("ground_audit %s: none measured" % kind)
			continue
		print("ground_audit %s n=%d now: mean_abs=%.1f cm worst=%+.1f cm off_by_more_than_%d_cm=%d | old placement: mean_abs=%.1f cm worst=%+.1f cm off=%d" % [kind, n, sum_now / n * 100.0, worst_now * 100.0, int(TOL * 100.0), off_now, sum_old / n * 100.0, worst_old * 100.0, off_old])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a["now"])) > absf(float(b["now"])))
	print("ground_audit worst now:")
	for r: Dictionary in rows.slice(0, 8):
		print("    %s key=%d at %s y=%.3f top=%.3f now=%+.1f cm old=%+.1f cm" % [r["kind"], r["key"], r["pos"], r["y"], r["top"], float(r["now"]) * 100.0, float(r["old"]) * 100.0])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a["old"])) > absf(float(b["old"])))
	print("ground_audit worst old:")
	for r: Dictionary in rows.slice(0, 5):
		print("    %s key=%d at %s old=%+.1f cm now=%+.1f cm" % [r["kind"], r["key"], r["pos"], float(r["old"]) * 100.0, float(r["now"]) * 100.0])
