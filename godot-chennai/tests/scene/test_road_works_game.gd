extends TestCase
## Road works in the real game (G-635…G-640), headless: the lane site nearest the start appears when
## the player comes near (the same site the plan makes), with the RDF1 barriers in at most 3 + 3 draw
## calls from any distance; its closed lane reaches the traffic and walkers (`RoadClosures`); no
## vehicle of the street's traffic drives through the closed box; and the player walking at the
## barriers is stopped by them; its work flood light is one of the street lights and at night a real
## light burns there (G-644).

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 180

var main: Main


func _nearest_lane_site(start: Vector2, keep_out: PackedVector3Array) -> RoadWorks.Site:
	var layouts := main.world.layouts
	var origin := main.world.source.get_grid_origin()
	var size := layouts.layout_for(Vector2i.ZERO).chunk_size
	var c0 := Vector2i(floori((start.x - origin.x) / size), floori((start.y - origin.y) / size))
	var best: RoadWorks.Site = null
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var cell := c0 + Vector2i(dx, dz)
			if not RoadWorks.chunk_chosen(cell):
				continue
			var layout := layouts.layout_for(cell)
			if layout == null:
				continue
			var square := Rect2(origin + Vector2(cell) * size, Vector2(size, size))
			for s in RoadWorks.for_chunk(layout, cell, square, keep_out):
				if s.kind == &"lane" and (best == null or s.centre.distance_to(start) < best.centre.distance_to(start)):
					best = s
	return best


func test_a_lane_site_in_the_city_closes_its_lane_and_stops_the_player() -> bool:
	main = MAIN.instantiate()
	root.add_child(main)
	if not assert_true(await wait_until(func() -> bool: return main.state == &"title", LOAD_FRAMES), "the game loaded"):
		return true
	main.play()
	# Mid-morning: full traffic (there are fewer vehicles late at night).
	GameLoop.clock.hour = 10.0
	var works := main.works
	if not assert_true(works != null, "the game has road works"):
		return true
	assert_eq(works.model_kinds().size(), RoadWorksLayer.PROP_FILES.size(), "every RDF1 barrier model loaded")
	var start: Vector2 = main.world.spawn["point"]
	var s := _nearest_lane_site(start, works.keep_out)
	if not assert_true(s != null, "a lane site within six chunks of the start"):
		return true
	# The player on the open lane beside the site's middle, facing along the road.
	var stand := s.point(0.0, s.band.x - 2.2)
	main.rig.place(WorldOrigin.to_scene(stand, 0.3), s.yaw())
	main.world.look_at_world(stand, s.yaw())
	assert_true(await main.world.wait_ready_around(s.centre, 60.0), "the streets round the site loaded")
	assert_true(await wait_until(func() -> bool: return works.views.has(s.id), 60 * 30), "the site %d at %s is shown" % [s.id, s.centre])
	if not works.views.has(s.id):
		return true
	var view := works.views[s.id]
	var b := works.builts[s.id]
	assert_true(b.props.has(&"concrete") and b.props.has(&"sawhorse") and b.props.has(&"cone"), "its barriers and cones are the RDF1 models")
	for d: float in [5.0, 50.0, 150.0]:
		var calls := RoadWorksLayer.draw_calls_of(view, d)
		assert_true(calls <= 6, "the site is %d draw calls from %.0f m (budget 3 + 3)" % [calls, d])
	# The closures reach the street's traffic and walkers between their steps.
	var pop := main.life.population
	assert_true(await wait_until(func() -> bool: return pop.traffic.closures != null and not pop.traffic.closures.is_empty(), 60 * 10), "the traffic has the closed lanes")
	assert_true(pop.walkers.closures == pop.traffic.closures, "the walkers have them too")
	var listed := false
	for c in pop.traffic.closures.list:
		if c.road_id == s.road_id and c.a.distance_to(s.centre) < s.length:
			listed = true
	assert_true(listed, "this site's lane is among them")
	# Traffic of the closed lane's direction is sure to come: three of the farthest vehicles are put on
	# the site's road 30 to 55 m before it (the street's own traffic comes as well).
	var g := pop.traffic.graph
	var spare: Array[AgentSystem.Agent] = []
	for a in pop.traffic.agents:
		if a.active:
			spare.append(a)
	spare.sort_custom(func(p: AgentSystem.Agent, q: AgentSystem.Agent) -> bool: return p.pos.distance_to(s.centre) > q.pos.distance_to(s.centre))
	var put := 0
	# Changes to the agents only between the AI's steps (it steps on its own thread).
	await main.life.between_steps
	for k in 3:
		if put >= spare.size():
			break
		var want := s.point(s.upstream * (s.length / 2.0 + 30.0 + 12.0 * k), 0.0)
		for e in g.edge_count():
			if g.road(e).id != s.road_id or g.edge_dir[e].dot(s.dir) * -s.upstream < 0.8:
				continue
			var from := g.node_pos[g.edge_from[e]]
			var t := (want - from).dot(g.edge_dir[e])
			if t < 1.0 or t > g.edge_length[e] - 1.0 or (from + g.edge_dir[e] * t).distance_to(want) > 1.0:
				continue
			pop.traffic.put_on(spare[put], e, t)
			put += 1
			break
	assert_true(put > 0, "vehicles put on the site's road before it (%d)" % put)
	# The real street for at least 20 s and until enough traffic came by (at most 60 s): no vehicle
	# body inside the closed box.
	var overlaps := 0
	var near := 0
	var elapsed := 0.0
	while elapsed < 60.0:
		if elapsed >= 20.0 and near >= 120:
			break
		# Read the agents between the AI's steps too.
		elapsed += maxf(float(await main.life.between_steps), 1.0 / 60.0)
		for a in pop.traffic.agents:
			if not a.active:
				continue
			var l := s.local(a.pos)
			if absf(l.x) > s.length / 2.0 + 30.0 or absf(l.y) > s.half_width + 3.0:
				continue
			near += 1
			var k := pop.traffic.kinds[a.kind]
			if absf(l.x) < s.length / 2.0 - k.half_length * 0.5 and l.y + k.half_width > s.band.x + 0.3 and l.y - k.half_width < s.band.y:
				overlaps += 1
	var active := 0
	var closest := INF
	for a in pop.traffic.agents:
		if a.active:
			active += 1
			closest = minf(closest, a.pos.distance_to(s.centre))
	print("road works game: %d of %d traffic agents active, the closest %.0f m from the site; population %s" % [active, pop.traffic.agents.size(), closest, pop.get("stats") if "stats" in pop else "-"])
	assert_true(near > 0, "traffic came past the site (%d agent-steps near it)" % near)
	assert_eq(overlaps, 0, "no vehicle drove through the closed lane (%d agent-steps near the site)" % near)
	print("road works game: site %d on road %d (%s) at %s, %d agent-steps of traffic near it, none in the closed lane" % [s.id, s.road_id, s.road_kind, s.centre, near])
	# The player walks at the barriers from the open lane: they stop at the barrier line.
	main.rig.place(WorldOrigin.to_scene(stand, 0.3), s.yaw())
	await wait_physics_frames(20)
	main.rig.reads_devices = false
	var goal := s.point(0.0, s.band.x + 2.0)
	var deepest := -INF
	for i in 60 * 6:
		var here := WorldOrigin.to_world(main.rig.body.global_position)
		deepest = maxf(deepest, s.local(here).y)
		var d := (goal - here).normalized()
		# The camera's yaw turns the stick: push in the world direction the camera faces.
		var yaw: float = main.rig.camera.yaw
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var right := Vector2(cos(yaw), -sin(yaw))
		main.rig.body.input = PlayerInput.make(Vector2(d.dot(right), d.dot(fwd)), yaw)
		await wait_physics_frames(1)
	main.rig.body.input = PlayerInput.make(Vector2.ZERO, 0.0)
	main.rig.reads_devices = true
	var inner := s.band.x + 0.25
	assert_true(deepest > s.band.x - 1.5, "the player walked up to the barriers (reached %.2f m out, barriers at %.2f)" % [deepest, inner])
	assert_true(deepest < inner, "and was stopped by them (reached %.2f m out, barrier line %.2f)" % [deepest, inner])
	print("road works game: the player walking at the barriers reached %.2f m out (closed lane from %.2f, barrier line %.2f)" % [deepest, s.band.x, inner])
	# G-644: the site's work flood light is one of the street lights; at night a real light burns there.
	var lights := main.play_wiring.environment.environment.street_lights
	var head := Vector3.INF
	for p in works.flood_points():
		if Vector2(p.x, p.z).distance_to(s.centre) < s.length:
			head = p
	if not assert_true(head != Vector3.INF, "the site has a work light"):
		return true
	var lamp_at := func() -> Vector3: return WorldOrigin.to_scene(Vector2(head.x, head.z), head.y)
	# The street lights hold each lamp's height above its ground (G-644 fix round): compare heads.
	var listed_at := func() -> bool:
		for i in lights.lamps.size():
			if lights.head_position(i).distance_to(lamp_at.call() as Vector3) < 0.05:
				return true
		return false
	assert_true(await wait_until(listed_at, 60 * 3), "the work light is among the street lights")
	GameLoop.clock.hour = 22.0
	var lit_at := func() -> bool:
		for light in lights.lights:
			if light.visible and light.light_energy > 0.05 and light.position.distance_to(lamp_at.call() as Vector3) < 0.5:
				return true
		return false
	assert_true(await wait_until(lit_at, 60 * 10), "at night a real light burns at the work light (real lights %d, pool %d)" % [lights.lit_lights(), lights.pool])
	GameLoop.clock.hour = 10.0
	# No parked vehicle stands in any planned site's works (those parked before their site was
	# planned were taken away; spots there stay empty).
	var parked := main.play_wiring.parked
	assert_true(parked.keep_clear.is_valid(), "the parked vehicles ask the road works where not to park")
	var in_works := 0
	for id: StringName in parked.vehicles:
		var v := parked.at_spot(id)
		var sp := parked.spot(id)
		if v == null or sp == null or WorldOrigin.to_world(v.global_position).distance_to(sp.point) > ParkedVehicles.AT_SPOT:
			continue
		var h := v.type.spec.half_extents
		if works.closed_footprint(WorldOrigin.to_world(v.global_position), v.global_rotation.y, Vector2(h.x, h.z)):
			in_works += 1
	assert_eq(in_works, 0, "no parked vehicle stands in the works (%d parked)" % parked.vehicles.size())
	print("road works game: %d parked vehicles, none in the works; spots kept closed %d times, %d taken away" % [parked.vehicles.size(), int(parked.stats["closed"]), int(works.stats.get("parked_evicted", 0))])
	# The works are planned clear of the parking spots (the missions' own vehicles keep their places).
	var resolved := 0
	var crowded := 0
	for sp in parked.spots:
		if sp.state != &"ready":
			continue
		resolved += 1
		for sid: int in works.sites:
			var st := works.sites[sid]
			var along := st.local(sp.point)
			var ext := st.extent()
			if along.x > ext.x and along.x < ext.y and along.y > st.band.x - 0.5 and along.y < st.band.y + 0.5:
				crowded += 1
	assert_true(resolved > 0, "some parking spots are resolved (%d)" % resolved)
	assert_eq(crowded, 0, "no planned site lies over a parking spot")
	for sid: int in works.sites:
		assert_false(works.on_a_spot(works.sites[sid]), "site %d is not on a parking spot" % sid)
	print("road works game: %d resolved parking spots, %d planned sites, none on a spot; %d sites gave way" % [resolved, works.sites.size(), int(works.stats.get("yielded", 0))])
	main.queue_free()
	await wait_frames(2)
	return true
