extends TestCase
## Street dressing (G-918) on hand-made streets: benches, bins and cones on main-road footpaths,
## guard rails beside big junctions, water drums and bins on residential verges, nothing on lanes,
## bridges or carriageways, in junction mouths, buildings, bus stops or on trees; the same every
## time; and the layer's phone budget.

const Works := preload("res://tests/unit/test_road_works.gd")


func _all(layout: CityLayout, buildings: Array[Building] = [], trees: Array[WorldTree] = [], rural: bool = false) -> Array[StreetDressing.Item]:
	var out: Array[StreetDressing.Item] = []
	var boxes := StreetFurniture.building_boxes(buildings)
	for cell: Vector2i in layout.spans:
		out.append_array(StreetDressing.for_chunk(layout, cell, buildings, boxes, trees, rural))
	return out


func _road_at(layout: CityLayout, p: Vector2) -> Road:
	var hit := layout.nearest_road_point(p)
	return layout.roads[int(hit["road_index"])] if not hit.is_empty() else null


func test_items_follow_the_road_classes() -> bool:
	var layout := Works.streets()
	var items := _all(layout)
	var n := StreetDressing.counts(items)
	check(items.size() > 40, "%d items along the hand-made streets (%s)" % [items.size(), n])
	for kind: StringName in StreetDressing.KINDS:
		check(n.get(kind, 0) > 0, "some %s (%d)" % [kind, n.get(kind, 0)])
	for it in items:
		var road := _road_at(layout, it.position)
		var klass := RoadStyle.klass_of(road)
		match it.kind:
			&"bench", &"cone", &"rail":
				check(klass == RoadStyle.ARTERIAL, "%s at %s stands by a main road (%s)" % [it.kind, it.position, road.kind])
			&"drum":
				check(klass == RoadStyle.RESIDENTIAL, "a drum at %s stands by a residential street (%s)" % [it.position, road.kind])
		if it.kind == &"bench":
			check(RoadStyle.of(road).footpath >= 2.0, "benches only on footpaths of 2 m and more")
		if it.kind == &"rail":
			check(road.kind == &"primary" or road.kind == &"trunk" or road.kind == &"secondary", "guard rails only on big roads (%s)" % road.kind)
	return true


func test_never_on_a_carriageway_a_junction_mouth_or_a_bridge() -> bool:
	var layout := Works.streets()
	var bad := 0
	for it in _all(layout):
		if layout.on_carriageway(it.position, 0.2):
			bad += 1
		# The bridge (road 4) carries nothing at its own level: nothing within its deck.
		check(not (absf(it.position.x + 600.0) < 9.0 and it.position.y > 490.0 and it.position.y < 910.0), "nothing on the bridge (%s at %s)" % [it.kind, it.position])
		if it.kind != &"rail":
			# The junction of the primary and the side street at (0, 0): its clearance is kept.
			check(it.position.distance_to(Vector2.ZERO) > StreetFurniture.END_CLEAR, "%s at %s outside the junction" % [it.kind, it.position])
		else:
			var d := it.position.distance_to(Vector2.ZERO)
			check(d > 9.0 and d < 25.0, "a guard rail %.1f m from the junction's centre, just past its clearance" % d)
	assert_eq(bad, 0, "items on a carriageway")
	return true


func test_buildings_bus_stops_and_trees_keep_their_ground() -> bool:
	var layout := Works.streets()
	var before := _all(layout)
	# A building over the whole east footpath of the primary road, a tree on every item of the rest.
	var b := Building.new()
	b.id = 1
	b.outline = PackedVector2Array([Vector2(7.3, -1000), Vector2(20, -1000), Vector2(20, 1000), Vector2(7.3, 1000)])
	var trees: Array[WorldTree] = []
	for it in before:
		if it.position.x < 0.0 and absf(it.position.x) < 20.0:
			var t := WorldTree.new()
			t.position = it.position + Vector2(0.4, 0.0)
			trees.append(t)
	var buildings: Array[Building] = [b]
	var after := _all(layout, buildings, trees)
	for it in after:
		check(not StreetFurniture.point_in_polygon(it.position, b.outline), "%s at %s not in the building" % [it.kind, it.position])
		for t in trees:
			check(t.position.distance_to(it.position) >= StreetDressing.TREE_CLEAR, "%s at %s clear of a tree" % [it.kind, it.position])
	check(after.size() < before.size(), "fewer items (%d, was %d)" % [after.size(), before.size()])
	# A rural chunk gets nothing.
	assert_eq(_all(layout, [], [], true).size(), 0, "nothing along rural roads")
	return true


func test_the_same_every_time() -> bool:
	var a := _all(Works.streets())
	var b := _all(Works.streets())
	assert_eq(a.size(), b.size(), "same count")
	var same := true
	for i in mini(a.size(), b.size()):
		same = same and a[i].kind == b[i].kind and a[i].position.is_equal_approx(b[i].position)
	return check(same, "same items in the same places")


func test_benches_face_the_road() -> bool:
	var layout := Works.streets()
	for it in _all(layout):
		if it.kind != &"bench":
			continue
		var hit := layout.nearest_road_point(it.position)
		var to_road: Vector2 = ((hit["point"] as Vector2) - it.position).normalized()
		# DetailModels' bench opens towards its -Z.
		var front := Vector2(-sin(it.yaw), -cos(it.yaw))
		check(front.dot(to_road) > 0.95, "the bench at %s faces the road" % it.position)
	return true


func test_the_layer_keeps_the_phone_budget() -> bool:
	# The most the layer can draw with the shipped meshes: two draw calls a kind, and triangles.
	var meshes: Dictionary[StringName, Array] = {}
	var detail := DetailModels.create()
	var mat := StandardMaterial3D.new()
	meshes[&"bench"] = [detail.models[&"bench"].commit(mat)]
	meshes[&"bin"] = [detail.models[&"waste_basket"].commit(mat)]
	for kind: StringName in StreetDressingLayer.FILES:
		var levels: Array = []
		for path: String in StreetDressingLayer.FILES[kind]:
			check(ResourceLoader.exists(path), "%s ships" % path)
			levels.append(RoadWorksLayer.mesh_of(load(path) as PackedScene))
		meshes[kind] = levels
	var layer := StreetDressingLayer.new()
	layer.meshes = meshes
	var worst := layer.max_triangles()
	check(worst <= 36000, "at most %d triangles of dressing in view (budget 36,000 of the 300,000 frame)" % worst)
	check(StreetDressing.KINDS.size() * 2 <= 10, "at most 10 draw calls")
	for kind: StringName in [&"bench", &"bin"]:
		check(StreetDressingLayer.mesh_triangles(meshes[kind][0] as Mesh) <= 60, "the scripted %s is a few dozen triangles" % kind)
	layer.free()
	return true
