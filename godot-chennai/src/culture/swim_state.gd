class_name SwimState
extends RefCounted
## The swimming rules for one swimmer (G-484, changed by G-2451…G-2453), pure logic:
## - **where:** any swimmable water `SwimWater` knows: the sea (no rope line unless `sea_limit` is
##   set; only the world's edge holds the swimmer back), rivers, canals and streams inside their
##   banks, ponds, lakes and reservoirs inside their edge. A move past a limit is slid back to it;
## - **tiring:** swimming uses stamina (`stamina_seconds` of moving, treading water costs
##   `idle_drain` of that). Below `low_energy` the swimmer is warned once (`low_energy`);
## - **drowning:** at zero the swimmer is exhausted (`exhausted`): no more strokes, only a struggle at
##   `struggle_speed`; within `rescue_reach` of the shore it can still get out (by the button or by
##   struggling onto the bank); after `drown_seconds` it drowns (`drowned`). What dying means is the
##   game's death path, not this class's: the wiring sends the player there;
## - **resting:** stamina comes back on land in `recover_seconds`.
## The wiring turns a swimmer's request into a world step with `move`; this class knows no nodes.

signal low_energy
signal exhausted
signal drowned(point: Vector2)
signal reached_shore(point: Vector2)

## How far past the shore the swimmer is put when getting out, metres.
const LAND_STEP := 1.8

var rules: CultureData.Swim
var water: SwimWater
## Whether the last step was in the monsoon flood (`move`).
var _in_flood := false
var swimming: bool = false
## Out of stamina and struggling: the drowning clock runs.
var struggling: bool = false
## Seconds left before a struggling swimmer drowns.
var drown_left: float = 0.0
## 1 full, 0 empty.
var stamina: float = 1.0
## The last answer for the swimmer's place (for the HUD and the figure).
var here: SwimWater.Sample = null

var _low_warned: bool = false


static func make(swim_rules: CultureData.Swim, swim_water: SwimWater) -> SwimState:
	var s := SwimState.new()
	s.rules = swim_rules
	s.water = swim_water
	return s


## True below the low-energy share while swimming (the plate turns red).
func low() -> bool:
	return stamina < rules.low_energy


## Can the player get in from `point` (on land)? The sample of the water to enter, or null:
## water within `entry_reach` of the shore, not forbidden, not tired out.
func entry(point: Vector2) -> SwimWater.Sample:
	if swimming or stamina < rules.min_entry_stamina or water.forbidden(point):
		return null
	var s := water.sample(point)
	if s != null and s.kind == &"flood":
		# Standing in the flood: deep enough to swim where the player is (G-2457).
		return s if s.depth > 0.0 else null
	if s == null or s.depth > 0.0 or -s.depth > rules.entry_reach or not s.has_shore():
		return null
	return s


## Already in the water at `point` on foot (a pool walked into, a deep flood, a gap in a bank;
## G-2458): the sample when swimming should start there by itself, else null. The wiring checks
## the feet are at the water's surface (not on a bridge or a causeway above it).
func wet_entry(point: Vector2) -> SwimWater.Sample:
	if swimming or stamina < rules.min_entry_stamina or water.forbidden(point):
		return null
	var s := water.sample(point)
	if s == null:
		return null
	if s.kind == &"flood":
		var auto := (rules.flood_auto_depth - rules.flood_swim_depth) * rules.flood_scale
		return s if s.depth >= auto else null
	return s if s.depth >= rules.auto_depth else null


## Starts swimming where the player already is (after `wet_entry`). Returns the point.
func begin_here(point: Vector2) -> Vector2:
	if wet_entry(point) == null:
		return Vector2.INF
	here = water.sample(point)
	_in_flood = here != null and here.kind == &"flood"
	swimming = true
	struggling = false
	drown_left = 0.0
	_low_warned = low()
	return point


## Gets in at `point` (on land): the swimmer starts one metre inside the water. Returns the world
## point to start from, or Vector2.INF when the water is not reachable.
func begin(point: Vector2) -> Vector2:
	var s := entry(point)
	if s == null:
		return Vector2.INF
	# One metre in; a narrow corner of a pond may need less.
	var start := Vector2.INF
	for step: float in [1.0, 0.6, 0.3]:
		var p := s.shore + s.inward * step
		var at := water.sample(p)
		if at != null and at.depth > 0.0:
			start = p
			here = at
			_in_flood = at.kind == &"flood"
			break
	if is_inf(start.x):
		return Vector2.INF
	swimming = true
	struggling = false
	drown_left = 0.0
	_low_warned = low()
	return start


## True when the swimmer at `point` can get out by the button: near enough to a shore it knows,
## `exit_reach` normally and `rescue_reach` while struggling.
func can_leave(point: Vector2) -> bool:
	if not swimming:
		return false
	var s := water.sample(point)
	if s == null or s.depth <= 0.0:
		return true
	if not s.has_shore():
		return false
	return s.depth <= (rules.rescue_reach if struggling else rules.exit_reach)


## One step of `dt` seconds from `from` wanting to go `want` (unit or shorter vector, world
## metres per second share of the swim speed). Returns where the swimmer ends up; sets `swimming`
## false when the swimmer gets out (on the shore it ends on) or drowns (`drowned`, where it was).
func move(from: Vector2, want: Vector2, dt: float) -> Vector2:
	if not swimming:
		return from
	var moving := want.length() > 0.1
	var drain := (1.0 if moving else rules.idle_drain) / maxf(1.0, rules.stamina_seconds)
	stamina = maxf(0.0, stamina - drain * dt)
	if low() and not _low_warned:
		_low_warned = true
		low_energy.emit()
	if stamina <= 0.0 and not struggling:
		struggling = true
		drown_left = rules.drown_seconds
		exhausted.emit()
	var step := Vector2.ZERO
	if moving:
		var pace := rules.struggle_speed if struggling else rules.speed
		step = want.limit_length(1.0) * pace * dt
	var to := _limited(from + step)
	here = water.sample(to)
	if here == null or here.depth <= 0.0:
		return _get_out(to)
	# The flood went down under the swimmer: out on the nearest shore, or where they are if nothing
	# is left there to swim in (19 Dec 2026: after the rain a swimmer stayed in the river's edge water
	# at St Andrews Bridge and could not reach a vehicle).
	var was_flood := _in_flood
	_in_flood = here.kind == &"flood"
	if was_flood and not _in_flood and here.depth <= rules.exit_reach:
		return _get_out(to, not here.has_shore())
	# Close to the shore and heading for it: out of the water (a struggling swimmer from further).
	var reach := rules.rescue_reach if struggling else 0.9
	if moving and here.has_shore() and here.depth < reach and want.normalized().dot(here.inward) < -0.3:
		return _get_out(to)
	if struggling:
		drown_left -= dt
		if drown_left <= 0.0:
			return _drown(to)
	return to


## Gets out where the swimmer is: on the nearest shore, a little way up the bank (the bank's stone
## bund, 0.55 m high, is stepped over by the ground's own step rule). The wiring offers it only
## where `can_leave` says so.
func leave(from: Vector2) -> Vector2:
	return _get_out(from)


func _get_out(near: Vector2, in_place: bool = false) -> Vector2:
	_in_flood = false
	var s := water.sample(near)
	var out := near
	if not in_place and s != null and s.has_shore():
		out = s.shore - s.inward * LAND_STEP
	swimming = false
	struggling = false
	drown_left = 0.0
	here = null
	reached_shore.emit(out)
	return out


func _drown(at: Vector2) -> Vector2:
	swimming = false
	struggling = false
	drown_left = 0.0
	here = null
	# The body that wakes at the hospital is rested.
	stamina = 1.0
	_low_warned = false
	drowned.emit(at)
	return at


## The point itself, or the nearest point inside the limits.
func _limited(to: Vector2) -> Vector2:
	to = water.inside_bounds(to)
	var s := water.sample(to)
	if s == null:
		return to
	if s.kind == &"flood":
		return to
	if s.kind == &"sea":
		if rules.sea_limit <= 0.0:
			return to
		var out := s.depth - rules.sea_limit
		if out > 0.0 and s.has_shore():
			return to - s.inward * out
		return to
	# A river or a pond: stay inside the banks by the margin.
	if s.has_shore() and s.depth < rules.bank_margin and s.depth > -rules.bank_margin * 6.0:
		return to + s.inward * (rules.bank_margin - s.depth)
	return to


## On land, resting: stamina comes back.
func rest(dt: float) -> void:
	if not swimming:
		stamina = minf(1.0, stamina + dt / maxf(1.0, rules.recover_seconds))
		if not low():
			_low_warned = false


## True when the sea's rope line, not the bank, is what holds the swimmer back at `point`.
func at_rope(point: Vector2) -> bool:
	if rules.sea_limit <= 0.0:
		return false
	var s := water.sample(point)
	return s != null and s.kind == &"sea" and s.depth >= rules.sea_limit - 0.5


## True when the world's edge holds the swimmer back at `point`.
func at_edge(point: Vector2) -> bool:
	return water.near_edge(point, 0.6)
