class_name CrowdField
extends RefCounted
## Crowds (TD-31, port of `ai/src/Crowds.ts` on `agent/crowd-density`): the people who stand,
## sit, talk and stroll near the player, as many as the place and hour call for. Not agents:
## each 32 m square has a fixed set of spots (made from the map the first time it is near, only
## once its ground has loaded, the same every visit), generated at the place's busiest and
## thinned by the hour (each spot has a rank: taken while the rank is below the hour's share).
## On pavements people stand beside the road (never on another road's carriageway) or stroll a
## few metres up and down it; on the sand they come in groups that sit in a ring, stand
## together or walk along the beach. They step out of the way of the player and vehicles.
##
## More of them (G-1061): every square has a second layer of spots made the same way, taken as far
## as `density` goes past 1 (the quality preset's "crowd": Low a little more than the estimate, High
## the most; at 1 the first layer's people stand where they always stood);
## a stroller may be a couple side by side and a talker may have one or two others with them; and
## people wait at the bus shelters (`stops`), more at the rush hours, hardly anyone at night.
##
## Children (G-18, brief §6): only as part of a family group at a station or on the sand (an
## adult beside them), and the cricket boy (role `play`) only on the sand; never alone on a
## pavement. Crowd people have no bodies and nothing drives through them (they make way and
## stand off the carriageway), so nothing can hurt them.
##
## Pure logic: the game draws the result (`CrowdFigures`).

const STAND := 0
const WALK := 1
const SIT := 2
const TALK := 3

## Side of a crowd square; drawn within RADIUS; beyond NEAR only FAR_SHARE of the spots; never
## more than CAP at once (nearest kept); at most NEW_CELLS new squares per call.
var cell: float = 32.0
var radius: float = 70.0
var near: float = 40.0
var far_share: float = 0.45
var cap: int = 90
var new_cells: int = 8

## Layers of spots: up to this many times the TD-31 estimate (`density`).
const MAX_DENSITY := 2.0
## A road piece this high off the ground (a bridge, a flyover) has no crowd beside it, metres (G-2622).
const RAISED_FROM := 0.6
## A strolling spot is a couple walking side by side this often; a talking one has others with them.
const COUPLE_SHARE := 0.22
const GROUP_SHARE := 0.5
## The kind of the people waiting at a bus shelter.
const STOP_KIND := &"bus_stop"
## Share of a shelter's places taken by the hour at density MAX_DENSITY (people waiting for the bus:
## the rush hours fill it, the small hours leave it empty). Estimates, not counts.
const STOP_WAITING: Array[Vector2] = [
	Vector2(0, 0.04), Vector2(4.5, 0.08), Vector2(6, 0.5), Vector2(8, 1.0), Vector2(10, 0.85), Vector2(11, 0.5),
	Vector2(13, 0.45), Vector2(15.5, 0.6), Vector2(17.5, 1.0), Vector2(20, 0.85), Vector2(21.5, 0.4), Vector2(23, 0.1), Vector2(24, 0.04),
]
## Places round a shelter, filled in this order: (x along its width, z towards its back, pose), in
## its own frame (`StreetFurniture.shelter_corners`; the road is at -z). Four under the roof in
## front of the bench, the rest beside its ends on the pavement, two of them talking.
const STOP_PLACES: Array[Vector3] = [
	Vector3(-0.45, -0.28, STAND), Vector3(0.55, -0.22, STAND), Vector3(-1.45, -0.25, STAND), Vector3(1.5, -0.3, STAND),
	Vector3(2.8, -0.35, TALK), Vector3(3.4, -0.05, TALK), Vector3(-2.85, -0.3, STAND), Vector3(-3.5, -0.45, STAND),
	Vector3(4.15, -0.4, STAND), Vector3(-4.2, -0.15, STAND),
]
## Keys of the people at shelters (apart from the squares' keys).
const STOP_KEY := 1 << 61
## Within this of the focus a spot keeps whether it was taken while the clock runs on (no one
## appears or vanishes in front of the player as the hour's share passes their rank); a jump of the
## clock (more than HOLD_JUMP hours), a new density or moving away lets it change.
const HOLD := 35.0
const HOLD_JUMP := 0.25
const MAKE_WAY := 0.5
## How someone of the crowd moves off their spot (the owner's report of 11 Dec 2026: people near the
## player slid round them). The place off the spot is kept from step to step (`Manner`) and changed at
## a walk; before, it was worked out afresh each step as "out of the player's 0.95 m circle", so a
## person the player passed was swept round that circle from in front to behind in a few frames.
## Someone standing lets a person come up to them: only a body nearer than TOUCH (centre to centre,
## the bodies' radii) is stepped back from.
const BODY := 0.28
const STEP_PACE := 1.2
const BACK_PACE := 0.8
## Seconds someone who stepped aside stays there once nobody is near, before walking back.
const STAY := 5.0
const CLEAR_OF := 2.2
const TURN := 4.0
## A stroller stops for whoever is this far ahead and this near their line, and turns round and
## strolls the other way after STROLL_WAIT seconds of it.
const STOP_AHEAD := 1.1
const STOP_SIDE := 0.5
const STROLL_WAIT := 2.5
## Squares the people a stroller may meet are looked up by, metres.
const MEET := 2.0
## Someone struck: carried at most this far, turns to face the attacker for this long, backing off.
const STRUCK_MAX := 1.2
const STRUCK_FOR := 6.0
const STRUCK_BACK := 0.9
const STRUCK_STUMBLE := 0.55
const PAVEMENT_FROM := 1.0
const PAVEMENT_SPREAD := 1.3
const JUNCTION_CLEAR := 6.0
## Share of standing and walking per kind of place (the rest sit or talk).
const POSES := {
	&"beach": Vector2(0.3, 0.2), &"promenade": Vector2(0.4, 0.6), &"market": Vector2(0.45, 0.4), &"station": Vector2(0.55, 0.3),
	&"temple": Vector2(0.5, 0.35), &"main_road": Vector2(0.4, 0.55), &"street": Vector2(0.35, 0.6), &"lane": Vector2(0.3, 0.65),
}
## Kinds of place where a pavement spot may be a family (an adult with a child beside them).
const FAMILY_PLACES: Array[StringName] = [&"station"]
const FAMILY_SHARE := 0.18


class Spot:
	extends RefCounted
	## Stable number of the spot (its square and place in it): who it is, frame to frame.
	var key: int = 0
	var pos: Vector2
	var yaw: float = 0.0
	var pose: int = STAND
	var rank: float = 0.0
	## Picks the person drawn.
	var look: int = 0
	var kind: StringName = &"lane"
	var stroll: float = 0.0
	var speed: float = 1.0
	## A child beside an adult (`look` then picks among the children).
	var child: bool = false
	## The cricket boy (role `play`): on the sand only.
	var play: bool = false
	## Metres into the stroll at time 0 (a couple keeps step); negative: from `look`.
	var phase: float = -1.0
	## 0: the TD-31 estimate's spots; 1: the second layer, out as far as `density` goes past 1.
	var layer: int = 0


## How one person drawn has moved from their spot (kept while they are near; see STEP_PACE).
class Manner:
	extends RefCounted
	## Metres off the spot (or the line of the stroll) now, and where they are stepping to.
	## The last way they were pressed to step.
	var last := Vector2.ZERO
	var off := Vector2.ZERO
	var goal := Vector2.ZERO
	var stay := 0.0
	## Strollers: metres of the walk held back, and seconds stopped for someone.
	var lag := 0.0
	var wait := 0.0
	var yaw := 0.0
	## A blow's push still to go; who it came from, and how long they mind it.
	var push := Vector2.ZERO
	var from := Vector2.ZERO
	var alarm := 0.0
	var stamp := 0


## Someone to draw this frame.
class Person:
	extends RefCounted
	var key: int = 0
	var pos: Vector2
	var yaw: float = 0.0
	var pose: int = STAND
	## Walking pace, m/s (strollers).
	var speed: float = 0.0
	## Metres walked so far (picks the walk phase), for walkers.
	var walked: float = 0.0
	var look: int = 0
	var kind: StringName = &"lane"
	var child: bool = false
	var play: bool = false
	var distance: float = 0.0
	## Struck a moment ago (`strike`): they mind whoever it was.
	var alarmed: bool = false


var places: PlaceMap
## Optional: ready(Vector2) -> bool once the buildings round a point are in; solid(Vector2) ->
## bool inside (or within a step of) a building.
var ground_ready: Callable = Callable()
var solid: Callable = Callable()
## How dense against the TD-31 estimates (0 .. MAX_DENSITY; 1 as estimated, G-1061).
var density: float = 1.0
## Bus shelters as (x, z, yaw) (`StreetFurniture.Shelter`, G-930): people wait there.
var stops: PackedVector3Array = PackedVector3Array()
var _cells: Dictionary[Vector2i, Array] = {}
var _stop_spots: Dictionary[int, Array] = {}
## Spots within HOLD at the last call: key -> taken; and the hour and density then.
var _held: Dictionary[int, bool] = {}
var _held_hour: float = -100.0
var _held_density: float = -1.0
var _manners: Dictionary[int, Manner] = {}
var _stamp: int = 0
var _last_time: float = -1.0
## Everyone handed out at the last call and the walkers given then, by MEET-metre square.
var _meet: Dictionary[Vector2i, PackedVector2Array] = {}


func _init(place_map: PlaceMap) -> void:
	places = place_map


func cell_count() -> int:
	return _cells.size()


## The spots made so far (handed to the next area's field: spots depend only on the roads).
func take_cells() -> Dictionary[Vector2i, Array]:
	var out := _cells
	_cells = {}
	return out


func give_cells(cells: Dictionary[Vector2i, Array]) -> void:
	_cells = cells


## Carries on from the field of the area before: the spots, who is out near the focus and where each
## has stepped to, so nobody changes place as the area is made again round the player.
func carry_on(old: CrowdField) -> void:
	_cells = old.take_cells()
	_held = old._held
	_held_hour = old._held_hour
	_held_density = old._held_density
	_manners = old._manners
	_stamp = old._stamp
	_last_time = old._last_time


## Person `key` is struck from world point `from` and carried by `by` metres (G-1968): they stumble,
## turn to face whoever struck them and back off. Between steps.
func strike(key: int, by: Vector2, from: Vector2) -> void:
	var m: Manner = _manners.get(key)
	if m == null:
		return
	m.push = by.limit_length(STRUCK_MAX)
	m.from = from
	m.alarm = STRUCK_FOR


## Person `key` steps aside by `by` metres at a walk (the player pushes to get past). Between steps.
func step_aside(key: int, by: Vector2) -> void:
	var m: Manner = _manners.get(key)
	if m == null or m.alarm > 0.0:
		return
	m.goal = m.off + by
	m.stay = STAY


## Person `key` was moved by `by` metres (out of a vehicle): they stay there.
func shift(key: int, by: Vector2) -> void:
	var m: Manner = _manners.get(key)
	if m == null:
		return
	m.off += by
	m.goal = m.off
	m.stay = STAY


func spots(c: Vector2i) -> Array:
	if not _cells.has(c):
		var list: Array = _pavement_spots(c)
		list.append_array(_sand_spots(c))
		var base := (((c.x & 0xfffff) << 20) | (c.y & 0xfffff)) << 10
		for i in list.size():
			(list[i] as Spot).key = base | (i & 0x3ff)
		_cells[c] = list
	return _cells[c]


func _in_cell(p: Vector2, c: Vector2i) -> bool:
	return floori(p.x / cell) == c.x and floori(p.y / cell) == c.y


func _is_solid(p: Vector2) -> bool:
	return solid.is_valid() and solid.call(p) == true


func _pavement_spots(c: Vector2i) -> Array:
	var centre := (Vector2(c) + Vector2(0.5, 0.5)) * cell
	var out: Array = []
	var seen: Dictionary[int, bool] = {}
	places.segments_near(centre, cell * 0.75, func(ri: int, i: int) -> bool:
		var key := ri * 65536 + i
		if seen.has(key):
			return false
		seen[key] = true
		var road := places.roads[ri]
		if road.kind == &"service" or road.kind == &"motorway":
			return false
		# Not beside a bridge or a flyover (G-2622): the crowds stand on the ground, which under a deck is
		# a river, a railway or a road below, never the deck's own pavement.
		if road.is_raised() and maxf(road.height_at(i, 0.0), road.height_at(i, 1.0)) > RAISED_FROM:
			return false
		var kind := places.segment_kind(ri, i)
		var pk := PlaceMap.peak(kind)
		if pk <= 0.0:
			return false
		var a := road.points[i]
		var b := road.points[i + 1]
		var length := a.distance_to(b)
		if length < 1.0:
			return false
		var d := (b - a) / length
		var spacing := 100.0 / pk
		var footway := road.kind == &"footway"
		var start_clear := JUNCTION_CLEAR if i == 0 else 0.0
		var end_clear := JUNCTION_CLEAR if i == road.points.size() - 2 else 0.0
		for layer in 2:
			var j := 0
			while j * spacing < length:
				var seed_a := int(road.id & 0x7fffffff)
				# The first layer keeps the seeds the crowds always had (the same people in the same places).
				var seed_b := i * 1024 + j + layer * 0x100000
				j += 1
				var along := (j - 1 + 0.1 + AiRandom.hash3(seed_a, seed_b, 1) * 0.8) * spacing
				if along > length - end_clear or along < start_clear:
					continue
				var side := 1.0 if AiRandom.hash3(seed_a, seed_b, 2) < 0.5 else -1.0
				var offset := (AiRandom.hash3(seed_a, seed_b, 3) - 0.5) * road.width if footway else side * (road.width / 2.0 + PAVEMENT_FROM + AiRandom.hash3(seed_a, seed_b, 3) * PAVEMENT_SPREAD)
				var p := a + d * along + Vector2(-d.y, d.x) * offset
				if not _in_cell(p, c) or _on_carriageway(p, ri) or places.in_water(p) or _is_solid(p):
					continue
				var poses: Vector2 = POSES[kind]
				var roll := AiRandom.hash3(seed_a, seed_b, 4)
				var walk := roll >= poses.x and roll < poses.x + poses.y
				var room := minf(along - start_clear, length - end_clear - along)
				var stroll := minf(room, 3.0 + AiRandom.hash3(seed_a, seed_b, 5) * 6.0) if walk else 0.0
				# The whole stroll on the pavement: never into a wall or onto a carriageway (G-1141).
				if stroll > 0.0:
					stroll = _free_stroll(p, d, stroll, ri)
				var forwards := AiRandom.hash3(seed_a, seed_b, 6) < 0.5
				var s := Spot.new()
				s.pos = p
				s.kind = kind
				s.layer = layer
				s.rank = AiRandom.hash3(seed_a, seed_b, 8)
				s.look = floori(AiRandom.hash3(seed_a, seed_b, 9) * 997)
				s.speed = 0.9 + AiRandom.hash3(seed_a, seed_b, 10) * 0.5
				if walk and stroll > 1.0:
					s.pose = WALK
					s.stroll = stroll
					s.yaw = atan2(-d.x, -d.y) if forwards else atan2(d.x, d.y)
				else:
					# Standing (or talking): turned towards the road or along it.
					s.pose = TALK if roll >= poses.x + poses.y else STAND
					var towards := Vector2(d.y, -d.x) * side
					s.yaw = atan2(-towards.x, -towards.y) + (AiRandom.hash3(seed_a, seed_b, 7) - 0.5) * 2.2
				out.append(s)
				var normal := Vector2(-d.y, d.x) * side
				if s.pose == WALK and AiRandom.hash3(seed_a, seed_b, 13) < COUPLE_SHARE:
					# A couple strolling side by side, in step, the second a little further from the road.
					var mate := _companion(s, seed_a, seed_b, 14)
					mate.phase = s.look * 0.37
					s.phase = mate.phase
					mate.pose = WALK
					mate.stroll = s.stroll
					mate.yaw = s.yaw
					for step: float in [0.62, -0.62]:
						mate.pos = p + normal * step
						if _in_cell(mate.pos, c) and not _on_carriageway(mate.pos, ri) and not _is_solid(mate.pos) and not places.in_water(mate.pos) and (footway or step > 0.0 or absf(offset) - 0.62 > road.width / 2.0 + 0.6):
							# In step: both stroll as far as the shorter free walk allows.
							mate.stroll = _free_stroll(mate.pos, d, s.stroll, ri)
							if mate.stroll > 1.0:
								s.stroll = mate.stroll
								out.append(mate)
							break
				elif s.pose == TALK and AiRandom.hash3(seed_a, seed_b, 15) < GROUP_SHARE:
					# One or two others talking with them: along the pavement (away from where a child
					# would stand), then further from the road.
					var dirs: Array[Vector2] = [-d, normal]
					var others := 2 if AiRandom.hash3(seed_a, seed_b, 16) < 0.35 else 1
					var faced := false
					for o in others:
						var mate := _companion(s, seed_a, seed_b, 17 + o)
						mate.pos = p + dirs[o] * 0.85
						if not _in_cell(mate.pos, c) or _on_carriageway(mate.pos, ri) or _is_solid(mate.pos) or places.in_water(mate.pos):
							continue
						mate.pose = TALK
						var to := p - mate.pos
						mate.yaw = atan2(-to.x, -to.y)
						if not faced:
							s.yaw = atan2(to.x, to.y)
							faced = true
						out.append(mate)
				# All crowd spots are adults (children removed per project update).
		return false)
	return out


## How far (up to `stroll`) someone at `p` can walk both ways along `d` with every half metre of
## it off other carriageways and out of buildings (G-1141: a stroll from a free spot went into a
## house's wall). 0 when not even a metre is free.
func _free_stroll(p: Vector2, d: Vector2, stroll: float, own: int) -> float:
	var t := 0.5
	while t <= stroll + 0.01:
		for way: float in [1.0, -1.0]:
			var q := p + d * t * way
			if _is_solid(q) or _on_carriageway(q, own) or places.in_water(q):
				return t - 0.5 if t - 0.5 >= 1.0 else 0.0
		t += 0.5
	return stroll


## Someone with the person at `s` (same place kind and rank: they come and go together).
func _companion(s: Spot, seed_a: int, seed_b: int, salt: int) -> Spot:
	var m := Spot.new()
	m.kind = s.kind
	m.layer = s.layer
	m.rank = s.rank
	m.look = floori(AiRandom.hash3(seed_a, seed_b, 100 + salt) * 997)
	m.speed = s.speed
	m.yaw = s.yaw
	return m


## The people who may wait at a shelter (x, z, yaw), made once per shelter: STOP_PLACES that are
## on the pavement (never on a carriageway, never in a building). Adults only.
func _stop_spots_for(st: Vector3) -> Array:
	var qx := roundi(st.x * 2.0) & 0xfffff
	var qz := roundi(st.y * 2.0) & 0xfffff
	var id := (qx << 20) | qz
	if _stop_spots.has(id):
		return _stop_spots[id]
	var c := cos(st.z)
	var n := sin(st.z)
	var at: Array[Vector2] = []
	for l in STOP_PLACES:
		at.append(Vector2(st.x + l.x * c + l.y * n, st.y - l.x * n + l.y * c))
	var out: Array = []
	for i in STOP_PLACES.size():
		var p := at[i]
		if _on_carriageway(p, -1) or _is_solid(p) or places.in_water(p):
			continue
		var s := Spot.new()
		s.key = STOP_KEY | (id << 4) | i
		s.pos = p
		s.kind = STOP_KIND
		s.pose = int(STOP_PLACES[i].z)
		s.rank = (i + AiRandom.hash3(qx, qz, 20 + i) * 0.9) / STOP_PLACES.size()
		s.look = floori(AiRandom.hash3(qx, qz, 40 + i) * 997)
		if s.pose == TALK:
			# The two talking face each other (places 4 and 5).
			var to := at[i ^ 1] - p
			s.yaw = atan2(-to.x, -to.y)
		elif AiRandom.hash3(qx, qz, 60 + i) < 0.3:
			# Looking down the road for the bus.
			s.yaw = st.z + (1.0 if AiRandom.hash3(qx, qz, 80 + i) < 0.5 else -1.0) * 1.25
		else:
			s.yaw = st.z + (AiRandom.hash3(qx, qz, 80 + i) - 0.5) * 1.0
		out.append(s)
	_stop_spots[id] = out
	return out


## True on the carriageway of a road other than `own` (index).
func _on_carriageway(p: Vector2, own: int) -> bool:
	var on := [false]
	places.segments_near(p, 16.0, func(ri: int, i: int) -> bool:
		var road := places.roads[ri]
		if ri == own or road.kind == &"footway":
			return false
		var reach := road.width / 2.0 + 0.6
		if Geometry2D.get_closest_point_to_segment(p, road.points[i], road.points[i + 1]).distance_squared_to(p) < reach * reach:
			on[0] = true
		return on[0])
	return on[0]


func _sand_spots(c: Vector2i) -> Array:
	var centre := (Vector2(c) + Vector2(0.5, 0.5)) * cell
	if not places.near_beach(centre, cell):
		return []
	var out: Array = []
	var ppl := cell * cell * PlaceMap.peak(&"beach") / 1000.0
	# Two layers of groups: the first as the crowds always were, the second out as far as `density`
	# goes past 1 (G-1061).
	for layer in 2:
		var gx := c.x * 131 + layer * 7919
		var groups := roundi(ppl / 2.5 + AiRandom.hash3(c.x, c.y, 1 + layer) - 0.5)
		for g in groups:
			var h := func(k: int) -> float: return AiRandom.hash3(gx + g, c.y, 100 + k)
			var gp := Vector2(c) * cell + Vector2(h.call(1), h.call(2)) * cell
			if not places.on_sand(gp) or _is_solid(gp):
				continue
			var poses: Vector2 = POSES[&"beach"]
			var roll: float = h.call(3)
			var pose := STAND if roll < poses.x else (WALK if roll < poses.x + poses.y else SIT)
			var size := 1 + floori(float(h.call(4)) * 2.0) if pose == WALK else 1 + floori(float(h.call(4)) * float(h.call(5)) * 5.0)
			var heading: float = float(h.call(6)) * TAU
			var dir := Vector2(-sin(heading), -cos(heading))
			var stroll := 6.0 + float(h.call(7)) * 10.0 if pose == WALK else 0.0
			var walking := pose == WALK and places.on_sand(gp + dir * stroll) and places.on_sand(gp - dir * stroll) and not _is_solid(gp + dir * stroll) and not _is_solid(gp - dir * stroll)
			var rank: float = h.call(8)
			# A family on the sand: the first is an adult, the others may be children; a lone
			# sitter or a pair standing may be the cricket boy at play with someone.
			var family := size >= 2 and pose != WALK and float(h.call(11)) < 0.35
			for m in size:
				var k := func(n: int) -> float: return AiRandom.hash3(gx + g, c.y * 7 + m, 300 + n)
				var p := gp
				var yaw := heading
				if pose == WALK:
					p = gp + Vector2(dir.y, -dir.x) * m * 0.8
				else:
					var angle := TAU * m / size + float(h.call(9)) * PI
					var r := 0.0 if size == 1 else (0.75 if pose == SIT else 0.6) + float(k.call(1)) * 0.2
					p = gp + Vector2(sin(angle), cos(angle)) * r
					if size > 1:
						var to := gp - p
						yaw = atan2(-to.x, -to.y)
				if not places.on_sand(p) or _is_solid(p):
					continue
				var s := Spot.new()
				s.pos = p
				s.yaw = yaw
				s.pose = WALK if pose == WALK and walking else (STAND if pose == WALK else pose)
				s.rank = rank
				s.look = floori(float(k.call(2)) * 997)
				s.kind = &"beach"
				s.layer = layer
				s.stroll = stroll if s.pose == WALK else 0.0
				s.speed = 0.8 + float(h.call(10)) * 0.35
				s.child = false
				s.play = false
				out.append(s)
	return out


## The people to draw round `focus` at this hour, nearest first, at most `cap`. `time`: game
## seconds (strollers follow it); `avoid`: Vector3(x, z, radius) of things people keep MAKE_WAY clear
## of (vehicles, poles); `bodies`: Vector3(x, z, radius) of people on their feet who are not of the
## crowd (the player, fighters); `walking`: where the walkers are.
func people_near(focus: Vector2, hour: float, time: float, avoid: PackedVector3Array = PackedVector3Array(), bodies: PackedVector3Array = PackedVector3Array(), walking: PackedVector2Array = PackedVector2Array()) -> Array[Person]:
	var dt := clampf(time - _last_time, 0.0, 0.1) if _last_time >= 0.0 else 0.0
	_last_time = time
	_stamp += 1
	for w in walking:
		if w.distance_squared_to(focus) < near * near:
			_add_meet(w)
	var fresh := new_cells
	var out: Array[Person] = []
	var share: Dictionary[StringName, float] = {}
	# The first layer of spots out as far as `density` reaches 1, the second for what is past 1.
	var take := Vector2(clampf(density, 0.0, 1.0), clampf(density - 1.0, 0.0, MAX_DENSITY - 1.0))
	var holding := density == _held_density and absf(wrapf(hour - _held_hour, -12.0, 12.0)) <= HOLD_JUMP
	var held := _held if holding else ({} as Dictionary[int, bool])
	var hold_now: Dictionary[int, bool] = {}
	_held_hour = hour
	_held_density = density
	var c0 := floori((focus.x - radius) / cell)
	var c1 := floori((focus.x + radius) / cell)
	var r0 := floori((focus.y - radius) / cell)
	var r1 := floori((focus.y + radius) / cell)
	for col in range(c0, c1 + 1):
		for row in range(r0, r1 + 1):
			var key := Vector2i(col, row)
			if not _cells.has(key):
				if ground_ready.is_valid() and ground_ready.call((Vector2(key) + Vector2(0.5, 0.5)) * cell) != true:
					continue
				fresh -= 1
				if fresh < 0:
					continue
			for s: Spot in spots(key):
				var d := s.pos.distance_to(focus)
				if d > radius:
					continue
				if not share.has(s.kind):
					share[s.kind] = PlaceMap.people(s.kind, hour) / PlaceMap.peak(s.kind)
				var taken := s.rank < share[s.kind] * (take.x if s.layer == 0 else take.y) * (1.0 if d < near else far_share)
				if d < HOLD:
					taken = held.get(s.key, taken)
					hold_now[s.key] = taken
				if not taken:
					continue
				var person := _person_at(s, time, dt, avoid, bodies)
				person.distance = person.pos.distance_to(focus)
				out.append(person)
	if not stops.is_empty():
		var waiting := TrafficDensity.sample(STOP_WAITING, hour) * clampf(density, 0.0, MAX_DENSITY) / MAX_DENSITY
		for st in stops:
			var where := Vector2(st.x, st.y)
			if where.distance_to(focus) > radius + 5.0:
				continue
			if ground_ready.is_valid() and ground_ready.call(where) != true:
				continue
			for s: Spot in _stop_spots_for(st):
				var d := s.pos.distance_to(focus)
				if d > radius:
					continue
				var taken := s.rank < waiting * (1.0 if d < near else far_share)
				if d < HOLD:
					taken = held.get(s.key, taken)
					hold_now[s.key] = taken
				if not taken:
					continue
				var person := _person_at(s, time, dt, avoid, bodies)
				person.distance = person.pos.distance_to(focus)
				out.append(person)
	_held = hold_now
	_meet.clear()
	for person in out:
		if person.distance < near:
			_add_meet(person.pos)
	if _stamp % 60 == 0:
		for key: int in _manners.keys():
			if _manners[key].stamp < _stamp - 60:
				_manners.erase(key)
	if out.size() > cap:
		out.sort_custom(func(a: Person, b: Person) -> bool: return a.distance < b.distance)
		out.resize(cap)
	_forget(focus)
	return out


func _add_meet(p: Vector2) -> void:
	var key := Vector2i(floori(p.x / MEET), floori(p.y / MEET))
	if not _meet.has(key):
		_meet[key] = PackedVector2Array()
	_meet[key].append(p)


## Metres walked by a stroller: their own clock, `lag` metres behind it.
static func _strolled(s: Spot, time: float, lag: float) -> float:
	return time * s.speed + (s.phase if s.phase >= 0.0 else s.look * 0.37) - lag


## Puts `p` on a stroll after `distance` metres of it: out, turn, back past the spot, turn.
static func _stroll(p: Person, s: Spot, distance: float) -> void:
	var u := fposmod(distance, s.stroll * 4.0)
	var along := u if u < s.stroll else (s.stroll * 2.0 - u if u < s.stroll * 3.0 else u - s.stroll * 4.0)
	var outwards := u < s.stroll or u >= s.stroll * 3.0
	p.pos = s.pos + Vector2(-sin(s.yaw), -cos(s.yaw)) * along
	p.yaw = s.yaw if outwards else s.yaw + PI
	p.walked = distance


func _person_at(s: Spot, time: float, dt: float, avoid: PackedVector3Array, bodies: PackedVector3Array) -> Person:
	var p := Person.new()
	p.key = s.key
	p.pos = s.pos
	p.yaw = s.yaw
	p.pose = s.pose
	p.look = s.look
	p.kind = s.kind
	p.child = s.child
	p.play = s.play
	p.speed = s.speed
	var strolls := s.pose == WALK and s.stroll > 0.0
	var m: Manner = _manners.get(s.key)
	if m == null:
		m = Manner.new()
		_manners[s.key] = m
		m.stamp = _stamp
		if strolls:
			_stroll(p, s, _strolled(s, time, 0.0))
		m.yaw = p.yaw
		# Not there before: they are clear of whatever stands at their spot from the start.
		m.off = _room_from(p.pos, avoid, MAKE_WAY) + _room_from(p.pos, bodies, BODY)
		m.goal = m.off
		m.stay = STAY if m.off != Vector2.ZERO else 0.0
		p.pos += m.off
		return p
	if m.stamp < _stamp - 1:
		# Away for a while: out of sight, so straight back on their spot.
		m.off = Vector2.ZERO
		m.goal = Vector2.ZERO
		m.alarm = 0.0
		m.push = Vector2.ZERO
	m.stamp = _stamp
	m.alarm = maxf(0.0, m.alarm - dt)
	p.alarmed = m.alarm > 0.0
	if strolls:
		_stroll(p, s, _strolled(s, time, m.lag))
		var way := Vector2(-sin(p.yaw), -cos(p.yaw))
		var blocked := m.alarm <= 0.0 and _someone_ahead(p.pos + m.off, way, bodies)
		m.wait = m.wait + dt if blocked else 0.0
		if m.alarm > 0.0 or blocked or absf(angle_difference(m.yaw, p.yaw)) > 0.6:
			# Held up, or still turning at the end of the walk: the walk waits for them.
			m.lag += s.speed * dt
			if m.wait > STROLL_WAIT:
				m.wait = 0.0
				var u := fposmod(_strolled(s, time, m.lag), s.stroll * 4.0)
				m.lag += u - (s.stroll * 2.0 - u)
			_stroll(p, s, _strolled(s, time, m.lag))
			p.speed = 0.0
	var at := p.pos + m.off
	var moving := Vector2.ZERO
	if m.push != Vector2.ZERO:
		# The blow carries them, dying away.
		moving = m.push * minf(1.0, dt * 5.0)
		m.push -= moving
		if m.push.length() < 0.04:
			m.push = Vector2.ZERO
			# ... and then a step or two back from whoever struck them.
			var away := at - m.from
			m.goal = m.off + (away.normalized() if away.length() > 0.05 else Vector2.RIGHT) * STRUCK_BACK
			m.stay = STAY + m.alarm
	else:
		var want := _room_from(at, avoid, MAKE_WAY) + _room_from(at, bodies, BODY)
		if want != Vector2.ZERO and want.dot(m.last) < 0.0 and m.stay > STAY - 1.0:
			# Between two things, no room to be clear of both: they stand, rather than tremble.
			want = Vector2.ZERO
			m.goal = m.off
			m.stay = STAY
		elif want != Vector2.ZERO:
			m.last = want
			m.goal = m.off + want
			m.stay = STAY
		elif m.stay > 0.0:
			if not _near_any(at, bodies, CLEAR_OF) and not _near_any(p.pos, bodies, CLEAR_OF):
				m.stay -= dt
		elif m.off != Vector2.ZERO and _room_from(p.pos, avoid, MAKE_WAY) == Vector2.ZERO:
			m.goal = Vector2.ZERO
		moving = (m.goal - m.off).limit_length((STEP_PACE if want != Vector2.ZERO else BACK_PACE) * dt)
	if moving != Vector2.ZERO and _is_solid(at + moving):
		moving = Vector2.ZERO
		m.push = Vector2.ZERO
		m.goal = m.off
	m.off += moving
	p.pos += m.off
	var turn_to := p.yaw
	if m.alarm > 0.0:
		# The stumble first, the way they were going; then round to face the attacker.
		turn_to = m.yaw
		if m.alarm < STRUCK_FOR - STRUCK_STUMBLE:
			var to := m.from - p.pos
			turn_to = atan2(-to.x, -to.y)
	elif (m.goal - m.off).length() > 0.3 and moving != Vector2.ZERO:
		turn_to = atan2(-moving.x, -moving.y)
	m.yaw = rotate_toward(m.yaw, turn_to, TURN * dt) if dt > 0.0 else m.yaw
	p.yaw = m.yaw
	return p


## The step that takes someone at `p` out of every circle of `things` widened by `room`.
static func _room_from(p: Vector2, things: PackedVector3Array, room: float) -> Vector2:
	var at := p
	for o in things:
		var c := Vector2(o.x, o.y)
		var reach := o.z + room
		var d := at.distance_to(c)
		if d < reach:
			at = c + ((at - c) * (reach / d) if d > 0.001 else Vector2(reach, 0.0))
	return at - p


static func _near_any(p: Vector2, things: PackedVector3Array, within: float) -> bool:
	for o in things:
		if p.distance_squared_to(Vector2(o.x, o.y)) < within * within:
			return true
	return false


## Somebody (the player, a fighter, a walker, one of the crowd) stands in the way of a stroller at
## `p` walking `way`.
func _someone_ahead(p: Vector2, way: Vector2, bodies: PackedVector3Array) -> bool:
	for b in bodies:
		if _in_way(Vector2(b.x, b.y) - p, way):
			return true
	var c := Vector2i(floori(p.x / MEET), floori(p.y / MEET))
	for x in range(c.x - 1, c.x + 2):
		for y in range(c.y - 1, c.y + 2):
			var key := Vector2i(x, y)
			if _meet.has(key):
				for q in _meet[key]:
					if _in_way(q - p, way):
						return true
	return false


static func _in_way(r: Vector2, way: Vector2) -> bool:
	var ahead := r.dot(way)
	return ahead > 0.25 and ahead < STOP_AHEAD and absf(r.x * way.y - r.y * way.x) < STOP_SIDE


func _forget(focus: Vector2) -> void:
	if _stop_spots.size() > 400:
		_stop_spots.clear()
	if _cells.size() < 600:
		return
	for key: Vector2i in _cells.keys():
		if ((Vector2(key) + Vector2(0.5, 0.5)) * cell).distance_to(focus) > radius * 4.0:
			_cells.erase(key)
