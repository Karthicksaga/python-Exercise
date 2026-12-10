class_name PoliceBikesWiring
extends Node3D
## Police motorbikes in play (decision G-1501): `PoliceBikes`' rules on the street.
## - From three stars bikes come out of sight from the sector the police use least (ahead and the
##   sides first) and ride the drive graph (`Pursuer`) at the player, or at the point the player is
##   heading for when they come from ahead; they brake for AI traffic like the police cars (G-992)
##   and traffic and walkers keep clear of them (`obstacles`, `boxes`).
## - The bike is the cruiser bike's `TrafficVehicleView` in its own white with a red and blue
##   flasher on a short mast behind the seat (the code light bar of a car would float over a bike);
##   the rider is a police constable of the cast, seated on the bike's seat pose. Views and riders
##   are made during loading (`prepare`) and reused, never in play.
## - Stopped or on foot near a bike: the rider gets off as an officer on foot (a "police:m" group,
##   armed from three stars by `PoliceWiring`); the player well away again: a living rider gets
##   back on. Shot (`shoot`), the rider is knocked off hurt. Below three stars bikes stand down
##   and go once out of sight; `clear()` takes them away at once.
## Phone budget: `PoliceBikes.CAP` by preset (Low 1); each bike costs one merged near mesh, its
## wheels, two lamp boxes and one rider figure.

const RIDER_CAST := "police-constable"
## A bike's flasher: mast height above the road and how far behind the seat (bike frame, metres).
const FLASHER_AT := Vector3(0.0, 1.32, 0.78)
const FLASH_EVERY := 0.18
const STAND_DOWN_FOR := 8.0
const SIREN_HEARD := 250.0
const SPAWN_SCAN := 300

var combat: Combat
var police: PoliceWiring
## The road graph round the player (read-only; null: bikes ride straight).
var graph_source: Callable = Callable()
## (a: Vector2, b: Vector2) -> bool: nothing solid between at chest height (world metres).
var line_clear: Callable = Callable()
## The most one dispatch (choosing where a new bike starts) took, µs (measurement).
var usec_dispatch_max := 0
## `CityLife.traffic_clear_ahead`, or invalid.
var traffic_ahead: Callable = Callable()
## Scene y of the drawn ground under a world point (x, z), or invalid (0).
var ground_y: Callable = Callable()
var pool: PeoplePool = null
var preset: int = QualitySettings.HIGH
var load_models := true
## Bikes dispatched so far (tests) and per sector.
var dispatched := 0
var dispatched_sectors: Array[int] = [0, 0, 0, 0]
var _runs: Array[Run] = []
var _spare: Array[TrafficVehicleView] = []
var _riders: Array[PersonView] = []
var _spawn_in := 0.0
var _flash := 0.0
var _flash_on := false
var _lamp_red: StandardMaterial3D = null
var _lamp_blue: StandardMaterial3D = null
var _player: Vector2 = Vector2.ZERO
var _player_dir := Vector2(0.0, -1.0)
var _seat_pose: SeatPose = null
var _seat_pose_foot: SeatPose = null
var _rng := RandomNumberGenerator.new()
var _next_id := 0


class Run:
	extends RefCounted
	var id := 0
	var pursuer := Pursuer.new()
	var view: TrafficVehicleView = null
	var rider: PersonView = null
	## &"ride", &"off" (the rider on foot as an officer), &"left" (rider dead: the bike stays),
	## &"down" (standing down, riding off).
	var state: StringName = &"ride"
	var group := ""
	var down_for := 0.0
	var sector := 0
	var stuck_for := 0.0


static func make(rules: Combat, p: PoliceWiring) -> PoliceBikesWiring:
	var w := PoliceBikesWiring.new()
	w.name = "PoliceBikes"
	w.combat = rules
	w.police = p
	w._rng.seed = 7311
	w.process_mode = Node.PROCESS_MODE_PAUSABLE
	return w


## Loading work: the bike views and riders for the most bikes this preset brings.
func prepare() -> void:
	if not load_models:
		return
	_lamp_red = _lamp_material(Color(1, 0.1, 0.08))
	_lamp_blue = _lamp_material(Color(0.15, 0.35, 1))
	var t := VehicleCatalog.variant(&"cruiser_bike").type
	_seat_pose = RidePoses.driver(t, CityLife.SEAT_HIP)
	_seat_pose_foot = RidePoses.driver(t, CityLife.SEAT_HIP)
	_seat_pose_foot.ground_foot = RidePoses.ground_foot(t, 0.0)
	_seat_pose_foot.set_foot_down(1.0)
	for i in PoliceBikes.CAP[PoliceBikes.CAP.size() - 1]:
		_spare.append(_new_view())
		if pool != null and pool.has_person(RIDER_CAST):
			var fig := pool.make_view(RIDER_CAST)
			if fig != null:
				fig.visible = false
				add_child(fig)
				_riders.append(fig)


static func _lamp_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c * 0.6
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = VehicleModel.BEACON_OFF
	return m


func _new_view() -> TrafficVehicleView:
	var v := TrafficVehicleView.make(&"cruiser_bike", 0.0, false, true)
	v.name = "PoliceBike"
	v.auto_flash_beacons = false
	var mast := MeshInstance3D.new()
	var pole := BoxMesh.new()
	pole.size = Vector3(0.025, 0.42, 0.025)
	mast.mesh = pole
	mast.position = FLASHER_AT - Vector3(0.0, 0.26, 0.0)
	v.model.add_child(mast)
	for i in 2:
		var lamp := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.11, 0.08, 0.09)
		box.material = _lamp_red if i == 0 else _lamp_blue
		lamp.mesh = box
		lamp.position = FLASHER_AT + Vector3(-0.065 if i == 0 else 0.065, 0.0, 0.0)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.model.add_child(lamp)
	v.set_shown(false)
	add_child(v)
	return v


## Everything gone at once (title, respawn, arrest, NEW GAME).
func clear() -> void:
	for r in _runs:
		_put_away(r)
	_runs.clear()
	_spawn_in = 0.0


func _put_away(r: Run) -> void:
	if r.group != "":
		PoliceFleet.remove_living(combat, r.group)
		r.group = ""
	if r.view != null:
		r.view.set_shown(false)
		_spare.append(r.view)
		r.view = null
	if r.rider != null:
		r.rider.visible = false
		_riders.append(r.rider)
		r.rider = null


## Bikes on the street now (tests, minimap): [{x, z, speed, state, sector}].
func bikes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in _runs:
		out.append({"x": r.pursuer.x, "z": r.pursuer.z, "speed": r.pursuer.speed, "state": r.state, "sector": r.sector, "group": r.group})
	return out


## A riding bike sees the player (the police's sight, `PoliceWiring.extra_sight`).
func sees(at: Vector2) -> bool:
	for r in _runs:
		if r.state == &"ride" and r.pursuer.position().distance_to(at) < Wanted.SIGHT_CAR and _clear(r.pursuer.position(), at):
			return true
	return false


func _clear(a: Vector2, b: Vector2) -> bool:
	return not line_clear.is_valid() or bool(line_clear.call(a, b))


## One fixed step: `p` is the player as `PoliceWiring.step` gets it.
func step(dt: float, stars: int, p: Dictionary, foot_cap: int) -> void:
	var at := Vector2(float(p["x"]), float(p["z"]))
	var vel := Vector2(float(p.get("vx", 0.0)), float(p.get("vz", 0.0)))
	var speed := float(p["speed"])
	var on_foot := bool(p["on_foot"])
	if vel.length() > 2.0:
		_player_dir = vel.normalized()
	_player = at
	var graph: RoadGraph = graph_source.call() if graph_source.is_valid() else null
	var want := PoliceBikes.wanted(stars, preset)
	_spawn_in -= dt
	if stars >= PoliceBikes.FROM_STARS and _counted() < want and _spawn_in <= 0.0:
		var t0 := Time.get_ticks_usec()
		_dispatch(graph, at)
		usec_dispatch_max = maxi(usec_dispatch_max, Time.get_ticks_usec() - t0)
	for i in range(_runs.size() - 1, -1, -1):
		var r := _runs[i]
		if _run_step(r, dt, graph, at, vel, speed, on_foot, stars, foot_cap):
			_put_away(r)
			_runs.remove_at(i)


## Bikes that count against the level: riding, or their rider out on foot alive.
func _counted() -> int:
	var n := 0
	for r in _runs:
		if r.state == &"ride" or (r.state == &"off" and PoliceFleet.living(combat, r.group) > 0):
			n += 1
	return n


func _dispatch(graph: RoadGraph, at: Vector2) -> void:
	var used: Array[int] = [0, 0, 0, 0]
	for r in _runs:
		used[PoliceBikes.sector(at, _player_dir, r.pursuer.position())] += 1
	if police != null:
		for c in police.cars():
			used[PoliceBikes.sector(at, _player_dir, Vector2(float(c["x"]), float(c["z"])))] += 1
	var want := PoliceBikes.pick_sector(used)
	var candidates := PackedVector2Array()
	var nodes := PackedInt32Array()
	if graph != null and graph.node_count() > 1:
		# At most about `SPAWN_SCAN` nodes looked at (every k-th from a random start): the whole graph
		# round the player is thousands of nodes, a 5-7 ms loop on the main thread (measured).
		var stride := maxi(1, graph.node_count() / SPAWN_SCAN)
		for i in range(_rng.randi_range(0, stride - 1), graph.node_count(), stride):
			if graph.node_out[i].is_empty():
				continue
			var d := graph.node_pos[i].distance_to(at)
			if d < PoliceBikes.SPAWN_NEAR or d > PoliceBikes.SPAWN_FAR:
				continue
			candidates.append(graph.node_pos[i])
			nodes.append(i)
	else:
		for k in 16:
			var a := TAU * k / 16.0
			var n := at + Vector2(cos(a), sin(a)) * (PoliceBikes.SPAWN_NEAR + PoliceBikes.SPAWN_FAR) * 0.5
			candidates.append(n)
	var goal := Pursuer.nearest_node(graph, at) if not nodes.is_empty() else -1
	var pick := -1
	for attempt in PoliceBikes.SPAWN_TRIES:
		var i := PoliceBikes.choose_spawn(candidates, at, _player_dir, want, func(q: Vector2) -> bool: return not _clear(at, q), _rng)
		if i < 0:
			break
		if goal < 0 or _reaches(graph, nodes[i], goal, at):
			pick = i
			break
		candidates.remove_at(i)
		nodes.remove_at(i)
	if pick < 0:
		_spawn_in = 1.0
		return
	var r := Run.new()
	_next_id += 1
	r.id = _next_id
	var spot := candidates[pick]
	# Pointed at the player whatever the road's way: it turns onto the route at once.
	r.pursuer = Pursuer.new(spot.x, spot.y, atan2(-(at.x - spot.x), -(at.y - spot.y)))
	r.pursuer.speed = 10.0
	r.sector = PoliceBikes.sector(at, _player_dir, spot)
	dispatched += 1
	dispatched_sectors[r.sector] += 1
	if load_models and not _spare.is_empty():
		r.view = _spare.pop_back()
		r.view.set_shown(true)
		r.view.set_pose(_road(spot), r.pursuer.heading, 0.0, 0.0, 999.0)
		if not _riders.is_empty():
			r.rider = _riders.pop_back()
	_runs.append(r)
	_spawn_in = PoliceBikes.SPAWN_EVERY


## A short way by road from node `from` to the player's node `goal` (`PoliceBikes.route_ok`).
func _reaches(graph: RoadGraph, from: int, goal: int, at: Vector2) -> bool:
	var route := Pursuer.find_route(graph, from, goal, PoliceBikes.ROUTE_SEARCH)
	return not route.is_empty() and PoliceBikes.route_ok(Pursuer.route_length(graph, route), graph.node_pos[from].distance_to(at))


func _road(p: Vector2) -> Vector3:
	var y := float(ground_y.call(p.x, p.y)) if ground_y.is_valid() else 0.0
	return WorldOrigin.to_scene_xz(p.x, p.y, y)


## True when the run is over (put away).
func _run_step(r: Run, dt: float, graph: RoadGraph, at: Vector2, vel: Vector2, speed: float, on_foot: bool, stars: int, foot_cap: int) -> bool:
	var bike := r.pursuer
	var to_player := bike.position().distance_to(at)
	if stars < PoliceBikes.FROM_STARS and r.state != &"down":
		if r.group != "":
			PoliceFleet.remove_living(combat, r.group)
			r.group = ""
		r.state = &"down"
		r.down_for = 0.0
	match r.state:
		&"down":
			r.down_for += dt
			var away := bike.position() + (bike.position() - at).normalized() * 60.0
			bike.update(dt, graph, away, PoliceBikes.TOP_SPEED * 0.7, 2.0, func(a: Vector2, b: Vector2) -> bool: return _clear(a, b))
			if r.down_for > STAND_DOWN_FOR or not _clear(at, bike.position()) or to_player > 140.0:
				return true
		&"off":
			bike.speed = 0.0
			if PoliceFleet.living(combat, r.group) == 0:
				r.group = ""
				r.state = &"left"
			elif PoliceBikes.should_remount(to_player, not on_foot, speed):
				PoliceFleet.remove_living(combat, r.group)
				r.group = ""
				r.state = &"ride"
		&"left":
			bike.speed = 0.0
			if to_player > 120.0 and not _clear(at, bike.position()):
				return true
		_:
			if to_player > PoliceBikes.RECYCLE_BEYOND:
				return true
			var goal := PoliceBikes.goal(bike.position(), at, vel)
			var stop := 6.0 if to_player < 25.0 else 2.0
			bike.update(dt, graph, goal, PoliceBikes.TOP_SPEED, stop, func(a: Vector2, b: Vector2) -> bool: return _clear(a, b))
			_keep_off_traffic(bike)
			_keep_off_siblings(r)
			# No way by road to the player (they left the streets): out of sight, another is sent.
			r.stuck_for = r.stuck_for + dt if bike.mode == &"stopped" else 0.0
			if r.stuck_for > PoliceBikes.STUCK_FOR and not _clear(at, bike.position()):
				return true
			var stopped := on_foot or speed < 2.0
			if PoliceBikes.should_dismount(to_player, stopped) and bike.speed < 3.0 and PoliceFleet.living_on_foot(combat) < foot_cap:
				_dismount(r, at, stars, PoliceResponse.OFFICER_HEALTH)
	if r.view != null:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var road := _road(bike.position())
		var d := cam.global_position.distance_to(road) if cam != null else 50.0
		r.view.set_pose(road, bike.heading, bike.speed, dt, d)
	return false


## The rider gets off beside the bike as an officer on foot, facing the player, with `health`.
func _dismount(r: Run, at: Vector2, stars: int, health: float) -> void:
	var h := r.pursuer.heading
	var side := Vector2(cos(h), -sin(h)) * -0.9
	var p := r.pursuer.position() + side
	r.group = "%s%d" % [PoliceBikes.GROUP, r.id]
	var weapon := PoliceResponse.weapon_for(stars, r.id)
	var armed := stars >= Wanted.ARMED_FROM and Weapons.is_gun(weapon)
	combat.spawn_group(r.group, [EnemySpot.make(p.x, p.y, armed, maxf(5.0, health), weapon if armed else "")])
	for e in combat.enemies:
		if e.group == r.group:
			e.alerted = true
			e.max_health = PoliceResponse.OFFICER_HEALTH
			e.heading = atan2(-(at.x - e.x), -(at.y - e.z))
	r.state = &"off"
	r.pursuer.speed = 0.0


## A melee blow on foot at `at` facing `heading` within `reach` knocks a riding police biker off
## their bike and hurts them (returning the bike's world XZ, or `Vector2.INF`).
func strike_at(at: Vector2, heading: float, reach: float, damage: float, stars: int) -> Vector2:
	var fwd := Vector2(-sin(heading), -cos(heading))
	for r in _runs:
		if r.state != &"ride" or r.pursuer == null:
			continue
		var pos := r.pursuer.position()
		var delta := pos - at
		var dist := delta.length()
		if dist > reach + 0.95:
			continue
		if dist > 0.75 and (delta / dist).dot(fwd) < -0.2:
			continue
		_dismount(r, _player, maxi(stars, Wanted.ARMED_FROM), PoliceResponse.OFFICER_HEALTH - damage * 1.4)
		return pos
	return Vector2.INF


## A round of `damage` hit `node`: when it is a riding police bike, its rider is knocked off hurt
## (and the police count it). True when it was one of the bikes.
func shoot(node: Object, damage: float, stars: int) -> bool:
	for r in _runs:
		if r.view == null or r.view != node:
			continue
		if r.state == &"ride":
			_dismount(r, _player, maxi(stars, Wanted.ARMED_FROM), PoliceResponse.OFFICER_HEALTH - damage * 1.5)
		return true
	return false


func _keep_off_traffic(bike: Pursuer) -> void:
	if not traffic_ahead.is_valid():
		return
	var half := Vector2(0.4, 1.2)
	var clear := float(traffic_ahead.call(bike.position(), bike.heading, half, bike.speed * 1.2 + 4.0))
	if clear == INF:
		return
	if clear < 0.0:
		bike.speed = 0.0
		return
	bike.speed = minf(bike.speed, maxf(0.0, (clear - 0.8) * 1.6))


func _keep_off_siblings(r: Run) -> void:
	var bike := r.pursuer
	var f := Vector2(-sin(bike.heading), -cos(bike.heading))
	for other in _runs:
		if other == r:
			continue
		var rel := other.pursuer.position() - bike.position()
		var dist := rel.length()
		if dist < 2.2:
			var push := (-rel / dist) if dist > 0.01 else Vector2(1.0, 0.0)
			var pen := 2.2 - dist
			bike.x += push.x * minf(pen * 0.5, 0.3)
			bike.z += push.y * minf(pen * 0.5, 0.3)
			if rel.dot(f) > 0.0:
				bike.speed = 0.0
	if police != null:
		for c in police.cars():
			var cpos := Vector2(float(c["x"]), float(c["z"]))
			var rel := cpos - bike.position()
			var dist := rel.length()
			if dist < 3.6:
				var push := (-rel / dist) if dist > 0.01 else Vector2(-f.x, -f.y)
				var pen := 3.6 - dist
				bike.x += push.x * minf(pen * 0.6, 0.4)
				bike.z += push.y * minf(pen * 0.6, 0.4)
				if rel.dot(f) > 0.0:
					bike.speed = 0.0


## Traffic gives way to the bikes: (x, z, radius) per bike, world metres.
func obstacles() -> PackedVector3Array:
	var out := PackedVector3Array()
	for r in _runs:
		var f := Vector2(-sin(r.pursuer.heading), -cos(r.pursuer.heading))
		for t: float in [-0.6, 0.6]:
			var q := r.pursuer.position() + f * t
			out.append(Vector3(q.x, q.y, 0.55))
	return out


## Bikes as boxes [x, z, heading, half length, half width] (walkers are parted from them).
func boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for r in _runs:
		out.append_array(PackedFloat32Array([r.pursuer.x, r.pursuer.z, r.pursuer.heading, 1.2, 0.4]))
	return out


## The flashers, the riders on their seats, and the siren with the police cars'.
func _process(dt: float) -> void:
	if not load_models:
		return
	_flash += dt
	if _flash > FLASH_EVERY:
		_flash = 0.0
		_flash_on = not _flash_on
		if _lamp_red != null:
			_lamp_red.emission_energy_multiplier = VehicleModel.BEACON_ON if _flash_on else VehicleModel.BEACON_OFF
			_lamp_blue.emission_energy_multiplier = VehicleModel.BEACON_OFF if _flash_on else VehicleModel.BEACON_ON
	var cam := get_viewport().get_camera_3d()
	var nearest := INF
	for r in _runs:
		if r.view == null:
			continue
		var riding := r.state == &"ride" or r.state == &"down"
		if r.rider != null:
			r.rider.visible = riding
			if riding:
				var seat := r.view.driver_transform()
				r.rider.global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * CityLife.SEAT_HIP)
				r.rider.play(&"sit", 0.0, 0.0)
				r.rider.set_seat(_seat_pose_foot if r.view.stopped_foot() else _seat_pose)
				var d := cam.global_position.distance_to(seat.origin) if cam != null else 50.0
				r.rider.advance(dt, d, cam == null or cam.is_position_in_frustum(seat.origin))
		if r.state == &"ride":
			nearest = minf(nearest, r.pursuer.position().distance_to(_player))
	# The siren follows the nearest chasing car or bike (the police wiring sets it for the cars just
	# before: this node is after it in the tree, so the louder of the two is kept).
	if nearest < SIREN_HEARD and police != null and police.wanted.stars > 0:
		var level := maxf(0.15, 1.0 - (nearest - 20.0) / (SIREN_HEARD - 20.0))
		if not Sound.police_siren_on() or level > 0.5:
			Sound.set_police_siren(level)
