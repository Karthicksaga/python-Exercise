class_name AgentSystem
extends RefCounted
## Road-following agents (port of `ai/src/Agents.ts`): traffic vehicles and pedestrians share
## this logic and differ only in their settings (`AgentPresets`). Each agent steers towards a
## "carrot" a few metres ahead in its lane, slows for anything in its path (other agents, the
## player, people on the road), stops at red lights and for people on zebra crossings
## (`TrafficSignals`), and takes turns through junctions: a vehicle claims a junction before it
## enters and waits while someone whose path crosses its own is inside. Agents far from the
## player are recycled to the spawn ring round them, so a small pool fills the streets.
##
## Lanes (Godot addition, G-121): a road's lanes each way come from the map (`CityLayout.
## lane_count`); each vehicle keeps a lane of its own (by its variation), one-way streets use
## the whole carriageway, so two vehicles side by side on a wide road do not block each other.
##
## `ground_ready(Vector2) -> bool` (optional) keeps agents off ground that has not loaded: no
## spawning there, and an agent whose next stretch is not loaded is re-placed (G-123).
##
## Pure logic: no nodes, no physics.

## How far towards the kerb traffic moves for a siren, metres.
const PULL_OVER := 1.8
## Walkers with no verge to walk on keep this far inside the kerb line (clear of the half metre a
## footprint may reach into a carriageway, `Clearway.ROAD_TOLERANCE`), and a stretch's verges are
## looked at every VERGE_STEP metres (G-702).
const EDGE_WALK := 0.45
const VERGE_STEP := 8.0
## The verge is looked at this far ahead of a walker (time to step down before the wall), per
## bucket of this length, and the answers are forgotten after this many steps, metres and steps.
const EDGE_AHEAD := 2.5
const EDGE_BUCKET := 2.0
const EDGE_FORGET := 600
const SIREN_RANGE := 55.0
const YIELD_SPEED := 2.0
## Stop lines further than this are ignored, metres.
const SIGNAL_RANGE := 50.0
## Where the steering axle sits, as a share of the half length ahead of the middle.
const FRONT_AXLE := 0.65
## A vehicle in a junction that has not moved for this long no longer holds others back, s.
const JAMMED := 4.0
const FLEE_SPEED := 3.8
const STEP_BACK := 1.2
const STEP_BACK_SPEED := 1.5
## Side of a spawn cell, metres.
const CELL := 100.0
const TURN_LEFT := -1
const TURN_STRAIGHT := 0
const TURN_RIGHT := 1
## Walkers step aside for someone in their way this far ahead (plus their speed), metres.
const DODGE_AHEAD := 3.5
## Furthest a walker steps out of its line, metres, and how fast, m/s.
const DODGE_MAX := 1.3
## On a raised way a walker's line stays this far inside its edge (half a body and the railing).
const RAISED_MARGIN := 0.35
## ... also this far past a raised stretch's ends (round a junction's corner), metres.
const CORNER := 1.5
## ... where it is at least this high: lower (a ramp's foot, an embankment) a step off is harmless.
const HIGH := 0.5
const DODGE_RATE := 1.1
## Room kept between two people passing, metres.
const PASSING_ROOM := 0.3
## Vehicles stopped behind an obstacle (parked or abandoned vehicle, not traffic) this long edge out
## and pass it when nothing comes the other way within `PASS_ONCOMING` metres (owner's report,
## 27 Nov: traffic queued for good behind the vehicles parked at the start). Estimates.
const PASS_WAIT := 1.5
const PASS_MAX := 3.4
const PASS_ONCOMING := 35.0
const PASS_RATE := 1.6
## A vehicle blocked this long passes even when a stopped vehicle faces it (a jam at a junction
## where everyone waits for everyone, found by `tests/tools/ai_audit.gd`, 27 Nov); only moving
## traffic, or a vehicle within `ONCOMING_NEAR`, holds a pass back before that.
const PASS_FORCE := 6.0
const ONCOMING_NEAR := 10.0
## Obstacles smaller than this are people (walkers 0.4 m, the player 0.45 m, 0.5 m in tests):
## traffic waits for them and never drives round them. Vehicles are 0.55 m pieces and more.
const PASSABLE_MIN := 0.55
## A walker stopped by something in the way (a parked vehicle, a pole) this long walks round it,
## as far out as `BLOCKED_DODGE_MAX` metres; still stuck after `TURN_BACK` seconds, it turns back.
const BLOCKED_WAIT := 2.0
const BLOCKED_DODGE_MAX := 2.8
const TURN_BACK := 9.0
## A walker getting round something it stopped at steers for a point this far on (a sharp turn
## off its line, on its own feet; it was carried sideways on the spot before).
const ROUND_LOOK := 1.2
## Two people this far apart sideways pass without touching (their bodies' widths and a little): a
## walker does not stop for, or step away from, someone beside them. (At 0.8 m, the circles the paths
## keep, a walker stopped dead when the player came up alongside.)
const BESIDE := 0.55
## A walker already stepped out this far to one side keeps to that side of whatever it passes unless
## the other is this much shorter: the player crossing its line swung it from side to side.
const KEEP_SIDE := 0.25
const ROUND_HOLD := 1.5
const CHANGE_SIDE := 0.8
## Struck on their feet: they stumble this long, then face the attacker this long, then make off.
const STUMBLE_FOR := 0.55
const FACE_FOR := 1.1
## Speed a vehicle keeps while edging out of its lane round an obstacle (it cannot move sideways
## standing still), m/s; a pass is considered from this far behind the obstacle, while there is
## still room to steer out, and the steering aims this far ahead while edging out.
const PASS_CREEP := 0.6
const PASS_FROM := 9.0
const PASS_LOOK := 1.6
## Nose against the obstacle before the vehicle is out of its lane (it stopped behind it first):
## it backs up this far, at most this many times, and tries again with the wheels turned.
const PASS_BACK := 2.0
const PASS_BACK_TRIES := 4
## A walker standing still on a zebra this long no longer holds traffic (someone waiting at the
## kerb, or stuck); people actually crossing keep their priority.
const CROSSING_STANDING := 6.0
## Side of the squares of the segment index (every stretch of road in every square it touches).
const SEG_CELL := 50.0
## Side of the broad phase's squares, metres.
const BUCKET := 16.0
## Vehicles never stand inside each other (G-992): after every step a pair whose boxes overlap (with
## this gap, metres) is parted, the one behind moved back along its heading (at most
## `SEPARATION_BACK` m in a step) or, when they are side by side, the one drifting in moved aside
## (at most `SEPARATION_ASIDE`); a vehicle reversing into the one behind it is moved forward.
const SEPARATION_GAP := 0.15
const SEPARATION_BACK := 0.35
const SEPARATION_ASIDE := 0.25
const SEPARATION_PASSES := 3
## People and vehicles never overlap (G-1140). A walker keeps out of where a moving vehicle will be
## within WARY_TIME s (its box run on along its heading and along the way it steers, widened by
## WARY_SIDE m at each side and WARY_END at each end): standing in it, they step back out of it
## (at STEP_BACK_SPEED, never into a wall) and wait; about to walk into it (WARY_PROBE m ahead),
## they wait at the kerb. Vehicles slower than WARY_MOVING are left to the usual stepping round.
const WARY_TIME := 1.3
const WARY_SIDE := 0.45
const WARY_END := 0.3
const WARY_PROBE := 0.7
const WARY_MOVING := 0.3
## After every step a walker still inside a vehicle's box (widened by PART_SIDE m at its sides and
## PART_END at its ends) is moved out of it, at most PART_STEP m a step; where that would put them
## in a wall, the vehicle is moved back instead (at most SEPARATION_BACK), as two vehicles are parted.
const PART_SIDE := 0.3
const PART_END := 0.2
const PART_STEP := 0.25
## A walker is parted from a non-traffic vehicle's box when nearer than this to it (half a body), m.
const BOX_CLEAR := 0.15
## Walkers' "in a building" answers are remembered on a grid of this side (metres) and forgotten
## with the verges' (`EDGE_FORGET`).
const SOLID_GRID := 0.5
## Floats per vehicle in the walkers' records of the traffic (`_vehicle_records`).
const VREC := 10
## A walker whose steps keep ending in a wall for this long turns back, seconds (G-1141).
const BUMP_TURN := 1.0
## Walkers: a stretch is looked along every this many metres for a place where no line to walk is
## out of the buildings (`walks_through_solid`, G-1914).
const SHUT_STEP := 2.0
## A walker is never put on the map where the player's camera sees them (G-1142): not in the
## view's cone (VIEW_COS: cos of the half angle, wider than a phone's view so the edges are safe),
## and never nearer the focus than `spawn_min`, except when the streets are first filled (loading).
## After VIEW_TRIES failed tries a place in the cone further than VIEW_FAR is taken.
const VIEW_COS := 0.5
const VIEW_TRIES := 30
const VIEW_FAR := 60.0
## Long vehicles (half length at least LONG_HALF m: the buses, 11-12 m) keep to stretches at least
## LONG_MIN_WIDTH m wide and off service roads (G-1280): put down only there, and at a junction
## they turn only onto such a stretch while there is one. On the 3.5 m lanes (OSM's residential
## streets without a width) an 11 m bus swept the corner houses with its tail on every turn
## (`test_npc_keep_out`, George Town: 20.7 of 21.2 vehicle-seconds inside a footprint). Route buses
## (`routes`) drive their mapped routes whatever the width.
const LONG_HALF := 3.4
const LONG_MIN_WIDTH := 5.5
## Two vehicles each stopped for the other this long are a deadlock: one backs up (G-1281), at most
## DEADLOCK_TRIES times before it has driven on, seconds.
const DEADLOCK := 5.0
const DEADLOCK_TRIES := 4
## Nose to nose with no room to back, the one that yields squeezes past for this long, seconds.
const SQUEEZE_TIME := 4.0


class Agent:
	extends RefCounted
	var id: int = 0
	## Stable 0..1 number, for picking a model, colour, lane and pace.
	var variation: float = 0.0
	## Index into the system's `kinds`.
	var kind: int = 0
	## False while put away (quiet streets): not moved, not drawn, not in the way.
	var active: bool = true
	var pos: Vector2 = Vector2.ZERO
	## Height of the road surface under the agent, metres (decks and ramps, G-122).
	var y: float = 0.0
	## Radians, 0 = towards -Z, positive turning left.
	var heading: float = 0.0
	var speed: float = 0.0
	## Changes whenever the agent is moved to a new place (snap visuals instead of gliding).
	var generation: int = 0
	var pull_over: float = 0.0
	var edge: int = 0
	var next: int = 0
	var stuck: float = 0.0
	## Seconds at rest for any reason (lights, queues, obstacles); a claim held this long past
	## JAMMED no longer holds others back.
	var still: float = 0.0
	## Held at a stop line this step, or queued behind someone who is.
	var at_signal: bool = false
	var giving_way: bool = false
	## Braking for the player or an obstacle this step.
	var blocked_by_obstacle: bool = false
	## Walkers: metres stepped to the left (negative: right) of their line to pass someone.
	## Vehicles: metres edged out to pass something stopped in their lane (`PASS_WAIT`).
	var dodge: float = 0.0
	## Vehicles: seconds held up by an obstacle (a parked or abandoned vehicle), the offset taken
	## to pass it and the metres still to drive before easing back into the lane.
	var blocked_for: float = 0.0
	var pass_dodge: float = 0.0
	var pass_left: float = 0.0
	## Vehicles: metres still to reverse to get round the obstacle, reverses made this pass, and
	## whether the vehicle is still moving out to (or back from) its passing line.
	var backing: float = 0.0
	var backed: int = 0
	var edging: bool = false
	## Walkers: the side of the road they walk on (1 left of the direction of travel, -1 right;
	## 0 not chosen yet). Picked per stretch so the verge is not another road's carriageway or a
	## building (`_choose_side`); vehicles ignore it.
	var side: float = 0.0
	## Walkers: both verges of the stretch are blocked, so they walk along the road's own edge,
	## `EDGE_WALK` inside the kerb line (G-702; `_choose_side`).
	var road_edge: bool = false
	## Vehicles: the heading it steers for (towards its carrot) at the last step; round a corner it
	## leads `heading`, and the way the vehicle is about to sweep is along it (G-1140).
	var aim: float = 0.0
	## Walkers: out of the way of a vehicle this step (stepping back, or waiting to cross, G-1140).
	var wary: bool = false
	## Walkers: seconds in a row their step was turned back at a building's wall (G-1141).
	var bumped: float = 0.0
	## Vehicles: the agent it stopped for at the last step (-1: none or not an agent), and the
	## times it has backed up out of a deadlock since it last drove (G-1281).
	var blocker_id: int = -1
	var unjam_backs: int = 0
	## Vehicles: squeezing past the agent `squeeze_from` nose to nose for `squeeze_left` s more (G-1281).
	var squeeze_from: int = -1
	var squeeze_left: float = 0.0
	## Vehicles: a burned-out wreck standing on the road (held, G-1380). Traffic does not queue behind
	## it as behind traffic: the owner feeds it in as an obstacle and it is passed like a parked car.
	var wreck: bool = false
	## Walkers: metres a blow still carries them (G-1968), and the way they are turned to face whoever
	## struck them (radians; NAN: the way they go).
	var shove: Vector2 = Vector2.ZERO
	var face: float = NAN
	## Walkers getting round something: seconds they still keep the line they stepped out to.
	var round_left: float = 0.0


class Fear:
	extends RefCounted
	var at: Vector2
	var facing: bool = false
	var left: float = 0.0
	var back: float = 0.0
	## Struck (`struck`): seconds left stumbling and then facing whoever struck them.
	var stare: float = 0.0


var settings: AgentPresets.Settings
var kinds: Array[AgentPresets.Kind] = []
var agents: Array[Agent] = []
var graph: RoadGraph
var bounds: Rect2
var signals: TrafficSignals = null
var ground_ready: Callable = Callable()
## Optional, walkers: `solid(Vector2) -> bool`, inside a building; a walker's side of the road
## keeps off such verges.
var solid: Callable = Callable()
## Optional, walkers: the area's water (`PlaceMap.in_water`: the sea, ponds, tanks, reservoirs and
## the drawn rivers, canals and streams). Nobody stands or walks in it (owner's bug list, 18 Dec
## 2026: "people also just stand in water"): a verge there is shut, a stretch that only crosses
## water is not walked, and a step into it is taken back. Raised ways (bridges) pass over it.
var water: PlaceMap = null
## Walkers with no free verge walk along the road's edge (G-702). Off only in tools that measure
## the walkers as they were (they then keep to the verge of habit, through what stands on it).
static var edge_walk: bool = true
## Vehicles are parted after every step (G-992). Off only in tests and tools that measure the
## overlaps as they were.
static var separation: bool = true
## Long vehicles keep to stretches they fit (G-1280, `fits`). Off only in tools that measure the
## traffic as it was.
static var fit_rule: bool = true
## A parked or police car beyond a junction does not hold traffic at the junction, and two vehicles
## standing in each other's way are unjammed (G-1281). Off only in tools that measure the traffic as
## it was.
static var gate_passes_parked: bool = true
static var unjam: bool = true
static var junction_look: bool = true
## `_verge_shut`'s answers and the steps since they were last forgotten.
var _verge_memo: Dictionary[int, bool] = {}
var _verge_memo_age: int = 0
## Optional: called (with the method's name) by every method that changes agents from outside the
## step (hold, let_go, move_agent, place_at, slow, scare). The owner that steps this system on
## another thread checks there that no step is running (`CityLife`, G-364): a change made while
## the step iterates the same agents and dictionaries crashes that thread.
var on_change: Callable = Callable()
var rng: AiRandom
var _weights: PackedFloat32Array = PackedFloat32Array()
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
## Every edge in every SEG_CELL square its stretch touches (for `_choose_side`).
var _seg_cells: Dictionary[Vector2i, PackedInt32Array] = {}
## The obstacles of the last step (spawning keeps clear of them).
var _obstacles_now: PackedVector3Array = PackedVector3Array()
## The vehicle-sized obstacles of this step's separation (`separate`).
var _sep_obstacles: PackedVector3Array = PackedVector3Array()
var _pool_key: Vector2i = Vector2i(-999999, -999999)
var _pool_edges: PackedInt32Array = PackedInt32Array()
var _pool_cumulative: PackedFloat64Array = PackedFloat64Array()
var _radius: PackedFloat32Array = PackedFloat32Array()
## node -> Array of claims [agent, dir: Vector2, turn]
var _claims: Dictionary[int, Array] = {}
var _holding: Array[PackedInt32Array] = []
var _wanted: int = 0
var _retire_now := false
var _held: Dictionary[int, bool] = {}
var _slowed: Dictionary[int, Vector2] = {}
var _fears: Dictionary[int, Fear] = {}
## The longest half length of any kind (the broad phase of the path check).
var _longest: float = 0.0
## Fixed routes for some agents (bus routes, G-214); null: everyone turns at random as before.
var routes: AgentRoutes = null
## Lanes and pavements closed by road works (G-637); set between steps only. Null: none.
var closures: RoadClosures = null
## Who of the pool is out follows the hour's mix (G-1060): per kind (index into `kinds`), its share
## of the agents out (`TrafficHours.kind_weights`). Empty: the first `count` ids are out, as before.
var _kind_weights: PackedFloat32Array = PackedFloat32Array()
## Per agent id: 1 when the mix wants it out (made again when the count or the weights change).
var _out: PackedByteArray = PackedByteArray()
var _out_dirty: bool = true
## Junction turns lean to the heavier stretches (the spawn weights raised to this power, G-1060):
## the main roads keep their traffic. 0 turns at random as before.
var turn_bias: float = 0.0
## Cruising speed at this hour against the usual, on every road and on the main roads on top of
## that (`TrafficHours.SPEED`, `MAIN_SPEED`, G-1060). Vehicles only.
var hour_speed: float = 1.0
var main_speed: float = 1.0
## Walkers: the traffic they keep out of the way of (G-1140; `WARY_*`, `part_from`). Null: none.
var traffic: AgentSystem = null
## Walkers: the player's camera on the ground (`view_from`) and the way it looks (`view_dir`, unit;
## zero: no camera, every place in the ring will do), set between steps (G-1142).
var view_from: Vector2 = Vector2.ZERO
var view_dir: Vector2 = Vector2.ZERO
## Walkers: who was parted from what at the last `part_from` (walker id, vehicle id, ...), for the audit.
var parted_pairs: PackedInt32Array = PackedInt32Array()
## Walkers: this step's records of `traffic` by square, still good for `part_from` right after.
var _vcells: Dictionary[Vector2i, PackedInt32Array] = {}
var _vcells_fresh: bool = false
## Walkers: the traffic's records this step (`_vehicle_records`, VREC floats per vehicle).
var _vrec: PackedFloat32Array = PackedFloat32Array()
## Walkers: `solid` per SOLID_GRID square (G-1141), forgotten with the verges.
var _solid_memo: Dictionary[Vector2i, bool] = {}
## Walkers: stretch -> `walks_through_solid`, forgotten with the verges and with a new graph.
var _shut_memo: Dictionary[int, bool] = {}
## Placing while the streets are first filled (`populate`): the view and the ring's inner edge
## do not apply (nobody sees the streets yet).
var _filling: bool = false


func _init(g: RoadGraph, world_bounds: Rect2, s: AgentPresets.Settings, seed_value: int = 1) -> void:
	settings = s
	bounds = world_bounds
	rng = AiRandom.new(seed_value)
	kinds = s.kinds
	for k in kinds:
		_longest = maxf(_longest, k.half_length)
	graph = g
	_wanted = 0 if g.edge_count() == 0 else s.count
	if g.edge_count() == 0:
		return
	_index(g)
	# The last ids may be given looks of their own (`Settings.tail`: the night's extra taxis and
	# goods carriers, G-1144); the others are spread by share as always.
	var tail_from := s.count - s.tail.size()
	for id in s.count:
		var a := Agent.new()
		a.id = id
		a.variation = rng.next()
		a.kind = _kind_named(s.tail[id - tail_from], id) if id >= tail_from else _kind_for(id)
		agents.append(a)
		_holding.append(PackedInt32Array())


## The kind whose look is `look`, else the spread's kind for `id`.
func _kind_named(look: StringName, id: int) -> int:
	for i in kinds.size():
		if kinds[i].name == look:
			return i
	return _kind_for(id)


## Kind for an agent id: a low-discrepancy spread, so every stretch of ids is mixed.
func _kind_for(id: int) -> int:
	var total := 0.0
	for k in kinds:
		total += k.share
	var v := fposmod(id * 0.6180339887, 1.0) * total
	var sum := 0.0
	for i in kinds.size():
		sum += kinds[i].share
		if v < sum:
			return i
	return kinds.size() - 1


func _index(g: RoadGraph) -> void:
	graph = g
	_radius = TrafficSignals.junction_radii(g) if settings.takes_turns else PackedFloat32Array()
	if not settings.takes_turns:
		_radius.resize(g.node_count())
	_cells.clear()
	_pool_key = Vector2i(-999999, -999999)
	_seg_cells.clear()
	# Remembered per stretch number, which a new graph gives to other stretches.
	_shut_memo.clear()
	_verge_memo.clear()
	for e in g.edge_count():
		var m := g.middle(e)
		var key := Vector2i(floori(m.x / CELL), floori(m.y / CELL))
		if not _cells.has(key):
			_cells[key] = PackedInt32Array()
		_cells[key].append(e)
		if not settings.vehicles:
			var a := g.node_pos[g.edge_from[e]]
			var b := g.node_pos[g.edge_to[e]]
			var lo := a.min(b)
			var hi := a.max(b)
			for cx in range(floori(lo.x / SEG_CELL), floori(hi.x / SEG_CELL) + 1):
				for cz in range(floori(lo.y / SEG_CELL), floori(hi.y / SEG_CELL) + 1):
					var sk := Vector2i(cx, cz)
					if not _seg_cells.has(sk):
						_seg_cells[sk] = PackedInt32Array()
					_seg_cells[sk].append(e)


## Move to a new road graph (the roads round a new area) without disturbing anyone: every agent
## keeps the stretch it is on, found in the new graph by its end points; agents whose road is not
## there are re-placed round `focus`. Junction claims start afresh; spawn weights are set again.
func rebase(g: RoadGraph, focus: Vector2) -> void:
	if g.edge_count() == 0 or agents.is_empty():
		return
	var old := graph
	var moved: Array[Vector2i] = []
	for a in agents:
		moved.append(Vector2i(_find_edge(g, old, a.edge), _find_edge(g, old, a.next)))
	_claims.clear()
	for i in _holding.size():
		_holding[i] = PackedInt32Array()
	_weights = PackedFloat32Array()
	_index(g)
	for i in agents.size():
		var a := agents[i]
		if moved[i].x < 0:
			if a.active:
				_place(a, focus, false)
			else:
				a.edge = 0
				a.next = 0
			continue
		a.edge = moved[i].x
		a.next = moved[i].y if moved[i].y >= 0 else _next_of(a)


static func _find_edge(g: RoadGraph, old: RoadGraph, e: int) -> int:
	if e < 0 or e >= old.edge_count():
		return -1
	return g.edge_between(g.node_at(old.node_pos[old.edge_from[e]]), g.node_at(old.node_pos[old.edge_to[e]]))


func use_signals(s: TrafficSignals) -> void:
	signals = s


func set_spawn_weights(w: PackedFloat32Array) -> void:
	_weights = w if w.size() == graph.edge_count() else PackedFloat32Array()
	_pool_key = Vector2i(-999999, -999999)


## How many agents should be out. Extra ones are put away once out of sight (or at once).
func set_active_count(count: int, immediately: bool = false) -> void:
	var n := clampi(count, 0, agents.size())
	if n != _wanted:
		_out_dirty = true
	_wanted = n
	if immediately:
		_retire_now = true


func active_count() -> int:
	var n := 0
	for a in agents:
		if a.active:
			n += 1
	return n


func wanted_count() -> int:
	return _wanted


## Who is out follows a mix (G-1060): `w[k]` is kind k's share of the agents out (any scale; empty
## or the wrong size: the first ids are out, as before). The count stays `set_active_count`'s.
func set_kind_weights(w: PackedFloat32Array) -> void:
	var next := w if w.size() == kinds.size() else PackedFloat32Array()
	if next != _kind_weights:
		_kind_weights = next
		_out_dirty = true


## Which agents the mix wants out: each kind's share of `_wanted` by largest remainder, a kind
## that has fewer agents than its share sends them all and the rest share what is left; within a
## kind those already out come first (no one is swapped for no reason), then by id.
func _choose_out() -> void:
	_out_dirty = false
	_out.resize(agents.size())
	_out.fill(0)
	var n := kinds.size()
	var members: Array[PackedInt32Array] = []
	members.resize(n)
	for k in n:
		members[k] = PackedInt32Array()
	for pass_i in 2:
		for a in agents:
			if a.active == (pass_i == 0):
				members[a.kind].append(a.id)
	var quota := PackedInt32Array()
	quota.resize(n)
	var open := PackedByteArray()
	open.resize(n)
	for k in n:
		open[k] = 1 if members[k].size() > 0 and _kind_weights[k] > 0.0 else 0
	var left := _wanted
	while left > 0:
		var total := 0.0
		for k in n:
			if open[k] == 1:
				total += _kind_weights[k]
		if total <= 0.0:
			break
		var capped := -1
		for k in n:
			if open[k] == 1 and left * _kind_weights[k] / total >= members[k].size() - quota[k]:
				capped = k
				break
		if capped >= 0:
			left -= members[capped].size() - quota[capped]
			quota[capped] = members[capped].size()
			open[capped] = 0
			continue
		var rest: Array[Vector2] = []
		var given := 0
		for k in n:
			if open[k] == 1:
				var ideal := left * _kind_weights[k] / total
				var whole := floori(ideal)
				quota[k] += whole
				given += whole
				rest.append(Vector2(ideal - whole, k))
		left -= given
		rest.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x or (a.x == b.x and a.y < b.y))
		for r in rest:
			if left <= 0:
				break
			quota[int(r.y)] += 1
			left -= 1
		break
	for k in n:
		for i in quota[k]:
			_out[members[k][i]] = 1
	# Every kind the mix wants has sent all it has: the rest of the count from the others.
	for a in agents:
		if left <= 0:
			break
		if _out[a.id] == 0:
			_out[a.id] = 1
			left -= 1


## Put every agent on the map round a point. Call once before the first update. `obstacles`:
## what already stands on the streets (the player, parked vehicles), kept clear of.
func populate(focus: Vector2, obstacles: PackedVector3Array = PackedVector3Array()) -> void:
	_obstacles_now = obstacles
	_filling = true
	for a in agents:
		if a.active:
			_place(a, focus, true)
	_filling = false


## Metres to the left of the centre line for an agent on an edge: its own lane.
## `along`: metres down the edge the offset is wanted at (default: where the agent is); lanes and
## pavements closed by road works (`closures`, G-637) move it out of the closed band.
## The agent's line on stretch `e` at `s` metres down it, metres to the left of the centre line: a
## vehicle's lane, a walker's verge, or (G-702) the road's own edge for a walker where the verge
## here or just ahead is built over or is another road's carriageway: people then step down and
## walk along the kerb, inside it, where no building stands (`Clearway` keeps footprints out of
## the carriageway), and step back up where the verge is free again. Never through the walls.
func _lane_of(a: Agent, e: int, s: float) -> float:
	var verge := settings.lane(graph, e, a.variation, a.side)
	if settings.vehicles or not edge_walk or graph.road(e).is_raised():
		return verge
	var side := signf(verge)
	# Shut here, just ahead (time to step down before the wall) or just behind (G-1141: the walker
	# steers for a point `look_ahead` on, and stepping back up as soon as that point was free took
	# them diagonally through the last metre of the wall they had walked past).
	var shut := _verge_shut(e, s, verge) or _verge_shut(e, s + EDGE_AHEAD, verge) or _verge_shut(e, s - EDGE_AHEAD, verge)
	if e == a.edge:
		a.road_edge = shut
	return maxf(0.5, graph.edge_width[e] / 2.0 - EDGE_WALK) * side if shut else verge


## Whether the verge of stretch `e` (`verge` metres left of the centre line) is shut at `s` metres
## down it: remembered per EDGE_BUCKET metres of each side of each stretch (asked several times a
## step by every walker there) and forgotten every EDGE_FORGET steps (buildings come and go as
## chunks load).
func _verge_shut(e: int, s: float, verge: float) -> bool:
	var bucket := clampi(floori(s / EDGE_BUCKET), 0, 4095)
	var key := ((e << 12) | bucket) * 2 + (1 if verge > 0.0 else 0)
	if _verge_memo.has(key):
		return _verge_memo[key]
	# Three places of the bucket: a house's corner may stand between two of its middles.
	var shut := false
	for t: float in [0.0, 0.5, 1.0]:
		if _verge_blocked(graph.point_on(e, clampf((bucket + t) * EDGE_BUCKET, 0.0, graph.edge_length[e]), verge), e):
			shut = true
			break
	_verge_memo[key] = shut
	return shut


func lane_offset(a: Agent, e: int, along: float = NAN) -> float:
	var off := _lane_offset(a, e, along)
	# Up on a deck or a footbridge a walker keeps to its walking surface whatever it steps aside
	# for: on Egmore's 2 m footbridge people passing each other stepped 1.1 m out, past the
	# railing into the air (G-882, the walk test, 30 Nov 2026).
	if not settings.vehicles and _up_high(e, along if not is_nan(along) else (a.pos - graph.node_pos[graph.edge_from[e]]).dot(graph.edge_dir[e])):
		var room := maxf(0.0, graph.edge_width[e] / 2.0 - RAISED_MARGIN)
		off = clampf(off, -room, room)
	return off


## A walker on a raised way (a deck, a footbridge, its steps) stays on its walking surface: its
## sideways place from the way's line is held within the room `lane_offset` allows (a step aside
## when stuck moved it there directly, G-882).
func _keep_on_deck(a: Agent) -> void:
	var e := a.edge
	var from := graph.node_pos[graph.edge_from[e]]
	var d := graph.edge_dir[e]
	var left := Vector2(d.y, -d.x)
	var along := (a.pos - from).dot(d)
	if not _up_high(e, along):
		return
	# Along the stretch and just past its ends (turning a corner onto it or off it).
	if along < -CORNER or along > graph.edge_length[e] + CORNER:
		return
	var lateral := (a.pos - from).dot(left)
	var room := maxf(0.0, graph.edge_width[e] / 2.0 - RAISED_MARGIN)
	if absf(lateral) > room:
		a.pos -= left * (lateral - clampf(lateral, -room, room))
	# Not past the end of a raised dead end (turning back there, the step went over its edge).
	if along < 0.0 and graph.node_out[graph.edge_from[e]].size() <= 1:
		a.pos -= d * along
	elif along > graph.edge_length[e] and graph.node_out[graph.edge_to[e]].size() <= 1:
		a.pos -= d * (along - graph.edge_length[e])


## True where stretch `e` is high enough off the ground (at `along`, clamped to it) to fall from.
func _up_high(e: int, along: float) -> bool:
	if not graph.road(e).is_raised():
		return false
	return graph.height_on(e, clampf(along, 0.0, graph.edge_length[e])) >= HIGH


func _lane_offset(a: Agent, e: int, along: float = NAN) -> float:
	var from := graph.node_pos[graph.edge_from[e]]
	var s := (a.pos - from).dot(graph.edge_dir[e]) if is_nan(along) else along
	if closures == null or closures.is_empty():
		var line := _lane_of(a, e, s)
		# A walker does not step aside into a wall (G-702): the step is left out where it would
		# end inside a building.
		if not settings.vehicles and edge_walk and absf(a.dodge) > 0.05 and solid.is_valid() and solid.call(graph.point_on(e, s, line + a.dodge)) == true:
			return line
		return _pulled(a, e, line) + a.dodge
	var at := graph.point_on(e, s)
	if not settings.vehicles:
		# Works on the footpath lead walkers round them from their verge (`walker_lane`); the
		# road's-edge line (G-702) may itself lie inside the works' fence, so of the two lines the
		# one further into the road is walked: clear of the works and of the buildings both.
		var by_works := closures.walker_lane(graph.road(e).id, at, graph.edge_dir[e], settings.lane(graph, e, a.variation, a.side), a.dodge)
		var by_walls := _lane_of(a, e, s) + a.dodge
		return by_works if absf(by_works) < absf(by_walls) else by_walls
	var lane := _pulled(a, e, _lane_of(a, e, s)) + a.dodge
	return closures.vehicle_lane(graph.road(e).id, at, graph.edge_dir[e], lane, kinds[a.kind].half_width)


## A lane line moved towards the kerb by the agent's `pull_over` (a siren, a bus at its stop): a
## vehicle's kerb side stays on the carriageway (G-1140: a bus pulled in 1.8 m stood over the
## footpath, on the people waiting at the shelter). Walkers move out by the whole of it, as before.
func _pulled(a: Agent, e: int, line: float) -> float:
	if a.pull_over <= 0.0:
		return line
	if not settings.vehicles:
		return line + a.pull_over * PULL_OVER
	var room := maxf(line, graph.edge_width[e] / 2.0 - kinds[a.kind].half_width - 0.2)
	return minf(line + a.pull_over * PULL_OVER, room)


## Walkers: pick the side of stretch `e` to walk on. Their own side by habit (`variation`, or the
## side they are on), unless that verge lies on another road's carriageway (the two ways of a
## dual carriageway run close together, G-531) or inside a building; then the other side.
func _choose_side(a: Agent, e: int) -> void:
	if settings.vehicles:
		return
	var habit := a.side if a.side != 0.0 else (1.0 if a.variation < 0.5 else -1.0)
	var out := settings.lane(graph, e, a.variation, 1.0)
	# Looked at every VERGE_STEP metres (five places at least): a single house on the verge of a
	# long stretch fell between five fixed places (G-702).
	var n := clampi(ceili(graph.edge_length[e] / VERGE_STEP), 5, 24) if edge_walk else 5
	a.road_edge = false
	var fewest := n + 1
	var least := habit
	for s: float in [habit, -habit]:
		var shut := 0
		for k in n:
			if _verge_blocked(graph.point_on(e, graph.edge_length[e] * (k + 0.5) / n, out * s), e):
				shut += 1
				if not edge_walk:
					break
		if shut == 0:
			a.side = s
			return
		if shut < fewest:
			fewest = shut
			least = s
	# Neither verge is free all the way: the side with more of it free (the side of habit as it
	# was, when measuring without the rule); where it is shut the walker keeps to the road's edge
	# (`_lane_of`).
	a.side = least if edge_walk else habit


## A point of a verge that is on the carriageway of another road, or in a building.
func _verge_blocked(p: Vector2, own: int) -> bool:
	var own_road := graph.edge_road[own]
	var key := Vector2i(floori(p.x / SEG_CELL), floori(p.y / SEG_CELL))
	for e: int in _seg_cells.get(key, PackedInt32Array()):
		if graph.edge_road[e] == own_road or graph.kind(e) == &"footway":
			continue
		var reach := graph.edge_width[e] / 2.0 + 0.3
		var from := graph.node_pos[graph.edge_from[e]]
		var along := clampf((p - from).dot(graph.edge_dir[e]), 0.0, graph.edge_length[e])
		if (from + graph.edge_dir[e] * along).distance_squared_to(p) < reach * reach:
			return true
	if closures != null and closures.blocks(p):
		return true
	if _wet(p) and not graph.road(own).is_raised():
		return true
	return solid.is_valid() and solid.call(p) == true


func _pool_at(focus: Vector2) -> void:
	var c := Vector2i(floori(focus.x / CELL), floori(focus.y / CELL))
	if c == _pool_key:
		return
	_pool_key = c
	var reach := ceili(settings.spawn_max / CELL) + 1
	_pool_edges = PackedInt32Array()
	for i in range(-reach, reach + 1):
		for k in range(-reach, reach + 1):
			_pool_edges.append_array(_cells.get(c + Vector2i(i, k), PackedInt32Array()))
	_pool_cumulative = PackedFloat64Array()
	_pool_cumulative.resize(_pool_edges.size())
	var sum := 0.0
	for i in _pool_edges.size():
		sum += maxf(0.0, _weights[_pool_edges[i]]) if not _weights.is_empty() else 1.0
		_pool_cumulative[i] = sum


func _pick_edge(focus: Vector2) -> int:
	_pool_at(focus)
	var total := _pool_cumulative[_pool_cumulative.size() - 1] if not _pool_cumulative.is_empty() else 0.0
	if total <= 0.0:
		return floori(rng.next() * graph.edge_count())
	var r := rng.next() * total
	var lo := 0
	var hi := _pool_cumulative.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _pool_cumulative[mid] > r:
			hi = mid
		else:
			lo = mid + 1
	return _pool_edges[lo]


## The hour's share of the cruising speed on stretch `e` (vehicles; 1 for walkers, G-1060).
func _hour_pace(e: int) -> float:
	if not settings.vehicles:
		return 1.0
	return hour_speed * (main_speed if TrafficHours.MAIN_CLASSES.has(graph.kind(e)) else 1.0)


func _ready_at(p: Vector2) -> bool:
	return not ground_ready.is_valid() or ground_ready.call(p) == true


## Move an agent to a random stretch of road in the spawn ring round the focus. Returns false
## (and puts the agent away) when no stretch on loaded ground was found.
func _place(a: Agent, focus: Vector2, any_distance: bool) -> bool:
	_release_all(a)
	if routes != null:
		if routes.place(self, a, focus):
			return true
		routes.placed_freely(a)
	var chosen := -1
	var chosen_t := 0.5
	for attempt in 40:
		var e := _pick_edge(focus)
		var length := graph.edge_length[e]
		if length < 6.0:
			continue
		var t := 0.3 + rng.next() * 0.4
		var m := graph.point_on(e, length * t)
		if not bounds.grow(-15.0).has_point(m):
			continue
		var distance := m.distance_to(focus)
		# Walkers come nearer than the ring's inner edge only while the streets are first filled
		# (G-1142); vehicles also when put out at once (a new cap).
		var near_ok := any_distance and (_filling or settings.vehicles)
		var minimum := settings.spawn_min * 0.4 if near_ok else settings.spawn_min
		if distance < minimum or distance > settings.spawn_max:
			continue
		# Walkers in the camera's sight: given up before the verges are looked at (they cost), on the
		# road's middle; the place itself is looked at again below (G-1142).
		if not settings.vehicles and not _filling and attempt < VIEW_TRIES and in_view(m):
			continue
		var s := length * t
		if s < _radius[graph.edge_from[e]] + 2.0 or length - s < _radius[graph.edge_to[e]] + 2.0:
			continue
		if not fits(a.kind, e):
			continue
		var crowded := false
		for other in agents:
			if other != a and other.active and other.pos.distance_to(m) < 12.0:
				crowded = true
				break
		if crowded or not _ready_at(m) or not _ready_at(graph.node_pos[graph.edge_to[e]]) or not _ready_at(graph.node_pos[graph.edge_from[e]]):
			continue
		if not settings.vehicles:
			# Walkers: a verge to stand on (not another road's carriageway, not a building), and
			# not where the verge is shut and they would walk the road's edge, inside the
			# carriageway (G-1140: nobody appears in a lane).
			a.side = 0.0
			_choose_side(a, e)
			var verge := settings.lane(graph, e, a.variation, a.side)
			if edge_walk and not graph.road(e).is_raised() and (_verge_shut(e, s, verge) or _verge_shut(e, s + EDGE_AHEAD, verge)):
				continue
			if _verge_blocked(graph.point_on(e, s, lane_offset(a, e, s)), e):
				continue
			# Nor on a stretch that leads through a building or a landmark's hall (G-1914).
			if walks_through_solid(e):
				continue
		# Never on top of the player, a parked vehicle or whatever else stood there last step
		# (where the agent will stand: in its lane or on its verge).
		var k := kinds[a.kind]
		var at := graph.point_on(e, s, _lane_of(a, e, s))
		# Walkers out of the camera's sight (G-1142); far ones in sight only when nothing else will do.
		if not settings.vehicles and not _filling and in_view(at) and (attempt < VIEW_TRIES or at.distance_to(view_from) < VIEW_FAR):
			continue
		for o in _obstacles_now:
			if Vector2(o.x, o.y).distance_to(at) < k.half_length + o.z + 1.0:
				crowded = true
				break
		if crowded:
			continue
		chosen = e
		chosen_t = t
		break
	if chosen < 0:
		# Nowhere on loaded ground: wait out of the way until the next try.
		a.active = false
		a.speed = 0.0
		a.generation += 1
		return false
	put_on(a, chosen, graph.edge_length[chosen] * chosen_t)
	# Walkers choose their way on as at any junction (G-1914: not into a building).
	a.next = graph.next_edge(chosen, rng) if settings.vehicles else _next_of(a)
	return true


## Put an agent on stretch `e`, `along` metres down it, in its lane, standing (the caller sets
## `a.next`). For `AgentRoutes.place` and the usual placing.
func put_on(a: Agent, e: int, along: float) -> void:
	a.active = true
	a.pull_over = 0.0
	a.dodge = 0.0
	a.blocked_for = 0.0
	a.pass_dodge = 0.0
	a.pass_left = 0.0
	a.backing = 0.0
	a.backed = 0
	a.edging = false
	a.blocker_id = -1
	a.unjam_backs = 0
	a.squeeze_left = 0.0
	a.shove = Vector2.ZERO
	a.face = NAN
	a.round_left = 0.0
	a.edge = e
	a.next = e
	a.side = 0.0
	_choose_side(a, e)
	a.pos = graph.point_on(e, along, lane_offset(a, e, along))
	a.heading = graph.heading(e)
	a.y = graph.height_on(e, along)
	a.speed = 0.0
	a.stuck = 0.0
	a.generation += 1
	_slowed.erase(a.id)
	_fears.erase(a.id)


## Move an agent to a new place round `focus` now (as when it is recycled). For `AgentRoutes`.
func replace(a: Agent, focus: Vector2) -> bool:
	return _place(a, focus, false)


## True when the agent's kind is a bus (`Kind.group`).
func is_bus(a: Agent) -> bool:
	return kinds[a.kind].group == &"bus"


func _next_of(a: Agent) -> int:
	if routes != null:
		var e := routes.next_edge(self, a)
		if e != -2:
			return e
	if settings.vehicles:
		if fit_rule and kinds[a.kind].half_length >= LONG_HALF:
			return _fitting_next(a)
		if turn_bias > 0.0 and not _weights.is_empty():
			return _weighted_next(a.edge)
		return graph.next_edge(a.edge, rng)
	# Walkers: any way onwards whose verge is free (not a carriageway, not through a building),
	# at random; else as the road graph would.
	var at := graph.edge_to[a.edge]
	var back := graph.edge_from[a.edge]
	var options := PackedInt32Array()
	for e in graph.node_out[at]:
		if graph.edge_to[e] != back:
			options.append(e)
	if options.is_empty():
		return graph.next_edge(a.edge, rng)
	var start := mini(options.size() - 1, floori(rng.next() * options.size()))
	for i in options.size():
		var e := options[(start + i) % options.size()]
		if _has_free_verge(e) and not walks_through_solid(e):
			return e
	# No verge free all along: any way on with a line out of the walls (the road's edge); none (every
	# way on goes through a building or a landmark's hall, G-1914): back the way they came.
	for i in options.size():
		var e := options[(start + i) % options.size()]
		if not walks_through_solid(e):
			return e
	for e in graph.node_out[at]:
		if graph.edge_to[e] == back and not walks_through_solid(e):
			return e
	return options[start]


## Whether a vehicle of kind `kind` fits stretch `e` (G-1280): everything fits except a long vehicle
## (LONG_HALF) on a stretch narrower than LONG_MIN_WIDTH or on a service road. Walkers fit anywhere.
func fits(kind: int, e: int) -> bool:
	if not settings.vehicles or not fit_rule or kinds[kind].half_length < LONG_HALF:
		return true
	return graph.edge_width[e] >= LONG_MIN_WIDTH and graph.kind(e) != &"service"


## A long vehicle's way on at a junction (G-1280): among the ways on it fits (`fits`), as the usual
## choice would pick (weighted by `turn_bias`, or at random); none fits: the widest way on (it is
## already where it does not fit, or the map leaves no other way); a U-turn only at a dead end.
func _fitting_next(a: Agent) -> int:
	var at := graph.edge_to[a.edge]
	var back := graph.edge_from[a.edge]
	var options := PackedInt32Array()
	var widest := -1
	for e in graph.node_out[at]:
		if graph.edge_to[e] == back:
			continue
		if fits(a.kind, e):
			options.append(e)
		elif widest < 0 or graph.edge_width[e] > graph.edge_width[widest]:
			widest = e
	if options.is_empty():
		return widest if widest >= 0 else graph.next_edge(a.edge, rng)
	return _weighted_next(a.edge, options)


## The stretch after `edge` at a junction, chosen with odds by the spawn weights raised to
## `turn_bias` (G-1060); a U-turn only at a dead end, as `RoadGraph.next_edge`. `among`: the ways
## on to choose from (empty: every way on but back).
func _weighted_next(edge: int, among: PackedInt32Array = PackedInt32Array()) -> int:
	var at := graph.edge_to[edge]
	var back := graph.edge_from[edge]
	var options := among
	if options.is_empty():
		for e in graph.node_out[at]:
			if graph.edge_to[e] != back:
				options.append(e)
	if options.is_empty():
		return graph.next_edge(edge, rng)
	if turn_bias <= 0.0 or _weights.is_empty():
		return options[mini(options.size() - 1, floori(rng.next() * options.size()))]
	var odds := PackedFloat32Array()
	odds.resize(options.size())
	var total := 0.0
	for i in options.size():
		odds[i] = pow(maxf(0.05, _weights[options[i]]), turn_bias)
		total += odds[i]
	var r := rng.next() * total
	for i in options.size():
		r -= odds[i]
		if r < 0.0:
			return options[i]
	return options[options.size() - 1]


## Walkers: somewhere along stretch `e` (looked at every SHUT_STEP metres, its ends too) both verges
## and both road's-edge lines (`_lane_of`'s fallback) are inside a building or a landmark's solid
## part (`solid`): whoever walks it goes through a wall (G-1914: paths across the temple's halls,
## lanes ending inside a house). Asked when a walker is placed or chooses its way on, never per
## step; remembered per stretch.
func walks_through_solid(e: int) -> bool:
	if settings.vehicles or not edge_walk or (not solid.is_valid() and water == null) or e < 0 or e >= graph.edge_count():
		return false
	var hit: Variant = _shut_memo.get(e)
	if hit == null and graph.road(e).is_raised():
		# A deck passes over whatever stands below it.
		_shut_memo[e] = false
		return false
	if hit != null:
		return hit == true
	var out := settings.lane(graph, e, 0.0, 1.0)
	var inner := maxf(0.5, graph.edge_width[e] / 2.0 - EDGE_WALK)
	var length := graph.edge_length[e]
	var n := maxi(1, ceili(length / SHUT_STEP))
	var shut := false
	for k in n + 1:
		var s := length * float(k) / n
		var free := false
		for off: float in [out, -out, inner, -inner]:
			var q := graph.point_on(e, s, off)
			if not _solid_at(q) and not _wet(q):
				free = true
				break
		if not free:
			shut = true
			break
	_shut_memo[e] = shut
	return shut


## Either verge of a stretch is free along its length (`_verge_blocked` at three points).
func _has_free_verge(e: int) -> bool:
	var out := settings.lane(graph, e, 0.0, 1.0)
	for s: float in [1.0, -1.0]:
		var free := true
		for t: float in [0.1, 0.3, 0.5, 0.7, 0.9]:
			if _verge_blocked(graph.point_on(e, graph.edge_length[e] * t, out * s), e):
				free = false
				break
		if free:
			return true
	return false


## Hold an agent still where it is (someone knocked down, a vehicle being taken): not steered,
## moved, recycled or put away until let go. It stays in everyone's way.
func _changing(what: StringName) -> void:
	if on_change.is_valid():
		on_change.call(what)


func hold(a: Agent) -> void:
	_changing(&"hold")
	_held[a.id] = true
	_release_all(a)
	a.speed = 0.0
	a.stuck = 0.0
	a.face = NAN
	_fears.erase(a.id)


func is_held(a: Agent) -> bool:
	return _held.has(a.id)


## Let a held agent go: it carries on from where it is, or with `respawn` is moved to a new
## place out of sight round `near`.
func let_go(a: Agent, respawn: bool = false, near: Vector2 = Vector2.ZERO) -> void:
	_changing(&"let_go")
	_held.erase(a.id)
	a.wreck = false
	if respawn and a.active and graph.edge_count() > 0:
		_place(a, near, false)


## Put an agent at a point at once (its road stays the same).
func move_agent(a: Agent, p: Vector2, heading: float) -> void:
	_changing(&"move_agent")
	a.pos = p
	a.heading = heading
	a.generation += 1


## Put an agent at a point on the nearest stretch of road (within ~100 m), going the way of
## that stretch closest to `heading` (a driver pulled out of a taken car). Lets go of a held agent.
func place_at(a: Agent, p: Vector2, heading: float) -> void:
	_changing(&"place_at")
	if graph.edge_count() == 0:
		return
	var f := Vector2(-sin(heading), -cos(heading))
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var best := -1
	var best_score := INF
	for i in range(-1, 2):
		for j in range(-1, 2):
			for e: int in _cells.get(c + Vector2i(i, j), PackedInt32Array()):
				var from := graph.node_pos[graph.edge_from[e]]
				var d := graph.edge_dir[e]
				var s := clampf((p - from).dot(d), 0.0, graph.edge_length[e])
				var score := (from + d * s).distance_to(p) - d.dot(f)
				if score < best_score:
					best_score = score
					best = e
	_held.erase(a.id)
	_release_all(a)
	if best >= 0:
		a.edge = best
		a.next = graph.next_edge(best, rng) if settings.vehicles else _next_of(a)
		_choose_side(a, best)
	a.active = true
	a.pos = p
	a.heading = heading
	a.stuck = 0.0
	a.generation += 1


## Keep an agent below `speed` m/s for `seconds` (limping).
func slow(a: Agent, speed: float, seconds: float) -> void:
	_changing(&"slow")
	_slowed[a.id] = Vector2(speed, seconds)


func speed_limit(a: Agent) -> float:
	return _slowed[a.id].x if _slowed.has(a.id) else INF


## Something frightening at `at`: agents within `radius` react for `seconds`. Those walking
## towards it stop and step back; the others run off along their way.
func scare(at: Vector2, radius: float, seconds: float) -> void:
	_changing(&"scare")
	for a in agents:
		if not a.active or _held.has(a.id):
			continue
		var r := at - a.pos
		if r.length() > radius:
			continue
		if _fears.has(a.id) and _fears[a.id].stare > 0.0:
			# Just struck: they have the attacker to look at first.
			continue
		var fear := Fear.new()
		fear.at = at
		fear.facing = r.dot(Vector2(-sin(a.heading), -cos(a.heading))) > 0.0
		fear.left = seconds
		fear.back = STEP_BACK if fear.facing else 0.0
		_fears[a.id] = fear


## A blow carries walker `a` by `by` metres, eased over the next steps, never into a wall (G-1968).
func shove(a: Agent, by: Vector2) -> void:
	_changing(&"shove")
	a.shove = by


## Walker `a` is struck from world point `from` by a blow that carries them `by` metres: they stumble,
## turn to face whoever it was, then make off away from them for `seconds`.
func struck(a: Agent, from: Vector2, by: Vector2, seconds: float) -> void:
	shove(a, by)
	var fear := Fear.new()
	fear.at = from
	fear.stare = STUMBLE_FOR + FACE_FOR
	fear.left = fear.stare + seconds
	_fears[a.id] = fear


## Walkers on their feet are eased apart from each other, and from the people standing about
## (`crowd`, Vector3 x, z, radius) who do not give way (G-1969); never into a wall. Only bodies really
## inside each other, and slowly: the paths take them round each other. (It pushed walkers off and
## past the player at 1.6 m/s, which slid them round him: the owner's report of 11 Dec 2026.)
const BODY_APART := 0.56
const BODY_HALF := 0.25
const PART_SPEED := 0.9


func part_people(dt: float, crowd: PackedVector3Array) -> int:
	var step := PART_SPEED * dt
	var parted := 0
	var cells: Dictionary[Vector2i, Array] = {}
	for a in agents:
		if a.active and not _held.has(a.id):
			var key := Vector2i(floori(a.pos.x / 2.0), floori(a.pos.y / 2.0))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(a)
	for key: Vector2i in cells:
		for a: Agent in cells[key]:
			for cx in range(key.x - 1, key.x + 2):
				for cy in range(key.y - 1, key.y + 2):
					for b: Agent in cells.get(Vector2i(cx, cy), []) as Array:
						if b.id <= a.id or absf(a.y - b.y) > 1.5:
							continue
						var d := b.pos - a.pos
						var gap := d.length()
						if gap >= BODY_APART:
							continue
						var n := d / gap if gap > 0.01 else Vector2(cos(float(a.id)), sin(float(a.id)))
						var push := minf(step, (BODY_APART - gap) * 0.5)
						_ease_off(a, -n, push)
						_ease_off(b, n, push)
						parted += 1
	for c in crowd:
		var at := Vector2(c.x, c.y)
		var apart := BODY_HALF + c.z
		var mid := Vector2i(floori(at.x / 2.0), floori(at.y / 2.0))
		for cx in range(mid.x - 1, mid.x + 2):
			for cy in range(mid.y - 1, mid.y + 2):
				for a: Agent in cells.get(Vector2i(cx, cy), []) as Array:
					var d := a.pos - at
					var gap := d.length()
					if gap >= apart or gap < 0.01:
						continue
					_ease_off(a, d / gap, minf(step, apart - gap))
					parted += 1
	return parted


func _ease_off(a: Agent, n: Vector2, push: float) -> void:
	var to := a.pos + n * push
	if not _blocked_at(to, a.edge):
		a.pos = to


func is_scared(a: Agent) -> bool:
	return _fears.has(a.id)


## The steering target: `look_ahead` metres further along the route, in the agent's lane,
## measured from the front axle.
func _carrot(a: Agent, front: Vector2) -> Vector2:
	var e := a.edge
	var from := graph.node_pos[graph.edge_from[e]]
	# Edging out round an obstacle, aim closer: a sharper turn at a crawl.
	var look := settings.look_ahead
	if a.edging:
		look = minf(look, PASS_LOOK if settings.vehicles else ROUND_LOOK)
	var along := (front - from).dot(graph.edge_dir[e]) + look
	var following := a.next
	# Look round the corner only when the route carries on roughly forwards (a target on a
	# stretch that doubles back would circle the agent).
	var gentle := graph.edge_dir[e].dot(graph.edge_dir[following]) > 0.3
	if along > graph.edge_length[e] and following != e and gentle:
		along -= graph.edge_length[e]
		e = following
	return graph.point_on(e, minf(along, graph.edge_length[e]), lane_offset(a, e, minf(along, graph.edge_length[e])))


## Speed that brings the front to a halt `room` metres ahead.
func _stop_speed(room: float) -> float:
	var left := room - 0.3
	return 0.0 if left <= 0.05 else sqrt(settings.braking * left)


## Distance from the agent's front to a stop line it must stop at, or INF.
func _signal_stop(a: Agent, k: AgentPresets.Kind, along: float) -> float:
	if signals == null:
		return INF
	var remaining := graph.edge_length[a.edge] - along
	var approach := signals.approach_on(a.edge)
	var to_line := 0.0
	if approach != null:
		to_line = remaining - approach.stop_back
	else:
		if a.next == a.edge:
			return INF
		approach = signals.approach_on(a.next)
		if approach == null:
			return INF
		to_line = remaining + graph.edge_length[a.next] - approach.stop_back
	var nose := to_line - k.half_length
	if nose < 0.0 or nose > SIGNAL_RANGE:
		return INF
	return nose if signals.must_stop(approach, a.speed, nose, settings.braking) else INF


func _turn_of(e: int, n: int) -> int:
	var d := graph.edge_dir[e]
	var nd := graph.edge_dir[n]
	if d.dot(nd) < -0.7:
		return TURN_RIGHT
	var cross := d.x * nd.y - d.y * nd.x
	if cross > 0.35:
		return TURN_RIGHT
	if cross < -0.35:
		return TURN_LEFT
	return TURN_STRAIGHT


func _compatible(node: int, a: Agent, d: Vector2, turn: int) -> bool:
	for claim: Array in _claims.get(node, []):
		var other: Agent = claim[0]
		if other == a or other.stuck > JAMMED or other.still > JAMMED:
			continue
		var dot := d.dot(claim[1] as Vector2)
		if dot > 0.7:
			continue
		if dot < -0.7 and turn != TURN_RIGHT and int(claim[2]) != TURN_RIGHT:
			continue
		return false
	return true


func _release(a: Agent, node: int) -> void:
	var list: Array = _claims.get(node, [])
	for i in list.size():
		if (list[i] as Array)[0] == a:
			list.remove_at(i)
			break
	if list.is_empty():
		_claims.erase(node)
	var held := _holding[a.id]
	var k := held.find(node)
	if k >= 0:
		held.remove_at(k)
		_holding[a.id] = held


func _release_all(a: Agent) -> void:
	if a.id >= _holding.size():
		return
	for node in _holding[a.id].duplicate():
		_release(a, node)


func _release_passed(a: Agent, k: AgentPresets.Kind) -> void:
	var held := _holding[a.id].duplicate()
	for n in held:
		if n == graph.edge_to[a.edge]:
			continue
		if a.pos.distance_to(graph.node_pos[n]) > _radius[n] + k.half_length + 0.5:
			_release(a, n)


## The way agent `a` will drive through junction `n` and out (G-1281): its lane where the box begins
## on its stretch, its lane on the next stretch where the box ends, and on to a length and a gap
## beyond (the room the "do not enter a box you cannot leave" rule needs), as a polyline.
func _exit_path(a: Agent, k: AgentPresets.Kind, n: int) -> PackedVector2Array:
	var e := a.edge
	var nx := a.next
	var r := _radius[n]
	var in_at := maxf(0.0, graph.edge_length[e] - r)
	var out_at := minf(r, graph.edge_length[nx])
	var far := minf(graph.edge_length[nx], r + 2.0 * k.half_length + k.gap + 2.0)
	return PackedVector2Array([
		graph.point_on(e, in_at, lane_offset(a, e, in_at)),
		graph.point_on(nx, out_at, lane_offset(a, nx, out_at)),
		graph.point_on(nx, far, lane_offset(a, nx, far)),
	])


## True when `p` is within `room` metres of the polyline `path`.
static func _near_path(p: Vector2, path: PackedVector2Array, room: float) -> bool:
	for i in path.size() - 1:
		if Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1]).distance_squared_to(p) < room * room:
			return true
	return false


## Distance from the front to a junction it must wait at, or INF; claims it when free. `clear`:
## metres to whatever is in the path ahead (INF: nothing): a vehicle does not enter a junction it
## could not leave (a queue past it would leave it standing in the box, across the zebra, and
## everyone else waiting for it: the start junction jammed that way, 27 Nov).
func _junction_gate(a: Agent, k: AgentPresets.Kind, along: float, may_enter: bool, clear: float = INF) -> float:
	var e := a.edge
	var n := graph.edge_to[e]
	var r := _radius[n]
	if r == 0.0 or _holding[a.id].has(n) or a.next == e:
		return INF
	var nose := graph.edge_length[e] - along - r - k.half_length
	if nose > 1.5 + a.speed * a.speed / settings.braking:
		return INF
	if not may_enter and nose > 0.0:
		return INF
	if nose > -0.5 and clear < nose + 2.0 * r + 2.0 * k.half_length + k.gap:
		return maxf(0.0, nose)
	var turn := _turn_of(e, a.next)
	if nose < -0.5 or _compatible(n, a, graph.edge_dir[e], turn):
		if not _claims.has(n):
			_claims[n] = []
		_claims[n].append([a, graph.edge_dir[e], turn])
		_holding[a.id].append(n)
		return INF
	return maxf(0.0, nose)


func _apply_active(focus: Vector2) -> void:
	var retire_beyond := settings.retire_beyond
	var by_mix := not _kind_weights.is_empty()
	if by_mix and (_out_dirty or _out.size() != agents.size()):
		_choose_out()
	for a in agents:
		var wanted := (_out[a.id] == 1 if by_mix else a.id < _wanted) or (routes != null and (routes.wants_out(self, a) or routes.keeps(a)))
		if wanted and not a.active:
			_place(a, focus, _retire_now)
		elif not wanted and a.active and not _held.has(a.id) and (_retire_now or a.pos.distance_to(focus) > retire_beyond):
			a.active = false
			a.speed = 0.0
			a.at_signal = false
			a.giving_way = false
			_release_all(a)
			a.generation += 1
	_retire_now = false


## Advance every agent one step. `obstacles`: Vector3(x, z, radius) things to stop for besides
## other agents (the player, parked vehicles, people on the road); `siren`: Vector3(x, z,
## heading) of an emergency vehicle traffic pulls over for, or null.
func update(dt: float, obstacles: PackedVector3Array, focus: Vector2, siren: Variant = null) -> void:
	if routes != null:
		routes.before_update(self, focus)
	_obstacles_now = obstacles
	_verge_memo_age += 1
	if _verge_memo_age >= EDGE_FORGET:
		_verge_memo_age = 0
		_verge_memo.clear()
		_solid_memo.clear()
		_shut_memo.clear()
	_apply_active(focus)
	# Broad phase (G-127): obstacles and agents by BUCKET-metre square, so each agent looks only
	# at those in the squares its reach touches, not at everyone.
	var obstacle_cells := _bucket_points(obstacles)
	var biggest := 0.0
	for o in obstacles:
		biggest = maxf(biggest, o.z)
	var agent_cells: Dictionary[Vector2i, Array] = {}
	for other in agents:
		if other.active:
			var key := Vector2i(floori(other.pos.x / BUCKET), floori(other.pos.y / BUCKET))
			if not agent_cells.has(key):
				agent_cells[key] = []
			agent_cells[key].append(other)
	# Walkers: the moving traffic they keep out of the way of (G-1140).
	var vehicle_cells: Dictionary[Vector2i, PackedInt32Array] = _vehicle_records(traffic) if not settings.vehicles else ({} as Dictionary[Vector2i, PackedInt32Array])
	_vcells = vehicle_cells
	_vcells_fresh = not settings.vehicles and traffic != null
	var near_obstacles := PackedVector3Array()
	var near_agents: Array[Agent] = []
	for a in agents:
		if not a.active or _held.has(a.id):
			continue
		var k := kinds[a.kind]
		var e := a.edge
		var from := graph.node_pos[graph.edge_from[e]]
		var f := Vector2(-sin(a.heading), -cos(a.heading))
		var before := a.pos
		# The nearest thing in the path: distance from the front to its near side.
		var reach := k.gap + a.speed * 1.1 + 2.0 + k.half_length
		# What is further than the usual reach is seen only because of the junction look below: it
		# counts only on the way the vehicle will take through and out of the junction (G-1281).
		var base_reach := reach
		var exit_path := PackedVector2Array()
		if settings.takes_turns and a.next != e:
			# Coming up to a junction, look to the far side of it and a length beyond: a vehicle
			# does not enter a box it could not leave (`_junction_gate`).
			var n_ahead := graph.edge_to[e]
			if _radius[n_ahead] > 0.0 and not _holding[a.id].has(n_ahead):
				var to_box := graph.edge_length[e] - (a.pos - from).dot(graph.edge_dir[e]) - _radius[n_ahead] - k.half_length
				if to_box < 1.5 + a.speed * a.speed / settings.braking + 4.0:
					reach = maxf(reach, to_box + 2.0 * _radius[n_ahead] + 2.0 * k.half_length + k.gap + 1.0)
					if junction_look and reach > base_reach:
						exit_path = _exit_path(a, k, n_ahead)
		var clear := INF
		var blocker: Agent = null
		var by_obstacle := false
		var walker := not settings.vehicles
		var pass_lateral := 0.0
		var pass_room := 0.0
		var pass_ahead := 0.0
		var oncoming := false
		var pass_blocked := false
		## Vehicles: what they stop for nearest is a person (G-1140: no swinging the nose into them).
		var person_block := false
		var step_to := 0.0
		var stepping := false
		## Walkers: something passed close is still beside them (hold the step out until clear),
		## and the step out may be wide once they have been held up or are already stepped out.
		var abreast := false
		var wide := a.blocked_for > 0.0 or absf(a.dodge) > DODGE_MAX - 0.05
		var look := reach + maxf(_longest, biggest) + DODGE_AHEAD + 1.0
		var c0 := Vector2i(floori((a.pos.x - look) / BUCKET), floori((a.pos.y - look) / BUCKET))
		var c1 := Vector2i(floori((a.pos.x + look) / BUCKET), floori((a.pos.y + look) / BUCKET))
		near_obstacles.clear()
		near_agents.clear()
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var key := Vector2i(cx, cz)
				for i: int in obstacle_cells.get(key, PackedInt32Array()):
					near_obstacles.append(obstacles[i])
				near_agents.append_array(agent_cells.get(key, []))
		for o in near_obstacles:
			var r := Vector2(o.x, o.y) - a.pos
			var ahead := r.dot(f)
			var lateral := r.x * f.y - r.y * f.x
			if walker and ahead > -o.z and ahead <= o.z + k.half_length + 0.15 and absf(lateral) < k.half_width + o.z + PASSING_ROOM + 0.5:
				abreast = true
			if walker and o.z < PASSABLE_MIN and absf(lateral) >= BESIDE and ahead < absf(lateral):
				# Somebody (or a post) beside them, not in front: they walk on as they were.
				continue
			if ahead <= 0.0 or ahead > reach + o.z:
				continue
			if walker and ahead > o.z + k.half_length + 0.15:
				var aside := _aside(a, k.half_width + o.z + PASSING_ROOM, lateral, ahead, BLOCKED_DODGE_MAX if wide else DODGE_MAX)
				if aside != INF:
					step_to = aside if not stepping or absf(aside) > absf(step_to) else step_to
					stepping = true
				continue
			if absf(lateral) >= (minf(k.half_width + o.z, BESIDE) if walker and o.z < PASSABLE_MIN else k.half_width + o.z) or ahead - o.z - k.half_length >= clear:
				continue
			if ahead > base_reach + o.z and not exit_path.is_empty() and not _near_path(Vector2(o.x, o.y), exit_path, k.half_width + o.z + 0.3):
				continue
			clear = ahead - o.z - k.half_length
			by_obstacle = true
			pass_lateral = lateral
			pass_room = k.half_width + o.z + PASSING_ROOM
			pass_ahead = ahead + o.z
			pass_blocked = o.z < PASSABLE_MIN
			person_block = o.z < PASSABLE_MIN
		if not walker and absf(angle_difference(a.aim, a.heading)) > 0.1:
			# Round a corner the vehicle sweeps along the way it steers, not only along its nose:
			# people there are in its way too (G-1140), and are never driven round.
			var fa := Vector2(-sin(a.aim), -cos(a.aim))
			for o in near_obstacles:
				if o.z >= PASSABLE_MIN:
					continue
				var r := Vector2(o.x, o.y) - a.pos
				var ahead := r.dot(fa)
				var lateral := r.x * fa.y - r.y * fa.x
				if ahead <= 0.0 or ahead > reach + o.z or absf(lateral) >= k.half_width + o.z or ahead - o.z - k.half_length >= clear:
					continue
				if ahead > base_reach + o.z and not exit_path.is_empty() and not _near_path(Vector2(o.x, o.y), exit_path, k.half_width + o.z + 0.3):
					continue
				clear = ahead - o.z - k.half_length
				by_obstacle = true
				pass_lateral = lateral
				pass_room = k.half_width + o.z + PASSING_ROOM
				pass_ahead = ahead + o.z
				pass_blocked = true
				person_block = true
		if by_obstacle and not walker and not pass_blocked:
			# The pass goes to the side of the obstacle: nothing else may stand where the vehicle
			# would then drive (the next post of a level crossing's barrier, a second parked car).
			var shift := (-1.0 if pass_lateral >= 0.0 else 1.0) * (pass_room - absf(pass_lateral))
			var reach_p := pass_ahead + 2.0 * k.half_length + 3.0
			for o in near_obstacles:
				var r := Vector2(o.x, o.y) - a.pos
				var ahead := r.dot(f)
				if ahead <= -o.z or ahead > reach_p + o.z:
					continue
				var lateral := r.x * f.y - r.y * f.x
				if lateral > shift - k.half_width - o.z and lateral < shift + k.half_width + o.z:
					pass_blocked = true
					break
		# Nobody further than this can be in the way this step (a bus's half length plus reach).
		var near_sq := (reach + _longest + DODGE_AHEAD) * (reach + _longest + DODGE_AHEAD)
		for other in near_agents:
			if other == a or not other.active or other.wreck or other.pos.distance_squared_to(a.pos) > near_sq:
				continue
			if a.squeeze_left > 0.0 and other.id == a.squeeze_from:
				continue
			var c := cos(other.heading - a.heading)
			if not walker and c < -0.3:
				var ro := other.pos - a.pos
				var ahead_o := ro.dot(f)
				if ahead_o > 0.0 and ahead_o < PASS_ONCOMING and absf(ro.x * f.y - ro.y * f.x) < 7.0 and (other.speed > 0.5 or ahead_o < ONCOMING_NEAR):
					oncoming = true
			if walker and (c < 0.0 or other.speed < a.speed * 0.7 or a.pos.distance_squared_to(other.pos) < 1.0):
				# Someone coming the other way, dawdling ahead, or walking close abreast: step clear.
				var rw := other.pos - a.pos
				var ahead_w := rw.dot(f)
				var room := k.half_width + kinds[other.kind].half_width + PASSING_ROOM
				if ahead_w > -room and ahead_w < DODGE_AHEAD + a.speed:
					var aside_w := _aside(a, room, rw.x * f.y - rw.y * f.x, ahead_w + room)
					if aside_w != INF:
						step_to = aside_w if not stepping or absf(aside_w) > absf(step_to) else step_to
						stepping = true
					continue
			if c < 0.0 and not settings.stops_for_oncoming:
				continue
			var theirs := kinds[other.kind]
			var ac := absf(c)
			var as_ := absf(sin(other.heading - a.heading))
			var depth := ac * theirs.half_length + as_ * theirs.half_width
			var side := as_ * theirs.half_length + ac * theirs.half_width
			var r := other.pos - a.pos
			var ahead := r.dot(f)
			if not walker and by_obstacle and ahead > -depth and ahead < pass_ahead + 2.0 * k.half_length + 3.0 + depth:
				# Someone standing (or crawling) in the corridor a pass round the obstacle would
				# take: no pass into them.
				var shift := (-1.0 if pass_lateral >= 0.0 else 1.0) * (pass_room - absf(pass_lateral))
				var lat := r.x * f.y - r.y * f.x
				if lat > minf(0.0, shift) - k.half_width - side and lat < maxf(0.0, shift) + k.half_width + side and other.speed < 0.5:
					pass_blocked = true
			if ahead <= 0.0 or ahead > reach + depth:
				continue
			var offset := absf(r.x * f.y - r.y * f.x)
			if offset >= k.half_width + side or ahead - depth - k.half_length >= clear:
				continue
			if ahead > base_reach + depth and not exit_path.is_empty() and not _near_path(other.pos, exit_path, k.half_width + theirs.half_width + 0.5):
				continue
			clear = ahead - depth - k.half_length
			blocker = other
			by_obstacle = false
			person_block = false
		a.blocked_by_obstacle = by_obstacle
		var side_stepping := false
		if walker:
			# Stopped by something in the way: after BLOCKED_WAIT step sideways on the spot until
			# clear of it (further out than a courtesy side-step), then walk on; still stuck after
			# TURN_BACK, give up and go back the way they came.
			if by_obstacle and clear <= k.gap + 0.2:
				a.blocked_for += dt
			elif not by_obstacle or a.speed > 0.3:
				a.blocked_for = 0.0
			if a.blocked_for >= TURN_BACK and _turn_back(a):
				continue
			if a.blocked_for >= BLOCKED_WAIT and by_obstacle and absf(a.dodge) < BLOCKED_DODGE_MAX:
				# Their line moves over and they turn and walk round on it.
				var ed := graph.edge_dir[e]
				var here := (a.pos - from).dot(Vector2(ed.y, -ed.x)) - (lane_offset(a, e) - a.dodge)
				var goal := clampf(_round(a, here, pass_room + 0.15, pass_lateral), -BLOCKED_DODGE_MAX, BLOCKED_DODGE_MAX)
				a.dodge += clampf(goal - a.dodge, -DODGE_RATE * dt, DODGE_RATE * dt)
				side_stepping = true
				a.round_left = ROUND_HOLD
			a.round_left = maxf(0.0, a.round_left - dt)
			a.edging = a.round_left > 0.0 or (a.edging and (stepping or abreast or by_obstacle))
			if not side_stepping:
				# Back to the line once past what was stepped round, not into its side; while
				# getting round something, step as far out as it takes.
				var most := BLOCKED_DODGE_MAX if (abreast or a.blocked_for > 0.0) else DODGE_MAX
				var goal := clampf(step_to, -most, most) if stepping else (a.dodge if abreast or a.round_left > 0.0 else 0.0)
				a.dodge += clampf(goal - a.dodge, -DODGE_RATE * dt, DODGE_RATE * dt)
		else:
			_pass_step(a, k, dt, by_obstacle, pass_lateral, pass_room, pass_ahead, oncoming, pass_blocked)
			# Still edging out while the vehicle itself (not only its lane line) is off the passing line.
			var line_at := graph.point_on(e, (a.pos - from).dot(graph.edge_dir[e]), lane_offset(a, e))
			var lane_error := (line_at - a.pos).dot(Vector2(graph.edge_dir[e].y, -graph.edge_dir[e].x))
			a.edging = a.pass_left > 0.0 and absf(lane_error) > 0.3
			if a.edging:
				# Still edging out: creep, so the nose does not touch what is being passed; nose
				# already against it, back up a little first.
				if a.backing <= 0.0 and clear <= 0.15 and a.speed <= 0.05 and a.backed < PASS_BACK_TRIES:
					a.backing = PASS_BACK
					a.backed += 1
				clear = minf(clear, 1.0 + k.gap)
			if a.backing > 0.0:
				a.backing -= maxf(0.0, -a.speed) * dt
		var target := minf(k.max_speed, settings.speed(graph, e, a.variation) * k.speed_factor * settings.pace(a.id) * _hour_pace(e))
		if clear < INF:
			target = 0.0 if clear <= k.gap else minf(target, (clear - k.gap) * 1.2)
		if not walker and a.pass_left > 0.0 and clear > 0.1:
			# Edging out of a lane needs some way on: a stopped vehicle cannot move sideways.
			target = maxf(target, PASS_CREEP)
		var along := (a.pos - from).dot(graph.edge_dir[e])
		var line := _signal_stop(a, k, along)
		if line < INF:
			target = minf(target, _stop_speed(line))
		a.at_signal = line < INF or (blocker != null and blocker.at_signal and clear < k.gap + 3.0)
		var kerb := 0.0
		if routes != null:
			var room := routes.stop_room(self, a, dt)
			if room < INF:
				target = minf(target, _stop_speed(room))
			kerb = routes.kerb(a)
		if settings.takes_turns:
			if not _holding[a.id].is_empty():
				_release_passed(a, k)
			# A parked or police car beyond the junction is never going to clear: the "do not enter a box
			# you cannot leave" rule waits only for traffic and people, and the vehicle drives in and
			# passes the car as anywhere else (G-1281; it waited for good, on the zebra before the box).
			var box_clear := INF if gate_passes_parked and by_obstacle and not person_block else clear
			var box := _junction_gate(a, k, along, line == INF, box_clear) if _radius[graph.edge_to[e]] > 0.0 else INF
			a.giving_way = box < INF
			if a.giving_way:
				target = minf(target, _stop_speed(box))
		var yielding := false
		if siren != null:
			var sv: Vector3 = siren
			var rs := a.pos - Vector2(sv.x, sv.y)
			var ahead_s := rs.dot(Vector2(-sin(sv.z), -cos(sv.z)))
			yielding = ahead_s > -4.0 and rs.length() < SIREN_RANGE
		a.pull_over += clampf(maxf(1.0 if yielding else 0.0, kerb) - a.pull_over, -dt, dt)
		if yielding:
			target = minf(target, YIELD_SPEED)
		var slowed := _slowed.has(a.id)
		if slowed:
			var sl := _slowed[a.id]
			target = minf(target, sl.x)
			sl.y -= dt
			if sl.y <= 0.0:
				_slowed.erase(a.id)
			else:
				_slowed[a.id] = sl
		var fear: Fear = _fears.get(a.id)
		if fear != null:
			if fear.stare > 0.0:
				fear.stare -= dt
				target = 0.0
				a.speed = 0.0
				if fear.stare < FACE_FOR:
					var to := fear.at - a.pos
					a.face = atan2(-to.x, -to.y)
				if fear.stare <= 0.0:
					a.face = NAN
					if (fear.at - a.pos).dot(graph.edge_dir[a.edge]) > 0.0:
						_turn_back(a)
						continue
			elif fear.facing:
				target = 0.0
				if fear.back > 0.0:
					var away := a.pos - fear.at
					var dist := away.length()
					if dist < 0.001:
						away = Vector2(1, 0)
						dist = 1.0
					var step := minf(fear.back, STEP_BACK_SPEED * dt)
					a.pos += away / dist * step
					fear.back -= step
				else:
					# Turned and gone, back the way they came.
					fear.facing = false
					if (a.pos - fear.at).dot(graph.edge_dir[a.edge]) < 0.0:
						_turn_back(a)
						fear.left -= dt
						continue
			elif not slowed:
				# No faster than whoever is in front (G-1969: they ran into each other's backs).
				target = maxf(target, FLEE_SPEED if clear == INF else clampf((clear - k.gap) * 2.0, 0.0, FLEE_SPEED))
			fear.left -= dt
			if fear.left <= 0.0:
				_fears.erase(a.id)
		if walker:
			# Out of the way of moving traffic (G-1140): standing where a vehicle is about to be,
			# step back out of its path (never into a wall) and wait; about to step into one's path,
			# wait at the kerb for it to pass. A vehicle coming up behind on the same line is only
			# stepped away from (it waits behind them, as it always did).
			a.wary = false
			if not vehicle_cells.is_empty():
				var way := _vehicle_way(a.pos, f, vehicle_cells)
				if way.z < 1.5 and way != Vector3.ZERO:
					var away := Vector2(way.x, way.y)
					var to := a.pos + away * STEP_BACK_SPEED * dt
					if not _blocked_at(to + away * 0.2, a.edge):
						a.pos = to
				a.wary = way.z > 0.5
			if a.wary:
				target = 0.0
		if not walker:
			a.blocker_id = blocker.id if blocker != null else -1
			if a.speed > 1.0:
				a.unjam_backs = 0
			# Two vehicles each standing in the other's way (a bus whose nose is in the path of a bike
			# turning in the junction, which it waits for: the start at 18:00 on Low, G-1281): after
			# DEADLOCK s the one that is waiting to enter (else the lower id) backs up PASS_BACK m, up to
			# DEADLOCK_TRIES times, so the other can go. Before, both stood for the whole run.
			# Nose to nose with queues behind both (no room to back: Mambalam at 18:00 on High), the one
			# that yields squeezes past on its left instead (as a two-wheeler or a car does in a
			# Chennai lane): for SQUEEZE_TIME s it does not stop for that vehicle and edges left by
			# both their widths; the separation (G-992) keeps the two boxes apart while they pass.
			a.squeeze_left = maxf(0.0, a.squeeze_left - dt)
			if unjam and blocker != null and a.backing <= 0.0 and a.squeeze_left <= 0.0 and a.still > DEADLOCK and blocker.still > DEADLOCK and blocker.blocker_id == a.id and _yields_to(a, blocker):
				if a.unjam_backs < DEADLOCK_TRIES and not _blocked_behind(a, k, near_agents):
					a.backing = PASS_BACK
					a.unjam_backs += 1
				elif cos(blocker.heading - a.heading) < -0.5:
					var kb := kinds[blocker.kind]
					a.squeeze_from = blocker.id
					a.squeeze_left = SQUEEZE_TIME
					a.pass_dodge = clampf(a.dodge + k.half_width + kb.half_width + PASSING_ROOM, -PASS_MAX, PASS_MAX)
					a.pass_left = 2.0 * (k.half_length + kb.half_length) + 3.0
					a.blocked_for = 0.0
		if a.backing > 0.0 and _blocked_behind(a, k, near_agents):
			# Someone queued close behind (suggestion 2026-11-27 item 5): no reversing into them.
			a.backing = 0.0
		if a.backing > 0.0:
			target = -PASS_CREEP
		var rate := settings.acceleration * k.acceleration_factor if target > a.speed else settings.braking
		a.speed += clampf(target - a.speed, -rate * dt, rate * dt)
		# Steer towards the carrot, gently when barely moving so stopped agents don't spin (and
		# straight back while reversing).
		var axle := k.half_length * FRONT_AXLE
		var front := a.pos + f * axle
		var carrot := _carrot(a, front)
		var wanted := atan2(-(carrot.x - front.x), -(carrot.y - front.y))
		a.aim = wanted
		var diff := wrapf(wanted - a.heading, -PI, PI)
		# (Full lock at a crawl while edging out: a driver turns the wheel before moving off.)
		var turn := 0.0 if a.backing > 0.0 else settings.turn_rate * dt * (1.0 if a.edging else minf(1.0, a.speed / 1.5 + 0.15))
		if not walker and person_block and clear <= k.gap:
			# Stopped for someone: the nose does not swing round into them either (G-1140).
			turn = 0.0
		a.heading += clampf(diff, -turn, turn)
		if absf(diff) > 0.5:
			a.speed = minf(a.speed, maxf(1.2, target * 0.45))
		a.pos += Vector2(-sin(a.heading), -cos(a.heading)) * a.speed * dt
		if walker and a.shove != Vector2.ZERO:
			var carried := a.shove * minf(1.0, dt * 5.0)
			if a.shove.length() < 0.02:
				a.shove = Vector2.ZERO
			elif _blocked_at(a.pos + carried, a.edge):
				a.shove = Vector2.ZERO
			else:
				a.pos += carried
				a.shove -= carried
		if walker:
			_keep_on_deck(a)
			if edge_walk and _blocked_at(a.pos, a.edge) and not _blocked_at(before, a.edge):
				# Into a wall the verge's checks missed (a corner plot between two of its points, a
				# step aside): back out, and walk this bit of the stretch along the road's edge
				# (G-1141); still against it after BUMP_TURN s, go back the way they came.
				a.pos = before
				a.speed = 0.0
				a.bumped += dt
				_shut_verge_at(a)
				if a.bumped > BUMP_TURN and _turn_back(a):
					a.bumped = 0.0
					continue
			else:
				a.bumped = 0.0
		a.y = graph.height_on(a.edge, (a.pos - graph.node_pos[graph.edge_from[a.edge]]).dot(graph.edge_dir[a.edge]))
		# Reached the end of this stretch (by the front axle, which steers): carry on.
		var moved := (a.pos - from).dot(graph.edge_dir[e]) + axle
		if moved >= graph.edge_length[e] - 1.0:
			if a.next == a.edge or not _ready_at(graph.node_pos[graph.edge_to[a.next]]):
				_place(a, focus, false)
				continue
			a.edge = a.next
			a.next = _next_of(a)
			_choose_side(a, a.edge)
		# Recycle agents far away, or jammed a long time out of sight (waiting at lights is not jammed).
		var kept := routes != null and routes.keeps(a)
		a.stuck = a.stuck + dt if a.speed < 0.2 and not a.at_signal and fear == null and not kept else 0.0
		a.still = a.still + dt if a.speed < 0.2 else 0.0
		var distance := a.pos.distance_to(focus)
		if not kept and (distance > settings.despawn or (a.stuck > 8.0 and distance > 45.0)):
			_place(a, focus, false)
	if settings.vehicles and separation:
		separate(obstacles)


## True when another vehicle stands within a metre behind `a`'s tail, across its width.
func _blocked_behind(a: Agent, k: AgentPresets.Kind, near: Array[Agent]) -> bool:
	var f := Vector2(-sin(a.heading), -cos(a.heading))
	for o in near:
		if o == a or not o.active:
			continue
		var ko := kinds[o.kind]
		var r := o.pos - a.pos
		var behind := -r.dot(f)
		if behind <= 0.0:
			continue
		var c := absf(cos(o.heading - a.heading))
		var sn := absf(sin(o.heading - a.heading))
		var depth := c * ko.half_length + sn * ko.half_width
		var side := sn * ko.half_length + c * ko.half_width
		if behind - depth - k.half_length < 1.0 and absf(r.x * f.y - r.y * f.x) < k.half_width + side:
			return true
	return false


## In a deadlock of `a` and `b` (each stopped for the other), whether `a` is the one to back up: the
## one waiting to enter a junction rather than the one inside it, else the one holding no junction,
## else the lower id (G-1281).
func _yields_to(a: Agent, b: Agent) -> bool:
	if a.giving_way != b.giving_way:
		return a.giving_way
	var a_holds := not _holding[a.id].is_empty()
	var b_holds := not _holding[b.id].is_empty()
	if a_holds != b_holds:
		return b_holds
	return a.id < b.id


## True when two vehicles' boxes (centre, heading, half length and width) overlap, with `gap`
## metres added round both: the separating-axis test on the four box axes.
static func boxes_overlap(pa: Vector2, ha: float, la: float, wa: float, pb: Vector2, hb: float, lb: float, wb: float, gap: float = 0.0) -> bool:
	var fa := Vector2(-sin(ha), -cos(ha))
	var ra := Vector2(-fa.y, fa.x)
	var fb := Vector2(-sin(hb), -cos(hb))
	var rb := Vector2(-fb.y, fb.x)
	var d := pb - pa
	for axis: Vector2 in [fa, ra, fb, rb]:
		var ea := absf(fa.dot(axis)) * la + absf(ra.dot(axis)) * wa
		var eb := absf(fb.dot(axis)) * lb + absf(rb.dot(axis)) * wb
		if absf(d.dot(axis)) >= ea + eb + gap:
			return false
	return true


## Parts every pair of vehicles whose boxes overlap, and pushes vehicles out of obstacles of a
## vehicle's size (the player's car, parked cars, police cars: `PASSABLE_MIN` and up; people are
## left to the path check). Runs at the end of each step; a step with no overlap costs one distance
## test per nearby pair.
func separate(obstacles: PackedVector3Array) -> void:
	var active: Array[Agent] = []
	for a in agents:
		if a.active:
			active.append(a)
	_sep_obstacles.clear()
	for o in obstacles:
		if o.z >= PASSABLE_MIN:
			_sep_obstacles.append(o)
	# Out of the vehicle-sized obstacles first; the pairs then never push a vehicle back into one
	# (`_pinned`: the other of the pair moves instead).
	for o in _sep_obstacles:
		var c := Vector2(o.x, o.y)
		for a in active:
			if _held.has(a.id):
				continue
			var k := kinds[a.kind]
			var reach := Vector2(k.half_length, k.half_width).length() + o.z * 1.42
			if a.pos.distance_squared_to(c) > reach * reach:
				continue
			var f := Vector2(-sin(a.heading), -cos(a.heading))
			var dx := _circle_depth(a.pos, f, k.half_length, k.half_width, c, o.z)
			if dx > 0.0:
				# Away along its own line: back from what is in front, on from what is behind. Only
				# a vehicle moving towards it is stopped (one backing away from it, passing, goes on).
				var ahead := (c - a.pos).dot(f)
				var way := -signf(ahead if absf(ahead) > 0.01 else 1.0)
				a.pos += f * way * minf(dx, SEPARATION_BACK)
				if a.speed * way < 0.0:
					a.speed = 0.0
				if way > 0.0:
					a.backing = 0.0
	# Broad phase: vehicles by BUCKET-metre square (no vehicle's box reaches further than a square
	# from its centre); each square is paired with itself and four of its neighbours, so every
	# pair close enough is looked at once. A pass that parts nobody ends the separation.
	for _pass in SEPARATION_PASSES:
		var cells: Dictionary[Vector2i, Array] = {}
		for a in active:
			var key := Vector2i(floori(a.pos.x / BUCKET), floori(a.pos.y / BUCKET))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(a)
		var parted := 0
		for key: Vector2i in cells:
			var here: Array = cells[key]
			for i in here.size():
				var a: Agent = here[i]
				for j in range(i + 1, here.size()):
					parted += _check_pair(a, here[j] as Agent)
			for step: Vector2i in _HALF_NEIGHBOURS:
				var there: Variant = cells.get(key + step)
				if there == null:
					continue
				for a: Agent in here:
					for b: Agent in there as Array:
						parted += _check_pair(a, b)
		if parted == 0:
			break


const _HALF_NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1)]


## Parts `a` and `b` if their boxes overlap (with the gap); 1 when it did.
func _check_pair(a: Agent, b: Agent) -> int:
	# A wreck is kept out of as an obstacle is (the circles it is fed in as, above), like a parked car:
	# parting the boxes too pushed the passing vehicle back again and again (36 s to get by).
	if a.wreck or b.wreck:
		return 0
	var ka := kinds[a.kind]
	var kb := kinds[b.kind]
	# Corner to corner the boxes reach their diagonals, not their half lengths (two vehicles offset
	# nose to nose stood inside each other unseen when this was the half lengths).
	var reach := Vector2(ka.half_length, ka.half_width).length() + Vector2(kb.half_length, kb.half_width).length() + SEPARATION_GAP
	if a.pos.distance_squared_to(b.pos) > reach * reach:
		return 0
	if not boxes_overlap(a.pos, a.heading, ka.half_length, ka.half_width, b.pos, b.heading, kb.half_length, kb.half_width, SEPARATION_GAP):
		return 0
	_part(a, ka, b, kb)
	return 1


## How far a box (centre, forward, half length and width) must move along its forward to clear a
## circle at `c` of radius `r`; 0 when they do not touch (the true circle, not a square round it:
## a vehicle edging out round a parked car's corner is not pushed back).
static func _circle_depth(p: Vector2, f: Vector2, hl: float, hw: float, c: Vector2, r: float) -> float:
	var d := c - p
	var along := absf(d.dot(f))
	var across := absf(d.x * f.y - d.y * f.x)
	if across >= hw + r or along >= hl + r:
		return 0.0
	var side := across - hw
	var reach := hl + r
	if side > 0.0:
		reach = hl + sqrt(maxf(0.0, r * r - side * side))
	return maxf(0.0, reach - along)


## True when moving `m` a push along its heading (`way`) would put it into an obstacle.
func _pinned(m: Agent, km: AgentPresets.Kind, way: float) -> bool:
	var f := Vector2(-sin(m.heading), -cos(m.heading))
	var to := m.pos + f * way * SEPARATION_BACK
	for o in _sep_obstacles:
		var c := Vector2(o.x, o.y)
		var reach := Vector2(km.half_length, km.half_width).length() + o.z * 1.42
		if to.distance_squared_to(c) > reach * reach:
			continue
		if _circle_depth(to, f, km.half_length, km.half_width, c, o.z) > 0.0:
			return true
	return false


func _part(a: Agent, ka: AgentPresets.Kind, b: Agent, kb: AgentPresets.Kind) -> void:
	var fa := Vector2(-sin(a.heading), -cos(a.heading))
	var fb := Vector2(-sin(b.heading), -cos(b.heading))
	var ahead_a := (b.pos - a.pos).dot(fa)
	var ahead_b := (a.pos - b.pos).dot(fb)
	var held_a := _held.has(a.id)
	var held_b := _held.has(b.id)
	if held_a and held_b:
		return
	# A vehicle reversing into the one behind it is the one that moves (forward, and stops backing).
	if a.speed < -0.05 and ahead_a < 0.0 and not held_a:
		_push(a, ka, b, kb, 1.0)
		return
	if b.speed < -0.05 and ahead_b < 0.0 and not held_b:
		_push(b, kb, a, ka, 1.0)
		return
	# Otherwise the one with the other more in front of it gives way (moves back); a held vehicle
	# (a wreck, a carjack) never moves: the other one does, whichever way parts them.
	var way_a := -1.0 if ahead_a >= 0.0 else 1.0
	var way_b := -1.0 if ahead_b >= 0.0 else 1.0
	var move_a := (ahead_a >= ahead_b and not held_a) or held_b
	# One with a parked car (or the player's) right behind it cannot give way: the other does.
	if move_a and not held_b and _pinned(a, ka, way_a):
		move_a = false
	elif not move_a and not held_a and _pinned(b, kb, way_b):
		move_a = true
	if move_a:
		_push(a, ka, b, kb, way_a)
	else:
		_push(b, kb, a, ka, way_b)


## Moves `m` out of `o`: along its heading (`way` -1 back, 1 forward) or, when they overlap mostly
## side by side, aside away from `o` (cheaper to undo: the lane steering brings it back).
func _push(m: Agent, km: AgentPresets.Kind, o: Agent, ko: AgentPresets.Kind, way: float) -> void:
	var f := Vector2(-sin(m.heading), -cos(m.heading))
	var r := Vector2(-f.y, f.x)
	var fo := Vector2(-sin(o.heading), -cos(o.heading))
	var ro := Vector2(-fo.y, fo.x)
	var d := o.pos - m.pos
	var along := km.half_length + absf(fo.dot(f)) * ko.half_length + absf(ro.dot(f)) * ko.half_width + SEPARATION_GAP - absf(d.dot(f))
	var across := km.half_width + absf(fo.dot(r)) * ko.half_length + absf(ro.dot(r)) * ko.half_width + SEPARATION_GAP - absf(d.dot(r))
	if across > 0.0 and across < along * 0.5:
		m.pos -= r * signf(d.dot(r) if absf(d.dot(r)) > 0.01 else 1.0) * minf(across, SEPARATION_ASIDE)
		m.speed *= 0.5
	else:
		m.pos += f * way * clampf(along, 0.0, SEPARATION_BACK)
		m.speed = 0.0
		m.backing = 0.0


## A vehicle held up by an obstacle edges out and passes it, holds the offset until it is past,
## then eases back into its lane. Traffic in the way (an agent `blocker`) is queued for, never passed.
func _pass_step(a: Agent, k: AgentPresets.Kind, dt: float, by_obstacle: bool, lateral: float, room: float, ahead: float, oncoming: bool, blocked: bool = false) -> void:
	if a.pass_left > 0.0:
		a.pass_left -= maxf(0.0, a.speed) * dt
		a.dodge += clampf(a.pass_dodge - a.dodge, -PASS_RATE * dt, PASS_RATE * dt)
		return
	if by_obstacle and room > 0.0 and (a.speed < 1.0 or ahead < PASS_FROM):
		a.blocked_for += dt
	elif not by_obstacle:
		a.blocked_for = 0.0
	if a.blocked_for >= (PASS_FORCE if oncoming else PASS_WAIT) and room > 0.0 and not blocked:
		var side := -1.0 if lateral >= 0.0 else 1.0
		a.pass_dodge = clampf(a.dodge + side * (room - absf(lateral)), -PASS_MAX, PASS_MAX)
		a.pass_left = ahead + k.half_length * 2.0 + 3.0
		a.blocked_for = 0.0
		a.backed = 0
		return
	a.dodge += clampf(0.0 - a.dodge, -PASS_RATE * dt, PASS_RATE * dt)


## Where a walker should stand across its line (its `dodge`, metres to the left) to pass someone
## `lateral` metres to its left (negative: right) and `ahead` metres in front with `room` between
## centres, or INF when there is room already. India keeps left: someone dead ahead is passed
## on the left; someone already to one side, on the other.
func _aside(a: Agent, room: float, lateral: float, ahead: float, most: float = DODGE_MAX) -> float:
	if absf(lateral) >= room or ahead <= 0.0:
		return INF
	return clampf(_round(a, a.dodge, room, lateral), -most, most)


## The line (metres left of the usual one) that passes something `lateral` metres to the left of a
## walker whose own line is now `from`, with `room` between: on the nearer side, or the side they are
## already stepped out to.
func _round(a: Agent, from: float, room: float, lateral: float) -> float:
	var side := -1.0 if lateral >= 0.0 else 1.0
	if absf(a.dodge) > KEEP_SIDE and signf(a.dodge) != side and room - side * lateral < room + side * lateral + CHANGE_SIDE:
		side = -side
	return from + side * maxf(0.0, room + side * lateral)


static func _bucket_points(points: PackedVector3Array) -> Dictionary[Vector2i, PackedInt32Array]:
	var cells: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in points.size():
		var key := Vector2i(floori(points[i].x / BUCKET), floori(points[i].y / BUCKET))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		cells[key].append(i)
	return cells


## A walker turns round on its stretch (the way back is an edge of its own in the walk graph),
## keeping to the same physical verge. False when the stretch has no way back. The same person on
## the same spot: no new `generation`, so nothing takes them for one put down afresh (G-2603).
func _turn_back(a: Agent) -> bool:
	var back := graph.edge_between(graph.edge_to[a.edge], graph.edge_from[a.edge])
	if back < 0:
		return false
	a.edge = back
	a.next = _next_of(a)
	a.side = -a.side
	a.heading = graph.heading(back)
	a.dodge = 0.0
	a.blocked_for = 0.0
	a.speed = 0.0
	return true


## True where the player's camera (`view_from`, `view_dir`) sees a point on the ground: inside the
## view's cone (VIEW_COS) and further than a step from the camera (G-1142). False without a camera.
func in_view(p: Vector2) -> bool:
	if view_dir == Vector2.ZERO:
		return false
	var d := p - view_from
	var n := d.length()
	return n > 0.5 and d.dot(view_dir) > VIEW_COS * n


## `solid` at a point, remembered per SOLID_GRID square (walkers ask it every step, G-1141).
func _solid_at(p: Vector2) -> bool:
	if not solid.is_valid():
		return false
	var key := Vector2i(floori(p.x / SOLID_GRID), floori(p.y / SOLID_GRID))
	var hit: Variant = _solid_memo.get(key)
	if hit == null:
		hit = solid.call((Vector2(key) + Vector2(0.5, 0.5)) * SOLID_GRID) == true or solid.call(p) == true
		_solid_memo[key] = hit
	return hit == true


## In the area's water (`water`), where nobody walks.
func _wet(p: Vector2) -> bool:
	return water != null and water.in_water(p)


## Where a walker on stretch `e` may not step: inside a building (`_solid_at`), or in water unless
## the stretch is raised over it (a bridge's deck, its footpath).
func _blocked_at(p: Vector2, e: int) -> bool:
	if _solid_at(p):
		return true
	return _wet(p) and not (e >= 0 and e < graph.edge_count() and graph.road(e).is_raised())


## The walker's verge is shut where it stands and a bucket on (it walked into a building there that
## the verge's checks missed, G-1141): until the verges are forgotten (`EDGE_FORGET`), its line there
## is the road's edge (`_lane_of`).
func _shut_verge_at(a: Agent) -> void:
	var e := a.edge
	var s := (a.pos - graph.node_pos[graph.edge_from[e]]).dot(graph.edge_dir[e])
	var verge := settings.lane(graph, e, a.variation, a.side)
	for ahead: float in [0.0, EDGE_BUCKET]:
		var bucket := clampi(floori((s + ahead) / EDGE_BUCKET), 0, 4095)
		_verge_memo[((e << 12) | bucket) * 2 + (1 if verge > 0.0 else 0)] = true


## The active vehicles of `of`, once per step, for the walkers' look at the traffic (G-1140): VREC
## floats each in `_vrec` (x, z, forward x, z, the aim's forward x, z or zeros when it steers straight
## on, half length, half width, speed, id), and their offsets in it under every BUCKET-metre square
## their reach (the way ahead, the sides, a walker's probe) touches: a walker looks in its own square.
func _vehicle_records(of: AgentSystem) -> Dictionary[Vector2i, PackedInt32Array]:
	var cells: Dictionary[Vector2i, PackedInt32Array] = {}
	_vrec.resize(0)
	if of == null:
		return cells
	for v in of.agents:
		if not v.active:
			continue
		var k := of.kinds[v.kind]
		var o := _vrec.size()
		var turning := absf(angle_difference(v.aim, v.heading)) >= 0.1
		_vrec.append_array(PackedFloat32Array([v.pos.x, v.pos.y, -sin(v.heading), -cos(v.heading), -sin(v.aim) if turning else 0.0, -cos(v.aim) if turning else 0.0, k.half_length, k.half_width, v.speed, float(v.id)]))
		var reach := k.half_length + k.half_width + absf(v.speed) * WARY_TIME + WARY_END + WARY_SIDE + WARY_PROBE
		for cx in range(floori((v.pos.x - reach) / BUCKET), floori((v.pos.x + reach) / BUCKET) + 1):
			for cz in range(floori((v.pos.y - reach) / BUCKET), floori((v.pos.y + reach) / BUCKET) + 1):
				var key := Vector2i(cx, cz)
				if not cells.has(key):
					cells[key] = PackedInt32Array()
				cells[key].append(o)
	return cells


## Walkers: whether someone at `p`, walking `wf`, is in a moving vehicle's way, or would step into
## one's WARY_PROBE ahead (G-1140). A vehicle's way: where its box will be within WARY_TIME s, run on
## along its heading and along the way it steers, widened by WARY_SIDE and WARY_END. Returns
## (x, z, 1): the unit step out to the side of the path `p` stands in, and wait; (x, z, 0): step out
## but walk on (the vehicle only comes up behind them on their line and waits behind them); (0, 0, 2):
## clear here but about to walk into a path, wait at the kerb; Vector3.ZERO: clear.
func _vehicle_way(p: Vector2, wf: Vector2, cells: Dictionary[Vector2i, PackedInt32Array]) -> Vector3:
	var found := Vector3.ZERO
	var probe := p + wf * WARY_PROBE
	var ahead_hit := false
	var list: PackedInt32Array = cells.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), PackedInt32Array())
	for o in list:
		var speed := _vrec[o + 8]
		if absf(speed) < WARY_MOVING:
			continue
		var hl := _vrec[o + 6]
		var hw := _vrec[o + 7]
		var run := absf(speed) * WARY_TIME
		var vp := Vector2(_vrec[o], _vrec[o + 1])
		var r := p - vp
		var reach := hl + run + WARY_END + hw + WARY_SIDE + WARY_PROBE
		if r.length_squared() > reach * reach:
			continue
		var rq := probe - vp
		var sgn := signf(speed)
		for n in 2:
			var f := Vector2(_vrec[o + 2], _vrec[o + 3]) if n == 0 else Vector2(_vrec[o + 4], _vrec[o + 5])
			if n == 1 and f == Vector2.ZERO:
				break
			var along := r.dot(f) * sgn
			var lateral := r.x * f.y - r.y * f.x
			var front := hl + WARY_END + run
			var behind := wf.dot(f) * sgn > 0.7
			if along > -hl - WARY_END and along < front and absf(lateral) < hw + WARY_SIDE:
				var out := Vector2(f.y, -f.x) * (1.0 if lateral >= 0.0 else -1.0)
				if not (behind and along > hl):
					return Vector3(out.x, out.y, 1.0)
				if found == Vector3.ZERO:
					found = Vector3(out.x, out.y, 0.0)
				break
			if not behind and not ahead_hit:
				var along_q := rq.dot(f) * sgn
				if along_q > -hl - WARY_END and along_q < front and absf(rq.x * f.y - rq.y * f.x) < hw + WARY_SIDE:
					ahead_hit = true
	if found == Vector3.ZERO and ahead_hit:
		return Vector3(0.0, 0.0, 2.0)
	return found


## After a step: every walker still inside a vehicle's box (widened by PART_SIDE and PART_END) is
## moved out of it by the shorter way, at most PART_STEP; where that would put them in a building,
## the vehicle is moved back off them instead (G-1140, as `separate` parts two vehicles). Returns
## how many were parted. Call on the walkers' system after both have stepped.
func part_from(vehicles: AgentSystem) -> int:
	if vehicles == null or settings.vehicles:
		return 0
	parted_pairs.resize(0)
	# The records this step's update made of the same traffic (nothing has moved since), else new ones.
	var cells := _vcells if vehicles == traffic and _vcells_fresh else _vehicle_records(vehicles)
	_vcells_fresh = false
	if cells.is_empty():
		return 0
	var parted := 0
	for w in agents:
		if not w.active or _held.has(w.id):
			continue
		var list: PackedInt32Array = cells.get(Vector2i(floori(w.pos.x / BUCKET), floori(w.pos.y / BUCKET)), PackedInt32Array())
		for o in list:
			var hl := _vrec[o + 6]
			var hw := _vrec[o + 7]
			var v := vehicles.agents[int(_vrec[o + 9])]
			var r := w.pos - v.pos
			var reach := hl + hw + PART_END + PART_SIDE
			if r.length_squared() > reach * reach:
				continue
			var f := Vector2(-sin(v.heading), -cos(v.heading))
			var side := Vector2(f.y, -f.x)
			var along := r.dot(f)
			var lateral := r.dot(side)
			var end_room := hl + PART_END - absf(along)
			var side_room := hw + PART_SIDE - absf(lateral)
			if end_room <= 0.0 or side_room <= 0.0:
				continue
			var way := side * signf(lateral if absf(lateral) > 0.01 else 1.0)
			var depth := side_room
			var most := SEPARATION_ASIDE
			if end_room < side_room:
				way = f * signf(along if absf(along) > 0.01 else 1.0)
				depth = end_room
				most = SEPARATION_BACK
			var to := w.pos + way * minf(depth, PART_STEP)
			if not _solid_at(to) or vehicles.is_held(v):
				w.pos = to
			else:
				# Against a wall: the vehicle moves off them the same way round, and stops.
				v.pos -= way * minf(depth, most)
				v.speed = 0.0
			parted += 1
			parted_pairs.append(w.id)
			parted_pairs.append(v.id)
	return parted


## After a step: every walker inside one of `boxes` (vehicles that are not traffic agents: the
## player's, parked ones, police cars; [x, z, heading, half length, half width] records, world
## metres), widened by BOX_CLEAR (half a body), is moved out by the shorter way, at most PART_STEP a
## step; where that is a building, the other side (G-1162: these vehicles never move for a walker).
## Only walkers really inside are moved: the paths keep the others clear already (the audit: a
## margin as wide as `part_from`'s nudged walkers passing close 741 times in 5 minutes and pushed
## some towards walls). Returns how many were parted.
func part_from_boxes(boxes: PackedFloat32Array) -> int:
	if settings.vehicles or boxes.size() < 5:
		return 0
	var parted := 0
	for w in agents:
		if not w.active or _held.has(w.id):
			continue
		for i in range(0, boxes.size() - 4, 5):
			var c := Vector2(boxes[i], boxes[i + 1])
			var hl := boxes[i + 3]
			var hw := boxes[i + 4]
			var r := w.pos - c
			var reach := hl + hw + 2.0 * BOX_CLEAR
			if r.length_squared() > reach * reach:
				continue
			var f := Vector2(-sin(boxes[i + 2]), -cos(boxes[i + 2]))
			var side := Vector2(f.y, -f.x)
			var along := r.dot(f)
			var lateral := r.dot(side)
			var end_room := hl + BOX_CLEAR - absf(along)
			var side_room := hw + BOX_CLEAR - absf(lateral)
			if end_room <= 0.0 or side_room <= 0.0:
				continue
			var way := side * signf(lateral if absf(lateral) > 0.01 else 1.0)
			var depth := side_room
			if end_room < side_room:
				way = f * signf(along if absf(along) > 0.01 else 1.0)
				depth = end_room
			var to := w.pos + way * minf(depth, PART_STEP)
			if _solid_at(to):
				# A wall that way: out by the other side (further, but never into the building).
				var back := w.pos - way * minf(2.0 * (hw if end_room >= side_room else hl) - depth + 0.4, PART_STEP)
				if _solid_at(back):
					continue
				to = back
			w.pos = to
			parted += 1
	return parted


## `p` moved out of every box of `boxes` (records as `part_from_boxes`) to `clear` metres outside,
## by the shorter way (one pass; for the crowd, G-1162).
static func out_of_boxes(p: Vector2, boxes: PackedFloat32Array, clear: float) -> Vector2:
	var out := p
	for i in range(0, boxes.size() - 4, 5):
		var c := Vector2(boxes[i], boxes[i + 1])
		var r := out - c
		var hl := boxes[i + 3] + clear
		var hw := boxes[i + 4] + clear
		if r.length_squared() > (hl + hw) * (hl + hw):
			continue
		var f := Vector2(-sin(boxes[i + 2]), -cos(boxes[i + 2]))
		var side := Vector2(f.y, -f.x)
		var along := r.dot(f)
		var lateral := r.dot(side)
		var end_room := hl - absf(along)
		var side_room := hw - absf(lateral)
		if end_room <= 0.0 or side_room <= 0.0:
			continue
		if side_room <= end_room:
			out += side * signf(lateral if absf(lateral) > 0.01 else 1.0) * side_room
		else:
			out += f * signf(along if absf(along) > 0.01 else 1.0) * end_room
	return out


## Positions of the active walkers that count as crossing a street: those moving, or still for
## less than CROSSING_STANDING seconds (`TrafficSignals.update`).
func crossing_positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	for a in agents:
		# Someone walking along the road's edge passes through the ends of its zebras without
		# crossing the road: they do not hold its traffic (G-702).
		if a.active and not _along_edge(a) and (a.speed > 0.15 or a.stuck < CROSSING_STANDING):
			out.append(a.pos)
	return out


## Walkers as circles the traffic stops for or passes: `radius` metres on a verge or crossing a
## road, `edge_radius` for someone walking along the road's edge (pressed to the kerb, shoulder to
## the wall; a driver squeezes past, G-702).
func circles(radius: float, edge_radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for a in agents:
		if a.active:
			out.append(Vector3(a.pos.x, a.pos.y, edge_radius if _along_edge(a) else radius))
	return out


## A walker who is in the edge strip of the road it walks along, going along it (not across):
## where it is, whatever its line says just ahead.
func _along_edge(a: Agent) -> bool:
	if settings.vehicles or not edge_walk:
		return false
	var e := a.edge
	var d := graph.edge_dir[e]
	var r := a.pos - graph.node_pos[graph.edge_from[e]]
	var lateral := absf(r.x * d.y - r.y * d.x)
	var half := graph.edge_width[e] / 2.0
	var f := Vector2(-sin(a.heading), -cos(a.heading))
	return lateral > half - EDGE_WALK - 0.6 and lateral < half + 0.3 and absf(f.dot(d)) > 0.7


## Active agents' positions (for crossings and the sound of traffic).
func positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	for a in agents:
		if a.active:
			out.append(a.pos)
	return out
