extends SceneTree
## Plans where the built hospitals stand (G-1350) and writes `assets/buildings/hospital/sites.json`.
## For each target (a mapped hospital point near the start, and the game's own hospital place) it
## tries the compound (`HospitalSites.FRONT` x `DEPTH`) along every road within `REACH`, on both
## sides, behind the footpath. A candidate must stay off every carriageway, the railway and water,
## must not hold a police station, a landmark or any place, parking spot or mission point of the
## game, and must not remove a temple, school or station building; the winner has the front gate
## nearest the target and removes the least mapped building area. Run again when the world data
## changes:
##
##     godot --headless --audio-driver Dummy --path . --script res://tools/places/plan_hospitals.gd

## [target x, target z, id, content place id ("" none), board name en, board name ta]
const TARGETS: Array[Array] = [
	[320.5, 55.7, "hospital-start", "", "GOVERNMENT HOSPITAL", "அரசு மருத்துவமனை"],
	[3581.6, 179.4, "hospital-sugam", "hospital", "SUGAM HOSPITAL", "சுகம் மருத்துவமனை"],
]
const REACH := 220.0
const STEP := 4.0
const KEEP_USES: Array[StringName] = [&"religious", &"school", &"transport"]
const OUT := "res://assets/buildings/hospital/sites.json"

var source: RegionalWorldSource
var layouts: CityLayouts
var clearway: Clearway
var landmarks: Array[LandmarkSpec] = []
var police := PackedVector2Array()
var game_points := PackedVector2Array()
var _chunks: Dictionary[Vector2i, ChunkData] = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	source = RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	layouts = CityLayouts.create(source)
	clearway = Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	landmarks = LandmarkSpec.load_all()
	police = PoliceStations.points(source)
	for path: String in ["res://src/missions/content/content.json", "res://src/missions/content/world_missions.json", "res://src/missions/content/anchors.json", "res://src/missions/content/weapon_pickups.json"]:
		_points_of(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var list: Array[Dictionary] = []
	for t in TARGETS:
		var target := Vector2(float(t[0]), float(t[1]))
		var best := _search(target, list)
		if best.is_empty():
			printerr("no site for ", t[2])
			quit(1)
			return
		print("%s: front %.1f, %.1f yaw %.3f; gate %.0f m from target; removes %d buildings (%.0f m2)" % [t[2], best["x"], best["z"], best["yaw"], best["gate"], best["removed"], best["area"]])
		list.append({"id": t[2], "x": snappedf(float(best["x"]), 0.01), "z": snappedf(float(best["z"]), 0.01), "yaw": snappedf(float(best["yaw"]), 0.0001), "place": t[3], "name_en": t[4], "name_ta": t[5]})
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"sites": list}, "\t", false))
	f.close()
	quit(0)


## Every {x, z} the game's content names.
func _points_of(v: Variant) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		if d.has("x") and d.has("z"):
			game_points.append(Vector2(float(d["x"]), float(d["z"])))
		for k: Variant in d:
			_points_of(d[k])
	elif v is Array:
		for e: Variant in v as Array:
			_points_of(e)


func _chunk(cell: Vector2i) -> ChunkData:
	if not _chunks.has(cell):
		var c := source.read_chunk(cell)
		source.apply_fusion(c)
		_chunks[cell] = c
	return _chunks[cell]


func _search(target: Vector2, taken: Array[Dictionary]) -> Dictionary:
	var layout := layouts.layout_for(source.cell_at(target))
	var best: Dictionary = {}
	var best_score := INF
	for road in layout.roads:
		if road.width < 5.5 or road.bridge or road.tunnel or not road.heights.is_empty():
			continue
		for i in road.points.size() - 1:
			var a := road.points[i]
			var b := road.points[i + 1]
			if Geometry2D.get_closest_point_to_segment(target, a, b).distance_to(target) > REACH:
				continue
			var dir := (b - a).normalized()
			var normal := Vector2(-dir.y, dir.x)
			var style := RoadStyle.of(road)
			var back := road.width / 2.0 + maxf(style.footpath, style.verge) + 0.6
			var along := 0.0
			while along <= a.distance_to(b):
				for side: float in [-1.0, 1.0]:
					var n := normal * side
					var s := HospitalSites.Site.new()
					s.centre = a + dir * along + n * back
					s.yaw = atan2(-n.x, -n.y)
					var gate := s.centre.distance_to(target)
					if gate > REACH or gate >= best_score:
						continue
					var fit := _fit(s, layout, taken)
					if fit.is_empty():
						continue
					var score := gate + float(fit["area"]) * 0.03 + (15.0 if road.width < 7.0 else 0.0)
					if score < best_score:
						best_score = score
						best = {"x": s.centre.x, "z": s.centre.y, "yaw": s.yaw, "gate": gate, "removed": fit["removed"], "area": fit["area"]}
				along += STEP
	return best


func _fit(s: HospitalSites.Site, layout: CityLayout, taken: Array[Dictionary]) -> Dictionary:
	var outline := s.outline(1.0)
	var box := s.box(1.0)
	for p in game_points:
		# The content hospital's own point may be on the gate's pavement, never inside.
		if box.has_point(p) and Geometry2D.is_point_in_polygon(p, outline):
			return {}
	for p in police:
		if p.distance_to(s.centre) < 60.0:
			return {}
	for t in taken:
		if Vector2(float(t["x"]), float(t["z"])).distance_to(s.centre) < 80.0:
			return {}
	for spec in landmarks:
		if not spec.exclude.is_empty() and spec.exclude_box.grow(5.0).intersects(box):
			return {}
	var h := HospitalSites.FRONT / 2.0
	for i in 25:
		for j in 24:
			var p := s.to_world(Vector3(-h + HospitalSites.FRONT * i / 24.0, 0.0, -HospitalSites.DEPTH * j / 23.0))
			if layout.on_carriageway(p, 0.6) or clearway.on_rail(p, 8.0):
				return {}
	var removed := 0
	var area := 0.0
	var seen: Dictionary[int, bool] = {}
	var c0 := source.cell_at(box.position - Vector2(40, 40))
	var c1 := source.cell_at(box.end + Vector2(40, 40))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var cell := Vector2i(cx, cz)
			var chunk := _chunk(cell)
			for w in chunk.areas:
				if w.kind == &"water" and not Geometry2D.intersect_polygons(outline, w.outline).is_empty():
					return {}
			for b in chunk.buildings:
				if seen.has(b.id) or not HospitalSites.touches(outline, box, b.outline):
					continue
				seen[b.id] = true
				if KEEP_USES.has(b.use):
					return {}
				removed += 1
				area += _area(b.outline)
	for w in layout.water_in(source.cell_at(s.centre)):
		for p in w.points:
			if box.grow(8.0).has_point(p):
				return {}
	return {"removed": removed, "area": area}


static func _area(ring: PackedVector2Array) -> float:
	var a := 0.0
	for i in ring.size():
		a += ring[i].cross(ring[(i + 1) % ring.size()])
	return absf(a) / 2.0
