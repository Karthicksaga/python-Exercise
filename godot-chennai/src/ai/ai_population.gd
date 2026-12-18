class_name AiPopulation
extends RefCounted
## The life of the streets round the player in one step (the Three.js `Population.ts`): traffic
## on the road graph, walkers on the pavements, the signals between them and the crowds that
## stand, sit and stroll, as many as the place and the hour call for (TD-31, G-126).
##
## - Traffic stops for walkers in its path (people crossing a street) and for whatever the
##   caller passes (the player, the player's vehicle); walkers step round each other, the
##   player and vehicles; crowds make way for both.
## - How many are out: every LEVELS_EVERY seconds the kinds of place within 250 m and the hour
##   give the walkers and vehicles wanted (`PlaceMap.area_levels`, `area_counts`); the rest are
##   put away out of sight.
## - Nothing is placed on ground that has not loaded (`ground_ready`, brief §7).
## - The hour (G-1060, `TrafficHours`): how much traffic is out, what it is made of (who of the pool
##   is out), how fast it goes and how much the main roads carry follow the game clock; those put
##   away go out of sight first (`AgentSystem`'s retire distance), new ones appear in the spawn ring.
## - Crowds as dense as the preset says (`crowd_density`) and people waiting at the bus shelters
##   round the focus (`stops`, G-1061).
## - People and vehicles never overlap (G-1140): walkers keep out of the way of moving traffic
##   (`AgentSystem.traffic`), turning vehicles stop for people in the way they steer, and whoever is
##   still inside a vehicle after the step is parted from it (`AgentSystem.part_from`). Walkers are
##   put down out of the camera's sight (`set_view`, G-1142).
##
## Pure logic: no nodes. `step` touches only this object's data, so the game runs it on a worker
## thread while the frame is drawn, and reads the agents when the step is done (`CityLife`).

## Seconds between re-reading the kinds of place round the focus.
const LEVELS_EVERY := 2.0
## Radius of a walker as an obstacle to traffic, metres.
const WALKER_RADIUS := 0.4
## Someone walking along a road's edge where the verge is built over (G-702): pressed to the kerb.
const EDGE_WALKER_RADIUS := 0.2
## A crowd person stands at least this far outside a non-traffic vehicle's box (G-1162), metres.
const CROWD_BOX_CLEAR := 0.4

var bounds: Rect2
var traffic_settings: AgentPresets.Settings
var walker_settings: AgentPresets.Settings
var area: AiArea = null
var traffic: AgentSystem = null
var walkers: AgentSystem = null
var crowd: CrowdField = null
## ground_ready(Vector2) -> bool: the chunks and colliders round a point are in.
var ground_ready: Callable = Callable()
## solid(Vector2) -> bool: inside a building (crowd spots skip it).
var solid: Callable = Callable()
## Game seconds since the population started (crowd strollers follow it).
var time: float = 0.0
## The last reading of the places round the focus: {people, traffic, place}.
var levels: Dictionary = {"people": 0.0, "traffic": 0.0, "place": &""}
## The crowd to draw after the last step, nearest first.
var people: Array[CrowdField.Person] = []
## Step cost on the thread that ran it (microseconds): traffic, walkers, crowd.
var cost_usec: Vector3i = Vector3i.ZERO
## Caps on how many are out, below the pools (quality presets, G-252); -1 is the pool.
var traffic_cap: int = -1
var walker_cap: int = -1
## False: no crowds are worked out or drawn (feature switch, G-254).
var crowds_on: bool = true
## The evening peak's volume at any hour (the TRAFFICHIGH cheat, G-1060).
var traffic_rush: bool = false
## How dense the crowds are against the TD-31 estimates (`CrowdField.density`, the preset's "crowd").
var crowd_density: float = 1.0
## Bus shelters round the focus as (x, z, yaw), where people wait (G-1061). Set between steps.
var stops: PackedVector3Array = PackedVector3Array()
## Junction turns lean to the heavier roads by this power (`AgentSystem.turn_bias`, G-1060).
const TURN_BIAS := 0.6
## The road weights are made again when the hour has moved on this much since the last time.
const WEIGHTS_EVERY := 0.1
## The area's own traffic weights (class and shops) and its arterials; the hour reshapes them.
var _drive_base: PackedFloat32Array = PackedFloat32Array()
var _arterial: PackedByteArray = PackedByteArray()
var _weights_hour: float = -100.0
var _until_levels: float = 0.0
var _seed: int = 1
## Walkers parted from vehicles after the last step (G-1140: 0 when the paths kept them apart).
var parted: int = 0
## Vehicles that are not traffic agents (the player's, parked, police cars) as boxes [x, z, heading,
## half length, half width], world metres, set before each step (G-1162): walkers still inside one
## after the step are parted from it and the crowd stands clear of them. Their circles stay in the
## step's `obstacles` (what the paths steer round); these catch what the paths cannot, such as a
## police car that drives straight at the player across the verge and stops on someone.
var solid_boxes: PackedFloat32Array = PackedFloat32Array()
## Walkers parted from those boxes after the last step, and crowd people moved out of them.
var parted_boxes: int = 0
var crowd_moved: int = 0


## For tools without the game's main thread (the audit): the boxes for the next steps.
func set_solid_boxes(boxes: PackedFloat32Array) -> void:
	solid_boxes = boxes
## The player's camera on the ground and the way it looks (`set_view`, G-1142).
var _view_from: Vector2 = Vector2.ZERO
var _view_dir: Vector2 = Vector2.ZERO


func _init(world_bounds: Rect2, traffic_pool: int, walker_pool: int, mix: Array[AgentPresets.Kind] = [], seed_value: int = 1) -> void:
	bounds = world_bounds
	traffic_settings = AgentPresets.traffic(traffic_pool, mix)
	walker_settings = AgentPresets.pedestrians(walker_pool)
	_seed = seed_value


## Re-reads the place and applies the caps at the next step (after a cap changed).
func refresh_levels() -> void:
	_until_levels = 0.0


## Where the player's camera stands on the ground and the way it looks (any length; zero: no
## camera), between steps: walkers are put on the map out of its sight (G-1142).
func set_view(from: Vector2, looking: Vector2) -> void:
	_view_from = from
	_view_dir = looking.normalized() if looking.length_squared() > 0.0001 else Vector2.ZERO
	if walkers != null:
		walkers.view_from = _view_from
		walkers.view_dir = _view_dir


## The bus shelters round the focus (x, z, yaw), between steps.
func set_stops(list: PackedVector3Array) -> void:
	stops = list
	if crowd != null:
		crowd.stops = list


## A fresh area is needed (none yet, or the focus moved REBUILD metres from its centre).
func needs_area(focus: Vector2) -> bool:
	return area == null or focus.distance_to(area.centre) > AiArea.REBUILD


## Use a new area (built on a worker thread). The first one fills the streets round `focus`;
## later ones move everyone onto the new graphs where they are (`AgentSystem.rebase`), keep the
## signal clock and the crowd spots already made.
## `hour`: the game clock's, for how many are put out at first.
func adopt(next: AiArea, focus: Vector2, obstacles: PackedVector3Array = PackedVector3Array(), hour: float = 12.0) -> void:
	var old_signals := area.signals if area != null else null
	area = next
	if old_signals != null:
		next.signals.time = old_signals.time
	if traffic == null:
		traffic = AgentSystem.new(next.drive, bounds, traffic_settings, _seed)
		walkers = AgentSystem.new(next.walk, bounds, walker_settings, _seed + 1)
		traffic.ground_ready = ground_ready
		walkers.ground_ready = ground_ready
		walkers.solid = solid
		walkers.water = next.places
		walkers.traffic = traffic
		walkers.view_from = _view_from
		walkers.view_dir = _view_dir
		traffic.turn_bias = TURN_BIAS
		_use_drive_weights(next, hour)
		walkers.set_spawn_weights(next.walk_weights)
		traffic.use_signals(next.signals)
		_read_levels(focus, hour)
		_apply_levels(hour, true)
		traffic.populate(focus, obstacles)
		# Nobody is put down on a vehicle just placed (G-1140).
		var with_vehicles := obstacles.duplicate()
		with_vehicles.append_array(vehicle_obstacles())
		walkers.populate(focus, with_vehicles)
	else:
		traffic.rebase(next.drive, focus)
		walkers.water = next.places
		walkers.rebase(next.walk, focus)
		_use_drive_weights(next, _weights_hour if _weights_hour > -50.0 else hour)
		walkers.set_spawn_weights(next.walk_weights)
		traffic.use_signals(next.signals)
	var before := crowd
	crowd = CrowdField.new(next.places)
	crowd.ground_ready = ground_ready
	crowd.solid = solid
	crowd.density = crowd_density
	crowd.stops = stops
	if before != null:
		crowd.carry_on(before)


## The area's traffic weights, reshaped for the hour (`TrafficHours.edge_weights`).
func _use_drive_weights(next: AiArea, hour: float) -> void:
	_drive_base = next.drive_weights
	_arterial = TrafficHours.arterial_edges(next.drive)
	_weights_hour = hour
	traffic.set_spawn_weights(TrafficHours.edge_weights(_drive_base, _arterial, hour))


func _read_levels(focus: Vector2, hour: float) -> void:
	levels = area.places.area_levels(focus, hour)


func _apply_levels(hour: float, immediately: bool = false) -> void:
	var volume := 1.0 if traffic_rush else TrafficHours.volume(hour)
	var counts := PlaceMap.area_counts(levels, walker_settings.count, traffic_settings.count, 1.0)
	# The place's peak traffic, at most the preset's cap; the hour scales below that on every preset
	# (G-1060), so Low has its quiet midday and empty night too instead of sitting at its cap from
	# 07:00 to 22:00.
	var peak := counts.y if traffic_cap < 0 else mini(counts.y, traffic_cap)
	var vehicles := maxi(roundi(peak * volume), mini(2, peak))
	walkers.set_active_count(counts.x if walker_cap < 0 else mini(counts.x, walker_cap), immediately)
	traffic.set_active_count(vehicles, immediately)
	# What the traffic is made of and how fast it goes at this hour (G-1060).
	traffic.set_kind_weights(TrafficHours.kind_weights(traffic.kinds, hour))
	traffic.hour_speed = TrafficDensity.sample(TrafficHours.SPEED, hour)
	traffic.main_speed = TrafficDensity.sample(TrafficHours.MAIN_SPEED, hour)
	if not _drive_base.is_empty() and absf(wrapf(hour - _weights_hour, -12.0, 12.0)) >= WEIGHTS_EVERY:
		_weights_hour = hour
		traffic.set_spawn_weights(TrafficHours.edge_weights(_drive_base, _arterial, hour))


## One step of everything. `obstacles`: Vector3(x, z, radius) things everyone stops for (player,
## vehicles, crossings); `walker_obstacles`: static roadside items (poles, tree trunks) only
## pedestrians avoid; `siren`: Vector3(x, z, heading) or null.
func step(dt: float, focus: Vector2, hour: float, obstacles: PackedVector3Array, siren: Variant = null, walker_obstacles: PackedVector3Array = PackedVector3Array()) -> void:
	if traffic == null:
		return
	time += dt
	_until_levels -= dt
	if _until_levels <= 0.0:
		_until_levels = LEVELS_EVERY
		_read_levels(focus, hour)
		_apply_levels(hour)
	var t0 := Time.get_ticks_usec()
	var walking := walkers.positions()
	# Crossings count people actually crossing (moving, or still for a moment): someone standing
	# on a zebra for good must not hold the junction's traffic for good (G-533).
	area.signals.update(dt, walkers.crossing_positions())
	var for_traffic := obstacles.duplicate()
	for_traffic.append_array(walkers.circles(WALKER_RADIUS, EDGE_WALKER_RADIUS))
	traffic.update(dt, for_traffic, focus, siren)
	var t1 := Time.get_ticks_usec()
	var vehicles := vehicle_obstacles()
	var for_walkers := obstacles.duplicate()
	for_walkers.append_array(vehicles)
	for_walkers.append_array(walker_obstacles)
	# People standing about are walked round like anything else in the way, seen from afar (they were
	# only pushed off at the last moment, which slid the walker along them).
	for person in people:
		if person.pose != CrowdField.WALK and person.distance < WALK_ROUND_REACH:
			for_walkers.append(Vector3(person.pos.x, person.pos.y, 0.3))
	walkers.update(dt, for_walkers, focus)
	# Nobody stays inside a vehicle (G-1140): what the paths missed is parted after the step.
	parted = walkers.part_from(traffic)
	parted_boxes = walkers.part_from_boxes(solid_boxes)
	var t2 := Time.get_ticks_usec()
	# Of `obstacles`, those of a person's size are people on their feet (the player, fighters).
	var bodies := PackedVector3Array()
	var avoid := vehicles.duplicate()
	for o in obstacles:
		if o.z <= 0.5:
			bodies.append(Vector3(o.x, o.y, BODY_RADIUS))
		else:
			avoid.append(o)
	avoid.append_array(walker_obstacles)
	crowd.density = crowd_density
	people = crowd.people_near(focus, hour, time, avoid, bodies, walkers.positions()) if crowds_on else ([] as Array[CrowdField.Person])
	_part_people(dt, bodies)
	crowd_moved = 0
	if not solid_boxes.is_empty():
		for person in people:
			var out := AgentSystem.out_of_boxes(person.pos, solid_boxes, CROWD_BOX_CLEAR)
			if out != person.pos:
				crowd.shift(person.key, out - person.pos)
				person.pos = out
				crowd_moved += 1
	cost_usec = Vector3i(t1 - t0, t2 - t1, Time.get_ticks_usec() - t2)


## A person on their feet as a body others keep clear of, metres.
const BODY_RADIUS := 0.32
## Walkers go round people standing this near the focus.
const WALK_ROUND_REACH := 45.0


## Person `key` of the crowd is struck from world point `from` and carried `by` metres (G-1968),
## between steps.
func shove_crowd(key: int, by: Vector2, from: Vector2) -> void:
	if crowd != null:
		crowd.strike(key, by, from)


## Nobody walks through anybody (G-1969): walkers still too near a person (the player, fighters, the
## crowd) or each other after their step are eased apart. The crowd sees to itself (`CrowdField`).
func _part_people(dt: float, bodies: PackedVector3Array) -> void:
	var all := bodies.duplicate()
	for person in people:
		if person.distance < WALK_ROUND_REACH:
			all.append(Vector3(person.pos.x, person.pos.y, 0.28))
	walkers.part_people(dt, all)


## Vehicles as circles people keep clear of: one per car, three along a bus.
func vehicle_obstacles() -> PackedVector3Array:
	var out := PackedVector3Array()
	for a in traffic.agents:
		if not a.active:
			continue
		var k := traffic.kinds[a.kind]
		var f := Vector2(-sin(a.heading), -cos(a.heading))
		var r := maxf(k.half_width, 0.4) + 0.2
		var pieces := maxi(1, ceili(k.half_length / maxf(r, 0.5)))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			var p := a.pos + f * (k.half_length - r) * t
			out.append(Vector3(p.x, p.y, r))
	return out
