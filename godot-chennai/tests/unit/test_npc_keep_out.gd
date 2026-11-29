extends TestCase
## Nobody walks and nothing drives through a building (G-702): the streets' AI (`AiPopulation`:
## traffic and walkers on the road graph) is run for two game minutes at real places, at its own
## 30 Hz step and with a fixed seed, against the footprints the game builds there (every source,
## cut back by `Clearway`), and the agent-seconds spent inside a footprint are counted. Pure
## logic, no scene: the same run every time.

const DT := 1.0 / 30.0
const MINUTES := 2.0
## Places, world metres: the start; George Town (lanes with houses at the kerb on both sides);
## Mambalam (the 21G route's streets by the station).
const PLACES: Array[Vector2] = [Vector2(40, 60), Vector2(8444.9, -2080.4), Vector2(1914.4, 5218.8)]

var _source: RegionalWorldSource
var _layouts: CityLayouts
var _clear: Clearway
var _cells: Dictionary[Vector2i, Array] = {}


func _solid(p: Vector2) -> bool:
	var cell := _source.cell_at(p)
	if not _cells.has(cell):
		var buildings: Array[Building] = []
		var chunk := _source.read_chunk(cell)
		if chunk.ok():
			_source.apply_fusion(chunk)
			ChunkBuilder.apply_detail(chunk, cell, _source.detail_for(cell), null, SignCategories.shared())
			var size := _source.get_chunk_size()
			buildings = _clear.clear_chunk(chunk.buildings, _layouts.layout_for(cell), Rect2(_source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size)))
		_cells[cell] = [buildings, StreetFurniture.building_boxes(buildings)]
	var entry: Array = _cells[cell]
	var b: Array[Building] = entry[0]
	var boxes: Array[Rect2] = entry[1]
	return StreetFurniture.in_building(b, boxes, p, 0.0)


func test_walkers_and_vehicles_stay_out_of_buildings() -> bool:
	_source = CityTestKit.regional()
	_layouts = CityLayouts.create(_source)
	_clear = Clearway.load_default(_source.get_grid_origin(), _source.get_chunk_size())
	var stations := AiArea.read_stations()
	for near in PLACES:
		var layout := _layouts.layout_for(_source.cell_at(near))
		var hit := layout.nearest_road_point(near)
		var spawn: Vector2 = hit.get("point", near)
		var area := AiArea.build(_source, spawn, stations)
		var population := AiPopulation.new(_source.get_bounds(), 34, 34, AgentPresets.chennai_mix(), 17)
		population.ground_ready = func(_p: Vector2) -> bool: return true
		population.solid = _solid
		var ts := population.traffic_settings
		ts.spawn_min = 50.0
		ts.spawn_max = 170.0
		ts.despawn = 220.0
		ts.retire_beyond = 60.0
		var ws := population.walker_settings
		ws.spawn_min = 18.0
		ws.spawn_max = 85.0
		ws.despawn = 110.0
		ws.retire_beyond = 70.0
		for k in ts.kinds:
			var t := VehicleCatalog.variant(k.name).type
			k.half_width = t.spec.half_extents.x
			k.half_length = t.spec.half_extents.z
		var obstacles := PackedVector3Array([Vector3(spawn.x, spawn.y, 0.45)])
		population.adopt(area, spawn, obstacles)
		var walker_seconds := 0.0
		var walker_inside := 0.0
		var vehicle_seconds := 0.0
		var vehicle_inside := 0.0
		var edge_seconds := 0.0
		var where := ""
		for step in int(MINUTES * 60.0 / DT):
			population.step(DT, spawn, 18.0, obstacles, null)
			for w in population.walkers.agents:
				if not w.active:
					continue
				walker_seconds += DT
				if w.road_edge:
					edge_seconds += DT
				if _solid(w.pos):
					walker_inside += DT
					where = "walker at %s" % w.pos
			for a in population.traffic.agents:
				if not a.active:
					continue
				vehicle_seconds += DT
				var fwd := Vector2(-sin(a.heading), -cos(a.heading)) * (population.traffic.kinds[a.kind].half_length - 0.2)
				if _solid(a.pos) or _solid(a.pos + fwd) or _solid(a.pos - fwd):
					vehicle_inside += DT
					where = "%s at %s" % [population.traffic.kinds[a.kind].name, a.pos]
		print("npc_keep_out %s: walkers %.0f s inside of %.0f s (%.0f s along a road's edge), vehicles %.0f s inside of %.0f s" % [spawn, walker_inside, walker_seconds, edge_seconds, vehicle_inside, vehicle_seconds])
		assert_true(walker_seconds > 600.0 and vehicle_seconds > 300.0, "people and traffic were out at %s (%.0f s, %.0f s)" % [spawn, walker_seconds, vehicle_seconds])
		# Measured 28 Nov 2026: walkers 2, 9 and 1 s of 2,379, 2,279 and 3,862 s (before the rules:
		# 1.8 %, 8.9 % and 9.2 % of the time); vehicles 0, 5 and 3 s of 2,520, 2,760 and 1,800 s (0.7 %,
		# 4.5 % and 1.7 % before). What is left: a walker's line cutting a corner plot for a step or two
		# where it turns, and a bus's nose or tail swinging over a corner plot in a junction. The guard
		# allows one agent-second in a hundred for walkers and one in two hundred for vehicles.
		assert_true(walker_inside <= 0.01 * walker_seconds, "walkers inside buildings at %s: %.1f s of %.0f s (%s)" % [spawn, walker_inside, walker_seconds, where])
		assert_true(vehicle_inside <= 0.005 * vehicle_seconds, "vehicles inside buildings at %s: %.1f s of %.0f s (%s)" % [spawn, vehicle_inside, vehicle_seconds, where])
	return true
