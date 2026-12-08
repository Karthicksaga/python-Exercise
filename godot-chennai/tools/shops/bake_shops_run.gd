extends Node
## The body of `bake_shops.gd` (see there).

const CITY_PATH := "res://src/game_world/city/city_world.tscn"
const START_OUT := "res://data/shops/start_shops.json"
const BUNKS_OUT := "res://data/shops/petrol_bunks.json"
## Kinds given to the start streets, in order (nearest bays first).
const FIRST: Array[StringName] = [&"fruit", &"tea", &"juice", &"vegetables", &"snacks", &"grocery", &"medical", &"mobile", &"fish", &"carrom"]
const SECOND: Array[StringName] = [&"bakery", &"flowers", &"textiles", &"hardware", &"salon", &"tailor", &"books", &"footwear", &"repair"]
## Chosen bays stand at least this far apart, metres (so they spread along the street).
const SPREAD := 7.0
## A bunk's forecourt keeps this gap to its road's edge (the footpath), metres.
const VERGE := 1.0
## A mapped station is used only if its forecourt centre stays this near the mapped point, metres.
const NEAR_POINT := 30.0
## The start-street bunk is searched within this distance of the start, metres.
const START_BUNK := 600.0

var source: RegionalWorldSource


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	await get_tree().process_frame
	source = RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		get_tree().quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
	get_tree().root.add_child(city)
	await city.call("setup", source)
	var streamer := city.get("streamer") as ChunkStreamer
	streamer.set_process(false)
	streamer.set_physics_process(false)
	var spawn: Vector2 = (city.get("spawn") as Dictionary)["point"]
	print("bake_shops: start %s" % spawn)
	var only := _arg("only", "")
	if only != "bunks":
		_start_shops(streamer.kit, spawn, float(_arg("radius", "260")))
	if only != "shops":
		_bunks(spawn)
	get_tree().quit(0)


# --- start shops ---------------------------------------------------------------------------------

func _start_shops(kit: ChunkBuilder.Kit, spawn: Vector2, radius: float) -> void:
	OpenFronts.use_table(OpenFronts.new())
	OpenFronts.collect_candidates = true
	var found: Array[Array] = []
	for cell in source.chunks_near(spawn, radius + 40.0):
		var out := ChunkBuilder.build(kit, cell)
		if out.error != "":
			continue
		for s in out.shop_spots:
			var d := s.at.distance_to(spawn)
			if d <= radius:
				found.append([d, s])
	OpenFronts.collect_candidates = false
	OpenFronts.use_table(null)
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	print("bake_shops: %d open-able bays within %d m" % [found.size(), int(radius)])
	var chosen: Array[OpenFronts.Spot] = []
	var rows: Array[Dictionary] = []
	for kind in FIRST + SECOND:
		for f in found:
			var s := f[1] as OpenFronts.Spot
			var ok := true
			for c in chosen:
				if c.key() == s.key() or c.at.distance_to(s.at) < SPREAD:
					ok = false
					break
			if not ok:
				continue
			chosen.append(s)
			rows.append({"kind": String(kind), "building": s.building, "wall": s.wall, "bay": s.bay, "x": snappedf(s.at.x, 0.01), "z": snappedf(s.at.y, 0.01), "distance": snappedf(float(f[0]), 0.1)})
			break
	print("bake_shops: %d start shops: %s" % [rows.size(), ", ".join(rows.map(func(r: Dictionary) -> String: return "%s %.0f m" % [r["kind"], r["distance"]]))])
	_write(START_OUT, {"format": 1, "note": "Open shop bays of the start streets given a kind (G-1700), written by tools/shops/bake_shops.gd from the game's own chunk builds; x, z and distance (from the start) are for reading only.", "start": [snappedf(spawn.x, 0.01), snappedf(spawn.y, 0.01)], "shops": rows})


# --- petrol bunks --------------------------------------------------------------------------------

func _bunks(spawn: Vector2) -> void:
	var rows: Array[Dictionary] = []
	var points: Array[Vector2] = []
	for tile: Vector2i in source.tiles:
		for p: Place in source.tiles[tile].pois:
			if p.kind == &"fuel":
				points.append(p.position)
	var near_start := false
	for p in points:
		var fit := _fit_near(p)
		if fit.is_empty():
			continue
		rows.append(fit)
		if Vector2(float(fit["x"]), float(fit["z"])).distance_to(spawn) <= START_BUNK:
			near_start = true
	print("bake_shops: %d of %d fuel stations have room for a forecourt" % [rows.size(), points.size()])
	if not near_start:
		var extra := _start_bunk(spawn)
		if not extra.is_empty():
			rows.append(extra)
			print("bake_shops: start bunk at %.0f, %.0f (%.0f m from the start)" % [float(extra["x"]), float(extra["z"]), Vector2(float(extra["x"]), float(extra["z"])).distance_to(spawn)])
		else:
			printerr("bake_shops: no room for a bunk near the start")
	_write(BUNKS_OUT, {"format": 1, "note": "Petrol bunk forecourts (G-1711), written by tools/shops/bake_shops.gd: the OpenStreetMap fuel stations (amenity=fuel) with room beside their road, and one added on the start streets (mapped false). Forecourt sizes and layouts are estimated.", "bunks": rows})


## A forecourt for the station mapped at `p`: beside the nearest carriageway, front to the road.
func _fit_near(p: Vector2) -> Dictionary:
	var near := _nearest_road(p, 60.0)
	if near.is_empty():
		return {}
	var c: Vector2 = near["point"]
	var road: Road = near["road"]
	var along: Vector2 = near["along"]
	var out := p - c
	if out.length() < 0.5:
		out = Vector2(-along.y, along.x)
	out = out.normalized()
	for size: StringName in [&"full", &"compact"]:
		var half: Vector2 = PetrolBunks.HALF[size]
		for slide: float in [0.0, 4.0, -4.0, 8.0, -8.0, 12.0, -12.0]:
			var centre := c + along * slide + out * (road.width * 0.5 + VERGE + half.y)
			if centre.distance_to(p) > NEAR_POINT:
				continue
			var n := -out
			var yaw := atan2(n.x, n.y)
			if _free(centre, yaw, half):
				return {"x": snappedf(centre.x, 0.01), "z": snappedf(centre.y, 0.01), "yaw": snappedf(yaw, 0.0001), "size": String(size), "mapped": true}
	return {}


## A bunk on the start streets: walks the roads near the start on both sides and takes the free
## forecourt nearest the start.
func _start_bunk(spawn: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for road in source.roads_near(spawn, START_BUNK):
		if road.kind == &"footway" or road.tunnel or road.is_raised() or road.width < 6.0:
			continue
		for i in road.points.size() - 1:
			var a := road.points[i]
			var b := road.points[i + 1]
			var seg := b - a
			var length := seg.length()
			if length < 1.0:
				continue
			var along := seg / length
			var t := 8.0
			while t < length - 8.0:
				var c := a + along * t
				t += 12.0
				var d := c.distance_to(spawn)
				if d > START_BUNK or d >= best_d or d < 40.0:
					continue
				for side: float in [1.0, -1.0]:
					var out := Vector2(-along.y, along.x) * side
					var half: Vector2 = PetrolBunks.HALF[&"full"]
					var centre := c + out * (road.width * 0.5 + VERGE + half.y)
					var n := -out
					var yaw := atan2(n.x, n.y)
					if _free(centre, yaw, half):
						best_d = d
						best = {"x": snappedf(centre.x, 0.01), "z": snappedf(centre.y, 0.01), "yaw": snappedf(yaw, 0.0001), "size": "full", "mapped": false}
						break
	return best


## The nearest carriageway point to `p`: {road, point, along} (empty when none within `radius`).
func _nearest_road(p: Vector2, radius: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := radius
	for road in source.roads_near(p, radius):
		if road.kind == &"footway" or road.tunnel or road.is_raised():
			continue
		for i in road.points.size() - 1:
			var a := road.points[i]
			var b := road.points[i + 1]
			var c := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := c.distance_to(p)
			if d < best_d and a.distance_to(b) > 0.5:
				best_d = d
				best = {"road": road, "point": c, "along": (b - a).normalized()}
	return best


## No building and no carriageway on the forecourt (rectangle `half` about `centre`, turned `yaw`).
func _free(centre: Vector2, yaw: float, half: Vector2) -> bool:
	var n := Vector2(sin(yaw), cos(yaw))
	var right := Vector2(n.y, -n.x)
	var samples: Array[Vector2] = []
	var x := -half.x
	while x <= half.x + 0.01:
		var z := -half.y
		while z <= half.y + 0.01:
			samples.append(centre + right * x + n * z)
			z += 1.0
		x += 1.0
	for cell in source.chunks_near(centre, half.length() + 5.0):
		for b: Building in _buildings_of(cell):
			for s in samples:
				if Geometry2D.is_point_in_polygon(s, b.outline):
					return false
	for road in source.roads_near(centre, half.length() + 30.0):
		if road.kind == &"footway" or road.tunnel or road.is_raised():
			continue
		for i in road.points.size() - 1:
			for s in samples:
				if Geometry2D.get_closest_point_to_segment(s, road.points[i], road.points[i + 1]).distance_to(s) < road.width * 0.5 + 0.3:
					return false
	return true


var _chunks: Dictionary[Vector2i, Array] = {}


func _buildings_of(cell: Vector2i) -> Array:
	if not _chunks.has(cell):
		var chunk := source.read_chunk(cell)
		if chunk != null:
			source.apply_fusion(chunk)
		_chunks[cell] = chunk.buildings if chunk != null else []
	return _chunks[cell]


func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, " ") + "\n")
	f.close()
	print("bake_shops: wrote %s" % path)
