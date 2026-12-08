class_name PoliceBikes
extends RefCounted
## Police motorbikes in a chase (decision G-1501; the owner's request of 8 Dec 2026: "police on
## bikes joining the chase at three stars and more, coming from different directions, not only
## behind"). Pure rules, read by `PoliceBikesWiring`:
## - **How many**: `BIKES` by stars (none below `FROM_STARS`), within the preset's `CAP` (Low 1,
##   Medium 2, High 3; their own budget, so the cars' and officers' preset values stay as they are).
## - **From where**: each new bike starts out of sight `SPAWN_NEAR`-`SPAWN_FAR` m from the player in
##   the *sector* (ahead, right, behind, left of the way the player is going) that the bikes and cars
##   already out use least, ahead and the sides before behind (`pick_sector`); a bike that starts
##   ahead rides at the point the player is heading for (`goal`), so it comes head-on or across. A
##   start must have a short way by road to the player (`route_ok`): a one-way street could otherwise
##   take a new bike hundreds of metres off the other way, never to be seen.
## - **Off the bike**: when the player is stopped or on foot within `DISMOUNT_WITHIN`, the rider gets
##   off as an officer on foot (an ordinary `Combat` enemy in a "police:" group: a gun from three
##   stars, counted in the preset's officers on foot); when the player gets well away again in a
##   vehicle (`REMOUNT_BEYOND`), a living rider gets back on. A bike whose rider died is left.
## Every number is a game-design estimate.

const FROM_STARS := 3
const BIKES: Array[int] = [0, 0, 0, 1, 2, 3]
## Bikes out at once at most by quality preset (Low, Medium, High).
const CAP: Array[int] = [1, 2, 3]
const SPAWN_NEAR := 70.0
const SPAWN_FAR := 150.0
const SPAWN_CLEAR := 55.0
const SPAWN_EVERY := 6.0
## A bike is quicker than the police car at five stars (20 m/s) and turns tighter.
const TOP_SPEED := 21.0
const DISMOUNT_WITHIN := 14.0
const REMOUNT_BEYOND := 90.0
## Seconds of the player's travel a bike from ahead aims in front of them (at most `LEAD_MAX` m).
const LEAD_TIME := 2.5
const LEAD_MAX := 45.0
## A bike this far from the player and the last sighting is taken away (metres).
const RECYCLE_BEYOND := 260.0
const GROUP := "police:m"

## The way by road from a new bike to the player is at most `DETOUR` times the straight line, or the
## straight line and `DETOUR_FREE` m (a corner or two round a block). Searched over `ROUTE_SEARCH`
## nodes at most, `SPAWN_TRIES` starts per dispatch (main-thread cost); none good: again in a second.
const DETOUR := 1.8
const DETOUR_FREE := 90.0
const ROUTE_SEARCH := 600
const SPAWN_TRIES := 3
## A bike with no way to the player for this long is taken away out of sight (seconds).
const STUCK_FOR := 6.0

## Sectors round the player's way of travel.
const AHEAD := 0
const RIGHT := 1
const BEHIND := 2
const LEFT := 3
## The order a new bike prefers when sectors are used equally: ahead, then the sides, then behind.
const PREFERENCE: Array[int] = [AHEAD, LEFT, RIGHT, BEHIND]


## Bikes the level brings within the preset's cap.
static func wanted(stars: int, preset: int) -> int:
	var s := clampi(stars, 0, BIKES.size() - 1)
	return mini(BIKES[s], CAP[clampi(preset, 0, CAP.size() - 1)])


## Which sector `p` is in, seen from `player` going along `dir` (unit; zero: north, -Z).
static func sector(player: Vector2, dir: Vector2, p: Vector2) -> int:
	var f := dir if dir.length() > 0.01 else Vector2(0.0, -1.0)
	var d := p - player
	if d.length() < 0.01:
		return AHEAD
	var ahead := d.dot(f)
	# Right of travel: +X when going north (-Z).
	var right := d.dot(Vector2(-f.y, f.x))
	if absf(ahead) >= absf(right):
		return AHEAD if ahead >= 0.0 else BEHIND
	return RIGHT if right >= 0.0 else LEFT


## The sector a new bike should come from: the least used, in `PREFERENCE` order on a tie.
## `used[k]`: units (bikes and cars) already in sector k.
static func pick_sector(used: Array[int]) -> int:
	var best := PREFERENCE[0]
	var least := 1 << 30
	for k in PREFERENCE:
		var n := used[k] if k < used.size() else 0
		if n < least:
			least = n
			best = k
	return best


## A spawn among `candidates` (road nodes, world metres) for sector `want`: in the ring
## SPAWN_NEAR-SPAWN_FAR, at least SPAWN_CLEAR from the player, hidden from them (`hidden(p) -> bool`,
## invalid: all hidden). Returns the index, or -1. Falls back to any sector, then to a seen spot.
static func choose_spawn(candidates: PackedVector2Array, player: Vector2, dir: Vector2, want: int, hidden: Callable, rng: RandomNumberGenerator) -> int:
	var in_sector: Array[int] = []
	var any: Array[int] = []
	for i in candidates.size():
		var d := candidates[i].distance_to(player)
		if d < SPAWN_NEAR or d > SPAWN_FAR or d < SPAWN_CLEAR:
			continue
		any.append(i)
		if sector(player, dir, candidates[i]) == want:
			in_sector.append(i)
	var hidden_pick := _hidden_pick(in_sector, candidates, hidden, rng)
	if hidden_pick < 0:
		hidden_pick = _hidden_pick(any, candidates, hidden, rng)
	if hidden_pick >= 0:
		return hidden_pick
	# Nothing hidden (open ground): one in the sector if any, still beyond SPAWN_CLEAR.
	var pool := in_sector if not in_sector.is_empty() else any
	return pool[rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else -1


static func _hidden_pick(pool: Array[int], candidates: PackedVector2Array, hidden: Callable, rng: RandomNumberGenerator) -> int:
	for attempt in mini(10, pool.size()):
		var pick := pool[rng.randi_range(0, pool.size() - 1)]
		if not hidden.is_valid() or bool(hidden.call(candidates[pick])):
			return pick
	return -1


## Whether a start whose road way to the player is `route_m` long, `crow_m` away in a straight line,
## brings the bike to them soon enough.
static func route_ok(route_m: float, crow_m: float) -> bool:
	return route_m <= maxf(crow_m * DETOUR, crow_m + DETOUR_FREE)


## Where a bike rides: at the player, or, coming from ahead or across, at the point the player is
## heading for (`vel` m/s), so it meets them instead of falling in behind.
static func goal(bike: Vector2, player: Vector2, vel: Vector2) -> Vector2:
	if vel.length() < 2.0:
		return player
	var dir := vel.normalized()
	if (bike - player).dot(dir) <= 0.0:
		return player
	var lead := vel * LEAD_TIME
	if lead.length() > LEAD_MAX:
		lead = lead.normalized() * LEAD_MAX
	# Never aim past the bike itself: once it is level with the player it turns onto them.
	var ahead := (bike - player).dot(dir)
	if lead.length() > ahead:
		lead = dir * maxf(0.0, ahead * 0.5)
	return player + lead


## The rider gets off: the player stopped or on foot, near enough.
static func should_dismount(distance: float, player_stopped: bool) -> bool:
	return player_stopped and distance <= DISMOUNT_WITHIN


## A living rider on foot gets back on: the player drives away well beyond reach.
static func should_remount(distance: float, player_in_vehicle: bool, player_speed: float) -> bool:
	return player_in_vehicle and player_speed > 4.0 and distance >= REMOUNT_BEYOND
