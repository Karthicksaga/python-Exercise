extends SceneTree
## Plans every police station of the world data (G-915) and prints how each was laid out: compound,
## frontage (the point is in a mapped building) or board, its place models (G-919: building, guard
## booth, check post), and whether any part of a plan (props, rack, the corners and middle of each
## place model's footprint) stands on a carriageway or in a building. Headless:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/station_audit.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var layouts := CityLayouts.create(source)
	var pts := PoliceStations.points(source)
	var kinds: Dictionary[String, int] = {}
	var bad := 0
	var tris := 0
	var racks := 0
	var models: Dictionary[String, int] = {}
	for p in pts:
		var cell := source.cell_at(p)
		var buildings: Array[Building] = []
		var trees: Array[WorldTree] = []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var c := source.read_chunk(cell + Vector2i(dx, dz))
				if c != null:
					# The buildings other datasets add (G-221), as the chunk builder merges them.
					source.apply_fusion(c)
					buildings.append_array(c.buildings)
					trees.append_array(c.trees)
		var layout := layouts.layout_for(cell)
		var boxes := StreetFurniture.building_boxes(buildings)
		var s := PoliceStations.plan(p, layout, buildings, boxes, trees)
		kinds[String(s.kind)] = kinds.get(String(s.kind), 0) + 1
		var issues := PackedStringArray()
		for kind: StringName in s.props:
			for at: Vector3 in s.props[kind]:
				var w := s.to_world(at)
				if layout.on_carriageway(w, 0.0):
					issues.append("%s on a carriageway" % kind)
				if StreetFurniture.in_building(buildings, boxes, w, 0.0):
					issues.append("%s in a building" % kind)
		if s.has_rack:
			racks += 1
			if layout.on_carriageway(s.rack_world(), 0.0):
				issues.append("rack pickup on a carriageway")
			if StreetFurniture.in_building(buildings, boxes, s.rack_world(), 0.0):
				issues.append("rack pickup in a building")
		for m: Array in s.models:
			models[String(m[0])] = models.get(String(m[0]), 0) + 1
			var size: Vector3 = PoliceStations.MODEL_SIZE[m[0]]
			var basis := Basis(Vector3.UP, float(m[2]))
			for i in 3:
				for j in 3:
					var w := s.to_world(m[1] + basis * Vector3((i - 1) * size.x / 2.0, 0.0, (j - 1) * size.z / 2.0))
					if layout.on_carriageway(w, 0.0):
						issues.append("%s on a carriageway" % m[0])
					if StreetFurniture.in_building(buildings, boxes, w, 0.0):
						issues.append("%s in a building" % m[0])
		var b := StationModels.build(s)
		tris = maxi(tris, b.body.triangle_count())
		if not issues.is_empty():
			bad += 1
		print("station_audit %s kind=%s model=%s placed=%d props=%d rack=%s body_triangles=%d %s" % [p, s.kind, s.model, s.models.size(), s.prop_count(), s.has_rack, b.body.triangle_count(), ", ".join(issues)])
	print("station_audit total=%d kinds=%s models=%s racks=%d with_issues=%d max_body_triangles=%d" % [pts.size(), kinds, models, racks, bad, tris])
	quit(0)
