extends TestCase
## Cars and buses over flyovers, ramp to ramp (owner, 29 Nov 2026: "driving a car or bus on
## bridges does not work"; decisions G-740, G-741). The streamed regional world, a `Vehicle` from
## the catalogue (the game's own body, crash damping included) steered along a flyover from the
## ground before its ramp, up, over the deck and down to the ground again. Before the fixes a
## bus stalled on every ramp (held level, its driven rear wheels hung out of reach) and a car
## stopped dead where a street lifted to meet the Anna Flyover laid its surface across the ramp
## 0.3 m higher; the Anna Arch path goes through the ramp foot where three raised pieces meet
## (the 28 Nov landing bug). Waits in game time; the vehicle is held (frozen) only while the
## ground 60 m ahead is still loading, which headless runs outpace.

const DeckPath := preload("res://tests/support/deck_path.gd")
const MAX_FRAMES := 60 * 240

## Anna Flyover (Gemini), from Anna Salai's north ramp over the deck and down.
const ANNA := {"id": 2145987290, "at": Vector2(4371.0, 3684.0)}
## Anna Arch Flyover, through the ramp foot at (916, 1111) where three raised pieces meet.
const ANNA_ARCH := {"id": 4279620570, "at": Vector2(1145.0, 1159.0)}

## Forks (G-760): a ramp leaving a road that goes on along the ground. Kathipara, where the ramp
## 10781101850 climbed 1.2 m inside the lanes of 236417520 it forks from, and by the Anna Arch
## flyover, where ramp 11881622480 stands over EVR Periyar Salai 10433322450's lanes (climber/
## other flipped when BAND tightened to 0.1, G-760).
const FORK_KATHIPARA := {"node": Vector2(-655.0, 8037.0), "climber": 10781101850, "other": 236417520}
const FORK_ANNA_ARCH := {"node": Vector2(1225.0, 1174.0), "climber": 11881622480, "other": 10433322450}

var streamer: ChunkStreamer
var holder: Node3D


func before_each() -> void:
	WorldOrigin.recentre(0.0, 0.0)
	holder = Node3D.new()
	root.add_child(holder)
	HandlingRig.ground(holder, 6000.0)
	streamer = ChunkStreamer.new()
	streamer.name = "Chunks"
	holder.add_child(streamer)
	streamer.start(CityTestKit.regional_kit())


func test_car_crosses_the_anna_flyover() -> bool:
	return await _cross(ANNA, &"hatchback")


## The bus is also pitched along the ramps and level on the flat deck (G-740).
func test_bus_crosses_the_anna_flyover() -> bool:
	return await _cross(ANNA, &"bus", true)


func test_car_crosses_the_anna_arch_flyover() -> bool:
	return await _cross(ANNA_ARCH, &"hatchback")


func test_bus_crosses_the_anna_arch_flyover() -> bool:
	return await _cross(ANNA_ARCH, &"bus")


func _cross(bridge: Dictionary, variant: StringName, check_pitch: bool = false) -> bool:
	var kit := CityTestKit.regional_kit()
	var at: Vector2 = bridge["at"]
	var path := DeckPath.build(kit.layouts.layout_for(kit.source.cell_at(at)), int(bridge["id"]), at, 1)
	if not assert_true(not path.is_empty(), "found the flyover %d in the data" % int(bridge["id"])):
		return _finish()
	var pts: PackedVector2Array = path["pts"]
	var hs: PackedFloat32Array = path["hs"]
	var total := DeckPath.length(pts)
	var top := 0.0
	for h in hs:
		top = maxf(top, h)
	assert_true(hs[0] < 0.05 and hs[hs.size() - 1] < 0.05, "the path starts and ends on the ground")
	assert_true(top > 6.0, "and climbs to the deck (%.1f m)" % top)
	var start := pts[0]
	WorldOrigin.recentre(start.x, start.y)
	streamer.focus = start
	assert_true(await wait_until(func() -> bool: return streamer.world_ready_around(start, 120.0), MAX_FRAMES), "the start loads")
	var v := Vehicle.create(variant, StringName("bridge_%s" % variant))
	var dir0 := (pts[1] - pts[0]).normalized()
	holder.add_child(v)
	v.place(WorldOrigin.to_scene(start, hs[0]), atan2(-dir0.x, -dir0.y))
	v.take_controls()
	await wait_physics_frames(30)
	var spec := v.type.spec
	var cruise := minf(19.5, spec.max_speed * 0.85)
	var look := 20.0 if variant == &"bus" else 14.0
	var travelled := 0.0
	var peak := -INF
	var worst_gap := 0.0
	var ramp_frames := 0
	var ramp_short := 0
	var deck_min := INF
	var drops: PackedStringArray = []
	var stalled := 0
	var last := 0.0
	var max_pitch := 0.0
	var deck_pitch := 0.0
	for frame in 60 * 240:
		var here := WorldOrigin.to_world(v.global_position)
		travelled = DeckPath.closest(pts, here).x
		if travelled > total - 15.0:
			break
		var target := DeckPath.point_at(pts, travelled + look)
		var err := wrapf(atan2(-(target.x - here.x), -(target.y - here.y)) - v.yaw(), -PI, PI)
		var speed := v.forward_speed()
		v.set_controls(1.0 if speed < cruise else 0.0, clampf(-err * 2.5, -1.0, 1.0), 1.0 if speed > cruise + 1.5 else 0.0)
		streamer.focus = here
		var ahead := DeckPath.point_at(pts, travelled + 60.0)
		if not streamer.world_ready_around(ahead, 40.0):
			var keep := v.linear_velocity
			v.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			v.freeze = true
			await wait_until(func() -> bool: return streamer.world_ready_around(ahead, 40.0), MAX_FRAMES)
			v.freeze = false
			v.linear_velocity = keep
			await tree.physics_frame
			v.linear_velocity = keep
			last = 0.0
		await tree.physics_frame
		var surface := DeckPath.height_at(pts, hs, travelled)
		var slope := absf(DeckPath.height_at(pts, hs, travelled + 2.0) - DeckPath.height_at(pts, hs, travelled - 2.0)) / 4.0
		var y := v.global_position.y
		peak = maxf(peak, y - spec.half_extents.y)
		if surface > 1.0:
			worst_gap = maxf(worst_gap, absf(y - v.type.ride_height - surface))
		var now := v.forward_speed()
		if last > 0.0 and last - now > 4.0:
			drops.append("%.1f -> %.1f m/s at %.0f m (surface %.2f m)" % [last, now, travelled, surface])
		last = now
		if slope > 0.03:
			ramp_frames += 1
			var touching := 0
			for w in spec.wheels.size():
				if v.wheel_in_contact(w):
					touching += 1
			if touching < spec.wheels.size():
				ramp_short += 1
			max_pitch = maxf(max_pitch, absf(v.pitch()))
		if surface > top - 0.3 and slope < 0.005:
			deck_min = minf(deck_min, now)
			# Level only where the whole vehicle (and the ramp's crest behind) is on the flat.
			var span := spec.half_extents.z * 2.0 + 4.0
			if absf(DeckPath.height_at(pts, hs, travelled + span) - surface) < 0.01 and absf(DeckPath.height_at(pts, hs, travelled - span) - surface) < 0.01:
				deck_pitch = maxf(deck_pitch, absf(v.pitch()))
		stalled = stalled + 1 if absf(now) < 1.0 else 0
		if stalled > 240:
			break
	v.set_controls(0.0, 0.0, 1.0)
	var label := "%s over %d" % [variant, int(bridge["id"])]
	assert_true(travelled > total - 20.0, "%s: drove the whole way, ground to ground (%.0f of %.0f m)" % [label, travelled, total])
	assert_true(peak > top - 0.5, "%s: rode up onto the deck (chassis bottom %.2f m, deck %.1f m)" % [label, peak, top])
	assert_true(worst_gap < 0.5, "%s: stayed on the ramp and deck surface (worst %.2f m off it)" % [label, worst_gap])
	assert_true(drops.is_empty(), "%s: never stopped short against anything: %s" % [label, ", ".join(drops)])
	assert_true(deck_min > 6.0, "%s: kept going on the deck (slowest %.1f m/s)" % [label, deck_min])
	assert_true(ramp_frames > 60 and ramp_short < ramp_frames / 10, "%s: wheels on the ramps (%d of %d steps short of a wheel)" % [label, ramp_short, ramp_frames])
	if check_pitch:
		assert_true(max_pitch > 0.03, "pitched along the ramps (up to %.3f rad)" % max_pitch)
		# Within 1:50: where the two carriageways' decks overlap, the strip nearer the other one
		# follows it (G-741), so the flat deck is flat to about a centimetre per metre.
		assert_true(deck_pitch < 0.02, "level on the flat deck (%.4f rad)" % deck_pitch)
	v.queue_free()
	return _finish()


## The owner's case (29 Nov 2026): two arrive at a fork, one takes the ramp, the other goes on
## along the road, at the same time. A car up the ramp in its lane nearest the road and a bus along
## the road in its lane nearest the ramp, 25 m apart, both through the shared stretch.
func test_car_up_the_ramp_and_bus_along_the_road_at_once_at_kathipara() -> bool:
	return await _fork(FORK_KATHIPARA, &"hatchback", &"bus")


## And the other way round: the bus takes the ramp, the car stays on the road.
func test_bus_up_the_ramp_and_car_along_the_road_at_once_by_the_anna_arch() -> bool:
	return await _fork(FORK_ANNA_ARCH, &"bus", &"hatchback")


func _fork(spot: Dictionary, ramp_variant: StringName, road_variant: StringName) -> bool:
	var kit := CityTestKit.regional_kit()
	var source := kit.source as RegionalWorldSource
	var node: Vector2 = spot["node"]
	var roads := source.tile_roads(source.tile_at(node)).roads
	var pair: ForkHeights.Pair = null
	for p in ForkHeights.pairs(roads):
		if p.node.distance_to(node) < 2.0 and p.climber.id == int(spot["climber"]) and p.other.id == int(spot["other"]):
			pair = p
	if not assert_true(pair != null, "found the fork at %s in the data" % node):
		return _finish()
	assert_true(pair.gap < DeckMeshes.SNAP, "the ramp stays within %.1f m of the road where they overlap (%.2f m over %.0f m)" % [DeckMeshes.SNAP, pair.gap, pair.overlap])
	var paths := DeckPath.fork_paths(roads, pair)
	if not assert_eq(paths.size(), 2, "a line along the road and one up the ramp"):
		return _finish()
	var ground: Dictionary = paths[0]
	var ramp: Dictionary = paths[1]
	var start: Vector2 = (ground["pts"] as PackedVector2Array)[0]
	WorldOrigin.recentre(start.x, start.y)
	streamer.focus = start
	assert_true(await wait_until(func() -> bool: return streamer.world_ready_around(start, 150.0), MAX_FRAMES), "the fork loads")
	# The ramp vehicle 25 m ahead of the road vehicle on the shared approach.
	var drivers: Array[Dictionary] = [_driver(ramp, ramp_variant, 25.0), _driver(ground, road_variant, 0.0)]
	# Where the two carriageways share the ground: from the node to the end of the overlap.
	var node_d: float = ground["node_d"]
	drivers[1]["window"] = Vector2(node_d - 5.0, node_d + pair.overlap)
	await wait_physics_frames(30)
	for frame in MAX_FRAMES:
		var done := true
		var mid := Vector2.ZERO
		for dr in drivers:
			if not _steer(dr):
				done = false
			mid += WorldOrigin.to_world((dr["v"] as Vehicle).global_position) / drivers.size()
		if done:
			break
		streamer.focus = mid
		if not streamer.world_ready_around(mid, 120.0):
			for dr in drivers:
				(dr["v"] as Vehicle).freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
				(dr["v"] as Vehicle).freeze = true
			await wait_until(func() -> bool: return streamer.world_ready_around(mid, 120.0), MAX_FRAMES)
			for dr in drivers:
				(dr["v"] as Vehicle).freeze = false
				dr["last"] = 0.0
		await tree.physics_frame
		for dr in drivers:
			_watch(dr)
	for dr in drivers:
		var v: Vehicle = dr["v"]
		var label := "%s %s" % [dr["variant"], dr["label"]]
		var total: float = dr["total"]
		assert_true(float(dr["travelled"]) > total - 20.0, "%s: drove through the fork (%.0f of %.0f m)" % [label, float(dr["travelled"]), total])
		assert_true((dr["drops"] as Array).is_empty(), "%s: never stopped short against anything: %s" % [label, str(dr["drops"])])
		assert_true(float(dr["worst"]) < 0.5, "%s: stayed on its own surface (worst %.2f m off it)" % [label, float(dr["worst"])])
		v.queue_free()
	var top: float = 0.0
	for h in (ramp["hs"] as PackedFloat32Array):
		top = maxf(top, h)
	assert_true(float(drivers[0]["peak"]) > minf(top, 3.0) - 0.5, "the ramp vehicle went up (%.2f m, ramp %.1f m)" % [float(drivers[0]["peak"]), top])
	assert_true(float(drivers[1]["window_peak"]) < 0.6, "the road vehicle stayed on the road beside the ramp (%.2f m)" % float(drivers[1]["window_peak"]))
	return _finish()


## A vehicle on a fork line, `ahead` metres from its start, with its run's numbers.
func _driver(path: Dictionary, variant: StringName, ahead: float) -> Dictionary:
	var pts: PackedVector2Array = path["pts"]
	var hs: PackedFloat32Array = path["hs"]
	var at := DeckPath.point_at(pts, ahead)
	var next := DeckPath.point_at(pts, ahead + 2.0)
	var v := Vehicle.create(variant, StringName("fork_%s" % variant))
	holder.add_child(v)
	v.place(WorldOrigin.to_scene(at, DeckPath.height_at(pts, hs, ahead)), atan2(-(next - at).x, -(next - at).y))
	v.take_controls()
	return {"v": v, "pts": pts, "hs": hs, "total": DeckPath.length(pts), "label": path["label"], "variant": variant, "travelled": ahead, "drops": [], "worst": 0.0, "peak": -INF, "window": Vector2(0.0, INF), "window_peak": -INF, "last": 0.0}


## Steers one fork driver for this step; false once it is through.
func _steer(dr: Dictionary) -> bool:
	var v: Vehicle = dr["v"]
	var pts: PackedVector2Array = dr["pts"]
	var here := WorldOrigin.to_world(v.global_position)
	var travelled := DeckPath.closest(pts, here).x
	dr["travelled"] = travelled
	if travelled > float(dr["total"]) - 15.0:
		v.set_controls(0.0, 0.0, 1.0)
		return true
	var target := DeckPath.point_at(pts, travelled + (16.0 if dr["variant"] == &"bus" else 10.0))
	var err := wrapf(atan2(-(target.x - here.x), -(target.y - here.y)) - v.yaw(), -PI, PI)
	var speed := v.forward_speed()
	# Both at a city pace (the road and the ramp at once, as two drivers would).
	v.set_controls(1.0 if speed < 11.0 else 0.0, clampf(-err * 2.5, -1.0, 1.0), 1.0 if speed > 12.5 else 0.0)
	return false


## After a step: surface gap, height reached and sudden stops of one fork driver.
func _watch(dr: Dictionary) -> void:
	var v: Vehicle = dr["v"]
	var pts: PackedVector2Array = dr["pts"]
	var travelled: float = dr["travelled"]
	if travelled > float(dr["total"]) - 15.0:
		return
	var surface := DeckPath.height_at(pts, dr["hs"] as PackedFloat32Array, travelled)
	var bottom := v.global_position.y - v.type.ride_height
	dr["peak"] = maxf(float(dr["peak"]), bottom)
	var window: Vector2 = dr["window"]
	if travelled >= window.x and travelled <= window.y:
		dr["window_peak"] = maxf(float(dr["window_peak"]), bottom)
	dr["worst"] = maxf(float(dr["worst"]), absf(bottom - surface))
	var now := v.forward_speed()
	var last: float = dr["last"]
	if last > 0.0 and last - now > 4.0:
		(dr["drops"] as Array).append("%.1f -> %.1f m/s at %.0f m (surface %.2f m)" % [last, now, travelled, surface])
	dr["last"] = now


## Puts the floating origin back for the tests that follow (they assume world = scene metres).
func _finish() -> bool:
	streamer.clear()
	WorldOrigin.recentre(0.0, 0.0)
	return true
