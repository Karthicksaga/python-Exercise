extends TestCase
## Nobody stands or walks in water (owner's bug list, 18 Dec 2026: "people also just stand in
## water"): the streets' AI (`AiPopulation`) is run for two game minutes, at its own 30 Hz step and
## with a fixed seed, beside a river with bridges, and the walker-seconds spent in the area's water
## (`PlaceMap.in_water`) off a raised road (a bridge deck) are counted. Pure logic, no scene.

const DT := 1.0 / 30.0
const MINUTES := 2.0
## World metres: by the river east of the start, with road bridges over it.
const PLACE := Vector2(6045.0, 1010.0)


func test_walkers_keep_out_of_the_water() -> bool:
	var source := CityTestKit.regional()
	var layouts := CityLayouts.create(source)
	var hit := layouts.layout_for(source.cell_at(PLACE)).nearest_road_point(PLACE)
	var spawn: Vector2 = hit.get("point", PLACE)
	var area := AiArea.build(source, spawn, AiArea.read_stations())
	var population := AiPopulation.new(source.get_bounds(), 34, 34, AgentPresets.chennai_mix(), 17)
	population.ground_ready = func(_p: Vector2) -> bool: return true
	var ws := population.walker_settings
	ws.spawn_min = 18.0
	ws.spawn_max = 120.0
	ws.despawn = 150.0
	ws.retire_beyond = 70.0
	var obstacles := PackedVector3Array([Vector3(spawn.x, spawn.y, 0.45)])
	population.adopt(area, spawn, obstacles)
	var walker_seconds := 0.0
	var wet := 0.0
	var where := ""
	for step in int(MINUTES * 60.0 / DT):
		population.step(DT, spawn, 18.0, obstacles, null)
		var graph := population.walkers.graph
		for w in population.walkers.agents:
			if not w.active:
				continue
			walker_seconds += DT
			var raised := w.edge >= 0 and w.edge < graph.edge_count() and graph.road(w.edge).is_raised()
			if not raised and area.places.in_water(w.pos):
				wet += DT
				where = "%s" % w.pos
	print("people_keep_out_of_water %s: walkers %.1f s in water of %.0f s" % [spawn, wet, walker_seconds])
	assert_true(walker_seconds > 300.0, "people were out by the river (%.0f s)" % walker_seconds)
	assert_true(wet <= 0.002 * walker_seconds, "walkers in water: %.1f s of %.0f s (%s)" % [wet, walker_seconds, where])
	return true
