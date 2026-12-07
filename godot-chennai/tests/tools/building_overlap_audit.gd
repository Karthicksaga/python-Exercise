extends SceneTree
## Counts building footprints that overlap one another (owner's bug list 6 Dec 2026, item 3:
## "overlapping homes / buildings"), on the footprints the city actually draws: each chunk read and
## fused as `ChunkBuilder.build` does (`read_chunk`, `apply_fusion`, the landmark filter, then
## `BuildingOverlap.drop_overlaps`, the fix, unless `--raw`), round the game's start and in a seeded
## sample of chunks over the whole map. A pair counts when the shared area is at least `MIN_AREA` m²
## and `MIN_SHARE` of the smaller footprint (walls drawn inside walls); pairs are counted across
## chunk edges too. Headless:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/building_overlap_audit.gd \
##       -- [--at=x,z] [--radius=400] [--sample=80] [--raw]
##
## Prints `overlap_audit <area>: buildings N, overlapping pairs P (by source pair …), worst …`.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"
const MIN_AREA := 1.0
const MIN_SHARE := 0.05


func _initialize() -> void:
	_run.call_deferred()


func _arg(arg_name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % arg_name):
			return a.trim_prefix("--%s=" % arg_name)
	return fallback


func _run() -> void:
	await process_frame
	var source: WorldSource = FileWorldSource.new()
	if RegionalWorldSource.available():
		source = RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var raw := OS.get_cmdline_user_args().has("--raw")
	var point := Vector2.ZERO
	var at_arg := _arg("at", "")
	if at_arg != "":
		var parts := at_arg.split(",")
		point = Vector2(float(parts[0]), float(parts[1]))
	else:
		var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
		root.add_child(city)
		await city.call("setup", source)
		point = (city.get("spawn") as Dictionary)["point"]
		city.queue_free()
		await process_frame
	var landmarks := LandmarkSpec.load_all()
	var radius := float(_arg("radius", "400"))
	var near_cells := source.chunks_near(point, radius)
	_report("start %s r %.0f m" % [point, radius], source, near_cells, landmarks, raw)
	# A seeded sample over the whole grid.
	var b := source.get_bounds()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6122026
	var sample: Array[Vector2i] = []
	var want := int(_arg("sample", "80"))
	var tries := 0
	while sample.size() < want and tries < want * 20:
		tries += 1
		var p := Vector2(rng.randf_range(b.position.x, b.end.x), rng.randf_range(b.position.y, b.end.y))
		var c := source.cell_at(p)
		if sample.has(c):
			continue
		var chunk := source.read_chunk(c)
		if chunk.ok() and chunk.buildings.size() >= 20:
			sample.append(c)
	_report("sample of %d built-up chunks" % sample.size(), source, sample, landmarks, raw)
	quit(0)


func _report(area: String, source: WorldSource, cells: Array[Vector2i], landmarks: Array[LandmarkSpec], raw: bool) -> void:
	var all: Array[Building] = []
	var fix_us := 0
	var worst_us := 0
	for c in cells:
		var chunk := source.read_chunk(c)
		if not chunk.ok():
			continue
		source.apply_fusion(chunk)
		if not landmarks.is_empty():
			chunk.buildings = ChunkBuilder.without_landmark_buildings(chunk.buildings, landmarks)
		if not raw:
			var t0 := Time.get_ticks_usec()
			chunk.buildings = BuildingOverlap.drop_overlaps(chunk.buildings)
			var took := Time.get_ticks_usec() - t0
			fix_us += took
			worst_us = maxi(worst_us, took)
		all.append_array(chunk.buildings)
	var found := BuildingOverlap.pairs(all, MIN_AREA, MIN_SHARE)
	var by_kind: Dictionary[String, int] = {}
	var worst: Array[String] = []
	for pr: Vector3 in found:
		var a := all[int(pr.x)]
		var c := all[int(pr.y)]
		var key := "%s/%s" % [a.fusion_source, c.fusion_source] if String(a.fusion_source) <= String(c.fusion_source) else "%s/%s" % [c.fusion_source, a.fusion_source]
		by_kind[key] = by_kind.get(key, 0) + 1
		if worst.size() < 8:
			worst.append("%.0f m2 at %s (%s %s / %s %s)" % [pr.z, _centre(a.outline).round(), a.fusion_source, a.id, c.fusion_source, c.id])
	print("overlap_audit %s%s: buildings %d, overlapping pairs %d, by source %s; drop_overlaps %.1f ms a chunk on average, worst %.1f ms" % [area, " (raw)" if raw else "", all.size(), found.size(), by_kind, float(fix_us) / 1000.0 / maxf(1.0, float(cells.size())), float(worst_us) / 1000.0])
	for w in worst:
		print("    ", w)


func _centre(o: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for p in o:
		s += p
	return s / maxf(1.0, float(o.size()))
