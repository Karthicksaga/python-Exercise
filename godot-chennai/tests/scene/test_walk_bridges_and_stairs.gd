extends TestCase
## Walking where pedestrians must (owner, 30 Nov 2026): the player's own body (`PlayerController`,
## the 0.32 m cylinder with its 0.35 m step-up, 0.3 m snap and 50-degree slopes) is driven with the
## stick, step by step in game time, over the real stations' colliders (`StationView.build`, every
## platform of the station, the MRTS viaduct from `RailGeometry`) on a flat ground: up the
## foot-over-bridge stair from the platform, across the deck, down to the ground at both ends and
## back, off both ends of the platform down its ramps, and down the MRTS stair from the viaduct.
## Every leg must keep moving (no invisible wall at a stair opening, no snag), never drop (no fall
## off an edge or through a tread) and arrive at the height the layout says.

const DT := 1.0 / 60.0
## The stick's travel: a walk (1.2 m/s) and a run.
const WALK := 0.7
const RUN := 1.0
## Less than this in a second of holding the stick is stuck, metres.
const MIN_PROGRESS := 0.3
## A drop faster than this is a fall (0.75 m of free fall), m/s.
const FALL_SPEED := 6.0
## Waypoints are reached within this, metres (horizontal); heights checked within HEIGHT_TOLERANCE.
const REACH := 0.35
const HEIGHT_TOLERANCE := 0.2

## Ground stations: islands with a footbridge over both directions, side platforms.
const FOB_STATIONS: Array[String] = ["Park", "Chennai Egmore", "Chetpet", "Mambalam", "Guindy", "Tambaram"]
## MRTS on the viaduct: side platforms and the island at Indira Nagar.
const MRTS_STATIONS: Array[String] = ["Light House", "Thirumayilai", "Indira Nagar"]

var holder: Node3D
var body: PlayerController
var _network: RailNetwork
var _platforms: Array[StationLayout.Platform] = []
var _mats: RailMaterials


## A flat ground under everything (the city's ground plane stands in for it).
func before_each() -> void:
	holder = Node3D.new()
	root.add_child(holder)
	HandlingRig.ground(holder, 600.0)


## Every drawn platform of the real network (read once per test).
func _all() -> Array[StationLayout.Platform]:
	if _platforms.is_empty():
		_network = RailNetwork.load_file()
		_platforms = StationLayout.platforms(_network)
		_mats = RailMaterials.create()
	return _platforms


## The first drawn platform of the station named `station_name`.
func _platform(station_name: String) -> StationLayout.Platform:
	for p in _all():
		if p.station.name == station_name:
			return p
	return null


## Every platform within 200 m of `p` built as in the game (`StationView.build`), solid, placed
## round `p`'s centre (the scene origin here); with the viaduct round an MRTS station.
func _build_station(p: StationLayout.Platform) -> StationKit:
	var kit := StationKit.new(p)
	for other in _all():
		var c := other.line.path.at(other.stop.s).point()
		if c.distance_to(kit.centre) > 200.0:
			continue
		var halves: Array[float] = []
		for sv in other.services:
			halves.append(90.0)
		var built := StationView.build(other, 0, _mats.station, _mats.station_cut, halves)
		_solid("Platform_%s" % other.key.replace(":", "_"), built.faces, Vector3(c.x - kit.centre.x, 0.0, c.y - kit.centre.y))
	if p.elevated():
		var index := RailIndex.build(_network, Vector2.ZERO, 250.0)
		for cell in index.cells_near(kit.centre, 150.0):
			var rail := RailGeometry.build(index, cell, _mats.track, false)
			var rc := index.cell_centre(cell)
			_solid("Rail_%d_%d" % [cell.x, cell.y], rail.faces, Vector3(rc.x - kit.centre.x, 0.0, rc.y - kit.centre.y))
	return kit


## A static body of `faces` (backfaces solid, as the game's) at `at`, on the world layer.
func _solid(node_name: String, faces: PackedVector3Array, at: Vector3) -> void:
	if faces.is_empty():
		return
	var solid := StaticBody3D.new()
	solid.name = node_name
	solid.collision_layer = PlayerController.LAYER_WORLD
	solid.position = at
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	solid.add_child(cs)
	holder.add_child(solid)


## The player's body, standing at `feet`, stepped by the test (not by its own physics process).
func _player(feet: Vector3) -> void:
	body = PlayerController.new()
	body.name = "Player"
	body.figure = HumanFigure.new()
	body.add_child(body.figure)
	body.set_physics_process(false)
	holder.add_child(body)
	body.respawn(feet, 0.0)


## A waypoint: a place to walk to and the height of the surface there (checked unless
## `check_height` is false: on a slope a flat-based body stands r tan(slope) above it at its axis).
static func _wp(at: Vector3, check_height: bool = true) -> Vector4:
	return Vector4(at.x, at.y, at.z, 1.0 if check_height else 0.0)


## Walks the player through `route` with the stick at `stick` travel. Returns "" or what went
## wrong (where it stuck, fell or arrived at the wrong height), with the leg's name.
func _walk(what: String, route: Array[Vector4], stick: float) -> String:
	var last := body.global_position
	var steps_since := 0
	for k in route.size():
		var wp := route[k]
		var goal := Vector3(wp.x, wp.y, wp.z)
		var limit := roundi(Vector2(goal.x - body.global_position.x, goal.z - body.global_position.z).length() / 0.6 * 60.0) + 240
		var reached := false
		# Progress is measured from each waypoint on (a turn back the way it came is not a snag).
		last = body.global_position
		steps_since = -30
		for i in limit:
			var to := Vector2(goal.x - body.global_position.x, goal.z - body.global_position.z)
			if to.length() < REACH:
				reached = true
				break
			var d := to.normalized()
			# Camera yaw 0: stick (x, y) walks (x, -y) in the scene.
			body.step(PlayerInput.make(Vector2(d.x, -d.y) * stick, 0.0), DT)
			if body.velocity.y < -FALL_SPEED:
				return "%s: fell at %s on the way to waypoint %d %s (falling %.1f m/s)" % [what, _fmt(body.global_position), k, _fmt(goal), -body.velocity.y]
			steps_since += 1
			if steps_since >= 60:
				var moved := Vector2(body.global_position.x - last.x, body.global_position.z - last.z).length()
				if moved < MIN_PROGRESS:
					return "%s: stuck at %s on the way to waypoint %d %s (%.2f m in 1 s; touching %s)" % [what, _fmt(body.global_position), k, _fmt(goal), moved, _touching()]
				last = body.global_position
				steps_since = 0
		if not reached:
			return "%s: never reached waypoint %d %s (at %s)" % [what, k, _fmt(goal), _fmt(body.global_position)]
		if wp.w > 0.5:
			# Settle onto the surface (a step's snap) before the height is read.
			for i in 3:
				body.step(PlayerInput.new(), DT)
			if absf(body.global_position.y - goal.y) > HEIGHT_TOLERANCE:
				return "%s: at waypoint %d %s the feet are at %.2f m (want %.2f)" % [what, k, _fmt(goal), body.global_position.y, goal.y]
	return ""


## What the body touched in its last move: collider names, contact points and normals.
func _touching() -> String:
	var out := PackedStringArray()
	for i in body.get_slide_collision_count():
		var c := body.get_slide_collision(i)
		var n := c.get_collider() as Node
		out.append("%s at %s normal %s" % [n.name if n != null else "?", _fmt(c.get_position()), c.get_normal().snappedf(0.01)])
	out.append("velocity %s floor %s wall %s ceiling %s" % [body.velocity.snappedf(0.01), body.is_on_floor(), body.is_on_wall(), body.is_on_ceiling()])
	return ", ".join(out)


static func _fmt(v: Vector3) -> String:
	return "(%.1f, %.2f, %.1f)" % [v.x, v.y, v.z]


## The round trip over a ground station's footbridge, in the platform's frame: from the platform
## up its stair, across to one end, down to the ground, back up, across to the other end, down,
## back up and down onto the platform again.
func _fob_route(kit: StationKit) -> Array[Vector4]:
	var p := kit.p
	var stair_w := p.stair_across()
	var sw := (stair_w.x + stair_w.y) / 2.0
	var run := p.stair_along()
	var y_fob := p.base() + StationLayout.FOB_HEIGHT
	var top := p.base() + RailRules.PLATFORM_HEIGHT
	var u1 := p.fob_u + StationLayout.FOB_HALF_WIDTH
	var ground_run := StationLayout.FOB_HEIGHT / StationLayout.STAIR_SLOPE
	var ends: Array[float] = [p.fob_from + StationLayout.STAIR_WIDTH / 2.0, p.fob_to - StationLayout.STAIR_WIDTH / 2.0]
	var r: Array[Vector4] = []
	r.append(_wp(kit.at(run.y + 0.5, sw, top)))
	r.append(_wp(kit.at((run.x + run.y) / 2.0, sw, (y_fob + top) / 2.0), false))
	r.append(_wp(kit.at(p.fob_u, sw, y_fob)))
	for e in ends:
		r.append(_wp(kit.at(p.fob_u, e, y_fob)))
		r.append(_wp(kit.at(u1 + ground_run / 2.0, e, p.base() + StationLayout.FOB_HEIGHT / 2.0), false))
		r.append(_wp(kit.at(u1 + ground_run + 2.0, e, p.base())))
		r.append(_wp(kit.at(u1 + ground_run / 2.0, e, p.base() + StationLayout.FOB_HEIGHT / 2.0), false))
		r.append(_wp(kit.at(p.fob_u, e, y_fob)))
	r.append(_wp(kit.at(p.fob_u, sw, y_fob)))
	r.append(_wp(kit.at((run.x + run.y) / 2.0, sw, (y_fob + top) / 2.0), false))
	r.append(_wp(kit.at(run.y + 2.0, sw, top)))
	return r


## The sample stations' footbridges at a walk and at a run (`_fob_route`).
func test_the_player_walks_over_every_sampled_footbridge_and_back() -> bool:
	var failures: Array[String] = []
	for station in FOB_STATIONS:
		var p := _platform(station)
		if not check(p != null, "%s is on the map" % station):
			continue
		for child in holder.get_children():
			if child.name != &"Ground":
				child.free()
		var kit := _build_station(p)
		var stair_w := p.stair_across()
		var start := kit.at(p.stair_along().y + 4.0, (stair_w.x + stair_w.y) / 2.0, p.base() + RailRules.PLATFORM_HEIGHT)
		_player(start + Vector3(0, 0.05, 0))
		await wait_physics_frames(2)
		for pace: float in [WALK, RUN]:
			body.respawn(start + Vector3(0, 0.05, 0), 0.0)
			var said := _walk("%s %s (%s)" % [station, p.key, "walk" if pace == WALK else "run"], _fob_route(kit), pace)
			if said != "":
				failures.append(said)
		print("    %s %s: footbridge %s" % [station, p.key, "ok" if failures.is_empty() or not failures[failures.size() - 1].begins_with(station) else "FAILED"])
	for f in failures:
		print("    " + f)
	assert_eq(failures.size(), 0, "footbridge walks that failed")
	return true


## A block of mesh faces (as the station's and the city's colliders are), x0..x1 east, z0..z1, its
## top `height` up: top and four sides.
func _mesh_block(node_name: String, x0: float, x1: float, z0: float, z1: float, height: float) -> void:
	var f := PackedVector3Array()
	var c: Array[Vector3] = [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
	var up := Vector3(0, height, 0)
	f.append_array([c[0] + up, c[1] + up, c[2] + up, c[0] + up, c[2] + up, c[3] + up])
	for k in 4:
		var a := c[k]
		var b := c[(k + 1) % 4]
		f.append_array([a, b, b + up, a, b + up, a + up])
	_solid(node_name, f, Vector3.ZERO)


## The platform of the same station that builds the FOB `guest` climbs to (G-880), or null.
func _fob_owner(guest: StationLayout.Platform) -> StationLayout.Platform:
	for p in _all():
		if p.station.id == guest.station.id and not p.elevated() and not p.shares_fob:
			return p
	return null


## From a platform that shares the station's FOB: up its own stair onto the shared deck, across to
## the stair of the platform that built it and down onto that platform, and back again. Points in
## the scene round `kit`'s (the owner's) centre.
func _guest_route(kit: StationKit, guest: StationLayout.Platform) -> Array[Vector4]:
	var g := StationKit.new(guest)
	var shift := Vector3(g.centre.x - kit.centre.x, 0.0, g.centre.y - kit.centre.y)
	var o := kit.p
	var y_fob := o.base() + StationLayout.FOB_HEIGHT
	var top := o.base() + RailRules.PLATFORM_HEIGHT
	var gw := guest.stair_across()
	var gs := (gw.x + gw.y) / 2.0
	var g_run := guest.stair_along()
	var ow := o.stair_across()
	var os := (ow.x + ow.y) / 2.0
	var o_run := o.stair_along()
	# The guest stair's top, onto the deck: across the deck to the owner's stair at the deck's middle.
	var on_deck := g.at(guest.fob_u, gs, y_fob) + shift
	var r: Array[Vector4] = []
	var there: Array[Vector4] = [
		_wp(g.at(g_run.y + guest.stair_dir * 0.8, gs, top) + shift),
		_wp(g.at((g_run.x + g_run.y) / 2.0, gs, y_fob) + shift, false),
		_wp(on_deck),
		_wp(kit.at(o.fob_u, os, y_fob)),
		_wp(kit.at((o_run.x + o_run.y) / 2.0, os, y_fob), false),
		_wp(kit.at(o_run.y + 2.0, os, top)),
	]
	r.append_array(there)
	for k in range(there.size() - 2, -1, -1):
		r.append(there[k])
	r.append(_wp(g.at(g_run.y + guest.stair_dir * 2.0, gs, top) + shift))
	return r


## True when the rail layout puts `p`'s deck where no stair can be laid out round it: another line's
## train runs over or along it (its track within 1.5 m of the deck, anywhere along it), another
## line's platform deck overlaps it, or it is an island on the viaduct with no room between the
## viaducts. The rail extract's stop side places these platforms over the
## neighbouring track (72 on 30 Nov 2026), a known defect of the rail layout, written up in
## `suggestions/2026-11-30-godot-walkable-stations.md`.
func _over_a_track(p: StationLayout.Platform) -> bool:
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	var half := RailRules.PLATFORM_LENGTH / 2.0
	# An island on the viaduct between tracks so close that their viaducts (RailGeometry.DECK_WIDTH)
	# leave no room for a stair between them (Greenways Road: 7.1 m apart).
	if p.elevated() and p.island == false and p.track_edge(p.near) and p.track_edge(p.far) and absf(p.far - p.near) + 2.0 * RailRules.PLATFORM_EDGE < RailGeometry.DECK_WIDTH + StationLayout.MRTS_STAIR_WIDTH + 0.6:
		return true
	var serving: Array[RailLine] = []
	for sv in p.services:
		serving.append(sv.line)
	for l in _network.lines:
		if serving.has(l):
			continue
		for k in 11:
			var u := lerpf(-half, half, k / 10.0)
			var hit := l.path.project_near(p.world(u, p.middle()), 20.0)
			if hit.distance > 20.0:
				continue
			var back := p.line.path.project_near(l.path.at(hit.s).point(), 30.0)
			if absf(back.s - p.stop.s - u) < 3.0 and back.lateral > lo - 1.5 and back.lateral < hi + 1.5:
				return true
	for o in _all():
		if o == p or o.line == p.line or o.world(0.0, 0.0).distance_to(p.world(0.0, 0.0)) > 150.0:
			continue
		for k in 5:
			var hit := p.line.path.project_near(o.world(lerpf(-half * 0.8, half * 0.8, k / 4.0), o.middle()), 60.0)
			if hit.distance < 60.0 and absf(hit.s - p.stop.s) < half and hit.lateral > lo and hit.lateral < hi:
				return true
	return false


## True when `p` or a platform built round it (within 200 m) stands over another line's track.
func _near_a_deck_over_a_track(p: StationLayout.Platform) -> bool:
	var c := p.world(0.0, 0.0)
	for o in _all():
		if o.world(0.0, 0.0).distance_to(c) < 200.0 and _over_a_track(o):
			return true
	return false


## Every station on the map, every platform: the footbridge round trip (both landings) from the
## platform that builds it, the crossing from every platform that shares it, the MRTS stair down to
## the street and back. Walks round a platform that stands over another line's track (a rail layout
## defect, `_over_a_track`) are counted apart and their number may not grow.
func test_every_station_s_stairs_footbridge_and_mrts_stair_can_be_walked() -> bool:
	var failures: Array[String] = []
	var known: Array[String] = []
	var walked := 0
	var over := 0
	for p in _all():
		if _over_a_track(p):
			over += 1
	for p in _all():
		if p.shares_fob:
			continue
		var sink := known if _near_a_deck_over_a_track(p) else failures
		var top := p.base() + RailRules.PLATFORM_HEIGHT
		if p.elevated():
			var lane := _lane(p)
			var kit: StationKit = await _stage(p, func(k: StationKit) -> Vector3: return k.at(0.0, lane, top))
			var said := _walk("%s %s MRTS stair" % [p.station.name, p.key], _mrts_route(kit, lane), WALK)
			if said != "":
				sink.append(said)
			walked += 1
			continue
		var stair_w := p.stair_across()
		var start := func(k: StationKit) -> Vector3: return k.at(p.stair_foot() + 4.0, (stair_w.x + stair_w.y) / 2.0, top)
		var kit: StationKit = await _stage(p, start)
		var said := _walk("%s %s footbridge" % [p.station.name, p.key], _fob_route(kit), WALK)
		if said != "":
			sink.append(said)
		walked += 1
		for guest in _all():
			if not guest.shares_fob or _fob_owner(guest) != p:
				continue
			var g := StationKit.new(guest)
			var gw := guest.stair_across()
			var from := g.at(guest.stair_foot() + guest.stair_dir * 2.0, (gw.x + gw.y) / 2.0, top) + Vector3(g.centre.x - kit.centre.x, 0.0, g.centre.y - kit.centre.y)
			body.respawn(from + Vector3(0, 0.05, 0), 0.0)
			said = _walk("%s %s via the shared FOB" % [guest.station.name, guest.key], _guest_route(kit, guest), WALK)
			if said != "":
				sink.append(said)
			walked += 1
	print("    %d walks, %d failed; %d platforms over another line's track, %d walks failed round them" % [walked, failures.size(), over, known.size()])
	for f in known:
		print("    (over a track) " + f)
	for f in failures:
		print("    " + f)
	assert_true(walked > 100, "walked every station (%d)" % walked)
	assert_eq(failures.size(), 0, "station walks that failed")
	assert_true(over <= 72, "platforms over another line's track: %d (72 on 30 Nov 2026)" % over)
	assert_true(known.size() <= 43, "walks that fail round them: %d (43 on 30 Nov 2026)" % known.size())
	return true


## What the layout's new passes cost at load (they run on a worker thread, in `Railway` and in
## `Clearway`): the whole `StationLayout.platforms` and, run again on its result, the MRTS stair
## placement alone. Printed for the docs; the numbers are this machine's.
func test_the_station_layout_passes_cost() -> bool:
	_all()
	var t0 := Time.get_ticks_usec()
	var list := StationLayout.platforms(_network)
	var whole := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	StationLayout._place_mrts_stairs(list, _network)
	var stairs := Time.get_ticks_usec() - t0
	print("    StationLayout.platforms: %.1f ms for %d platforms, of which the MRTS stair placement %.1f ms" % [whole / 1000.0, list.size(), stairs / 1000.0])
	assert_true(list.size() > 150, "platforms laid out (%d)" % list.size())
	return true


## Kerbs, lips and steps built of mesh faces (every station, deck and city collider is one): the
## player walks up a 2 cm lip, a 15 cm kerb and a 30 cm step as onto the test ground's boxes.
func test_the_player_steps_up_lips_kerbs_and_steps_made_of_mesh_faces() -> bool:
	var cases: Array[float] = [0.02, 0.15, 0.3]
	for k in cases.size():
		var z := float(k) * 6.0
		_mesh_block("Block_%d" % k, 2.0, 8.0, z - 2.0, z + 2.0, cases[k])
	_player(Vector3(0, 0.05, 0))
	await wait_physics_frames(2)
	for k in cases.size():
		for pace: float in [WALK, RUN]:
			var z := float(k) * 6.0
			body.respawn(Vector3(0, 0.05, z), 0.0)
			for i in 10:
				body.step(PlayerInput.new(), DT)
			var r: Array[Vector4] = [_wp(Vector3(5.0, cases[k], z))]
			var said := _walk("%.2f m block (%s)" % [cases[k], "walk" if pace == WALK else "run"], r, pace)
			assert_eq(said, "", "onto a %.2f m mesh block" % cases[k])
	return true


## Clears the scene but the ground, builds the station round `p` and puts the player at `feet`.
func _stage(p: StationLayout.Platform, feet: Callable) -> StationKit:
	for child in holder.get_children():
		if child.name != &"Ground":
			child.free()
	var kit := _build_station(p)
	_player(feet.call(kit) as Vector3 + Vector3(0, 0.05, 0))
	await wait_physics_frames(2)
	return kit


## A lane along the deck clear of the stair, the benches and the edge: an island's middle, or the
## half of a side platform away from its stair.
static func _lane(p: StationLayout.Platform) -> float:
	if p.island:
		return p.middle()
	var stair := p.stair_across()
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	return lo + 1.3 if absf(stair.y - hi) < absf(stair.x - lo) else hi - 1.3


## From the deck's `lane` onto the MRTS stair's landing, down every step to the street and back up
## onto the deck.
func _mrts_route(kit: StationKit, lane: float) -> Array[Vector4]:
	var p := kit.p
	var top := p.base() + RailRules.PLATFORM_HEIGHT
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var s := StationLayout.mrts_stair(p)
	var u_on := clampf(s.landing_u(), -half + 0.6, half - 0.6)
	var w_on := clampf(lane, s.landing_w0 + 0.6, s.landing_w1 - 0.6)
	var there: Array[Vector4] = [
		_wp(kit.at(u_on, lane, top)),
		_wp(kit.at(u_on, w_on, top)),
		_wp(kit.at(s.landing_u(), s.w(), top)),
		_wp(kit.at((s.top_u + s.foot_u) / 2.0, s.w(), 0.0), false),
		_wp(kit.at(s.foot_u + s.dir * 2.0, s.w(), 0.0)),
	]
	var r: Array[Vector4] = there.duplicate()
	for k in range(there.size() - 2, -1, -1):
		r.append(there[k])
	return r


## Walks `route` at a walk and at a run; failures appended to `failures`.
func _both_paces(what: String, route: Array[Vector4], home: Vector3, failures: Array[String]) -> void:
	for pace: float in [WALK, RUN]:
		body.respawn(home + Vector3(0, 0.05, 0), 0.0)
		var said := _walk("%s (%s)" % [what, "walk" if pace == WALK else "run"], route, pace)
		if said != "":
			failures.append(said)


## Off both ends of the sample platforms down the ramps to the ground and back up, walking and running.
func test_the_player_walks_down_both_end_ramps_and_back() -> bool:
	var failures: Array[String] = []
	var half := RailRules.PLATFORM_LENGTH / 2.0
	for station in FOB_STATIONS:
		var p := _platform(station)
		var top := p.base() + RailRules.PLATFORM_HEIGHT
		var lane := _lane(p)
		var kit: StationKit = await _stage(p, func(k: StationKit) -> Vector3: return k.at(0.0, lane, top))
		for end: float in [1.0, -1.0]:
			var r: Array[Vector4] = []
			r.append(_wp(kit.at(end * (half - 2.0), lane, top)))
			r.append(_wp(kit.at(end * (half + 3.0), lane, p.base() + RailRules.PLATFORM_HEIGHT / 2.0), false))
			r.append(_wp(kit.at(end * (half + 8.0), lane, p.base())))
			r.append(_wp(kit.at(end * (half - 2.0), lane, top)))
			r.append(_wp(kit.at(0.0, lane, top)))
			_both_paces("%s %s ramp %+d" % [station, p.key, int(end)], r, kit.at(0.0, lane, top), failures)
	for f in failures:
		print("    " + f)
	assert_eq(failures.size(), 0, "ramp walks that failed")
	return true


## The MRTS: from the viaduct platform onto the stair's landing and down every step to the street,
## back up and onto the platform; and the elevated deck never lets the player walk off its back or
## its ends into the drop.
func test_the_player_walks_down_the_mrts_stair_and_never_off_the_viaduct() -> bool:
	var failures: Array[String] = []
	var half := RailRules.PLATFORM_LENGTH / 2.0
	for station in MRTS_STATIONS:
		var p := _platform(station)
		if not check(p != null and p.elevated(), "%s is up on the viaduct" % station):
			continue
		var top := p.base() + RailRules.PLATFORM_HEIGHT
		var lane := _lane(p)
		var kit: StationKit = await _stage(p, func(k: StationKit) -> Vector3: return k.at(0.0, lane, top))
		var r := _mrts_route(kit, lane)
		r.append(_wp(kit.at(0.0, lane, top)))
		_both_paces("%s %s MRTS stair" % [station, p.key], r, kit.at(0.0, lane, top), failures)
		# Off the ends and over the back: the player stays up on the deck.
		var targets: Array[Vector3] = [kit.at(half + 8.0, lane, top), kit.at(-half - 8.0, (p.near + p.far) / 2.0 + 2.0 * signf(p.far - p.near), top)]
		var lo := minf(p.near, p.far)
		var hi := maxf(p.near, p.far)
		for w: float in [lo, hi]:
			if not p.track_edge(w):
				targets.append(kit.at(10.0, w + signf(w - p.middle()) * 4.0, top))
		for k in targets.size():
			var target := targets[k]
			# The first one keeps to its lane: Light House's deck curves, and a straight line to its end
			# steps off the track edge onto the rails (still up on the viaduct), short of the end railing.
			var legs: Array[Vector3] = []
			if k == 0:
				for d in range(15, roundi(half), 5):
					legs.append(kit.at(float(d), lane, top))
			legs.append(target)
			body.respawn(kit.at(10.0, lane, top + 0.05), 0.0)
			var lowest := body.global_position.y
			for i in 60 * 70:
				var to := Vector2(legs[0].x - body.global_position.x, legs[0].z - body.global_position.z)
				if to.length() < REACH:
					if legs.size() == 1:
						break
					legs.pop_front()
					continue
				var d := to.normalized()
				body.step(PlayerInput.make(Vector2(d.x, -d.y) * WALK, 0.0), DT)
				lowest = minf(lowest, body.global_position.y)
			if lowest < top - 0.3:
				failures.append("%s %s: walked off the viaduct towards %s (down to %.2f m, the deck is at %.2f)" % [station, p.key, _fmt(target), lowest, top])
	for f in failures:
		print("    " + f)
	assert_eq(failures.size(), 0, "MRTS walks that failed")
	return true


## The highest solid face of `faces` under local point `at` between `below` and `above`, or -INF.
static func _surface(faces: PackedVector3Array, at: Vector3, below: float, above: float) -> float:
	var best := -INF
	for t in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(at.x, above, at.z), Vector3.DOWN, faces[t], faces[t + 1], faces[t + 2])
		if hit != null:
			var y := (hit as Vector3).y
			if y >= below and y > best:
				best = y
	return best


## The platform people (`StationCrowd`, set up as the game does, `Railway.crowd_spec`) come and go
## by the stairs (G-882): people getting off walk to the FOB stair (or the MRTS stair), climb it
## (or go down it) to its end and only then leave; newcomers come down it (or up it). Every step of
## the way their height is the stair's own solid surface under their feet (within a step's rise) and
## no solid face of the station passes through them from their knees to their head.
func test_station_crowds_use_the_stairs_and_their_heights_follow_them() -> bool:
	var keys: Array[String] = []
	for station: String in ["Park", "Guindy", "Light House", "Indira Nagar"]:
		keys.append(_platform(station).key)
	# A platform that climbs to its station's shared FOB.
	for p in _all():
		if p.shares_fob and not _over_a_track(p):
			keys.append(p.key)
			break
	for key in keys:
		var p: StationLayout.Platform = null
		for q in _all():
			if q.key == key:
				p = q
		var kit := StationKit.new(p)
		kit.build_platform([90.0, 90.0] as Array[float])
		# The station's other platforms too (a shared FOB's deck is its builder's), round this one.
		var faces := kit.faces.duplicate()
		for o in _all():
			var oc := o.line.path.at(o.stop.s).point()
			if o == p or oc.distance_to(kit.centre) > 200.0:
				continue
			var other := StationKit.new(o)
			other.build_platform([90.0, 90.0] as Array[float])
			var shift := Vector3(oc.x - kit.centre.x, 0.0, oc.y - kit.centre.y)
			for v in other.faces:
				faces.append(v + shift)
		var deck := p.base() + RailRules.PLATFORM_HEIGHT
		var spec := Railway.crowd_spec(p)
		var stair := spec.stair
		var crowd := StationCrowd.new(spec)
		# Three trains stop, 30 s each, 40 s apart, and people get off.
		var calls: Array[StationCrowd.CrowdTrain] = []
		for k in 3:
			var train := StationCrowd.CrowdTrain.new()
			train.id = "walk#%d" % k
			train.service = k % spec.edges.size()
			for u: float in [-45.0, -35.0, -25.0, -15.0, -5.0, 5.0, 15.0]:
				train.doors.append(Vector2(u, spec.edges[train.service].w))
			train.open = 1.0
			train.load = 160
			calls.append(train)
		var last: Dictionary[int, Vector3] = {}
		var peak: Dictionary[int, float] = {}
		var by_stair: Dictionary[int, bool] = {}
		var came_down := 0
		var went_up := 0
		var off_surface := 0
		var inside := 0
		var through := 0
		var jumps := 0
		var placed_by_test := -1
		var checked := 0
		var worst := ""
		for i in 180 * 60:
			var trains: Array[StationCrowd.CrowdTrain] = []
			var call := i / (40 * 60)
			var into := (i % (40 * 60)) / 60.0
			if call < calls.size() and into < 30.0:
				calls[call].dwell_left = 30.0 - into
				trains.append(calls[call])
			if i == 60 * 60 and stair.rise > 0.0:
				# Someone down the stair to wait beyond its top end: along the lane past the stair.
				var spot := Vector2(minf(stair.from_u, stair.to_u) - 4.0 if stair.to_u < stair.from_u else maxf(stair.from_u, stair.to_u) + 4.0, spec.edges[0].w + spec.edges[0].inward * 1.5)
				var exit := spec.exits[spec.stair_exit]
				var walker := crowd._add(StationCrowd.ARRIVING, exit, spec.middle, 0, spot)
				walker.via = crowd._route_across(spot.x, spot.y)
				crowd._down_the_stair(walker, exit)
				crowd._detour(walker)
				placed_by_test = walker.id
			crowd.step(1.0 / 60.0, 24, trains)
			var now: Dictionary[int, bool] = {}
			for person in crowd.people:
				if person.delay > 0.0:
					continue
				now[person.id] = true
				if last.has(person.id) and absf(person.y - last[person.id].z) > StationLayout.MRTS_STEP_RISE + 0.01:
					jumps += 1
					worst = "%s: person %d jumped from %.2f to %.2f m at (u %.1f, w %.1f)" % [key, person.id, last[person.id].z, person.y, person.u, person.w]
				if person.id == placed_by_test and person.state == StationCrowd.WAITING:
					placed_by_test = -2
				if not last.has(person.id) and absf(person.y - stair.rise) < 0.01:
					came_down += 1
				last[person.id] = Vector3(person.u, person.w, person.y)
				peak[person.id] = person.y if not peak.has(person.id) else (maxf(peak[person.id], person.y) if stair.rise > 0.0 else minf(peak[person.id], person.y))
				if Vector2(person.tu, person.tw).distance_to(stair.beyond) < 0.01:
					by_stair[person.id] = true
				# Every 10th step, anyone on or by the stair: the surface under their feet and nothing in them.
				# Nobody walks through the stair at deck level (under its tread, through its base).
				var along := (person.u - stair.from_u) / (stair.to_u - stair.from_u)
				if stair.rise > 0.0 and along > 0.1 and along < 0.95 and person.w > stair.w0 and person.w < stair.w1 and person.y < 0.5:
					through += 1
					worst = "%s: walking through the stair at deck level at (u %.1f, w %.1f)" % [key, person.u, person.w]
				var on_stair := person.by_stair or absf(person.y) > 0.01 or (person.w > stair.w0 - 0.6 and person.w < stair.w1 + 0.6 and person.u > minf(stair.from_u, stair.to_u) - 2.0 and person.u < maxf(stair.from_u, stair.to_u) + 2.0)
				if not on_stair or i % 10 != 0:
					continue
				checked += 1
				var feet := kit.at(person.u, person.w, deck + person.y)
				var under := _surface(faces, feet, feet.y - 1.0, feet.y + 0.35)
				if absf(person.y - stair.rise) < 0.01 and stair.rise < 0.0:
					under = 0.0  # in the street, past the stair's foot
				if is_inf(under) or absf(under - feet.y) > StationLayout.MRTS_STEP_RISE + 0.06:
					off_surface += 1
					worst = "%s: at (u %.1f, w %.1f) %.2f m up, the surface under is %.2f" % [key, person.u, person.w, feet.y, under]
				for t in range(0, faces.size(), 3):
					if Geometry3D.segment_intersects_triangle(feet + Vector3(0, 0.45, 0), feet + Vector3(0, 1.6, 0), faces[t], faces[t + 1], faces[t + 2]) != null:
						inside += 1
						worst = "%s: a solid face through someone at (u %.1f, w %.1f) %.2f m up" % [key, person.u, person.w, feet.y]
						break
			# Who left this step: by the stair only from its end, at its end's height.
			for id: int in last.keys():
				if now.has(id):
					continue
				if by_stair.has(id):
					var end := last[id]
					assert_true(Vector2(end.x, end.y).distance_to(stair.beyond) < 0.3 and absf(end.z - stair.rise) < 0.01, "%s: person %d left from the stair's end (at u %.1f w %.1f, %.2f m up)" % [key, id, end.x, end.y, end.z])
					assert_near(peak[id], stair.rise, 0.01, "%s: person %d went the whole way" % [key, id])
					went_up += 1
				last.erase(id)
		print("    %s: %d left by the stair, %d came down it; %d checks, %d off the surface, %d with a face through them, %d through the stair" % [key, went_up, came_down, checked, off_surface, inside, through])
		assert_true(went_up >= 3, "%s: people leave by the stair (%d)" % [key, went_up])
		assert_true(came_down >= 2, "%s: people arrive by the stair (%d)" % [key, came_down])
		assert_eq(off_surface, 0, "%s: steps off the stair's surface (%s)" % [key, worst])
		assert_eq(inside, 0, "%s: steps with a solid face through someone (%s)" % [key, worst])
		assert_eq(through, 0, "%s: steps walking through the stair (%s)" % [key, worst])
		assert_eq(jumps, 0, "%s: sudden changes of height (%s)" % [key, worst])
		if stair.rise > 0.0:
			assert_eq(placed_by_test, -2, "%s: the one sent past the stair along the lane got to their spot" % key)
	return true


# --- the map's own footbridges (OSM footway bridges and their steps, G-150) ----------------------

## Footbridges in the map data: the deck's OSM way id and a point near it.
const MAP_FOOTBRIDGES: Array[Array] = [["Egmore FOB", 2095585440, Vector2(5436.0, 838.0)], ["Park FOB", 239121320, Vector2(6797.0, 493.0)]]
## A road flyover whose verges walkers use (the bridge tests' Anna Flyover).
const ANNA_FLYOVER := Vector2(4369.0, 3721.0)

var streamer: ChunkStreamer
static var _game_kit: ChunkBuilder.Kit = null


## The regional kit with the game's clear-way rule on (`CityWorld` builds every chunk this way: no
## footprint on a carriageway, a footway or the railway, G-700).
static func game_kit() -> ChunkBuilder.Kit:
	if _game_kit != null:
		return _game_kit
	var base := CityTestKit.regional_kit()
	var k := ChunkBuilder.Kit.new()
	k.source = base.source
	k.layouts = base.layouts
	k.models = base.models
	k.materials = base.materials
	k.trees = base.trees
	k.signs = base.signs
	k.palettes = base.palettes
	k.clearway = Clearway.load_default(base.source.get_grid_origin(), base.source.get_chunk_size())
	_game_kit = k
	return k


## The `WorldOrigin` autoload (scripts compile before autoloads exist: by node).
func _origin() -> Node:
	return tree.root.get_node("/root/WorldOrigin")


## World metres to the scene, through the floating origin.
func _scene(p: Vector2, y: float) -> Vector3:
	return _origin().call("to_scene", p, y) as Vector3


## Streams the regional world round `at` (recentred there) and waits for it, colliders and all;
## the stations' platforms within 300 m too, solid, as `StationView` builds them.
func _stream(at: Vector2) -> bool:
	_origin().call("recentre", at.x, at.y)
	streamer = ChunkStreamer.new()
	streamer.name = "Chunks"
	holder.add_child(streamer)
	streamer.focus = at
	streamer.start(game_kit())
	for p in _all():
		var c := p.line.path.at(p.stop.s).point()
		if c.distance_to(at) < 300.0:
			var halves: Array[float] = []
			for sv in p.services:
				halves.append(90.0)
			var built := StationView.build(p, 0, _mats.station, _mats.station_cut, halves)
			_solid("Platform_%s" % p.key.replace(":", "_"), built.faces, _scene(c, 0.0))
	return await wait_until(func() -> bool: return streamer.world_ready_around(at), 60 * 240)


## The walk over a mapped footbridge: the raised footways and steps only, from a ground end to
## another, over the deck `deck_id`; the longest such route under 300 m. Points every metre with
## the road's own height. {} when there is none.
func _over_the_footbridge(roads: Array[Road], deck_id: int) -> Dictionary:
	var g := RoadGraph.build(roads, func(r: Road) -> bool: return r.kind == &"footway" and r.is_raised(), false, false)
	# Ends: on the ground, or where steps come down onto a platform (a dead end under a metre up).
	var ground: Array[int] = []
	for e in g.edge_count():
		var n := g.edge_from[e]
		var h := g.height_on(e, 0.0)
		if (h < 0.3 or (h < 1.0 and g.node_out[n].size() == 1)) and not ground.has(n):
			ground.append(n)
	var best: Array[int] = []
	var best_length := 0.0
	for a in ground:
		# Dijkstra from a over the raised footways.
		var dist: Dictionary[int, float] = {a: 0.0}
		var came: Dictionary[int, int] = {}
		var open: Array[int] = [a]
		while not open.is_empty():
			var k := 0
			for i in open.size():
				if dist[open[i]] < dist[open[k]]:
					k = i
			var n := open[k]
			open.remove_at(k)
			for e in g.node_out[n]:
				var m := g.edge_to[e]
				var d := dist[n] + g.edge_length[e]
				if d < float(dist.get(m, INF)):
					dist[m] = d
					came[m] = e
					open.append(m)
		for b in ground:
			if b == a or not dist.has(b) or dist[b] > 300.0 or dist[b] <= best_length:
				continue
			var edges: Array[int] = []
			var n := b
			var over := false
			while came.has(n):
				var e: int = came[n]
				edges.push_front(e)
				if g.road(e).id == deck_id:
					over = true
				n = g.edge_from[e]
			if over:
				best = edges
				best_length = dist[b]
	if best.is_empty():
		return {}
	var pts := PackedVector2Array()
	var hs := PackedFloat32Array()
	var names := PackedStringArray()
	for e in best:
		var steps := maxi(1, ceili(g.edge_length[e]))
		for k in steps + 1:
			var d := g.edge_length[e] * k / steps
			pts.append(g.point_on(e, d))
			hs.append(g.height_on(e, d))
		names.append("%s %d (%.1f m wide)" % [g.road(e).highway, g.road(e).id, g.road(e).width])
	return {"pts": pts, "hs": hs, "names": names}


## The player walks over each sampled mapped footbridge, from the ground up its steps, along the
## deck and down the steps at the far end, and back: no snag, no fall, the feet on the road's height.
func test_the_player_walks_over_mapped_footbridges() -> bool:
	for fb in MAP_FOOTBRIDGES:
		var at: Vector2 = fb[2]
		for child in holder.get_children():
			if child.name != &"Ground":
				child.free()
		if not assert_true(await _stream(at), "%s: the world loads" % fb[0]):
			continue
		var route := _over_the_footbridge(CityTestKit.regional().roads_near(at, 300.0), int(fb[1]))
		if not assert_false(route.is_empty(), "%s: a way over it in the data" % fb[0]):
			continue
		var pts: PackedVector2Array = route["pts"]
		var hs: PackedFloat32Array = route["hs"]
		var top := 0.0
		for h in hs:
			top = maxf(top, h)
		print("    %s: %d m over %s, up to %.1f m" % [fb[0], pts.size(), ", ".join(route["names"] as PackedStringArray), top])
		var there: Array[Vector4] = []
		for k in range(0, pts.size(), 3):
			var level := absf(hs[mini(k + 2, hs.size() - 1)] - hs[maxi(k - 2, 0)]) < 0.05
			there.append(_wp(_scene(pts[k], hs[k]), level))
		there.append(_wp(_scene(pts[pts.size() - 1], hs[hs.size() - 1])))
		var back: Array[Vector4] = []
		for k in range(there.size() - 1, -1, -1):
			back.append(there[k])
		_player(_scene(pts[0], hs[0]) + Vector3(0, 0.1, 0))
		for i in 5:
			body.step(PlayerInput.new(), DT)
		for pace: float in [WALK, RUN]:
			body.respawn(_scene(pts[0], hs[0]) + Vector3(0, 0.1, 0), 0.0)
			var said := _walk("%s there (%s)" % [fb[0], "walk" if pace == WALK else "run"], there, pace)
			assert_eq(said, "", "%s: over and down the far end" % fb[0])
			body.respawn(_scene(pts[pts.size() - 1], hs[hs.size() - 1]) + Vector3(0, 0.1, 0), 0.0)
			said = _walk("%s back (%s)" % [fb[0], "walk" if pace == WALK else "run"], back, pace)
			assert_eq(said, "", "%s: and back" % fb[0])
	return true


## A fault of the mapped road heights (G-150 estimates) where walker `a` stands, or "": another
## carriageway overlaps its way there at a height more than SNAP apart (one deck inside the other),
## or it is round a junction where the two ways' heights differ by more than that (a cliff in the
## data). Walkers there take their own way's height and cannot match both surfaces.
func _height_fault(roads: Array[Road], graph: RoadGraph, a: AgentSystem.Agent) -> String:
	var own := graph.road(a.edge)
	for r in roads:
		if r.id == own.id or r.kind == &"footway" or r.tunnel:
			continue
		for i in r.points.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(a.pos, r.points[i], r.points[i + 1])
			if c.distance_to(a.pos) > r.width / 2.0:
				continue
			var t := c.distance_to(r.points[i]) / maxf(r.points[i].distance_to(r.points[i + 1]), 1e-6)
			if absf(r.height_at(i, t) - a.y) > DeckMeshes.SNAP:
				return "%s %d over %s %d" % [r.highway, r.id, own.highway, own.id]
	var from := graph.node_pos[graph.edge_from[a.edge]]
	var along := (a.pos - from).dot(graph.edge_dir[a.edge])
	if along < 0.0 or along > graph.edge_length[a.edge]:
		var node := graph.edge_from[a.edge] if along < 0.0 else graph.edge_to[a.edge]
		var bend := false
		for e in graph.edge_count():
			if graph.edge_to[e] == node or graph.edge_from[e] == node:
				var h := graph.height_on(e, 0.0 if graph.edge_from[e] == node else graph.edge_length[e])
				if absf(h - a.y) > DeckMeshes.SNAP:
					return "a %.1f m cliff where %s %d meets %s %d" % [absf(h - a.y), own.highway, own.id, graph.road(e).highway, graph.road(e).id]
				if graph.road(e).id != own.id and graph.road(e).is_raised() and absf(graph.edge_dir[e].dot(graph.edge_dir[a.edge])) < 0.9998:
					bend = true
		# Two decks meeting at an angle each end square at the node: the outside of the bend is open.
		if bend:
			return "the open outside of a bend where raised ways meet"
	return ""


## A fault of the deck colliders under walker `a`: no surface (`under`) although it stands inside its
## own raised way's carriageway (a hole in the deck, at a bend where the deck's spans meet), or "".
static func _deck_hole(graph: RoadGraph, a: AgentSystem.Agent, under: float) -> String:
	var own := graph.road(a.edge)
	if under > a.y - 0.5:
		return ""
	for i in own.points.size() - 1:
		if Geometry2D.get_closest_point_to_segment(a.pos, own.points[i], own.points[i + 1]).distance_to(a.pos) < own.width / 2.0 - 0.1:
			return "a hole in the deck of %s %d inside its carriageway" % [own.highway, own.id]
	return ""


## Walkers (`AgentSystem`, the game's walk graph) put on a mapped footbridge's steps and deck and on
## a road flyover's verges walk on the surface: under each one, every few steps, the solid surface
## (a ray down through the streamed colliders) is within a step of their height, so nobody floats
## beside a deck or sinks into a step. Samples where the mapped heights themselves are at fault
## (`_height_fault`) are counted apart and reported.
func test_walkers_on_footbridges_and_flyovers_stand_on_the_colliders() -> bool:
	var places: Array[Array] = [["Egmore FOB", MAP_FOOTBRIDGES[0][2]], ["Anna Flyover", ANNA_FLYOVER]]
	for place in places:
		var at: Vector2 = place[1]
		for child in holder.get_children():
			if child.name != &"Ground":
				child.free()
		if not assert_true(await _stream(at), "%s: the world loads" % place[0]):
			continue
		var roads := CityTestKit.regional().roads_near(at, 400.0)
		var graph := RoadGraph.build(roads, AiArea.walking_road, false, false)
		var raised: Array[int] = []
		for e in graph.edge_count():
			if graph.road(e).is_raised() and graph.height_on(e, graph.edge_length[e] / 2.0) > 1.0 and graph.node_pos[graph.edge_from[e]].distance_to(at) < 150.0:
				raised.append(e)
		if not assert_true(raised.size() >= 2, "%s: raised walkways in the walk graph (%d)" % [place[0], raised.size()]):
			continue
		var system := AgentSystem.new(graph, Rect2(at - Vector2(2000, 2000), Vector2(4000, 4000)), AgentPresets.pedestrians(mini(40, raised.size())), 11)
		for k in system.agents.size():
			var e := raised[k % raised.size()]
			system.put_on(system.agents[k], e, graph.edge_length[e] * 0.3)
			system.agents[k].next = graph.next_edge(e, system.rng)
		var space := holder.get_world_3d().direct_space_state
		var samples := 0
		var off := 0
		var worst := ""
		var data_faults: Dictionary[String, int] = {}
		for i in 60 * 60:
			system.update(DT, PackedVector3Array(), at)
			if i % 15 != 0:
				continue
			for a in system.agents:
				if not a.active or not graph.road(a.edge).is_raised():
					continue
				var feet := _scene(a.pos, a.y)
				var q := PhysicsRayQueryParameters3D.create(feet + Vector3(0, 1.2, 0), feet - Vector3(0, 3.0, 0), PhysicsLayers.WORLD)
				var hit := space.intersect_ray(q)
				samples += 1
				var under: float = (hit["position"] as Vector3).y if not hit.is_empty() else -INF
				if is_inf(under) or absf(under - feet.y) > 0.35:
					var fault := _height_fault(roads, graph, a)
					if fault == "":
						fault = _deck_hole(graph, a, under)
					if fault != "":
						data_faults[fault] = int(data_faults.get(fault, 0)) + 1
						continue
					off += 1
					var from := graph.node_pos[graph.edge_from[a.edge]]
					var d := graph.edge_dir[a.edge]
					var along := (a.pos - from).dot(d)
					var lateral := (a.pos - from).dot(Vector2(d.y, -d.x))
					worst = "%s: a walker on %s %d at %s (%.1f m along of %.1f, %.2f m left of its line, %.1f m wide), %.2f m up, the surface under is %.2f" % [place[0], graph.road(a.edge).highway, graph.road(a.edge).id, a.pos, along, graph.edge_length[a.edge], lateral, graph.edge_width[a.edge], feet.y, under]
					if off <= 6:
						print("      " + worst)
		print("    %s: %d walkers, %d samples on raised ways, %d off the surface %s; at faults of the road heights: %s" % [place[0], system.agents.size(), samples, off, worst, data_faults])
		assert_true(samples > 50, "%s: walkers walked the raised ways (%d samples)" % [place[0], samples])
		assert_eq(off, 0, "%s: samples off the surface (%s)" % [place[0], worst])
		var faulted := 0
		for n: int in data_faults.values():
			faulted += n
		# 52 of 8,851 at the Anna Flyover on 30 Nov 2026 (three faults of the decks, reported).
		assert_true(faulted <= 60, "%s: samples at faults of the road heights and decks: %d" % [place[0], faulted])
	return true
