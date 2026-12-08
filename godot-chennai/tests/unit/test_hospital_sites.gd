extends TestCase
## The built hospitals on the real map (decisions G-1350, G-1351): nothing mapped is left under
## one, none stands on a road, and the player never wakes inside a building or boxed in. The same
## rule (`WakeSpot`) is held at the police release points and the start.

const SPAWN := Vector2(12.65, 54.5)

var _source: RegionalWorldSource
var _layouts: CityLayouts


func _open() -> bool:
	if _source == null:
		_source = RegionalWorldSource.new()
		var err := _source.open()
		check(err == "", "the world opens: %s" % err)
		if err != "":
			return false
		_layouts = CityLayouts.create(_source)
	return true


## The footprints round a point as the city builds them under the hospitals.
func _buildings(at: Vector2) -> Array[Building]:
	var out: Array[Building] = []
	var cell := _source.cell_at(at)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var chunk := _source.read_chunk(cell + Vector2i(dx, dz))
			_source.apply_fusion(chunk)
			out.append_array(HospitalSites.without_buildings(chunk.buildings, HospitalSites.all()))
	return WakeSpot.standing(out)


## Whether a body at `p` meets a solid box of a hospital compound.
func _in_solid(p: Vector2) -> bool:
	var boxes := HospitalSites.solids()
	for s in HospitalSites.all():
		if not s.box(3.0).has_point(p):
			continue
		var d := p - s.centre
		var local := Vector2(d.dot(s.axis_x()), d.dot(s.axis_z()))
		for b: Array in boxes:
			var c: Vector3 = b[0]
			var size: Vector3 = b[1]
			if absf(local.x - c.x) < size.x / 2.0 + 0.4 and absf(local.y - c.z) < size.z / 2.0 + 0.4:
				return true
	return false


## The way out from `p` to a road over the map's footprints and the hospitals' walls.
func _way_out(p: Vector2, buildings: Array[Building]) -> bool:
	var layout := _layouts.layout_for(_source.cell_at(p))
	var goal: Vector2 = layout.nearest_road_point(p)["point"]
	var boxes := StreetFurniture.building_boxes(buildings)
	return WakeSpot.way_out(p, goal,
		func(q: Vector2) -> bool: return WakeSpot.in_building(buildings, boxes, q) or _in_solid(q),
		func(q: Vector2) -> bool: return layout.on_carriageway(q, WakeSpot.ROAD_MARGIN))


func test_two_hospitals_are_built_near_the_start_and_at_the_game_hospital() -> bool:
	var sites := HospitalSites.all()
	assert_eq(sites.size(), 2, "two built hospitals")
	assert_true(sites[0].centre.distance_to(SPAWN) < 600.0, "one near the start (%s)" % sites[0].centre)
	assert_eq(sites[1].place, "hospital", "one is the game's own hospital")
	assert_true(sites[1].centre.distance_to(Vector2(3581.6, 179.4)) < 250.0, "beside its place (%s)" % sites[1].centre)
	return true


func test_the_wake_spot_is_outside_every_building_with_a_way_to_the_road() -> bool:
	if not _open():
		return true
	for s in HospitalSites.all():
		var wake := s.wake()
		var buildings := _buildings(wake)
		var boxes := StreetFurniture.building_boxes(buildings)
		assert_false(WakeSpot.in_building(buildings, boxes, wake), "%s: not in a mapped building" % s.id)
		assert_false(_in_solid(wake), "%s: not in the hospital's own walls" % s.id)
		assert_true(_way_out(wake, buildings), "%s: not boxed in" % s.id)
		var layout := _layouts.layout_for(_source.cell_at(wake))
		assert_false(layout.on_carriageway(wake, 0.5), "%s: not on the road" % s.id)
		# Facing the street: a few steps ahead is nearer the gate.
		var ahead := wake + Vector2(-sin(s.wake_yaw()), -cos(s.wake_yaw())) * 3.0
		assert_true(ahead.distance_to(s.centre) < wake.distance_to(s.centre) - 2.5, "%s: facing the gate" % s.id)
	return true


func test_no_hospital_stands_on_a_road_or_keeps_a_building_under_it() -> bool:
	if not _open():
		return true
	for s in HospitalSites.all():
		var layout := _layouts.layout_for(_source.cell_at(s.centre))
		var h := HospitalSites.FRONT / 2.0
		var on_road := 0
		for i in 37:
			for j in 35:
				if layout.on_carriageway(s.to_world(Vector3(-h + i, 0.0, -float(j))), 0.1):
					on_road += 1
		assert_eq(on_road, 0, "%s: off every carriageway" % s.id)
		for b in _buildings(s.centre):
			assert_false(HospitalSites.touches(s.outline(0.0), s.box(0.0), b.outline), "%s: building %d left under it" % [s.id, b.id])
	return true


func test_police_releases_and_the_start_are_never_inside_a_building_or_boxed_in() -> bool:
	if not _open():
		return true
	var wanted: Array[Vector2] = [SPAWN]
	for p in PoliceStations.points(_source):
		if p.distance_to(SPAWN) < 3000.0:
			wanted.append(p + Vector2(0.0, 6.0))
	check(wanted.size() > 1, "police stations near the start")
	for at in wanted:
		var buildings := _buildings(at)
		var boxes := StreetFurniture.building_boxes(buildings)
		var layout := _layouts.layout_for(_source.cell_at(at))
		var goal: Vector2 = layout.nearest_road_point(at)["point"]
		var found := WakeSpot.find(at, buildings,
			func(_p: Vector2) -> bool: return true,
			_in_solid, goal,
			func(q: Vector2) -> bool: return layout.on_carriageway(q, WakeSpot.ROAD_MARGIN))
		assert_true(found.is_finite(), "a spot near %s" % at)
		if found.is_finite():
			assert_false(WakeSpot.in_building(buildings, boxes, found), "%s -> %s: outside" % [at, found])
			assert_true(_way_out(found, buildings), "%s -> %s: a way to the road" % [at, found])
	return true


func test_the_gate_and_the_footpath_before_it_are_kept_clear() -> bool:
	for s in HospitalSites.all():
		assert_true(s.covers(s.to_world(Vector3(0.0, 0.0, 3.5))), "%s: before the gate" % s.id)
		assert_false(s.covers(s.to_world(Vector3(12.0, 0.0, 3.5))), "%s: the footpath beside it stays" % s.id)
	return true


func test_the_hospital_model_fits_a_phone() -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HospitalSites.MANIFEST))
	assert_true(parsed is Dictionary, "the manifest")
	var d: Dictionary = parsed
	var tris: Array = d["triangles"]
	assert_true(int(tris[0]) <= 15000, "LOD0 %s" % tris[0])
	assert_true(int(tris[1]) <= 3500, "LOD1 %s" % tris[1])
	assert_true(int(tris[2]) <= 800, "LOD2 %s" % tris[2])
	var bytes := 0
	for i in HospitalLayer.LODS + 1:
		var scene := load(HospitalLayer.model_path(i)) as PackedScene
		var mesh := RoadWorksLayer.mesh_of(scene)
		assert_true(mesh != null and mesh.get_surface_count() == 1, "model %d: one surface, one draw call" % i)
		bytes += FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(HospitalLayer.model_path(i))).size()
	assert_true(bytes < 3 * 1024 * 1024, "models %d bytes" % bytes)
	var img := HospitalLayer.paint_boards("அரசு மருத்துவமனை", "GOVERNMENT HOSPITAL", "அவசர சிகிச்சைப் பிரிவு", "EMERGENCY")
	assert_eq(img.get_width(), HospitalLayer.BOARD_W, "the boards are painted")
	return true
