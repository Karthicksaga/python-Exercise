extends SceneTree
## Simulates the streets' AI (`AiPopulation`: traffic, walkers, crowds, signals) at a real place
## of the city for minutes of game time, headless and without the scene, and counts what a
## player would call broken: vehicles stuck for good, vehicles overlapping, vehicles standing in
## a junction or on a zebra crossing, walkers on a carriageway away from any crossing, walkers
## inside buildings, people run over, agents placed on top of something. Pure logic at the AI's
## own 30 Hz step, so five minutes run in seconds:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/ai_audit.gd \
##       -- --minutes=5 --hour=18 [--at=x,z] [--pools=34,34] [--seed=17] [--verbose] [--no-separation]
##          [--caps=18,16] [--crowd=1.15] [--stops=0] [--landmark-rule=0]
##
## "Inside a building" counts the mapped buildings and the landmarks' solid parts (`LandmarkSolids`,
## G-1914: halls, shrines, walls and piers of a landmark's model). `--landmark-rule=0` gives the
## walkers and the crowd only the buildings, as the game did before G-1914 (measured the same way).
##
## `--no-separation` runs the traffic without the overlap separation (G-992), to measure as before.
##
## Prints `ai_audit …` lines: the counts, the worst cases with world positions, and the parked
## vehicles near the start with their distance to the nearest junction and zebra crossing.

const DT := 1.0 / 30.0
## A vehicle (walker) that has not moved for this long, not held by a light, is stuck.
const STUCK_AFTER := 20.0
## Standing this long in a junction's circle or on a crossing counts as blocking it.
const BLOCK_AFTER := 6.0
## A walker further than this from a junction node or crossing while on a carriageway jaywalks.
const CROSSING_REACH := 9.0
## The police car that pulls up at the player (`--police=3`): every this many seconds, standing this long.
const PULL_UP_EVERY := 60.0
const PULL_UP_STAY := 45.0

var _solid_cache: Dictionary[Vector2i, Array] = {}
var _source: WorldSource
var _layouts: CityLayouts
var _clear: Clearway
var _landmarks: Array[LandmarkSpec] = []
var _landmarks_read: bool = false
## The landmarks' solid parts near the start (G-1914), built once from the specs and GLBs.
var _landmark_solids: LandmarkSolids = null


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	await process_frame
	var minutes := float(_arg("minutes", "5"))
	var hour := float(_arg("hour", "18"))
	var pools := _arg("pools", "34,34").split(",")
	var verbose := OS.get_cmdline_user_args().has("--verbose")
	AgentSystem.separation = not OS.get_cmdline_user_args().has("--no-separation")
	# `--fit=0`: long vehicles drive any stretch, as before G-1280.
	AgentSystem.fit_rule = _arg("fit", "1") != "0"
	# `--gate=0`: a parked or police car beyond a junction holds traffic at it, as before G-1281.
	if _arg("gate", "") != "":
		AgentSystem.gate_passes_parked = _arg("gate", "") != "0"
	# `--unjam=0`: two vehicles in each other's way stand there, as before G-1281.
	if _arg("unjam", "") != "":
		AgentSystem.unjam = _arg("unjam", "") != "0"
	# `--look=0`: the look across a junction stops for anything straight ahead, as before G-1281.
	if _arg("look", "") != "":
		AgentSystem.junction_look = _arg("look", "") != "0"
	var source: WorldSource = FileWorldSource.new()
	if RegionalWorldSource.available() and _arg("world", "v2") != "v1":
		source = RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	_source = source
	var layouts := CityLayouts.create(source)
	_layouts = layouts
	if _arg("rule", "1") != "0":
		_clear = Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	var near := Vector2(40.0, 60.0)  # CityWorld.SPAWN_NEAR (that class needs the autoloads)
	var at_arg := _arg("at", "")
	if at_arg != "":
		var parts := at_arg.split(",")
		near = Vector2(float(parts[0]), float(parts[1]))
	var layout := layouts.layout_for(source.cell_at(near))
	var hit := layout.nearest_road_point(near)
	var spawn: Vector2 = hit.get("point", near)
	print("ai_audit place=%s road=%s" % [spawn, layout.roads[int(hit.get("road_index", 0))].name if not hit.is_empty() else "?"])
	# The player stands on the footpath beside that road (a player in the middle of the carriageway
	# holds the traffic behind them for good: people are never driven round, `PASSABLE_MIN`, and the
	# audit counted those queues as stuck vehicles). `--player=road`: in the road, as before 4 Dec.
	if _arg("player", "kerb") != "road" and not hit.is_empty():
		var heading := float(hit["heading"])
		var across := Vector2(-cos(heading), sin(heading))
		var half := layout.roads[int(hit["road_index"])].width / 2.0
		for side: float in [1.0, -1.0]:
			var p := spawn + across * side * (half + 1.2)
			if not _solid(p) and not _on_carriageway(p, layout):
				spawn = p
				break
		print("ai_audit player on the footpath at %s" % spawn)
	var probe := _arg("probe", "")
	if probe != "":
		var pp := probe.split(",")
		var q := Vector2(float(pp[0]), float(pp[1]))
		layout.segments_near(q, 16.0, func(ri: int, i: int) -> bool:
			var road := layout.roads[ri]
			var c := Geometry2D.get_closest_point_to_segment(q, road.points[i], road.points[i + 1])
			print("ai_audit probe %s: road %d %s (%s) width %.1f at %.1f m, points %s -> %s" % [q, road.id, road.name, road.kind, road.width, c.distance_to(q), road.points[i], road.points[i + 1]])
			return false)
		print("ai_audit probe solid=%s" % _solid(q))
		# The footprints round the point (outline, world metres).
		var entry: Array = _solid_cache[_source.cell_at(q)]
		var blist: Array[Building] = entry[0]
		for b in blist:
			var box := Rect2(b.outline[0], Vector2.ZERO)
			for v in b.outline:
				box = box.expand(v)
			if box.grow(3.0).has_point(q):
				print("ai_audit probe building %s inside=%s outline %s" % [box, StreetFurniture.point_in_polygon(q, b.outline), b.outline])
		quit(0)
		return
	var stations := AiArea.read_stations()
	var area := AiArea.build(source, spawn, stations)
	# The game's traffic pool has the night's extra taxi and goods carriers after it (G-1144); `--tail=0`
	# leaves them out, as before 5 Dec.
	var tail := _arg("tail", "1") != "0"
	var population := AiPopulation.new(source.get_bounds(), int(pools[0]) + (AgentPresets.NIGHT_TAIL.size() if tail else 0), int(pools[1]), AgentPresets.chennai_mix(), int(_arg("seed", "17")))
	if tail:
		population.traffic_settings.tail = AgentPresets.NIGHT_TAIL.duplicate()
	population.ground_ready = func(_p: Vector2) -> bool: return true
	_read_landmark_solids(spawn)
	population.solid = _solid_all if _arg("landmark-rule", "1") != "0" else _solid
	_count_walker_lines(area.walk, population.walker_settings, spawn, 100.0)
	# `--rule=0`: the footprints and the walkers as they were before G-700 and G-702.
	AgentSystem.edge_walk = _arg("rule", "1") != "0" and _arg("walk", "edge") != "old"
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
	# The player stands at the spawn; the vehicles parked round the start are obstacles, as in
	# `CityLife._obstacles` (one circle per piece of the car's length).
	var obstacles := PackedVector3Array([Vector3(spawn.x, spawn.y, 0.45)])
	var radii := TrafficSignals.junction_radii(area.drive)
	var junction_points := PackedVector2Array()
	for n in area.drive.node_count():
		if radii[n] > 0.0:
			junction_points.append(area.drive.node_pos[n])
	var crossing_points := PackedVector2Array()
	for ap in area.signals.approaches:
		crossing_points.append(ap.crossing)
	# Vehicles that are not traffic agents, as boxes [x, z, heading, half length, half width] (the
	# owner's report of 6 Dec 2026: "NPCs walk into cars, like police cars"): the parked ones round
	# the start and, with `--police=N` (default 3), police cars standing as in a chase: one pulled
	# up in the kerb lane 9 m from the player (`PoliceWiring.STOP_SHORT`), one across the road 25 m
	# behind (a roadblock), and with 3 one that pulls up at the player each minute. They are the walkers' obstacles as `PoliceWiring.obstacles` makes them.
	var parked_boxes := PackedFloat32Array()
	var police_boxes := PackedFloat32Array()
	var content := GameContent.load_file()
	for s in ParkingSpots.load_all(content):
		if s.near.distance_to(spawn) > 200.0:
			continue
		var h := layout.nearest_road_point(s.near)
		if h.is_empty():
			continue
		var half := VehicleCatalog.variant(s.variant).type.spec.half_extents
		if _arg("spots", "slide") == "slide":
			h = ParkingSpots.clear_of_junctions(layout, h, half.z + 1.5)
		var k := ParkingSpots.kerb(s.near, h, layout.roads[int(h["road_index"])].width)
		if k.is_empty():
			continue
		var p: Vector2 = k["point"]
		var yaw: float = k["yaw"]
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var r := maxf(half.x, 0.4) + 0.15
		var pieces := maxi(1, ceili(half.z / r))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			var q := p + fwd * (half.z - r) * t
			obstacles.append(Vector3(q.x, q.y, r))
		parked_boxes.append_array(PackedFloat32Array([p.x, p.y, yaw, half.z, half.x]))
		var dj := _nearest(p, junction_points)
		var dc := _nearest(p, crossing_points)
		var road := layout.roads[int(h["road_index"])]
		print("ai_audit parked %s (%s) at %s on %s (%s, %.1f m wide) %.1f m from the spawn, %.1f m from a junction, %.1f m from a zebra" % [s.id, s.variant, p, road.name, road.kind, road.width, p.distance_to(spawn), dj, dc])
	var police_n := int(_arg("police", "3"))
	# `--police-obstacles=0`: the police cars are not the walkers' and traffic's obstacles, as in the
	# game before G-1162 (the railway's level crossings replaced them in `CityLife.extra_obstacles`).
	var police_obstacles := _arg("police-obstacles", "1") != "0"
	if police_n > 0 and not hit.is_empty():
		var ph := VehicleCatalog.variant(&"police").type.spec.half_extents
		var hd := float(hit["heading"])
		var fwd := Vector2(-sin(hd), -cos(hd))
		var across := Vector2(-cos(hd), sin(hd))
		var road_half := layout.roads[int(hit["road_index"])].width / 2.0
		var kerb_side := signf((spawn - (hit["point"] as Vector2)).dot(across))
		if kerb_side == 0.0:
			kerb_side = 1.0
		var cars: Array[Vector3] = []
		var c0 := (hit["point"] as Vector2) + fwd * 9.0 + across * kerb_side * maxf(0.0, road_half - ph.x - 0.3)
		cars.append(Vector3(c0.x, c0.y, hd))
		if police_n > 1:
			var c1 := (hit["point"] as Vector2) - fwd * 25.0
			cars.append(Vector3(c1.x, c1.y, hd + PI / 2.0))
		for c in cars:
			police_boxes.append_array(PackedFloat32Array([c.x, c.y, c.z, ph.z, ph.x]))
			if police_obstacles:
				obstacles.append_array(_car_circles(Vector2(c.x, c.y), c.z, ph))
			print("ai_audit police car standing at %s heading %.2f" % [Vector2(c.x, c.y), c.z])
		if police_n > 2:
			print("ai_audit a police car pulls up straight at the player every %.0f s (Pursuer's direct mode)" % PULL_UP_EVERY)
	# `--box-part=0`: the walkers and the crowd are not given the boxes (as before the fix of 7 Dec).
	var give_boxes := _arg("box-part", "1") != "0"
	var solid_boxes := parked_boxes.duplicate()
	solid_boxes.append_array(police_boxes)
	# The camera: 4 m behind the player, looking along the road (G-1142); `--view=0`: no camera.
	var look_dir := Vector2.ZERO
	if not hit.is_empty() and _arg("view", "1") != "0":
		var hd := float(hit["heading"])
		look_dir = Vector2(-sin(hd), -cos(hd))
		population.set_view(spawn - look_dir * 4.0, look_dir)
	population.adopt(area, spawn, obstacles)
	var traffic := population.traffic
	var walkers := population.walkers
	# `--turn=x`: how strongly junction turns lean to the heavier roads (G-1060; 0 at random as before).
	if _arg("turn", "") != "":
		traffic.turn_bias = float(_arg("turn", "0"))
	var still_v := PackedFloat32Array()
	still_v.resize(traffic.agents.size())
	var in_junction := PackedFloat32Array()
	in_junction.resize(traffic.agents.size())
	var on_crossing := PackedFloat32Array()
	on_crossing.resize(traffic.agents.size())
	var gen_v := PackedInt32Array()
	gen_v.resize(traffic.agents.size())
	var still_w := PackedFloat32Array()
	still_w.resize(walkers.agents.size())
	var gen_w := PackedInt32Array()
	gen_w.resize(walkers.agents.size())
	var counts := {
		"steps": 0, "stuck_vehicle_seconds": 0.0, "stuck_vehicles_max": 0, "vehicle_overlap_steps": 0, "vehicle_overlap_max": 0,
		"vehicle_box_overlap_steps": 0,
		"junction_block_seconds": 0.0, "crossing_block_seconds": 0.0, "jaywalk_seconds": 0.0, "walker_in_building_seconds": 0.0,
		"run_over_steps": 0, "walker_overlap_steps": 0, "stuck_walker_seconds": 0.0, "bad_vehicle_spawns": 0, "bad_walker_spawns": 0,
		"vehicle_respawns": 0, "walker_respawns": 0, "walker_off_graph_seconds": 0.0,
		"vehicle_in_building_seconds": 0.0, "vehicle_seconds": 0.0, "walker_seconds": 0.0,
		"walker_spawns_in_view": 0, "walker_spawns_near": 0, "walkers_parted": 0, "crowd_in_vehicle_steps": 0,
		"crowd_in_building_seconds": 0.0, "crowd_seconds": 0.0, "walker_in_landmark_seconds": 0.0,
		"walker_in_parked_steps": 0, "walker_in_police_steps": 0, "crowd_in_parked_steps": 0, "crowd_in_police_steps": 0,
		"walker_in_parked_meetings": 0, "walker_in_police_meetings": 0,
	}
	var worst: Dictionary = {}
	# Walker id * 1000 + vehicle id -> the last step the walker was inside that vehicle.
	var met: Dictionary = {}
	# Walker id -> the last step it was inside a building; -> the step it was last placed.
	var inside: Dictionary = {}
	var placed_at: Dictionary = {}
	# Walker id -> where it stood after the step before.
	var last_w: Dictionary = {}
	var steps := int(minutes * 60.0 / DT)
	# `--caps=traffic,walkers`: a quality preset's caps below the pools (G-252); `--crowd=x` its crowd
	# density (G-1061); `--stops=0` leaves the bus shelters' waiting people out. The step's own cost is
	# summed per part.
	var caps := _arg("caps", "").split(",")
	if caps.size() == 2:
		population.traffic_cap = int(caps[0])
		population.walker_cap = int(caps[1])
	if _arg("crowd", "") != "":
		population.crowd_density = float(_arg("crowd", "1"))
	# The bus shelters round the spawn, as `CityLife._shelters_near` hands them over (G-1061).
	if _arg("stops", "1") != "0":
		var stops := PackedVector3Array()
		var c0 := source.cell_at(spawn - Vector2(320, 320))
		var c1 := source.cell_at(spawn + Vector2(320, 320))
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var cell := Vector2i(cx, cz)
				for s: StreetFurniture.Shelter in layouts.layout_for(cell).shelters.get(cell, []):
					if s.position.distance_to(spawn) <= 320.0:
						stops.append(Vector3(s.position.x, s.position.y, s.yaw))
		population.set_stops(stops)
		print("ai_audit shelters near: %d" % stops.size())
	var cost := Vector3i.ZERO
	var cost_max := 0
	var roles: Dictionary[StringName, int] = {}
	var out_sum := Vector3.ZERO
	var started := Time.get_ticks_msec()
	# Walker id -> the last step it was inside a parked or police car (meetings, not steps).
	var in_box: Dictionary[int, int] = {}
	var base_obstacles := obstacles.duplicate()
	var static_police := police_boxes.duplicate()
	var pull_heading := float(hit.get("heading", 0.0))
	var ph3 := VehicleCatalog.variant(&"police").type.spec.half_extents
	for step in steps:
		# The car that pulls up (`--police=3` and more): every PULL_UP_EVERY s it comes from 40 m off,
		# by turns along the road either way and 25 degrees off it (across the verge), straight at the
		# player at 10 m/s, stops 9 m short (`PoliceWiring.STOP_SHORT`), stands PULL_UP_STAY s, goes.
		obstacles = base_obstacles
		police_boxes = static_police
		if police_n > 2:
			var t_in := fmod(step * DT, PULL_UP_EVERY)
			var cycle := int(step * DT / PULL_UP_EVERY)
			if t_in < PULL_UP_STAY:
				var from_dir := pull_heading + (PI if cycle % 2 == 1 else 0.0) + (0.44 if cycle % 4 < 2 else -0.44)
				var away := Vector2(-sin(from_dir), -cos(from_dir))
				var dist := maxf(9.0, 40.0 - 10.0 * t_in)
				var cp := spawn + away * dist
				var ch := atan2(away.x, away.y)
				obstacles = base_obstacles.duplicate()
				if police_obstacles:
					obstacles.append_array(_car_circles(cp, ch, ph3))
				police_boxes = static_police.duplicate()
				police_boxes.append_array(PackedFloat32Array([cp.x, cp.y, ch, ph3.z, ph3.x]))
		solid_boxes = parked_boxes.duplicate()
		solid_boxes.append_array(police_boxes)
		population.set_solid_boxes(solid_boxes if give_boxes else PackedFloat32Array())
		population.step(DT, spawn, hour, obstacles, null)
		counts["steps"] = step + 1
		cost += population.cost_usec
		cost_max = maxi(cost_max, population.cost_usec.x + population.cost_usec.y + population.cost_usec.z)
		out_sum += Vector3(traffic.active_count(), walkers.active_count(), population.people.size())
		if step % 30 == 0:
			for a in traffic.agents:
				if a.active:
					var r := TrafficHours.role_of(traffic.kinds[a.kind])
					roles[r] = roles.get(r, 0) + 1
		var vehicles := population.vehicle_obstacles()
		# --- vehicles ---
		var stuck_now := 0
		var overlaps := 0
		var exact := 0
		var active: Array[AgentSystem.Agent] = []
		for a in traffic.agents:
			if not a.active:
				still_v[a.id] = 0.0
				in_junction[a.id] = 0.0
				on_crossing[a.id] = 0.0
				continue
			active.append(a)
			if a.generation != gen_v[a.id]:
				gen_v[a.id] = a.generation
				counts["vehicle_respawns"] = int(counts["vehicle_respawns"]) + 1
				if _overlaps_anything(a, traffic, obstacles):
					counts["bad_vehicle_spawns"] = int(counts["bad_vehicle_spawns"]) + 1
					_note(worst, "bad_vehicle_spawn", "vehicle %d (%s) placed over something at %s" % [a.id, traffic.kinds[a.kind].name, a.pos])
			# A vehicle's nose, tail or middle inside a building's footprint (G-702).
			counts["vehicle_seconds"] = float(counts["vehicle_seconds"]) + DT
			var fwd := Vector2(-sin(a.heading), -cos(a.heading)) * (traffic.kinds[a.kind].half_length - 0.2)
			if _solid_all(a.pos) or _solid_all(a.pos + fwd) or _solid_all(a.pos - fwd):
				counts["vehicle_in_building_seconds"] = float(counts["vehicle_in_building_seconds"]) + DT
				if step % 300 == 0:
					_note(worst, "vehicle_in_building", "vehicle %d (%s) inside a building at %s" % [a.id, traffic.kinds[a.kind].name, a.pos])
			var held := a.at_signal
			if a.speed < 0.2 and not held:
				still_v[a.id] += DT
			else:
				still_v[a.id] = 0.0
			if still_v[a.id] > STUCK_AFTER:
				stuck_now += 1
				counts["stuck_vehicle_seconds"] = float(counts["stuck_vehicle_seconds"]) + DT
				if fmod(still_v[a.id], 30.0) < DT:
					# Who stands near it: the walkers within 12 m (where, how fast, waiting for traffic).
					var near_w := PackedStringArray()
					for w in walkers.agents:
						if w.active and w.pos.distance_to(a.pos) < 12.0:
							var fa := Vector2(-sin(a.heading), -cos(a.heading))
							var rw := w.pos - a.pos
							near_w.append("w%d %.1f ahead %.1f aside v%.1f%s" % [w.id, rw.dot(fa), rw.x * fa.y - rw.y * fa.x, w.speed, " wary" if w.wary else ""])
					# Who holds the junction ahead (`AgentSystem._claims`): id, speed, seconds still, stopped for an obstacle.
					var holders := PackedStringArray()
					var node := traffic.graph.edge_to[a.edge]
					for claim: Array in traffic._claims.get(node, []):
						var ca: AgentSystem.Agent = claim[0]
						holders.append("v%d %s v%.1f still %.0f obstacle %s giving_way %s at %s" % [ca.id, traffic.kinds[ca.kind].name, ca.speed, ca.still, ca.blocked_by_obstacle, ca.giving_way, ca.pos])
					# What stands ahead within 20 m and 4 m aside: obstacles (ahead, aside, radius) and vehicles.
					var fa2 := Vector2(-sin(a.heading), -cos(a.heading))
					var ahead_of := PackedStringArray()
					for ob in obstacles:
						var ro := Vector2(ob.x, ob.y) - a.pos
						if ro.dot(fa2) > 0.0 and ro.dot(fa2) < 20.0 and absf(ro.x * fa2.y - ro.y * fa2.x) < 4.0:
							ahead_of.append("o(%.1f,%.1f,r%.2f)" % [ro.dot(fa2), ro.x * fa2.y - ro.y * fa2.x, ob.z])
					for o2 in traffic.agents:
						var rv := o2.pos - a.pos
						if o2 != a and o2.active and rv.dot(fa2) > 0.0 and rv.dot(fa2) < 20.0 and absf(rv.x * fa2.y - rv.y * fa2.x) < 4.0:
							ahead_of.append("v%d(%.1f,%.1f,v%.1f,gw %s)" % [o2.id, rv.dot(fa2), rv.x * fa2.y - rv.y * fa2.x, o2.speed, o2.giving_way])
					_note(worst, "stuck_vehicle", "vehicle %d (%s) still %.0f s at %s (%.0f m from the spawn, heading %.2f, edge %d next %d) giving_way=%s obstacle=%s at_signal=%s; ahead: %s; walkers near: %s; junction held by: %s" % [a.id, traffic.kinds[a.kind].name, still_v[a.id], a.pos, a.pos.distance_to(spawn), a.heading, a.edge, a.next, a.giving_way, a.blocked_by_obstacle, a.at_signal, " ".join(ahead_of), ", ".join(near_w), ", ".join(holders)])
			var dj := _nearest(a.pos, junction_points)
			if a.speed < 0.3 and dj < 7.0 and not _at_stop_line(a, traffic.kinds[a.kind].half_length, area.signals):
				in_junction[a.id] += DT
				if in_junction[a.id] > BLOCK_AFTER:
					counts["junction_block_seconds"] = float(counts["junction_block_seconds"]) + DT
					if fmod(in_junction[a.id], 30.0) < DT:
						_note(worst, "junction_block", "vehicle %d standing %.0f s in the junction at %s at_signal=%s giving_way=%s" % [a.id, in_junction[a.id], a.pos, a.at_signal, a.giving_way])
			else:
				in_junction[a.id] = 0.0
			if a.speed < 0.3 and _on_crossing(a.pos, traffic.kinds[a.kind].half_length, area.signals):
				on_crossing[a.id] += DT
				if on_crossing[a.id] > BLOCK_AFTER:
					counts["crossing_block_seconds"] = float(counts["crossing_block_seconds"]) + DT
					if fmod(on_crossing[a.id], 30.0) < DT:
						_note(worst, "crossing_block", "vehicle %d standing %.0f s on a zebra at %s at_signal=%s" % [a.id, on_crossing[a.id], a.pos, a.at_signal])
			else:
				on_crossing[a.id] = 0.0
		for i in active.size():
			for j in range(i + 1, active.size()):
				var a := active[i]
				var b := active[j]
				var ka := traffic.kinds[a.kind]
				var kb := traffic.kinds[b.kind]
				# The exact test (both boxes' axes, G-992); the older one below looks along the first
				# box only and is kept so its numbers compare with earlier runs.
				if AgentSystem.boxes_overlap(a.pos, a.heading, ka.half_length, ka.half_width, b.pos, b.heading, kb.half_length, kb.half_width):
					exact += 1
					if int(counts["vehicle_box_overlap_steps"]) % 50 == 0:
						_note(worst, "vehicle_box_overlap", "vehicles %d (%s) and %d (%s) at %s and %s, %.1f m apart, speeds %.1f and %.1f, %.0f deg apart, held %s %s, headings %.3f %.3f, sizes %.2fx%.2f %.2fx%.2f" % [a.id, ka.name, b.id, kb.name, a.pos, b.pos, a.pos.distance_to(b.pos), a.speed, b.speed, rad_to_deg(absf(angle_difference(a.heading, b.heading))), traffic.is_held(a), traffic.is_held(b), a.heading, b.heading, ka.half_length, ka.half_width, kb.half_length, kb.half_width])
				if _boxes_overlap(a, b, traffic):
					overlaps += 1
					if int(counts["vehicle_overlap_steps"]) % 300 == 0:
						_note(worst, "vehicle_overlap", "vehicles %d and %d overlap at %s (speeds %.1f, %.1f, %.0f deg apart, exact %s)" % [a.id, b.id, a.pos, a.speed, b.speed, rad_to_deg(absf(angle_difference(a.heading, b.heading))), AgentSystem.boxes_overlap(a.pos, a.heading, ka.half_length, ka.half_width, b.pos, b.heading, kb.half_length, kb.half_width)])
		counts["stuck_vehicles_max"] = maxi(int(counts["stuck_vehicles_max"]), stuck_now)
		counts["vehicle_overlap_max"] = maxi(int(counts["vehicle_overlap_max"]), overlaps)
		if overlaps > 0:
			counts["vehicle_overlap_steps"] = int(counts["vehicle_overlap_steps"]) + 1
		if exact > 0:
			counts["vehicle_box_overlap_steps"] = int(counts["vehicle_box_overlap_steps"]) + 1
		# --- walkers ---
		var walking: Array[AgentSystem.Agent] = []
		for w in walkers.agents:
			if not w.active:
				still_w[w.id] = 0.0
				continue
			walking.append(w)
			counts["walker_seconds"] = float(counts["walker_seconds"]) + DT
			if w.generation != gen_w[w.id]:
				gen_w[w.id] = w.generation
				placed_at[w.id] = step
				counts["walker_respawns"] = int(counts["walker_respawns"]) + 1
				# (A turn back also starts a new generation: those that stayed where they stood are turn-backs.)
				var prev: Vector2 = last_w.get(w.id, w.pos)
				var moved_far := w.pos.distance_to(prev) > 2.0
				if _solid_all(w.pos) or _in_vehicle(w.pos, vehicles):
					counts["bad_walker_spawns"] = int(counts["bad_walker_spawns"]) + 1
					_note(worst, "bad_walker_spawn", "walker %d %s in a building or vehicle at %s" % [w.id, "placed" if moved_far or step == 0 else "turned back", w.pos])
				# Put down where the camera sees them (G-1142), or nearer the player than the ring (18 m).
				if step > 0 and moved_far and walkers.in_view(w.pos):
					var far := w.pos.distance_to(walkers.view_from) >= AgentSystem.VIEW_FAR
					var key := "walker_spawns_in_view_far" if far else "walker_spawns_in_view"
					counts[key] = int(counts.get(key, 0)) + 1
					if not far:
						_note(worst, "walker_spawn_in_view", "walker %d put down in view at %s, %.0f m from the player" % [w.id, w.pos, w.pos.distance_to(spawn)])
				if step > 0 and moved_far and w.pos.distance_to(spawn) < ws.spawn_min:
					counts["walker_spawns_near"] = int(counts["walker_spawns_near"]) + 1
			last_w[w.id] = w.pos
			for which: int in 2:
				var boxes := parked_boxes if which == 0 else police_boxes
				var bi := _box_at(w.pos, boxes, 0.1)
				if bi < 0:
					continue
				var box_kind := "parked" if which == 0 else "police"
				counts["walker_in_%s_steps" % box_kind] = int(counts["walker_in_%s_steps" % box_kind]) + 1
				var mkey := w.id * 2 + which
				if not in_box.has(mkey) or step - in_box[mkey] > 30:
					counts["walker_in_%s_meetings" % box_kind] = int(counts["walker_in_%s_meetings" % box_kind]) + 1
					var bc := Vector2(boxes[bi], boxes[bi + 1])
					var bf := Vector2(-sin(boxes[bi + 2]), -cos(boxes[bi + 2]))
					var rb := w.pos - bc
					_note(worst, "walker_in_%s" % box_kind, "walker %d (speed %.1f, side %.0f, road_edge %s, %d steps since placed) inside the %s car at %s: %.2f ahead %.2f aside of its middle, %.0f m from the player" % [w.id, w.speed, w.side, w.road_edge, step - int(placed_at.get(w.id, -1)), box_kind, bc, rb.dot(bf), rb.x * bf.y - rb.y * bf.x, w.pos.distance_to(spawn)])
				in_box[mkey] = step
			if w.speed < 0.1 and not walkers.is_scared(w):
				still_w[w.id] += DT
			else:
				still_w[w.id] = 0.0
			if still_w[w.id] > STUCK_AFTER:
				counts["stuck_walker_seconds"] = float(counts["stuck_walker_seconds"]) + DT
				if fmod(still_w[w.id], 30.0) < DT:
					_note(worst, "stuck_walker", "walker %d still %.0f s at %s obstacle=%s" % [w.id, still_w[w.id], w.pos, w.blocked_by_obstacle])
			if _solid_all(w.pos):
				if _landmark_solids != null and _landmark_solids.has_point(w.pos):
					counts["walker_in_landmark_seconds"] = float(counts.get("walker_in_landmark_seconds", 0.0)) + DT
				counts["walker_in_building_seconds"] = float(counts["walker_in_building_seconds"]) + DT
				# Once per time in: how it got there (its line, its step aside, the road's edge, just placed).
				if not inside.has(w.id) or step - int(inside[w.id]) > 30:
					var e := w.edge
					var g := walkers.graph
					var along := (w.pos - g.node_pos[g.edge_from[e]]).dot(g.edge_dir[e])
					_note(worst, "walker_in_building", "walker %d inside a building at %s: edge %d (%s, %.1f m wide, %.1f of %.1f m along), side %.0f, road_edge %s, dodge %.2f, speed %.1f, %d steps since placed, blocked_for %.1f" % [w.id, w.pos, e, g.kind(e), g.edge_width[e], along, g.edge_length[e], w.side, w.road_edge, w.dodge, w.speed, step - int(placed_at.get(w.id, -1)), w.blocked_for])
				inside[w.id] = step
			if _in_vehicle(w.pos, vehicles):
				counts["run_over_steps"] = int(counts["run_over_steps"]) + 1
				# Where it happened (the walker on its verge, along the road's edge, on a crossing or
				# away from one) and which vehicle, once per walker and vehicle meeting.
				var v := _vehicle_at(w.pos, traffic)
				var where := "verge"
				if w.road_edge:
					where = "edge"
				elif _on_carriageway(w.pos, layout):
					where = "crossing" if minf(_nearest(w.pos, junction_points), _nearest(w.pos, crossing_points)) <= CROSSING_REACH else "jaywalk"
				var key := "run_over_%s" % where
				counts[key] = int(counts.get(key, 0)) + 1
				var pair := w.id * 1000 + (v.id if v != null else 999)
				if not met.has(pair) or step - int(met[pair]) > 30:
					counts["run_over_meetings"] = int(counts.get("run_over_meetings", 0)) + 1
					if v != null:
						var kv := traffic.kinds[v.kind]
						var fv := Vector2(-sin(v.heading), -cos(v.heading))
						var r := w.pos - v.pos
						_note(worst, "run_over", "walker %d (%s, speed %.1f, edge %s) in vehicle %d (%s %.2fx%.2f, speed %.1f, at_signal %s, giving_way %s, obstacle %s, pass_left %.1f) at %s: %.2f m ahead, %.2f m aside of its middle, %.0f deg apart, %.0f m from the spawn" % [w.id, where, w.speed, walkers.edge_walk, v.id, kv.name, kv.half_length, kv.half_width, v.speed, v.at_signal, v.giving_way, v.blocked_by_obstacle, v.pass_left, w.pos, r.dot(fv), r.x * fv.y - r.y * fv.x, rad_to_deg(absf(angle_difference(w.heading, v.heading))), w.pos.distance_to(spawn)])
				met[pair] = step
			if w.road_edge:
				# Walking along the road's edge because both verges are built over (G-702): counted
				# apart, not as jaywalking.
				counts["walker_road_edge_seconds"] = float(counts.get("walker_road_edge_seconds", 0.0)) + DT
			elif _on_carriageway(w.pos, layout):
				var d := minf(_nearest(w.pos, junction_points), _nearest(w.pos, crossing_points))
				if d > CROSSING_REACH:
					counts["jaywalk_seconds"] = float(counts["jaywalk_seconds"]) + DT
					if step % 300 == 0:
						_note(worst, "jaywalk", "walker %d on a carriageway %.0f m from any crossing at %s" % [w.id, d, w.pos])
		for i in walking.size():
			for j in range(i + 1, walking.size()):
				if walking[i].pos.distance_squared_to(walking[j].pos) < 0.35 * 0.35:
					counts["walker_overlap_steps"] = int(counts["walker_overlap_steps"]) + 1
					if int(counts["walker_overlap_steps"]) % 300 == 1:
						_note(worst, "walker_overlap", "walkers %d and %d on top of each other at %s" % [walking[i].id, walking[j].id, walking[i].pos])
		counts["walkers_parted"] = int(counts["walkers_parted"]) + population.parted
		counts["walkers_parted_from_boxes"] = int(counts.get("walkers_parted_from_boxes", 0)) + population.parted_boxes
		counts["crowd_moved_from_boxes"] = int(counts.get("crowd_moved_from_boxes", 0)) + population.crowd_moved
		for i in range(0, walkers.parted_pairs.size(), 2):
			var pw := walkers.agents[walkers.parted_pairs[i]]
			var pv := traffic.agents[walkers.parted_pairs[i + 1]]
			var pkey := pw.id * 1000 + pv.id
			if not met.has(-pkey) or step - int(met[-pkey]) > 60:
				var fv := Vector2(-sin(pv.heading), -cos(pv.heading))
				var rp := pw.pos - pv.pos
				_note(worst, "parted", "walker %d (speed %.1f, wary %s, road_edge %s) parted from vehicle %d (%s, speed %.1f, held %s, obstacle %s) at %s: %.2f ahead %.2f aside, %.0f deg apart, %.0f m from the player" % [pw.id, pw.speed, pw.wary, pw.road_edge, pv.id, traffic.kinds[pv.kind].name, pv.speed, traffic.is_held(pv), pv.blocked_by_obstacle, pw.pos, rp.dot(fv), rp.x * fv.y - rp.y * fv.x, rad_to_deg(absf(angle_difference(pw.heading, pv.heading))), pw.pos.distance_to(spawn)])
			met[-pkey] = step
		# --- crowd people (standing, strolling, at the shelters) ---
		var crowd_in := false
		for person in population.people:
			counts["crowd_seconds"] = float(counts["crowd_seconds"]) + DT
			if _box_at(person.pos, parked_boxes, 0.1) >= 0:
				counts["crowd_in_parked_steps"] = int(counts["crowd_in_parked_steps"]) + 1
				if int(counts["crowd_in_parked_steps"]) % 100 == 1:
					_note(worst, "crowd_in_parked", "crowd person %d (%s) inside a parked car at %s" % [person.key, person.kind, person.pos])
			if _box_at(person.pos, police_boxes, 0.1) >= 0:
				counts["crowd_in_police_steps"] = int(counts["crowd_in_police_steps"]) + 1
				if int(counts["crowd_in_police_steps"]) % 100 == 1:
					_note(worst, "crowd_in_police", "crowd person %d (%s) inside a police car at %s" % [person.key, person.kind, person.pos])
			if _in_vehicle(person.pos, vehicles):
				crowd_in = true
				if int(counts["crowd_in_vehicle_steps"]) % 100 == 0:
					var v := _vehicle_at(person.pos, traffic)
					_note(worst, "crowd_in_vehicle", "crowd person %d (%s) in vehicle %s at %s" % [person.key, person.kind, traffic.kinds[v.kind].name if v != null else "?", person.pos])
			if step % 10 == 0 and _solid_all(person.pos):
				counts["crowd_in_building_seconds"] = float(counts["crowd_in_building_seconds"]) + DT * 10.0
				if step % 300 == 0:
					_note(worst, "crowd_in_building", "crowd person %d (%s) inside a building at %s" % [person.key, person.kind, person.pos])
		if crowd_in:
			counts["crowd_in_vehicle_steps"] = int(counts["crowd_in_vehicle_steps"]) + 1
		if verbose and step % (30 * 30) == 0:
			print("ai_audit t=%.0fs vehicles=%d walkers=%d crowd=%d stuck=%d overlaps=%d" % [step * DT, traffic.active_count(), walkers.active_count(), population.people.size(), stuck_now, overlaps])
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	print("ai_audit done %.1f game minutes in %.1f s; vehicles=%d walkers=%d crowd=%d" % [minutes, seconds, traffic.active_count(), walkers.active_count(), population.people.size()])
	var n := maxi(1, steps)
	print("ai_audit cost per step: traffic %.3f ms, walkers %.3f ms, crowd %.3f ms, total %.3f ms, worst %.3f ms" % [cost.x / 1000.0 / n, cost.y / 1000.0 / n, cost.z / 1000.0 / n, (cost.x + cost.y + cost.z) / 1000.0 / n, cost_max / 1000.0])
	print("ai_audit average out: vehicles %.1f, walkers %.1f, crowd %.1f" % [out_sum.x / n, out_sum.y / n, out_sum.z / n])
	var role_total := 0
	for r: StringName in roles:
		role_total += roles[r]
	var mix := PackedStringArray()
	for r: StringName in TrafficHours.ROLES:
		mix.append("%s %.0f%%" % [r, 100.0 * roles.get(r, 0) / maxi(1, role_total)])
	print("ai_audit mix out (sampled every second): %s" % ", ".join(mix))
	for k: String in counts:
		var v: Variant = counts[k]
		print("ai_audit %s=%s" % [k, ("%.1f" % float(v)) if v is float else str(v)])
	for k: String in worst:
		var list: Array = worst[k]
		print("ai_audit worst %s (%d noted):" % [k, list.size()])
		for line: String in list.slice(0, 12 if verbose else 6):
			print("    " + line)
	quit(0)


static func _note(worst: Dictionary, key: String, line: String) -> void:
	if not worst.has(key):
		worst[key] = []
	(worst[key] as Array).append(line)


static func _nearest(p: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for q in points:
		best = minf(best, q.distance_to(p))
	return best


## Oriented boxes of two vehicles overlap (each as the other's box seen along its heading).
static func _boxes_overlap(a: AgentSystem.Agent, b: AgentSystem.Agent, s: AgentSystem) -> bool:
	var ka := s.kinds[a.kind]
	var kb := s.kinds[b.kind]
	var r := b.pos - a.pos
	if r.length_squared() > (ka.half_length + kb.half_length) * (ka.half_length + kb.half_length):
		return false
	var fa := Vector2(-sin(a.heading), -cos(a.heading))
	var fb := Vector2(-sin(b.heading), -cos(b.heading))
	var c := absf(fa.dot(fb))
	var sn := absf(fa.x * fb.y - fa.y * fb.x)
	# b's extent along a's axes.
	var depth := c * kb.half_length + sn * kb.half_width
	var side := sn * kb.half_length + c * kb.half_width
	var ahead := absf(r.dot(fa))
	var lateral := absf(r.x * fa.y - r.y * fa.x)
	return ahead < ka.half_length + depth - 0.2 and lateral < ka.half_width + side - 0.1


static func _overlaps_anything(a: AgentSystem.Agent, s: AgentSystem, obstacles: PackedVector3Array) -> bool:
	var k := s.kinds[a.kind]
	for o in s.agents:
		if o != a and o.active and _boxes_overlap(a, o, s):
			return true
	for ob in obstacles:
		if Vector2(ob.x, ob.y).distance_to(a.pos) < k.half_length + ob.z:
			return true
	return false


## The vehicle whose circles (`AiPopulation.vehicle_obstacles`) hold `p`, or null.
static func _vehicle_at(p: Vector2, traffic: AgentSystem) -> AgentSystem.Agent:
	for a in traffic.agents:
		if not a.active:
			continue
		var k := traffic.kinds[a.kind]
		var f := Vector2(-sin(a.heading), -cos(a.heading))
		var r := maxf(k.half_width, 0.4) + 0.2
		var pieces := maxi(1, ceili(k.half_length / maxf(r, 0.5)))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			var q := a.pos + f * (k.half_length - r) * t
			if q.distance_squared_to(p) < (r - 0.1) * (r - 0.1):
				return a
	return null


## Circles along a car (as `PoliceWiring.obstacles` and `CityLife._obstacles` make them).
static func _car_circles(c: Vector2, heading: float, half: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var f := Vector2(-sin(heading), -cos(heading))
	var rad := maxf(half.x, 0.4) + 0.15
	var pieces := maxi(1, ceili(half.z / rad))
	for i in pieces:
		var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
		var q := c + f * (half.z - rad) * t
		out.append(Vector3(q.x, q.y, rad))
	return out


## The first box of `boxes` ([x, z, heading, half length, half width] records) that holds `p` more
## than `depth` metres inside, as the record's index; -1 for none.
static func _box_at(p: Vector2, boxes: PackedFloat32Array, depth: float) -> int:
	for i in range(0, boxes.size() - 4, 5):
		var r := p - Vector2(boxes[i], boxes[i + 1])
		if r.length_squared() > 49.0:
			continue
		var f := Vector2(-sin(boxes[i + 2]), -cos(boxes[i + 2]))
		if absf(r.dot(f)) < boxes[i + 3] - depth and absf(r.x * f.y - r.y * f.x) < boxes[i + 4] - depth:
			return i
	return -1


static func _in_vehicle(p: Vector2, vehicles: PackedVector3Array) -> bool:
	for v in vehicles:
		if Vector2(v.x, v.y).distance_squared_to(p) < (v.z - 0.1) * (v.z - 0.1):
			return true
	return false


## Standing just behind an approach's stop line (correctly held by a light or a crossing).
static func _at_stop_line(a: AgentSystem.Agent, half_length: float, signals: TrafficSignals) -> bool:
	for ap in signals.approaches:
		var r := a.pos - ap.point
		if absf(r.x) > 25.0 or absf(r.y) > 25.0:
			continue
		var along := r.dot(ap.dir)
		var across := absf(r.x * ap.dir.y - r.y * ap.dir.x)
		if along > -half_length - 4.0 and along < -half_length + 0.6 and across < ap.width / 2.0 + 0.5:
			return true
	return false


static func _on_crossing(p: Vector2, half_length: float, signals: TrafficSignals) -> bool:
	for a in signals.approaches:
		var r := p - a.crossing
		if absf(r.x) > 20.0 or absf(r.y) > 20.0:
			continue
		var along := absf(r.dot(a.dir))
		var across := absf(r.x * a.dir.y - r.y * a.dir.x)
		if along < a.depth / 2.0 + half_length and across < a.span / 2.0:
			return true
	return false


static func _on_carriageway(p: Vector2, layout: CityLayout) -> bool:
	var on := [false]
	layout.segments_near(p, 16.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if road.kind == &"footway" or road.kind == &"service":
			return false
		var q := Geometry2D.get_closest_point_to_segment(p, road.points[i], road.points[i + 1])
		if q.distance_squared_to(p) < (road.width / 2.0) * (road.width / 2.0):
			on[0] = true
		return on[0])
	return on[0]


## The buildings the game builds in a chunk (G-702): every source (`apply_fusion`), without the
## ones a landmark replaces, with the mapped parts, and cut back by the clear-way rule unless
## `--rule=0`. The audit used the OSM footprints of the chunk file alone before, a fifth of what
## stands in the game.
func _solid(p: Vector2) -> bool:
	var cell := _source.cell_at(p)
	if not _solid_cache.has(cell):
		var chunk := _source.read_chunk(cell)
		var buildings: Array[Building] = []
		if chunk != null and chunk.ok():
			_source.apply_fusion(chunk)
			if _landmarks.is_empty() and not _landmarks_read:
				_landmarks = LandmarkSpec.load_all()
				_landmarks_read = true
			chunk.buildings = ChunkBuilder.without_landmark_buildings(chunk.buildings, _landmarks)
			ChunkBuilder.apply_detail(chunk, cell, _source.detail_for(cell), null, SignCategories.shared())
			if _clear != null and _layouts != null:
				var size := _source.get_chunk_size()
				chunk.buildings = _clear.clear_chunk(chunk.buildings, _layouts.layout_for(cell), Rect2(_source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size)))
			buildings = chunk.buildings
		_solid_cache[cell] = [buildings, StreetFurniture.building_boxes(buildings)]
	var entry: Array = _solid_cache[cell]
	var b: Array[Building] = entry[0]
	var boxes: Array[Rect2] = entry[1]
	return StreetFurniture.in_building(b, boxes, p, 0.0)


## `_solid` or inside a landmark's solid part (G-1914): what a player sees as "inside a building".
func _solid_all(p: Vector2) -> bool:
	return _solid(p) or (_landmark_solids != null and _landmark_solids.has_point(p))


## The landmarks within 600 m of the start: their spec parts and their GLB's `COL_` boxes, as the
## game builds them (`LandmarkSolids.from_city`; the tool has no landmark nodes, so the GLB's scene).
func _read_landmark_solids(at: Vector2) -> void:
	_landmark_solids = LandmarkSolids.new()
	for spec in LandmarkSpec.load_all():
		if spec.origin.distance_to(at) > 600.0:
			continue
		for ring in LandmarkSolids.spec_rings(spec):
			_landmark_solids.add_ring(ring)
		var res := ResourceLoader.load(spec.glb_path(), "PackedScene")
		if res is PackedScene:
			var scene := (res as PackedScene).instantiate() as Node3D
			_landmark_solids.add_model(spec, scene)
			scene.free()
		print("ai_audit landmark %s: %d solid footprints so far" % [spec.id, _landmark_solids.size()])


## The walkers' lines on the walking graph within `reach` of the start, sampled every metre: the
## centre line and both verges (`Settings.lane`). Counts the samples inside a building or a
## landmark's solid part, and the stretches with a metre where all three are (no line to walk:
## a path through a building).
func _count_walker_lines(g: RoadGraph, ws: AgentPresets.Settings, at: Vector2, reach: float) -> void:
	var samples := 0
	var verge_in := 0
	var verge_in_landmark := 0
	var centre_in := 0
	var shut_edges := 0
	var shut_landmark_edges := 0
	for e in g.edge_count():
		var a := g.node_pos[g.edge_from[e]]
		var b := g.node_pos[g.edge_to[e]]
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) > reach:
			continue
		var out := ws.lane(g, e, 0.0, 1.0)
		var shut := false
		var shut_lm := false
		var n := maxi(1, ceili(g.edge_length[e]))
		for k in n + 1:
			var s := g.edge_length[e] * float(k) / n
			var all_in := true
			var lm_in := false
			for off: float in [out, -out, 0.0]:
				var q := g.point_on(e, s, off)
				samples += 1
				var lm := _landmark_solids != null and _landmark_solids.has_point(q)
				var inside := lm or _solid(q)
				if inside and off != 0.0:
					verge_in += 1
					if lm:
						verge_in_landmark += 1
				if inside and off == 0.0:
					centre_in += 1
				all_in = all_in and inside
				lm_in = lm_in or lm
			if all_in:
				shut = true
				shut_lm = shut_lm or lm_in
		if shut:
			shut_edges += 1
			if shut_lm:
				shut_landmark_edges += 1
	print("ai_audit walker lines within %.0f m: %d samples, verge samples inside %d (landmarks %d), centre samples inside %d, stretches with no free line %d (landmarks %d)" % [reach, samples, verge_in, verge_in_landmark, centre_in, shut_edges, shut_landmark_edges])
