extends TestCase
## Road works in the real game (G-635…G-640), headless: the lane site nearest the start appears when
## the player comes near (the same site the plan makes), with the RDF1 barriers in at most 3 + 3 draw
## calls from any distance; its closed lane reaches the traffic and walkers (`RoadClosures`); no
## vehicle of the street's traffic drives through the closed box; and the player walking at the
## barriers is stopped by them.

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
	main.queue_free()
	await wait_frames(2)
	return true
