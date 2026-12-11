## The wanted level (port of `combat/src/Wanted.ts`: the TD-27 base, TD-28 heat before stars and
## police crews from `agent/police-tuning`, and the TD-30 `carjacking` crime from
## `agent/carjacking`). 0 (not wanted) to 5 stars. Crimes add heat points; stars follow from the
## points, with a minimum for the worse crimes. Street incidents add only part of a star and cool
## off while not wanted; once wanted each adds more; one a police unit sees gives a star at once.
## The level climbs one star at a time (owner, 8 Dec 2026, G-1383: "it jumps to 5 stars"): one
## incident raises at most one, `RISE_GAP` seconds pass between rises, and heat is never banked past
## the next star's threshold, so a worse crime or a burst cannot queue up several.
## The level drops a star at a time once no unit has seen the player for a while; at low levels
## an officer beside a player who keeps still arrests them. Every number is a game-design
## estimate. Events are Dictionaries {type: raised|lowered|busted, ...}, also emitted as signals.
class_name Wanted
extends RefCounted

signal raised(stars: int, crime: String)
signal lowered(stars: int)
signal busted(stars: int, fine: int)

const MAX_STARS := 5
## Heat points at which each level starts (index = stars).
const STAR_AT: Array[float] = [0.0, 1.0, 5.0, 12.0, 22.0, 35.0]
## Seconds after a rise before the next one (index = stars now): five stars take at least 107 s of
## crime. The first star is at once.
const RISE_GAP: Array[float] = [0.0, 12.0, 20.0, 30.0, 45.0, 0.0]
## Heat lost per second while not wanted (about a point per 33 s).
const HEAT_COOL := 0.03
## Per crime: points, points_wanted (instead, once wanted; -1: same), min_stars,
## witnessed_stars (-1: none), every (seconds before the same crime counts again).
const CRIMES := {
	# Owner, 10 Dec 2026: "if I pick the gun it arises at once; only after I kill a couple of people". A
	# shot is a little heat, never a star by itself.
	"gunfire": {"points": 0.05, "points_wanted": 0.5, "min_stars": 0, "witnessed_stars": -1, "every": 3.0},
	# Street incidents (TD-28): no star by themselves.
	"pedestrianInjured": {"points": 0.45, "points_wanted": 1.0, "min_stars": 0, "witnessed_stars": 1, "every": 0.0},
	"pedestrianAssaulted": {"points": 0.3, "points_wanted": 0.5, "min_stars": 0, "witnessed_stars": 1, "every": 2.0},
	# G-1601: cash picked up off a knocked-down tough, reported only when someone saw it: a little heat,
	# a star when the police see it.
	"looting": {"points": 0.35, "points_wanted": 0.5, "min_stars": 0, "witnessed_stars": 1, "every": 3.0},
	# A death: heat; two deaths soon after make a star, then each death while wanted is worth more.
	# (Owner, 10 Dec 2026: the first death is not yet a star; the second, soon after, is.)
	"pedestrianKilled": {"points": 0.55, "points_wanted": 2.5, "min_stars": 0, "witnessed_stars": -1, "every": 0.0},
	# Taking a parked or empty vehicle (owner, 28 Nov, G-720; was a star when seen, 27 Nov): never a
	# star and no heat while not wanted; once wanted it still adds heat. See THEFT.
	"vehicleTheft": {"points": 0.0, "points_wanted": 1.0, "min_stars": 0, "witnessed_stars": -1, "every": 0.0},
	"policeCarRammed": {"points": 2.0, "points_wanted": -1.0, "min_stars": 1, "witnessed_stars": -1, "every": 3.0},
	"policeCarShot": {"points": 2.0, "points_wanted": -1.0, "min_stars": 1, "witnessed_stars": -1, "every": 2.0},
	"officerAssaulted": {"points": 4.0, "points_wanted": -1.0, "min_stars": 2, "witnessed_stars": -1, "every": 1.0},
	"officerDown": {"points": 10.0, "points_wanted": -1.0, "min_stars": 3, "witnessed_stars": -1, "every": 0.0},
	# TD-30: a vehicle taken from traffic, its driver pulled out. Two in a row make two stars.
	"carjacking": {"points": 3.0, "points_wanted": -1.0, "min_stars": 1, "witnessed_stars": -1, "every": 0.0},
	# G-615: a bus taken from its driver with its passengers aboard: a carjacking and a little more
	# (one is a star, a bus and a car in a row make two).
	"busHijack": {"points": 4.5, "points_wanted": -1.0, "min_stars": 1, "witnessed_stars": -1, "every": 0.0},
	# G-917: a gun taken from the rack of a police station. It happens in the station's own yard,
	# so it always counts (no witness rule) and is worth two stars: one at once, the second with the
	# next offence (G-1383) (police cars and officers on foot; armed units only from ARMED_FROM, and jobs refused from JOBS_BLOCKED_FROM).
	"policeArmouryTheft": {"points": 5.0, "points_wanted": -1.0, "min_stars": 2, "witnessed_stars": -1, "every": 0.0},
}
## Stealing a vehicle (owner, 28 Nov 2026, G-720: "when I steal any car or auto, police arrive
## immediately"). One table to tune. While not wanted, a theft is counted (its CRIMES row, so the
## star it gives) only when `police` is true and a police unit sees the player at that moment
## (at once), or when `witness` is true and a bystander saw it (`passengers`: the bus's passengers
## count): they shout, and after WITNESS_REPORT_AFTER seconds the star arrives unless the player is
## more than WITNESS_ESCAPE metres from the scene by then. Already wanted: counted at once as before.
const THEFT := {
	"vehicleTheft": {"police": false, "witness": false, "passengers": false},
	"carjacking": {"police": true, "witness": true, "passengers": false},
	"busHijack": {"police": true, "witness": true, "passengers": true},
}
const WITNESS_REPORT_AFTER := 20.0
const WITNESS_ESCAPE := 150.0
## Seconds unseen before the level drops one star (index = stars).
const LOSE_AFTER: Array[float] = [0.0, 30.0, 40.0, 55.0, 70.0, 85.0]
const SIGHT_CAR := 70.0
const SIGHT_OFFICER := 45.0
const BUST_UP_TO := 2
const BUST_RANGE := 3.2
const STILL_BELOW := 0.6
const BUST_AFTER := 2.0
const BUST_FINE: Array[int] = [0, 500, 1000, 2000, 3500, 5000]
## Cars and officers on foot by level: `PoliceResponse` (G-1012; were 3 cars and 4 officers at most:
## the owner, 4 Dec 2026, "at five stars many police must come").
const CARS: Array[int] = PoliceResponse.CARS
const OFFICERS: Array[int] = PoliceResponse.OFFICERS
const ARMED_FROM := 3
const RAM_FROM := 3
const JOBS_BLOCKED_FROM := 2
## Officers on foot are ordinary Combat enemies in groups named after their car.
const POLICE_GROUP := "police:"

var points := 0.0
var stars := 0
var unseen_for := 0.0
var seen := false
var held_for := 0.0
## Seconds since a crime last raised the level (INF: none since it was set).
var since_rise := INF
var _since: Dictionary = {}


static func stars_for(heat: float) -> int:
	var s := 0
	for i in range(1, MAX_STARS + 1):
		if heat >= STAR_AT[i]:
			s = i
	return s


## {cars, officers, armed, ram} at a level.
static func police_units(level: float) -> Dictionary:
	var s := clampi(floori(level), 0, MAX_STARS)
	return {"cars": CARS[s], "officers": OFFICERS[s], "armed": s >= ARMED_FROM, "ram": s >= RAM_FROM}


static func jobs_allowed(level: int) -> bool:
	return level < JOBS_BLOCKED_FROM


## Getting into `vehicle` ({id, kind}) is a theft: not the player's own (`own` ids), not a kind
## the current job or story step asks for, not already taken. `taken`: set (id -> true).
static func is_vehicle_theft(vehicle: Dictionary, own: Array, allowed_kinds: Array, taken: Dictionary) -> bool:
	if own.has(vehicle["id"]) or taken.has(vehicle["id"]):
		return false
	return not allowed_kinds.has(vehicle["kind"])


static func is_police_group(group: String) -> bool:
	return group.begins_with(POLICE_GROUP)


## A car's crew after a look at the officers it let out (TD-28): those who died are gone for good.
## Returns {crew, out}; crew 0 means the car is abandoned.
static func crew_left(crew: int, out: int, living_out: int) -> Dictionary:
	var living := maxi(0, mini(out, living_out))
	return {"crew": maxi(0, crew - (out - living)), "out": living}


## How many of a car's living crew get out: never more than it has, nor than the level allows.
static func officers_to_deploy(crew: int, level: int, living_on_foot: int) -> int:
	return maxi(0, mini(crew, int(police_units(level)["officers"]) - living_on_foot))


## Whether a report counts as witnessed (TD-28, `Police.report`): only crimes that have a
## witnessed minimum, and only when a police unit can see the player at that moment.
static func witnessed(crime: String, police_sees_player: bool) -> bool:
	return int(CRIMES[crime]["witnessed_stars"]) >= 0 and police_sees_player


## What a theft does now (THEFT, G-720): &"now" (count it at once, seen by the police when
## `police_sees`), &"later" (a witness report after WITNESS_REPORT_AFTER) or &"none".
static func theft_outcome(crime: String, stars_now: int, police_sees: bool, bystanders: bool, passengers: int) -> StringName:
	var rule: Dictionary = THEFT.get(crime, {"police": true, "witness": true, "passengers": false})
	if stars_now > 0:
		return &"now"
	if police_sees and bool(rule["police"]):
		return &"now"
	if bool(rule["witness"]) and (bystanders or (bool(rule["passengers"]) and passengers > 0)):
		return &"later"
	return &"none"


## Count a crime. Returns the "raised" event, or {} when the level did not rise.
func report(crime: String, was_witnessed: bool = false) -> Dictionary:
	var rule: Dictionary = CRIMES[crime]
	if _since.has(crime) and float(_since[crime]) < float(rule["every"]):
		return {}
	_since[crime] = 0.0
	var before := stars
	var wanted_points: float = rule["points_wanted"]
	points += wanted_points if before > 0 and wanted_points >= 0.0 else float(rule["points"])
	var min_stars: int = rule["min_stars"]
	if was_witnessed:
		min_stars = maxi(min_stars, maxi(0, int(rule["witnessed_stars"])))
	if stars < MAX_STARS:
		# A crime with a minimum above the level is worth the whole next step, never more.
		var next := STAR_AT[stars + 1]
		if min_stars > stars:
			points = maxf(points, next)
		if points >= next and since_rise >= RISE_GAP[stars]:
			stars += 1
			since_rise = 0.0
	points = clampf(points, STAR_AT[stars], STAR_AT[mini(stars + 1, MAX_STARS)])
	unseen_for = 0.0
	if stars > before:
		raised.emit(stars, crime)
		return {"type": "raised", "stars": stars, "crime": crime}
	return {}


func set_level(level: float) -> void:
	stars = clampi(floori(level), 0, MAX_STARS)
	points = STAR_AT[stars]
	unseen_for = 0.0
	held_for = 0.0
	since_rise = INF


func clear() -> void:
	set_level(0)
	seen = false
	_since.clear()


## Advance the timers. `sight_seen`: a unit has a clear view; `held`: an officer is within
## BUST_RANGE of a player on foot keeping still; `responding`: the police have not reached the
## reported crime yet. Returns the event, or {}.
func update(dt: float, sight_seen: bool, held: bool, responding: bool = false) -> Dictionary:
	for crime: String in _since:
		_since[crime] = float(_since[crime]) + dt
	since_rise += dt
	seen = stars > 0 and sight_seen
	if stars == 0:
		points = maxf(0.0, points - HEAT_COOL * dt)
		unseen_for = 0.0
		held_for = 0.0
		return {}
	if held and stars <= BUST_UP_TO:
		held_for += dt
		if held_for >= BUST_AFTER:
			var level := stars
			clear()
			busted.emit(level, BUST_FINE[level])
			return {"type": "busted", "stars": level, "fine": BUST_FINE[level]}
	else:
		held_for = 0.0
	if seen:
		unseen_for = 0.0
		return {}
	if responding:
		return {}
	unseen_for += dt
	if unseen_for < LOSE_AFTER[stars]:
		return {}
	stars -= 1
	points = STAR_AT[stars]
	unseen_for = 0.0
	lowered.emit(stars)
	return {"type": "lowered", "stars": stars}
