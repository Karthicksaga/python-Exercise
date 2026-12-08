extends SceneTree
## Measures what the chunk build really draws and collides on a carriageway or in the railway's
## corridor, apart from buildings (G-700): trees and plants, lamp and wire poles, masts, bus
## shelters, street props, chevrons, kilometre stones, and (whatever made them) every vertex of the
## chunk's merged street-object mesh and of its solid colliders. Whole chunks are built with the
## game's own `ChunkBuilder.build` and the game's kit (`CityWorld.setup`), then read back.
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/obstruction_props_audit.gd \
##       -- --out=file.json [--rule=0|1] [--route=train|bus] [--sample=41] [--tiles=3_5,3_6] [--max=400]
##
## --route=train: every chunk the Beach - Tambaram line runs through; --route=bus: every chunk of
## bus route 21G; --sample=N: about one chunk in N of the listed tiles (all tiles when none given).
## "On the road": more than MARGIN inside a carriageway's edge at street level (a raised median's
## strip counts apart); "on the rail": within `Clearway.RAIL_HARD` of a drawn track's centre.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"
## A thing may reach this far inside the kerb line before it counts (kerb stones, pole feet), metres.
const MARGIN := 0.3
## Vertices between these heights above the street count (things a car or a walker meets), metres.
const LOW := 0.4
const HIGH := 4.2
## Vertices of one thing fall in one square of this side, metres.
const THING := 1.5


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _bump(d: Dictionary, key: String, by: int = 1) -> void:
	d[key] = int(d.get(key, 0)) + by


var _clear: Clearway
var _counts: Dictionary = {}
var _cases: Array[Dictionary] = []


## 0 clear, 1 on a carriageway, 2 in a raised median's strip (and on no other road), 3 on a deck's
## carriageway at the deck's height. `y` is the height above the ground.
func _on_road(layout: CityLayout, p: Vector2, y: float) -> int:
	var worst := 0
	for code in layout.segments_in(Rect2(p, Vector2.ZERO).grow(24.0)):
		var road := layout.roads[code >> 16]
		if road.kind == &"footway" or road.tunnel:
			continue
		var i := code & 0xffff
		var a := road.points[i]
		var ab := road.points[i + 1] - a
		var len2 := ab.length_squared()
		if len2 < 1e-9:
			continue
		var u := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var d := (a + ab * u).distance_to(p)
		if d >= road.width / 2.0 - MARGIN:
			continue
		var lift := road.height_at(i, u) if road.is_raised() else 0.0
		if lift >= Clearway.RAISED:
			if y > lift - Clearway.ROAD_DECK_UNDER and y < lift + HIGH:
				worst = maxi(worst, 3)
			continue
		if y - lift < LOW or y - lift > HIGH:
			continue
		if StreetFurniture.has_median(road) and d < StreetFurniture.MEDIAN_HALF + 0.45:
			worst = maxi(worst, 2) if worst != 1 else 1
			continue
		return 1
	return worst


func _check(kind: String, layout: CityLayout, p: Vector2, y: float, seen: Dictionary) -> void:
	var road := _on_road(layout, p, y)
	var rail := y < 5.0 and _clear.on_rail(p, Clearway.RAIL_HARD, y)
	if road == 0 and not rail:
		return
	var key := "%s:%d:%d" % [kind, floori(p.x / THING), floori(p.y / THING)]
	if seen.has(key):
		return
	seen[key] = true
	if road == 1:
		_bump(_counts, "road:" + kind)
	elif road == 2:
		_bump(_counts, "median:" + kind)
	elif road == 3:
		_bump(_counts, "deck:" + kind)
	if rail:
		_bump(_counts, "rail:" + kind)
	if (road == 1 or rail) and _cases.size() < 4000:
		_cases.append({"kind": kind, "x": snappedf(p.x, 0.1), "z": snappedf(p.y, 0.1), "y": snappedf(y, 0.1), "road": road == 1, "rail": rail})


func _mesh_vertices(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mesh == null:
		return out
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		out.append_array(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	return out


func _run() -> void:
	await process_frame
	var out_path := _arg("out", "")
	var rule := _arg("rule", "0") == "1"
	var route := _arg("route", "")
	var sample := int(_arg("sample", "0"))
	var limit := int(_arg("max", "100000"))
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
	if "clear_ways" in city:
		city.set("clear_ways", rule)
	root.add_child(city)
	await city.call("setup", source)
	var streamer := city.get("streamer") as ChunkStreamer
	streamer.set_process(false)
	streamer.set_physics_process(false)
	var kit := streamer.kit
	_clear = Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	var net := RailNetwork.load_file()
	# Before the rule, the first chunks were built before the railway's index arrived: plants then
	# knew no tracks until `set_rail_index` pruned them, so the index is given either way.
	kit.rail_index = RailIndex.build(net, source.get_grid_origin(), source.get_chunk_size())
	if not rule:
		kit.clearway = null
	var cells: Array[Vector2i] = []
	var have: Dictionary[Vector2i, bool] = {}
	if route == "train":
		var line := net.line("beach-tambaram")
		var s := 0.0
		while s <= line.path.length():
			var cell := source.cell_at(line.path.point_at(s))
			if not have.has(cell):
				have[cell] = true
				cells.append(cell)
			s += 40.0
	elif route == "bus":
		var transit := TransitNetwork.load_dir()
		for r in transit.routes:
			if r.ref != "21G":
				continue
			for i in r.path.size() - 1:
				var n := maxi(1, ceili(r.path[i].distance_to(r.path[i + 1]) / 40.0))
				for k in n + 1:
					var cell := source.cell_at(r.path[i].lerp(r.path[i + 1], float(k) / n))
					if not have.has(cell):
						have[cell] = true
						cells.append(cell)
			break
	else:
		var tiles: Array[Vector2i] = []
		var wanted := _arg("tiles", "")
		if wanted != "":
			for t in wanted.split(","):
				var xy := t.split("_")
				tiles.append(Vector2i(int(xy[0]), int(xy[1])))
		else:
			tiles.assign(source.tiles.keys())
			tiles.sort()
		for tile in tiles:
			for cx in range(tile.x * source.tile_chunks, (tile.x + 1) * source.tile_chunks):
				for cz in range(tile.y * source.tile_chunks, (tile.y + 1) * source.tile_chunks):
					if posmod(cx * 7 + cz * 13, maxi(1, sample)) == 0 and source.cells.has(Vector2i(cx, cz)):
						cells.append(Vector2i(cx, cz))
	if cells.size() > limit:
		cells.resize(limit)
	print("obstruction_props_audit: %d chunks, rule %s" % [cells.size(), rule])
	var started := Time.get_ticks_msec()
	var built := 0
	var build_usec := 0
	for cell in cells:
		kit.layouts.layout_for(cell).all_roads_test = rule
		var out := ChunkBuilder.build(kit, cell)
		if out.error != "" or out.view == null:
			continue
		built += 1
		build_usec += out.usec
		var layout := kit.layouts.layout_for(cell)
		var seen: Dictionary = {}
		_bump(_counts, "n:buildings", out.chunk.buildings.size())
		# Typed lists (who made it).
		for pole in out.furniture.poles:
			_bump(_counts, "n:pole")
			_check("pole", layout, pole.position, 1.0, seen)
		for sh in out.furniture.shelters:
			_bump(_counts, "n:shelter")
			for c in StreetFurniture.shelter_corners(sh):
				_check("shelter", layout, c, 1.0, seen)
		for prop in out.props:
			_bump(_counts, "n:prop")
			for c in StreetProps.corners(prop):
				_check("prop", layout, c, 0.6, seen)
		if out.roads != null:
			for pole in out.roads.poles:
				_bump(_counts, "n:road_pole")
				_check("road_pole_" + String(pole.kind), layout, pole.position, 1.0, seen)
			for post in out.roads.chevrons:
				_bump(_counts, "n:chevron")
				_check("chevron", layout, post.position, 0.9, seen)
			for post in out.roads.stones:
				_bump(_counts, "n:stone")
				_check("stone", layout, post.position, 0.5, seen)
		if out.tree_batch != null:
			for g in out.tree_batch.groups:
				var kind := "plant_" + String(TreeSpecies.kind_of(g.species))
				for i in g.count:
					_bump(_counts, "n:" + kind)
					_check(kind, layout, Vector2(g.local[i].x + out.centre.x, g.local[i].z + out.centre.y), 1.0, seen)
		# Whatever made it: the merged street objects as drawn, and the solid colliders.
		var near := out.view.get_node_or_null("Near")
		var objects := near.get_node_or_null("Objects") as MeshInstance3D if near != null else null
		if objects != null:
			for v in _mesh_vertices(objects.mesh):
				_check("drawn", layout, Vector2(v.x + out.centre.x, v.z + out.centre.y), v.y, seen)
		for body in out.bodies:
			var label := String(body.name).rstrip("0123456789")
			if label in ["Walls", "Decks", "Platforms"]:
				continue
			var shape := (body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
			if shape == null:
				continue
			for v in shape.get_faces():
				_check("solid_" + label, layout, Vector2(v.x + out.centre.x, v.z + out.centre.y), v.y, seen)
		# Free what the build made.
		for body in out.bodies:
			body.free()
		if out.tree_batch != null and not out.tree_batch.is_inside_tree() and out.tree_batch.get_parent() == null:
			out.tree_batch.free()
		out.view.free()
		if built % 50 == 0:
			print("obstruction_props_audit: %d built, %.0f s" % [built, (Time.get_ticks_msec() - started) / 1000.0])
			await process_frame
	var result := {"rule": rule, "route": route, "sample": sample, "chunks": built, "seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"build_ms_mean": build_usec / 1000.0 / maxi(1, built), "margin": MARGIN, "counts": _counts, "cases": _cases}
	print("obstruction_props_audit total: chunks %d, build %.1f ms mean, %s" % [built, build_usec / 1000.0 / maxi(1, built), JSON.stringify(_counts)])
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(result, " "))
		f.close()
	quit(0)
