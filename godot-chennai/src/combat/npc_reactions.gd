class_name NpcReactions
extends RefCounted
## How a person reacts to being hurt, the same everywhere in the game (decision G-884, death G-1010):
## street walkers and crowd adults (`StreetReactions`), platform passengers (`Railway.strike_crowd`)
## and the fighters (`CombatWiring`). Pure logic, no nodes: the callers draw and voice what it decides.
##
## - **Hit outcome** (a band): &"flinch" (rocks, keeps their feet), &"stagger" (reels a step back),
##   &"fall" (knocked off the feet, lies `LIE` s, gets up), &"ko" (knocked out or wounded: lies
##   `KO_LIE` s, then gets up) and &"dead" (G-1010, the owner's playtest of 4 Dec 2026: "civilians hit
##   only make a sound and get up"): the person lies still, stays a while as a body and fades
##   (`NpcRules.BODY_STAY`); nothing graphic is ever shown. Each person has their own health
##   (`NpcRules.health_of`: by age, tougher for labourers and guards); blows, bullets and vehicles
##   wear it down. A beating that empties it knocks them down the first time (they get up with
##   `NpcRules.DOWN_RECOVER_SHARE` of it and stay that hurt for `NpcRules.DOWN_MEMORY` s) and kills
##   them the next; a gun that empties it kills at once, a round that does not makes them reel
##   and run, hurt (`STAGGER`: only the dead fall to a gun, G-1160);
##   a vehicle kills from `VEHICLE_KILL_FROM` m/s, or when its blow empties what is left. Someone
##   only shaken and left alone for `HEAL_AFTER` s is fresh again.
##   Enemies go by the fight's own heavy and counter flags (`enemy_band`).
## - **Voice kind**: `PAIN` (a grunt), `PANIC` (a yelp or scream), `SHOUT` (a bystander's or a
##   fighter's shout), `DOWN` (a knockout or death groan), `EFFORT` (an attacker's grunt). The
##   voice's pitch follows the person (`voice_pitch`: sex and age from the cast data).
## - **Flee and panic**: how long the struck person and the people round them run (`flee_seconds`).
## - **Witness shout**: whether someone near by shouts at the attacker (`witness_shouts`).
## Children are never given to these rules (`FightSafety.adults_only`, `StreetHits.can_be_hit`).
## Numbers are game-design estimates, not measurements.

const FLINCH := &"flinch"
const STAGGER := &"stagger"
const FALL := &"fall"
const KO := &"ko"
const DEAD := &"dead"
const BANDS: Array[StringName] = [FLINCH, STAGGER, FALL, KO, DEAD]

const PAIN := "pain"
const PANIC := "panic"
const SHOUT := "shout"
const DOWN := "down"
const EFFORT := "effort"
const VOICES: Array[String] = [PAIN, PANIC, SHOUT, DOWN, EFFORT]

## A civilian's health against blows (`Melee.COMBAT_FEEL` "civilian_health", the Three.js value).
const HEALTH := 60.0
## Seconds without a blow after which a person is fresh again.
const HEAL_AFTER := 10.0
## Seconds a person knocked down lies before getting up; knocked out, longer.
const LIE := 2.2
const KO_LIE := 6.0
## A vehicle this fast (m/s) knocks a person out rather than down (`PedestrianHits` "killed_from":
## the Three.js rule's worst band), and from VEHICLE_KILL_FROM (50 km/h) kills them (G-1010; was 58
## km/h until G-1283: a person struck at 45-58 km/h lay 6 s and got up, which the owner read as the
## dead coming back). Below it a vehicle only kills when its blow empties what the person has left.
const VEHICLE_KO_FROM := 12.5
const VEHICLE_KILL_FROM := 50.0 / 3.6
## Share of a person's health a vehicle's blow takes, by band (G-1010): a second knock on someone
## already hurt can kill them.
const VEHICLE_DAMAGE := {&"stagger": 0.15, &"fall": 0.45, &"ko": 0.8}
## How far a stagger carries a person back from the blow, metres.
const STAGGER_STEP := 0.7
## Seconds the struck person runs from the attacker afterwards, by band.
const FLEE := {&"flinch": 3.0, &"stagger": 4.5, &"fall": 6.0, &"ko": 8.0, &"dead": 12.0}
## Bystanders this near (metres) run when someone is killed (G-1010), and for this long.
const DEATH_PANIC_REACH := 22.0
const DEATH_PANIC_SECONDS := 12.0
## Bystanders this near (metres) are scared, and one of them may shout.
const BYSTANDER_REACH := 8.0
## The most people remembered at once (oldest forgotten first): a street fight, not a census.
const REMEMBER := 48

## Game seconds, advanced by the owner (`advance`).
var clock := 0.0
var _health: Dictionary[int, float] = {}
var _hit_at: Dictionary[int, float] = {}
## People knocked down (id -> clock then): they get up hurt, and the next emptying blow kills.
var _downs: Dictionary[int, float] = {}


func advance(dt: float) -> void:
	clock += dt


## A blow from the player (fists, a kick, the bat or a gun) on civilian `id`: the band. `damage`
## and `weapon` as `Combat`'s `civilianHit` gives them; `move` the punch, kick or "bat";
## `max_health` the person's own (`NpcRules.health_of`).
func strike(id: int, damage: float, weapon: String, move: String = "", max_health: float = HEALTH) -> StringName:
	_heal(id)
	var health: float = _health.get(id, max_health)
	var left := health - damage
	var band := FLINCH
	if left <= 0.0:
		# Emptied: a gun kills; a beating knocks a person down the first time and kills the next.
		band = DEAD if Weapons.is_gun(weapon) or _downs.has(id) else FALL
	elif Weapons.is_gun(weapon):
		# A round that does not kill: they reel and run, hurt, but keep their feet (G-1160; the owner's
		# play test of 6 Dec 2026: people shot fell with a groan, lay 6 s and got up, "they die, but
		# after some time they are coming back"). Only the dead fall to a gun.
		band = STAGGER
	elif bool(Melee.hit_reaction(damage, "bat" if weapon == "bat" else move)["heavy"]):
		# A heavy blow (a hook, a front kick, the bat) on someone still standing makes them reel.
		band = STAGGER
	_after(id, band, left, max_health)
	return band


## A vehicle reaches person `id` at `speed` m/s (the street's bands `stagger_from`, `fall_from`):
## the band by speed, or DEAD when its blow empties what the person has left. &"" too slow.
func vehicle_hit(id: int, speed: float, stagger_from: float, fall_from: float, max_health: float = HEALTH) -> StringName:
	var band := vehicle_band(speed, stagger_from, fall_from)
	if band == &"" or band == DEAD:
		if band == DEAD:
			_forget(id)
		return band
	_heal(id)
	var health: float = _health.get(id, max_health)
	var left := health - float(VEHICLE_DAMAGE.get(band, 0.0)) * max_health
	if left <= 0.0:
		band = DEAD
	_after(id, band, left, max_health)
	return band


## Remember what a blow left: the dead are forgotten, the knocked down get up hurt.
func _after(id: int, band: StringName, left: float, max_health: float) -> void:
	if band == DEAD:
		_forget(id)
		return
	if band == FALL or band == KO:
		_downs[id] = clock
		_health[id] = max_health * NpcRules.DOWN_RECOVER_SHARE
	else:
		_health[id] = left
	_hit_at[id] = clock
	if _health.size() > REMEMBER:
		_forget_oldest()


## Forget a person who healed: shaken people after HEAL_AFTER s, the knocked down after
## `NpcRules.DOWN_MEMORY` s.
func _heal(id: int) -> void:
	if _downs.has(id):
		if clock - _downs[id] > NpcRules.DOWN_MEMORY:
			_forget(id)
	elif _hit_at.has(id) and clock - _hit_at[id] > HEAL_AFTER:
		_forget(id)


## Health left of civilian `id` (tests, the debug panel); `max_health` for someone not hurt.
func health_of(id: int, max_health: float = HEALTH) -> float:
	_heal(id)
	return _health.get(id, max_health)


## Whether `id` was knocked down and is still that hurt (the next emptying blow kills).
func was_down(id: int) -> bool:
	_heal(id)
	return _downs.has(id)


## A band from `Melee.attack_outcome`'s outcome.
static func _band_of(outcome: String) -> StringName:
	match outcome:
		"stumble":
			return STAGGER
		"injured":
			return FALL
		"killed":
			return KO
	return FLINCH


## The band for a person a vehicle reaches at `speed` m/s, given the street's bands (`StreetHits`
## STAGGER_FROM and FALL_FROM): &"" too slow to count.
static func vehicle_band(speed: float, stagger_from: float, fall_from: float) -> StringName:
	if speed >= VEHICLE_KILL_FROM:
		return DEAD
	if speed >= VEHICLE_KO_FROM:
		return KO
	if speed >= fall_from:
		return FALL
	if speed >= stagger_from:
		return STAGGER
	return &""


## The band for an enemy hit in a fight: a counter or a heavy blow staggers, the last blow knocks
## out, the chain's finisher (`floored`, G-950) knocks a standing enemy down to get up again,
## anything else flinches.
static func enemy_band(heavy: bool, counter: bool, down: bool, floored: bool = false) -> StringName:
	if down:
		return KO
	if floored:
		return FALL
	if heavy or counter:
		return STAGGER
	return FLINCH


## Whether the band takes the person off their feet.
static func knocked_down(band: StringName) -> bool:
	return band == FALL or band == KO or band == DEAD


## Whether the band is a death (G-1010): the person never gets up.
static func is_dead(band: StringName) -> bool:
	return band == DEAD


## The voice of a person struck: a grunt for a flinch or stagger, a yelp going over (or hit by a
## vehicle), a groan knocked out.
static func voice(band: StringName, by_vehicle: bool = false) -> String:
	match band:
		KO, DEAD:
			return DOWN
		FALL:
			return PANIC
		STAGGER:
			return PANIC if by_vehicle else PAIN
	return PAIN


## Seconds lying before getting up (0 for a band that keeps its feet; INF for the dead).
static func lie_seconds(band: StringName) -> float:
	if band == DEAD:
		return INF
	if band == KO:
		return KO_LIE
	if band == FALL:
		return LIE
	return 0.0


## Seconds the struck person runs from the attacker afterwards.
static func flee_seconds(band: StringName) -> float:
	return float(FLEE.get(band, 0.0))


## Whether a bystander shouts at the attacker: anyone struck by the player on foot hard enough to
## reel, or knocked down by a vehicle.
static func witness_shouts(band: StringName, by_vehicle: bool = false) -> bool:
	if by_vehicle:
		return knocked_down(band)
	return band != FLINCH and band != &""


## The voice's pitch for a person (the recordings are men's voices: a woman's is raised, an older
## person's lowered a little, a young adult's raised a little), with a small per-person spread
## from `seed` so two men do not sound the same. 1.0 for an unknown person.
static func voice_pitch(sex: String, age: String, seed: int = 0) -> float:
	if sex == "" and age == "":
		return 1.0
	var p := 1.0
	if sex == "female":
		p = 1.24
	match age:
		"young":
			p *= 1.04
		"elderly":
			p *= 0.92
	var spread := float(posmod(seed * 7919, 13) - 6) / 6.0 * 0.03
	return clampf(p + spread, 0.8, 1.32)


func _forget(id: int) -> void:
	_health.erase(id)
	_hit_at.erase(id)
	_downs.erase(id)


func _forget_oldest() -> void:
	var oldest := 0
	var found := false
	var at := INF
	for id: int in _hit_at:
		if _hit_at[id] < at:
			at = _hit_at[id]
			oldest = id
			found = true
	if found:
		_forget(oldest)
