## Fighting rules (port of `combat/src/Combat.ts` from the TD-27 combat redesign, plus `hurt`
## from TD-29): the player's health and weapons, punches (the jab-cross-hook combo), shots, block
## and dodge, and enemies that notice the player, close in, wind up, strafe, circle, retreat and
## attack. Pure logic: the world answers `CombatWorld`'s questions, the game draws the events.
##
## Events are Dictionaries in the TS shapes ({type: "enemyHit", enemy, damage, heavy, weapon},
## ...); every one is also emitted as `combat_event`. `random` is injectable (a SeededRandom or
## a Callable) so tests are exact; the game passes its own seeded source.
class_name Combat
extends RefCounted

signal combat_event(event: Dictionary)

## How enemies use each gun (estimates; the pistol keeps the values from before).
## Every gun of the catalog in a fighter's or officer's hand (`GunStats` npc_*: damage, range,
## interval, accuracy; 13 Dec 2026, was a table here).
static var ENEMY_GUNS: Dictionary = Weapons.enemy_guns()
## An enemy's punch or bat swing.
const ENEMY_MELEE := {"fists": 6.0, "bat": 10.0}
const BODY_HALF_WIDTH := 0.35
const BODY_DEPTH := 0.45
const PLAYER_MAX_HEALTH := 100.0
const ENEMY_HEALTH := 100.0
const ENEMY_NOTICE := 28.0
const ENEMY_SPEED := 3.4
const WALL_LOOKAHEAD := 0.9
const ENEMY_PUNCH_RANGE := 1.7
## Fighters walk, not run, from this near (metres), this fast (G-1967).
const CLOSE_WALK_FROM := 3.2
const CLOSE_WALK := 2.2
## An armed officer in a good place side-steps at this (G-1967): a slow walk, not a run.
const HOLD_PACE := 0.9
## Bodies on their feet keep this far apart, centre to centre (metres), eased at PART_SPEED (m/s).
const BODY_APART := 0.8
const PLAYER_APART := 0.8
## Closer than this, centre to centre, a fighter is inside the player's body (metres).
const PLAYER_INSIDE := 0.5
const PART_SPEED := 2.5
## A standing fighter's body is kept this far from a building, wall or vehicle, round its centre
## (shoulders about 0.45 m across, plus a little room). The rules' own rays only look ahead from the
## centre, so a fighter walking along a car or nudged sideways could slide a shoulder into it
## (owner's play test, 17 Dec 2026: "police fights still have collisions").
const BODY_ROOM := 0.32
## Directions round a body that are checked for room (rays from its centre).
const ROOM_RAYS := 12
## Armed officers who fight hand to hand at once, and how near they must be.
const HAND_MAX := 3
const HAND_REACH := 6.0
const REGEN_DELAY := 6.0
const REGEN_RATE := 7.0
const RUN_OVER_SPEED := 4.0
const DOWN_TIME := 5.0
const FEEL := Melee.COMBAT_FEEL


class Enemy:
	var id := 0
	var group := ""
	var armed := false
	var max_health := 100.0
	var weapon := "fists"
	var tint := -1
	var calm := false
	var unease := 0.0
	var x := 0.0
	var z := 0.0
	## Radians, 0 = towards -Z (north), positive turning left.
	var heading := 0.0
	var health := 100.0
	var speed := 0.0
	var alerted := false
	var cooldown := 1.0
	## Seconds since death, or -1 while alive.
	var down_for := -1.0
	var stun := 0.0
	## Seconds left fighting through light blows after a stun (`COMBAT_FEEL` "poise_for", G-952).
	var poise := 0.0
	var knock_x := 0.0
	var knock_z := 0.0
	## Seconds left winding up, or -1 when not.
	var windup := -1.0
	var retreat := 0.0
	var retreated := false
	var strafe := 1.0
	var strafe_for := 1.0
	var since_hit := 99.0
	var heavy_hit := false
	var hit_dx := 0.0
	var hit_dz := 0.0
	var next_move := "jab"
	## Seconds left on the ground after the chain's finisher (G-950): lying, then getting up; no
	## blow or bullet lands meanwhile, and it does not fight.
	var floored := 0.0
	## How it fights (`Melee.STYLES`, G-952): "brawler", "feinter" or "flanker".
	var style := "brawler"
	## Blows started (feints included), and whether the one winding up is a feint.
	var attacks := 0
	var feint := false
	## The wind-up's full length, seconds (a feint breaks off part way).
	var windup_total := 0.0
	## A brawler's jab landed or missed: its next blow is the cross of a one-two.
	var follow_up := false
	## Has shouted for the rest of the group (`enemyCalls`, G-953).
	var called := false
	## Armed police in a gunfight (G-1013, `PoliceTactics`): seconds to the next decision, seconds
	## left in cover and where, the slot it makes for, and whether it saw the player at its last look.
	var tactic_in := 0.0
	var cover_for := 0.0
	var cover_x := 0.0
	var cover_z := 0.0
	var goal_x := 0.0
	var goal_z := 0.0
	var sees := false
	var look_in := 0.0
	## Street hard cases (G-1601, `StreetToughs`, set by `apply_profile`): the profile ("" none),
	## their blows' and stuns' multipliers, the guard (chance to block a light blow), the blocks in
	## a row and the seconds the guard is shown, when they give up (health share, knock-downs, the
	## group's morale), whether they spread round the player, seconds squaring up before the first
	## blow, chappals left to throw, rupees dropped when first knocked down.
	var profile := ""
	var hit_mult := 1.0
	var stun_mult := 1.0
	var guard := 0.0
	var guard_streak := 0
	var guard_up := 0.0
	var give_up_below := 0.0
	var floors_to_quit := 0
	var morale := 0.0
	var knockdowns := 0
	var surround := false
	## An armed officer who has put the gun up to fight hand to hand this step (G-1967).
	var hand := false
	var taunt := 0.0
	var taunted := false
	var throws := 0
	## The wind-up under way is a throw.
	var throwing := false
	## Seconds since giving up and running, or -1 while still in the fight.
	var fleeing := -1.0
	var cash := 0
	## Knocked out by blows (a hard case is not killed by fists or props): gets up and runs.
	var ko := false


## The player as the rules see them this step.
class PlayerState:
	var x := 0.0
	var z := 0.0
	var heading := 0.0
	var in_vehicle := false
	var speed := 0.0
	## A weapon in hand (a loaded gun or the bat): makes gang members uneasy.
	var armed := false
	## Holding BLOCK: melee hits do a fifth of their damage.
	var blocking := false
	## Getting into or out of a vehicle, or just done (`Driving.shielded`): no fighter starts a
	## blow or lands one, and shots miss (the owner: NPCs came at the player at the car door).
	var shielded := false
	## Seconds BLOCK has been held (G-951): a blow met within `perfect_block` of raising the guard is
	## parried (no damage, the attacker reels, a long counter window). Large when not just raised.
	var block_for := 99.0

	static func make(px: float = 0.0, pz: float = 0.0, facing: float = 0.0) -> PlayerState:
		var p := PlayerState.new()
		p.x = px
		p.z = pz
		p.heading = facing
		return p


var health := PLAYER_MAX_HEALTH
## The GODMODE cheat (`CheatsWiring`): nothing hurts the player while it is on.
var invulnerable := false
var arsenal := Arsenal.new()
var enemies: Array[Enemy] = []
## What the last swing was: a combo punch, "bat" or "".
var last_swing := ""

var _world: CombatWorld
var _random: Callable
var _rng: RefCounted
var _next_id := 1
var _since_hurt := 99.0
var _combo_last := ""
var _since_swing := 99.0
var _since_fight_act := 99.0
var _dodging := 0.0
var _dodge_wait := 0.0
var _counter_window := 0.0
var _attackers: Dictionary = {}
## Armed police may fire this many at a time (G-1013; the police wiring sets it by stars from
## `PoliceResponse.SHOOTERS`): the nearest do, the others move to flank or to cover.
var police_shooters := 99
var _shooters: Dictionary[int, bool] = {}
## The shooters are chosen again every SHOOTERS_EVERY s (G-1013).
const SHOOTERS_EVERY := 0.3
var _shooters_in := 0.0
## Thrown chappals in flight (G-1600): [{x, z, dx, dz, left, by_player, enemy, prop}], world metres.
var projectiles: Array[Dictionary] = []
## Where each waiting hard case stands round the player (G-1601): enemy id -> bearing (radians).
var _slots: Dictionary[int, float] = {}
## The most members each group has had (its morale counts those down or gone against it).
var _group_peak: Dictionary[String, int] = {}
## Comedy street-brawling XP & level (1..5): unlocks faster swings, counter disarms, crowd bowling,
## and extra prop durability without disturbing Level 1 defaults.
var brawl_xp: int = 0
const LEVEL_XP: Array[int] = [0, 15, 35, 70, 120]


func combat_level() -> int:
	var lvl := 1
	for i in range(1, LEVEL_XP.size()):
		if brawl_xp >= LEVEL_XP[i]:
			lvl = i + 1
	return lvl


func _grant_brawl_xp(xp: int, events: Array[Dictionary]) -> void:
	if xp <= 0:
		return
	var before := combat_level()
	brawl_xp += xp
	var after := combat_level()
	arsenal.melee_speed_mult = 0.88 if after >= 2 else 1.0
	arsenal.prop_bonus_uses = 2 if after >= 5 else 0
	if after > before:
		events.append({"type": "brawlLevelUp", "level": after, "xp": brawl_xp})


func _init(world: CombatWorld = null, random: Variant = null) -> void:
	_world = world if world != null else CombatWorld.new()
	if random is Callable:
		_random = random
	elif random is SeededRandom:
		_rng = random
		_random = (random as SeededRandom).next
	else:
		_random = randf


## Pistol rounds (the stages issue these for armed fights).
var ammo: int:
	get:
		return arsenal.ammo_of("pistol")
	set(rounds):
		arsenal.set_ammo("pistol", rounds)


## Put a group of enemies on the map. Does nothing if the group is already there.
func spawn_group(group: String, spots: Array) -> void:
	for e in enemies:
		if e.group == group:
			return
	for spot: EnemySpot in spots:
		join_group(group, spot)


## Add one enemy to `group`, there or not yet (G-1601: a street group is lent person by person).
func join_group(group: String, spot: EnemySpot) -> Enemy:
	var hp := spot.health if spot.health > 0.0 else ENEMY_HEALTH
	var asked := spot.weapon if spot.weapon != "" and Weapons.is_weapon(spot.weapon) and Weapons.is_gun(spot.weapon) == spot.armed else ""
	var e := Enemy.new()
	e.id = _next_id
	_next_id += 1
	e.group = group
	e.armed = spot.armed
	e.max_health = hp
	e.weapon = asked if asked != "" else ("pistol" if spot.armed else "fists")
	e.tint = spot.tint
	e.calm = spot.calm
	e.x = spot.x
	e.z = spot.z
	e.health = hp
	e.strafe = 1.0 if e.id % 2 == 0 else -1.0
	e.strafe_for = 1.0 + (e.id % 3) * 0.6
	e.style = Melee.style_of(e.id)
	enemies.append(e)
	var n := 0
	for o in enemies:
		if o.group == group:
			n += 1
	_group_peak[group] = maxi(int(_group_peak.get(group, 0)), n)
	return e


## Make `e` a street hard case of `profile` (G-1601, `StreetToughs.PROFILES`): health, guard, nerve,
## style, a prop (`prop` "?": the profile's pick for `key`; "" fists; else that prop; an armed
## enemy keeps its gun), chappals to throw, cash, squaring up. `key` (-1: the enemy's id) keeps the
## same person deciding the same way. `keep_health`: a person lent with the health they have left.
func apply_profile(e: Enemy, profile: String, prop: String = "?", key: int = -1, keep_health: bool = false) -> void:
	if not StreetToughs.has(profile):
		return
	var k := key if key >= 0 else e.id
	var pr: Dictionary = StreetToughs.PROFILES[profile]
	e.profile = profile
	if not keep_health:
		e.max_health = float(pr["health"])
		e.health = e.max_health
	e.hit_mult = float(pr["hit_mult"])
	e.stun_mult = float(pr["stun_mult"])
	e.guard = float(pr["guard"])
	e.give_up_below = float(pr["give_up_below"])
	e.floors_to_quit = int(pr["floors_to_quit"])
	e.morale = float(pr["morale"])
	e.surround = bool(pr["surround"])
	e.taunt = float(pr["taunt"])
	e.style = StreetToughs.style_for(profile, k)
	e.cash = StreetToughs.cash_of(profile, k)
	var chosen := StreetToughs.prop_for(profile, k) if prop == "?" else prop
	if not e.armed:
		e.weapon = chosen if FightProps.is_prop(chosen) else e.weapon
		e.throws = int(pr["throws"]) if FightProps.throwable(e.weapon) else 0


## Take a group off the map at once.
func remove_group(group: String) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].group == group:
			enemies.remove_at(i)


## A calm group turns on the player: every member notices them and attacks.
func provoke(group: String, events: Array[Dictionary]) -> void:
	var changed := false
	for e in enemies:
		if e.group != group or e.health <= 0.0:
			continue
		if e.calm:
			changed = true
		e.calm = false
		e.alerted = true
		e.unease = 0.0
	if changed:
		events.append({"type": "crewProvoked", "group": group})


## Remove every enemy not in one of the given groups.
func keep_only(groups: Array) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		if not groups.has(enemies[i].group):
			enemies.remove_at(i)


func remaining(group: String) -> int:
	var n := 0
	for e in enemies:
		if e.group == group and e.health > 0.0:
			n += 1
	return n


## Hurt the player by something that is not a fighter (a crash, TD-29): no dodge or block.
func hurt(amount: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if amount <= 0.0 or health <= 0.0 or invulnerable:
		return events
	health = maxf(0.0, health - amount)
	_since_hurt = 0.0
	events.append({"type": "playerHurt", "amount": amount})
	if health == 0.0:
		events.append({"type": "playerDied"})
	return _emit(events)


func revive() -> void:
	health = PLAYER_MAX_HEALTH
	_since_hurt = 99.0
	_since_fight_act = 99.0


## A blast at world point (x, z) (a vehicle exploding, G-1320): every enemy within `reach` metres
## takes `damage_at.call(distance) -> float` (police officers on foot and people lent to the fight
## included): enough to kill them dies on the spot (`enemyDown`, a body), less staggers them away
## from the blast. The player is hurt separately (`hurt`). Children are never enemies.
func blast(x: float, z: float, reach: float, damage_at: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for e in enemies:
		if e.health <= 0.0:
			continue
		var d := RulesMath.hypot(e.x - x, e.z - z)
		if d > reach:
			continue
		var amount := float(damage_at.call(d))
		if amount <= 0.0:
			continue
		if amount >= e.health:
			e.stun = 0.0
			e.windup = -1.0
			_damage_enemy(e, amount, events)
		else:
			_hit_enemy(e, amount, events, x, z, "blast")
	return _emit(events)


func _hit_enemy(e: Enemy, amount: float, events: Array[Dictionary], fx: float, fz: float, weapon: String, move: String = "", finisher: bool = false) -> void:
	if e.health <= 0.0 or e.floored > 0.0:
		return
	var counter := (_counter_window > 0.0 or (e.windup >= 0.0 and (move == "front_kick" or move == "low_kick"))) and move != ""
	if counter:
		amount *= float(FEEL["counter_mult"])
		_counter_window = 0.0
	var reaction := Melee.hit_reaction(amount, move)
	# Squaring up ends with the first blow: the whole group comes at once (G-1601).
	if e.taunt > 0.0:
		_end_taunt(e.group, events)
	# A hard case's guard (G-1601): a light blow from the front may be blocked; two in a row, a heavy
	# blow, a kick or a counter always goes through.
	if _guards(e, fx, fz, move, counter, finisher, bool(reaction["heavy"])):
		amount *= StreetToughs.GUARD_SHARE
		e.guard_streak += 1
		e.guard_up = 0.45
		e.since_hit = 0.0
		events.append({"type": "enemyBlocked", "enemy": e, "damage": amount, "weapon": weapon, "move": move})
		_damage_enemy(e, minf(amount, e.health - 1.0) if e.health > 1.0 else 0.0, events)
		return
	e.guard_streak = 0
	# Just over a stun, a light blow is traded, not a stagger (G-952): no stun, the blow under way
	# goes on.
	var behind := move != "" and not Weapons.is_gun(weapon) and _from_behind(e, fx, fz)
	var trades := e.poise > 0.0 and not behind and not counter and not finisher and not bool(reaction["heavy"])
	if not trades:
		e.stun = maxf(e.stun, float(reaction["stun"]) * e.stun_mult)
		e.windup = -1.0
		e.throwing = false
	e.since_hit = 0.0
	e.heavy_hit = counter or bool(reaction["heavy"])
	var away := RulesMath.hypot(e.x - fx, e.z - fz)
	if away > 0.01:
		var nx := (e.x - fx) / away
		var nz := (e.z - fz) / away
		if behind:
			# In the back: nothing to brace against, they are carried further.
			nx *= BEHIND_KNOCK
			nz *= BEHIND_KNOCK
		e.hit_dx = (e.x - fx) / away
		e.hit_dz = (e.z - fz) / away
		# Knock-back travels over about a fifth of a second; each blow of the chain pushes its own
		# distance (G-1301, `MeleeFeel.knock_scale`: a jab rocks, a cross pushes a step).
		var knock := float(reaction["knock"]) * 5.0 * MeleeFeel.knock_scale(move) * (1.25 if combat_level() >= 5 and weapon != "blast" else 1.0)
		e.knock_x = nx * knock
		e.knock_z = nz * knock
	# The chain's finisher takes a standing enemy off their feet (G-950): they fall back, lie a
	# moment and get up, out of the fight meanwhile.
	# A hard case emptied by blows (not a gun, a vehicle or a blast) is knocked out, not killed
	# (G-1601): down a while, then up and running.
	var ko := e.profile != "" and move != "" and not Weapons.is_gun(weapon) and e.health - amount <= 0.0
	if ko:
		amount = maxf(0.0, e.health - 1.0)
	# The pan and the stool take a standing fighter off their feet like the finisher (G-1600).
	var floors := ((finisher or FightProps.floors(weapon)) and e.health - amount > 0.0) or ko
	if floors:
		e.floored = StreetToughs.KO_FOR if ko else float(FEEL["floored_for"])
		e.ko = e.ko or ko
		e.knockdowns += 1
		e.heavy_hit = true
		e.knock_x *= 1.3
		e.knock_z *= 1.3
		e.taunt = 0.0
		_knocked_down(e, ko, events)
	if weapon != "blast" and (not Weapons.is_gun(weapon) or ko):
		var lvl := combat_level()
		if lvl >= 3 and (counter or finisher):
			_drop_prop(e, events)
		var xp := 1 + (2 if FightProps.is_prop(weapon) else 0) + (3 if counter else 0) + (3 if floors else 0)
		_grant_brawl_xp(xp, events)
	var band := NpcReactions.enemy_band(e.heavy_hit, counter, e.health - amount <= 0.0, floors)
	events.append({"type": "enemyHit", "enemy": e, "damage": amount, "heavy": e.heavy_hit, "counter": counter, "move": move, "weapon": weapon, "finisher": finisher, "band": band, "trades": trades})
	_damage_enemy(e, amount, events)


## A blow from (fx, fz) lands in `e`'s back.
static func _from_behind(e: Enemy, fx: float, fz: float) -> bool:
	var away := RulesMath.hypot(e.x - fx, e.z - fz)
	if away < 0.01:
		return false
	return ((e.x - fx) * -sin(e.heading) + (e.z - fz) * -cos(e.heading)) / away > 0.45


func _damage_enemy(e: Enemy, amount: float, events: Array[Dictionary]) -> void:
	if e.health <= 0.0:
		return
	e.health = maxf(0.0, e.health - amount)
	if e.calm:
		provoke(e.group, events)
	e.alerted = true
	if e.health > 0.0:
		if e.profile != "" and e.floored <= 0.0:
			_maybe_give_up(e, events)
		return
	e.down_for = 0.0
	e.speed = 0.0
	events.append({"type": "enemyDown", "enemy": e})
	if remaining(e.group) == 0:
		events.append({"type": "groupCleared", "group": e.group})
	elif e.profile != "":
		_morale_check(e.group, events)


# --- Street hard cases (G-1600, G-1601) ------------------------------------------------------

## Whether `e`'s guard turns a blow from (fx, fz) aside: a hard case with a guard, on their feet,
## not winding up or reeling, facing the blow, a light blow from the player (not a kick, a counter,
## the finisher or a heavy one), fewer than `GUARD_STREAK` blocked in a row, and the roll.
func _guards(e: Enemy, fx: float, fz: float, move: String, counter: bool, finisher: bool, heavy: bool) -> bool:
	if e.guard <= 0.0 or move == "" or counter or finisher or heavy or move == "front_kick" or move == "low_kick":
		return false
	if e.stun > 0.0 or e.windup >= 0.0 or e.floored > 0.0 or e.fleeing >= 0.0 or e.guard_streak >= StreetToughs.GUARD_STREAK:
		return false
	var toward := atan2(-(fx - e.x), -(fz - e.z))
	if RulesMath.angle_between(toward, e.heading) > StreetToughs.GUARD_ARC:
		return false
	return float(_random.call()) < e.guard


## Knocked off their feet: the cash they carry falls (once), and a knock-out loses the prop too.
func _knocked_down(e: Enemy, ko: bool, events: Array[Dictionary]) -> void:
	if e.cash > 0:
		events.append({"type": "cashDropped", "enemy": e, "amount": e.cash, "x": e.x, "z": e.z})
		e.cash = 0
	if ko:
		events.append({"type": "enemyKnockedOut", "enemy": e})
		_drop_prop(e, events)


func _drop_prop(e: Enemy, events: Array[Dictionary]) -> void:
	if FightProps.is_prop(e.weapon):
		events.append({"type": "enemyDropped", "enemy": e, "weapon": e.weapon, "x": e.x + cos(e.heading) * 0.7, "z": e.z - sin(e.heading) * 0.7})
		e.weapon = "fists"
		e.throws = 0


## Gives up when hurt past their nerve or knocked down too often (or knocked out); with half the
## group down or gone, sooner (`morale`).
func _maybe_give_up(e: Enemy, events: Array[Dictionary]) -> void:
	if e.profile == "" or e.fleeing >= 0.0 or e.health <= 0.0:
		return
	var below := e.give_up_below
	if _group_broken(e.group):
		below = maxf(below, e.morale)
	if e.ko or e.knockdowns >= maxi(1, e.floors_to_quit) or e.health < e.max_health * below:
		_give_up(e, events)


func _give_up(e: Enemy, events: Array[Dictionary]) -> void:
	e.fleeing = 0.0
	e.windup = -1.0
	e.throwing = false
	e.taunt = 0.0
	e.alerted = false
	e.stun = 0.0
	events.append({"type": "enemyGaveUp", "enemy": e})
	_drop_prop(e, events)
	_morale_check(e.group, events)


## Half the group (by the most it has had) is down, knocked out or running.
func _group_broken(group: String) -> bool:
	var peak := int(_group_peak.get(group, 0))
	if peak < 2:
		return false
	var standing := 0
	for o in enemies:
		if o.group == group and o.health > 0.0 and o.fleeing < 0.0 and not o.ko:
			standing += 1
	return float(standing) <= float(peak) * 0.5


func _morale_check(group: String, events: Array[Dictionary]) -> void:
	if not _group_broken(group):
		return
	for o in enemies:
		if o.group == group and o.profile != "" and o.floored <= 0.0 and o.fleeing < 0.0 and o.health > 0.0 and o.health < o.max_health * o.morale:
			_give_up(o, events)


## The first blow ends the squaring up of the whole group.
func _end_taunt(group: String, events: Array[Dictionary]) -> void:
	for o in enemies:
		if o.group == group and o.taunt > 0.0:
			o.taunt = 0.0
			o.alerted = true
			events.append({"type": "enemyTauntOver", "enemy": o})


## A chappal thrown from (x, z) at (tx, tz) (G-1600): it flies straight at `THROW_SPEED`.
func _launch(x: float, z: float, tx: float, tz: float, by_player: bool, enemy_id: int, prop: String) -> void:
	var d := Vector2(tx - x, tz - z)
	if d.length() < 0.01:
		d = Vector2(0.0, -1.0)
	d = d.normalized()
	projectiles.append({"x": x + d.x * 0.5, "z": z + d.y * 0.5, "dx": d.x, "dz": d.y, "left": FightProps.THROW_RANGE, "by_player": by_player, "enemy": enemy_id, "prop": prop})


## Thrown chappals fly on: one meets the first body in its way (a fighter's for the player's, the
## player's for a fighter's: a dodge lets it pass, a block stops it), else lands where its flight
## ends. Either way it lies there to be picked up (`propLanded`).
func _step_projectiles(dt: float, p: PlayerState, events: Array[Dictionary]) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var pr := projectiles[i]
		var step := FightProps.THROW_SPEED * dt
		pr["x"] = float(pr["x"]) + float(pr["dx"]) * step
		pr["z"] = float(pr["z"]) + float(pr["dz"]) * step
		pr["left"] = float(pr["left"]) - step
		var x := float(pr["x"])
		var z := float(pr["z"])
		var done := float(pr["left"]) <= 0.0 or _world.solid_distance(x, z, float(pr["dx"]), float(pr["dz"]), 0.3) != null
		if bool(pr["by_player"]):
			for e in enemies:
				if e.health > 0.0 and e.floored <= 0.0 and RulesMath.hypot(e.x - x, e.z - z) <= FightProps.THROW_RADIUS:
					_hit_enemy(e, FightProps.THROW_DAMAGE, events, x - float(pr["dx"]), z - float(pr["dz"]), str(pr["prop"]), str(pr["prop"]))
					done = true
					break
		elif not p.in_vehicle and not p.shielded and not bool(pr.get("dodged", false)) and RulesMath.hypot(p.x - x, p.z - z) <= FightProps.THROW_RADIUS:
			if _dodging > 0.0:
				# Ducked: it flies past and on.
				_counter_window = float(FEEL["counter_window"])
				events.append({"type": "dodged"})
				pr["dodged"] = true
			else:
				events.append({"type": "propHitPlayer", "prop": pr["prop"], "fromX": x - float(pr["dx"]), "fromZ": z - float(pr["dz"])})
				_hurt_player(FightProps.THROW_DAMAGE * 0.5, events, true, p.blocking)
				done = true
		if done:
			events.append({"type": "propLanded", "prop": pr["prop"], "x": x, "z": z, "by_player": pr["by_player"]})
			projectiles.remove_at(i)


## Where each waiting hard case should stand (G-1601): evenly round the player, starting across from
## the one attacking (behind the player when nobody is), so they surround instead of queueing.
func _choose_slots(p: PlayerState) -> void:
	_slots.clear()
	var waiting: Array[Enemy] = []
	var base := p.heading + PI
	var based := false
	for e in enemies:
		if e.health <= 0.0 or e.calm or not e.alerted or (e.armed and not e.hand) or e.fleeing >= 0.0 or e.floored > 0.0:
			continue
		if _attackers.has(e.id):
			if not based:
				base = atan2(-(e.x - p.x), -(e.z - p.z))
				based = true
		elif e.surround and e.taunt <= 0.0:
			waiting.append(e)
	var n := waiting.size()
	for k in n:
		_slots[waiting[k].id] = base + float(k + 1) * TAU / float(n + 1)


## A waiting hard case works round to its slot (along the circle when it is far round, so it does
## not cut across the player) and holds there facing the player.
func _surround_step(e: Enemy, p: PlayerState, distance: float, dt: float) -> void:
	var want: float = _slots[e.id]
	var here := atan2(-(e.x - p.x), -(e.z - p.z))
	var off := wrapf(want - here, -PI, PI)
	var ring := float(FEEL["circle_at"])
	var radial := clampf(distance - ring, -1.0, 1.0)
	# Towards the player is -(the bearing's direction); round the circle is its derivative.
	var out_x := -sin(here)
	var out_z := -cos(here)
	if absf(off) > 0.45:
		var side := signf(off)
		var mx := -cos(here) * side - out_x * radial
		var mz := sin(here) * side - out_z * radial
		var length := maxf(0.001, RulesMath.hypot(mx, mz))
		if not _step_round_walls(e, Vector2(mx, mz) / length, float(FEEL["circle_speed"]) * 1.4, dt):
			_slots.erase(e.id)
		return
	var tx := p.x - sin(want) * ring
	var tz := p.z - cos(want) * ring
	var to := Vector2(tx - e.x, tz - e.z)
	if to.length() > 0.35:
		_step_round_walls(e, to.normalized(), float(FEEL["circle_speed"]), dt)


## Throw the next punch of the combo or swing the bat. Returns the enemy hit; null for a miss
## (or a pedestrian hit, reported as `civilianHit`); `false` when still recovering or unable.
## `civilians`: [{id, x, z}, optional source: who owns the person, copied into `civilianHit`].
## `move`: the chain's blow (`ComboChain`: "jab", "cross", "hook", "uppercut"); "" keeps the
## rules' own jab-cross-hook. `aim` (G-1300): the swing's aimed target, {enemy: id} or {civilian: id,
## source}, which keeps a little grace (`MeleeReach`); {} none.
func punch(p: PlayerState, events: Array[Dictionary], civilians: Array = [], move: String = "", aim: Dictionary = {}) -> Variant:
	return _melee_strike(p, "", events, civilians, move, false, aim)


## Throw a kick (`"front_kick"` or `"low_kick"`). Shares cooldown and lock-on target selection
## with `punch()` (`false` when unable/recovering, `Enemy` on hit, `null` on miss or civilianHit).
## `finisher`: the kick ends the chain (`ComboChain.finisher`): harder, and it floors a standing enemy.
func kick(p: PlayerState, kind: String, events: Array[Dictionary], civilians: Array = [], finisher: bool = false, aim: Dictionary = {}) -> Variant:
	var kicks: Dictionary = FEEL["kicks"]
	var chosen := kind if kicks.has(kind) else "front_kick"
	return _melee_strike(p, chosen, events, civilians, "", finisher, aim)


func _melee_strike(p: PlayerState, kick_kind: String, events: Array[Dictionary], civilians: Array, chain_move: String = "", finisher: bool = false, aim: Dictionary = {}) -> Variant:
	if p.in_vehicle or p.blocking:
		return false
	var start := events.size()
	var melee := arsenal.try_swing()
	if melee.is_empty():
		return false
	var move := kick_kind
	var best_distance: float = float(melee["range"])
	var damage := float(melee["damage"])
	if move != "":
		var kspec: Dictionary = (FEEL["kicks"] as Dictionary)[move]
		best_distance = maxf(best_distance, float(kspec["range"]))
		damage = float(Weapons.spec("fists")["damage"]) * float(kspec["damage"])
		if finisher:
			damage *= float(FEEL["finisher_mult"])
		_combo_last = ""
	else:
		var combo: Dictionary = FEEL["combo"]
		if melee["id"] == "bat":
			move = "bat"
		elif FightProps.is_prop(melee["id"]):
			# A street prop's blow is the prop itself (G-1600): its own reaction, feel and sound.
			move = str(melee["id"])
		elif chain_move != "" and combo.has(chain_move):
			move = chain_move
		else:
			move = Melee.next_combo_move(_combo_last, _since_swing)
		var plain := move == "bat" or FightProps.is_prop(move)
		_combo_last = "" if plain else move
		damage *= (1.0 if plain else float(FEEL["combo"][move]))
	_since_swing = 0.0
	_since_fight_act = 0.0
	last_swing = move
	# A chappal in hand and the aimed fighter out of reach (G-1600): it is thrown at them instead.
	if kick_kind == "" and FightProps.throwable(move) and aim.has("enemy"):
		for e in enemies:
			if e.id == int(aim["enemy"]) and e.health > 0.0:
				var far := RulesMath.hypot(e.x - p.x, e.z - p.z)
				if far > best_distance + 0.3 and far <= FightProps.THROW_RANGE and _world.line_of_sight(p.x, p.z, e.x, e.z):
					_launch(p.x, p.z, e.x, e.z, true, -1, move)
					arsenal.drop_prop()
					events.append({"type": "propThrown", "prop": move, "x": p.x, "z": p.z})
					_emit_from(events, start)
					return null
				break
	var best: Enemy = null
	var best_civilian: Dictionary = {}
	var assist: float = melee["aim_assist"]
	# The swing's aimed target (G-1300, `MeleeReach`): the one the player was turned to when it began
	# keeps a little more reach and arc (it moved during the wind-up); never through a wall.
	var aimed_found := false
	if aim.has("enemy"):
		for e in enemies:
			if e.id == int(aim["enemy"]) and e.health > 0.0 and e.floored <= 0.0:
				var d := _reach(p, e.x, e.z, best_distance, assist, true)
				if d >= 0.0:
					best = e
					aimed_found = true
				break
	elif aim.has("civilian"):
		for c: Dictionary in civilians:
			if int(c["id"]) == int(aim["civilian"]) and str(c.get("source", "")) == str(aim.get("source", "")):
				if _reach(p, float(c["x"]), float(c["z"]), best_distance, assist, true) >= 0.0:
					best_civilian = c
					aimed_found = true
				break
	if not aimed_found:
		for e in enemies:
			if e.health <= 0.0 or e.floored > 0.0:
				continue
			var d := _reach(p, e.x, e.z, best_distance, assist)
			if d >= 0.0:
				best = e
				best_distance = d
		for c: Dictionary in civilians:
			var d := _reach(p, c["x"], c["z"], best_distance, assist)
			if d >= 0.0:
				best = null
				best_civilian = c
				best_distance = d
	if best != null:
		var was_counter := _counter_window > 0.0
		_hit_enemy(best, damage, events, p.x, p.z, String(melee["id"]) if kick_kind == "" else "fists", move, finisher)
		# Level 4+ Mass Hero shockwave: a finisher, sprint kick, or counter sends adjacent foes flying back.
		if combat_level() >= 4 and (finisher or was_counter or (kick_kind != "" and p.speed >= 4.0)):
			var bowled := 0
			for other in enemies:
				if other != best and other.health > 0.0 and other.floored <= 0.0 and RulesMath.hypot(other.x - p.x, other.z - p.z) <= 2.6:
					_hit_enemy(other, damage * 0.6, events, p.x, p.z, String(melee["id"]) if kick_kind == "" else "fists", move, true)
					bowled += 1
			if bowled > 0:
				events.append({"type": "massSkill", "x": p.x, "z": p.z, "count": bowled, "level": combat_level()})
	elif not best_civilian.is_empty():
		events.append({"type": "civilianHit", "id": best_civilian["id"], "source": str(best_civilian.get("source", "")), "damage": damage, "heavy": Melee.hit_reaction(damage, move)["heavy"], "weapon": melee["id"], "move": move, "fromX": p.x, "fromZ": p.z, "toX": best_civilian["x"], "toZ": best_civilian["z"]})
	if kick_kind == "" and FightProps.is_prop(move):
		# The broom and the banana stem sweep (G-1600): every other fighter in the arc is hit too.
		if best != null and FightProps.sweeps(move):
			for e in enemies:
				if e != best and e.health > 0.0 and e.floored <= 0.0 and _reach(p, e.x, e.z, float(melee["range"]), assist) >= 0.0:
					_hit_enemy(e, damage, events, p.x, p.z, move, move)
		# A prop that landed wears; some break (a stool cracks, a banana stem splits).
		if (best != null or not best_civilian.is_empty()) and arsenal.wear_prop():
			events.append({"type": "propBroke", "prop": move, "x": p.x, "z": p.z})
	_emit_from(events, start)
	return best


## A blow's reach (G-1300, `MeleeReach.in_reach`): the distance to (x, z) when the blow gets there
## (`aimed`: the swing's own target, with a little grace) and no building, tree or vehicle stands in
## front of the body; -1 otherwise.
func _reach(p: PlayerState, x: float, z: float, within: float, assist: float, aimed: bool = false) -> float:
	var d := MeleeReach.in_reach(p.x, p.z, p.heading, x, z, within, assist, aimed)
	if d < 0.0:
		return -1.0
	if d > MeleeReach.BODY_RADIUS + 0.05:
		var dx := (x - p.x) / d
		var dz := (z - p.z) / d
		if MeleeReach.blocked(_world.solid_distance(p.x, p.z, dx, dz, d), d):
			return -1.0
	return d


## Dodge: a moment untouchable. False while the last dodge is recovering.
func dodge() -> bool:
	if _dodge_wait > 0.0 or health <= 0.0:
		return false
	_dodging = FEEL["dodge_for"]
	_dodge_wait = FEEL["dodge_every"]
	_since_fight_act = 0.0
	return true


func dodging_now() -> bool:
	return _dodging > 0.0


## Fire the gun in hand the way the player faces, with a little aim assistance. Returns
## {fired, weapon, to_x, to_z, hit: Enemy or null, civilian, pellets: [{to_x, to_z, hit, civilian}]}.
## `aimed` (G-1031): the enemy the wiring's aim chose (`GunAim.pick`); with `assist` false the rules
## do not choose another (a shot with no `aimed` then goes along the heading).
func shoot(p: PlayerState, events: Array[Dictionary], civilians: Array = [], aimed: Enemy = null, assist: bool = true) -> Dictionary:
	var none := {"fired": false, "weapon": "", "to_x": p.x, "to_z": p.z, "hit": null, "civilian": -1, "pellets": []}
	if p.in_vehicle:
		return none
	var gun := arsenal.try_fire()
	if gun.is_empty():
		return none
	_since_fight_act = 0.0
	var start := events.size()
	events.append({"type": "playerShot", "x": p.x, "z": p.z, "weapon": gun["id"]})
	for e in enemies:
		if e.calm and e.health > 0.0 and Gangs.hears_gunshot(e.x, e.z, p.x, p.z):
			provoke(e.group, events)
	var target := aimed if aimed != null and aimed.health > 0.0 else (_assisted(p, gun) if assist else null)
	var aim := atan2(-(target.x - p.x), -(target.z - p.z)) if target != null else p.heading
	var pellets: Array[Dictionary] = []
	for i in int(gun["pellets"]):
		if float(gun["spread"]) == 0.0 and target != null:
			_hit_enemy(target, Weapons.hit_damage(gun, RulesMath.hypot(target.x - p.x, target.z - p.z)), events, p.x, p.z, gun["id"])
			pellets.append({"to_x": target.x, "to_z": target.z, "hit": target, "civilian": -1})
		else:
			var angle := aim if float(gun["spread"]) == 0.0 else Weapons.stray_angle(gun, aim, _random.call())
			pellets.append(_pellet(p, gun, angle, events, civilians))
	var first: Dictionary = pellets[0]
	for pl in pellets:
		if pl["hit"] != null:
			first = pl
			break
	_emit_from(events, start)
	return {"fired": true, "weapon": gun["id"], "to_x": first["to_x"], "to_z": first["to_z"], "hit": first["hit"], "civilian": first["civilian"], "pellets": pellets}


func _assisted(p: PlayerState, gun: Dictionary) -> Enemy:
	var target: Enemy = null
	var best_angle: float = gun["aim_assist"]
	for e in enemies:
		if e.health <= 0.0 or e.floored > 0.0:
			continue
		var distance := RulesMath.hypot(e.x - p.x, e.z - p.z)
		if distance > float(gun["range"]) or distance < 0.3:
			continue
		var off := RulesMath.angle_between(atan2(-(e.x - p.x), -(e.z - p.z)), p.heading)
		if off < best_angle and _world.line_of_sight(p.x, p.z, e.x, e.z):
			target = e
			best_angle = off
	return target


func _pellet(p: PlayerState, gun: Dictionary, angle: float, events: Array[Dictionary], civilians: Array) -> Dictionary:
	var dx := -sin(angle)
	var dz := -cos(angle)
	var r: float = gun["range"]
	var wall_at: Variant = _world.wall_distance(p.x, p.z, dx, dz, r)
	var wall := minf(r, float(wall_at) if wall_at != null else r)
	var hit: Enemy = null
	var nearest := wall
	for e in enemies:
		if e.health <= 0.0 or e.floored > 0.0:
			continue
		var ex := e.x - p.x
		var ez := e.z - p.z
		var along := ex * dx + ez * dz
		# The ray also stops at people's own boxes: someone up to a body's depth past the "wall" is hit.
		if along <= 0.3 or along >= nearest + BODY_DEPTH:
			continue
		if absf(ex * dz - ez * dx) <= BODY_HALF_WIDTH:
			hit = e
			nearest = along
	var civilian: Dictionary = {}
	for c: Dictionary in civilians:
		var cx: float = float(c["x"]) - p.x
		var cz: float = float(c["z"]) - p.z
		var along := cx * dx + cz * dz
		if along <= 0.3 or along >= nearest + BODY_DEPTH:
			continue
		if absf(cx * dz - cz * dx) <= BODY_HALF_WIDTH:
			civilian = c
			nearest = along
			hit = null
	if not civilian.is_empty():
		var damage := Weapons.hit_damage(gun, nearest)
		events.append({"type": "civilianHit", "id": civilian["id"], "source": str(civilian.get("source", "")), "damage": damage, "heavy": Melee.hit_reaction(damage)["heavy"], "weapon": gun["id"], "fromX": p.x, "fromZ": p.z})
		return {"to_x": civilian["x"], "to_z": civilian["z"], "hit": null, "civilian": civilian["id"]}
	if hit == null:
		return {"to_x": p.x + dx * wall, "to_z": p.z + dz * wall, "hit": null, "civilian": -1}
	_hit_enemy(hit, Weapons.hit_damage(gun, nearest), events, p.x, p.z, gun["id"])
	return {"to_x": hit.x, "to_z": hit.z, "hit": hit, "civilian": -1}


func _hurt_player(amount: float, events: Array[Dictionary], melee: bool = false, blocking: bool = false, attacker: Enemy = null, block_for: float = 99.0) -> void:
	if health <= 0.0 or invulnerable:
		return
	if _dodging > 0.0:
		_counter_window = float(FEEL["counter_window"])
		events.append({"type": "dodged"})
		return
	if melee and blocking and attacker != null and block_for <= float(FEEL["perfect_block"]):
		# A guard raised just in time (G-951): the blow is turned aside, the attacker reels back
		# open, and the player has a long counter window (the next HIT is the riposte uppercut).
		_counter_window = float(FEEL["parry_counter_window"])
		var heavy: Dictionary = FEEL["heavy"]
		attacker.stun = maxf(attacker.stun, float(heavy["stun"]))
		attacker.windup = -1.0
		attacker.heavy_hit = true
		attacker.knock_x = sin(attacker.heading) * float(heavy["knock"]) * 3.0
		attacker.knock_z = cos(attacker.heading) * float(heavy["knock"]) * 3.0
		events.append({"type": "parried", "enemy": attacker})
		return
	if melee and blocking:
		amount *= float(FEEL["block_share"])
		_counter_window = float(FEEL["counter_window"])
		events.append({"type": "blocked", "amount": amount})
	health = maxf(0.0, health - amount)
	_since_hurt = 0.0
	events.append({"type": "playerHurt", "amount": amount})
	if health == 0.0:
		events.append({"type": "playerDied"})


## Advance one step: cooldowns, healing, and every enemy's decision.
func update(dt: float, p: PlayerState) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	arsenal.tick(dt)
	_since_hurt += dt
	_since_swing += dt
	_since_fight_act += dt
	if p.blocking:
		_since_fight_act = 0.0
	_dodging = maxf(0.0, _dodging - dt)
	_dodge_wait = maxf(0.0, _dodge_wait - dt)
	_counter_window = maxf(0.0, _counter_window - dt)
	if health > 0.0 and _since_hurt > REGEN_DELAY:
		health = minf(PLAYER_MAX_HEALTH, health + REGEN_RATE * dt)

	# Melee fighters take turns: a couple attack, the rest circle and wait.
	_pick_hand_to_hand(p)
	var brawlers: Array = []
	for e in enemies:
		if e.health > 0.0 and not e.calm and e.alerted and (not e.armed or e.hand) and e.fleeing < 0.0 and e.taunt <= 0.0:
			brawlers.append({"id": e.id, "distance": RulesMath.hypot(p.x - e.x, p.z - e.z)})
	_attackers = Melee.choose_attackers(brawlers, _attackers)
	_shooters_in -= dt
	if _shooters_in <= 0.0:
		_shooters_in = SHOOTERS_EVERY
		_choose_shooters(p)
	if not projectiles.is_empty():
		_step_projectiles(dt, p, events)
	_choose_slots(p)

	for i in range(enemies.size() - 1, -1, -1):
		var e := enemies[i]
		if e.health <= 0.0:
			e.down_for += dt
			if e.down_for > DOWN_TIME:
				enemies.remove_at(i)
			continue
		var dx := p.x - e.x
		var dz := p.z - e.z
		var distance := RulesMath.hypot(dx, dz)
		e.cooldown = maxf(0.0, e.cooldown - dt)
		e.speed = 0.0
		e.since_hit += dt
		e.strafe_for -= dt
		if e.strafe_for <= 0.0:
			e.strafe = -e.strafe
			e.strafe_for = 1.4 + float(_random.call()) * 1.2
		_knock_back(e, dt)
		if e.stun > 0.0:
			e.stun = maxf(0.0, e.stun - dt)
			if e.stun == 0.0:
				e.poise = float(FEEL["poise_for"])
		else:
			e.poise = maxf(0.0, e.poise - dt)

		# A fast vehicle knocks down anyone it hits.
		if p.in_vehicle and p.speed > RUN_OVER_SPEED and distance < 1.9:
			_damage_enemy(e, 70.0, events)
			continue
		e.guard_up = maxf(0.0, e.guard_up - dt)
		if e.floored > 0.0:
			# Down after the finisher: lies, gets up, then fights on (a hard case up again may give up).
			e.floored = maxf(0.0, e.floored - dt)
			e.windup = -1.0
			if e.floored == 0.0 and e.profile != "":
				_maybe_give_up(e, events)
			continue
		if e.fleeing >= 0.0:
			# Gave up (G-1601): runs from the player, round walls, and is gone once far enough.
			e.fleeing += dt
			if e.fleeing > StreetToughs.FLEE_FOR or distance > StreetToughs.FLEE_GONE:
				events.append({"type": "enemyFled", "enemy": e})
				enemies.remove_at(i)
				if remaining(e.group) == 0:
					events.append({"type": "groupCleared", "group": e.group})
				continue
			if distance > 0.01:
				e.heading = atan2(dx, dz)
				_step_round_walls(e, Vector2(-dx, -dz) / distance, StreetToughs.FLEE_SPEED, dt)
			continue
		if e.calm:
			var before := e.unease
			var step := Gangs.linger_step(e.unease, INF if p.in_vehicle else distance, p.armed, dt)
			e.unease = step["unease"]
			if e.unease > 0.0 and distance > 0.01:
				e.heading = atan2(-dx, -dz)
			if step["provoked"]:
				provoke(e.group, events)
			elif before < float(Gangs.GANG_RULES["warn_at"]) and e.unease >= float(Gangs.GANG_RULES["warn_at"]) and not _has_warning(events, e.group):
				events.append({"type": "crewWarning", "group": e.group})
			if e.calm:
				continue
		if not e.alerted:
			e.look_in -= dt
			if distance < ENEMY_NOTICE:
				if e.look_in <= 0.0:
					e.look_in = 0.25
					if _world.line_of_sight(e.x, e.z, p.x, p.z):
						e.alerted = true
			if not e.alerted:
				continue
		if health <= 0.0 or distance < 0.01:
			continue
		if e.stun > 0.0:
			# Reeling: they turn round to the player once they have their feet again.
			continue
		e.heading = atan2(-dx, -dz)
		var ux := dx / distance
		var uz := dz / distance
		# Squaring up (G-1601): walks up, stands in the player's face shouting, no blow yet. The first
		# blow either way, or the time running out, starts the fight. The time runs while he is in the
		# player's face (a quarter as fast further off); he walks up faster than the player walks, so
		# jogging off is what leaves him behind (`StreetToughs.TAUNT_LEAVE`).
		if e.taunt > 0.0:
			if not e.taunted:
				e.taunted = true
				events.append({"type": "enemyTaunt", "enemy": e})
			if distance > StreetToughs.TAUNT_DISTANCE:
				var pace := StreetToughs.TAUNT_WALK if distance > StreetToughs.TAUNT_DISTANCE + 2.0 else float(FEEL["strafe_speed"])
				_step_round_walls(e, Vector2(ux, uz), pace, dt)
			var spent := dt if distance <= StreetToughs.TAUNT_DISTANCE + 1.5 else dt * 0.25
			if e.taunt <= spent:
				_end_taunt(e.group, events)
				e.cooldown = maxf(e.cooldown, 0.4)
			else:
				e.taunt -= spent
			continue
		# Badly hurt: shout for the rest of the group (G-953), who come even without seeing the player.
		if not e.called and e.health < e.max_health * float(FEEL["call_below"]):
			e.called = true
			_call_friends(e, events)

		# A wound-up punch or swing lands now, if the player is still in reach.
		if e.windup >= 0.0:
			e.windup -= dt
			if e.throwing:
				# A chappal's throw (G-1600): it leaves the hand at the player and flies on its own.
				if e.windup <= 0.0:
					e.windup = -1.0
					e.throwing = false
					e.cooldown = 1.2
					e.throws = maxi(0, e.throws - 1)
					var thrown_prop := e.weapon if FightProps.throwable(e.weapon) else "chappal"
					_launch(e.x, e.z, p.x, p.z, false, e.id, thrown_prop)
					events.append({"type": "enemyThrow", "enemy": e, "prop": thrown_prop})
					if FightProps.throwable(e.weapon):
						e.weapon = "fists"
				continue
			if e.feint and e.windup <= e.windup_total * (1.0 - float(FEEL["feint_at"])):
				# A feint (G-952): the blow is broken off half way; the real one follows shortly.
				e.feint = false
				e.windup = -1.0
				e.cooldown = float(FEEL["feint_cooldown"])
				events.append({"type": "enemyFeint", "enemy": e})
				continue
			if e.windup <= 0.0:
				e.windup = -1.0
				e.cooldown = 1.3
				# A brawler follows a jab with a quick cross (G-952): a one-two, each still telegraphed.
				if e.style == "brawler" and e.next_move == "jab":
					e.cooldown = float(FEEL["follow_up_cooldown"])
					e.follow_up = true
				if distance <= ENEMY_PUNCH_RANGE + 0.4 and not p.in_vehicle and not p.shielded:
					events.append({"type": "enemyPunch", "enemy": e, "move": e.next_move})
					var fist: float = ENEMY_MELEE["fists"]
					var share := float((Melee.ENEMY_MOVES.get(e.next_move, Melee.ENEMY_MOVES["jab"]) as Dictionary)["damage"])
					var hand := FightProps.enemy_damage(e.weapon) if FightProps.is_prop(e.weapon) else float(ENEMY_MELEE.get(e.weapon, fist))
					var amount := (fist * 0.7 if e.armed else hand * (share if e.weapon == "fists" else 1.0)) * e.hit_mult
					_hurt_player(amount, events, true, p.blocking, e, p.block_for)
			continue

		# A chappal thrown from out of reach first (G-1600): the wind-up is the tell, it can be dodged.
		if e.throws > 0 and not e.armed and distance >= StreetToughs.THROW_FROM and distance <= StreetToughs.THROW_TO \
				and not p.in_vehicle and not p.shielded and _world.line_of_sight(e.x, e.z, p.x, p.z):
			if e.cooldown > 0.0:
				# Stands off, facing the player, until the throw is ready.
				continue
			e.throwing = true
			e.feint = false
			e.next_move = "throw"
			e.windup = StreetToughs.THROW_WINDUP
			e.windup_total = e.windup
			events.append({"type": "enemyWindup", "enemy": e, "move": "throw", "windup": e.windup, "behind": false, "feint": false})
			continue

		# Badly hurt: back off once (not the boss), only with open ground behind. A hard case gives up
		# instead (G-1601).
		if not e.retreated and e.profile == "" and e.max_health <= 150.0 and e.health < e.max_health * float(FEEL["retreat_below"]):
			e.retreated = true
			if _world.solid_distance(e.x, e.z, -ux, -uz, 3.0) == null:
				e.retreat = FEEL["retreat_for"]
		if e.retreat > 0.0:
			e.retreat -= dt
			if not _walk(e, -ux, -uz, ENEMY_SPEED * 0.8, dt):
				e.retreat = 0.0
			continue

		# Armed police flank, take cover and fire in turns (G-1013); at punch range, fight hand-to-hand.
		if e.armed and not e.hand and Wanted.is_police_group(e.group) and ENEMY_GUNS.has(e.weapon):
			if _police_gun(e, p, distance, ux, uz, dt, events):
				continue

		var gun: Dictionary = ENEMY_GUNS.get(e.weapon, ENEMY_GUNS["pistol"]) if e.armed else {}
		var sees := not gun.is_empty() and distance < float(gun["range"]) and _world.line_of_sight(e.x, e.z, p.x, p.z)
		if not gun.is_empty() and not e.hand and sees and distance > 5.0:
			if e.cooldown == 0.0:
				e.cooldown = float(gun["interval"]) * (0.8 + float(_random.call()) * 0.4)
				var chance: float = float(gun["accuracy"]) * (1.0 - distance / (float(gun["range"]) * 1.6))
				if p.speed > 3.0:
					chance *= 0.6
				if p.in_vehicle:
					chance *= 0.5
				# The roll is made either way, so a shield does not change what comes after it.
				var hit: bool = float(_random.call()) < chance and not p.shielded
				events.append({"type": "enemyShot", "fromX": e.x, "fromZ": e.z, "toX": p.x, "toZ": p.z, "hit": hit})
				if hit:
					_hurt_player(gun["damage"], events)
			elif distance < float(FEEL["gunman_space"]) + 1.0:
				_walk(e, -ux, -uz, FEEL["strafe_speed"], dt)
			elif not _walk(e, -uz * e.strafe, ux * e.strafe, FEEL["strafe_speed"], dt):
				e.strafe = -e.strafe
			continue
		if distance <= ENEMY_PUNCH_RANGE:
			if e.cooldown == 0.0 and not p.in_vehicle and not p.shielded and ((e.armed and not e.hand) or _attackers.has(e.id)):
				e.attacks += 1
				var swings := e.weapon == "bat" or FightProps.is_prop(e.weapon)
				if swings:
					e.next_move = "bat"
				else:
					# One roll a blow, as before: the cross of a brawler's one-two, else its style's move.
					var roll := float(_random.call())
					e.next_move = "cross" if e.follow_up else Melee.enemy_move(e.style, roll)
				e.follow_up = false
				var windup := float(FEEL["windup"]) + float((Melee.ENEMY_MOVES.get(e.next_move, Melee.ENEMY_MOVES["jab"]) as Dictionary)["windup"])
				# A heavy prop is a longer, more readable swing (G-1600).
				if FightProps.is_prop(e.weapon):
					windup += FightProps.enemy_windup(e.weapon)
				# From outside the player's view the blow is telegraphed longer (fair to a player
				# who cannot see it coming; the grunt is heard).
				var bearing := atan2(-(e.x - p.x), -(e.z - p.z))
				var behind := RulesMath.angle_between(bearing, p.heading) > float(FEEL["behind_arc"])
				if behind:
					windup *= float(FEEL["behind_windup"])
				e.windup = windup
				e.windup_total = windup
				var style: Dictionary = Melee.STYLES.get(e.style, Melee.STYLES["brawler"])
				e.feint = bool(style["feints"]) and not swings and e.attacks % int(FEEL["feint_every"]) == 0
				events.append({"type": "enemyWindup", "enemy": e, "move": e.next_move, "windup": windup, "behind": behind, "feint": e.feint})
			continue
		# A waiting hard case takes its place round the player (G-1601), from further out than the
		# ring so the group closes round instead of queueing.
		if e.surround and (not e.armed or e.hand) and not _attackers.has(e.id) and _slots.has(e.id) and distance < float(FEEL["circle_at"]) + 6.0:
			_surround_step(e, p, distance, dt)
			continue
		if (not e.armed or e.hand) and not _attackers.has(e.id) and distance < float(FEEL["circle_at"]) + 3.0:
			var radial := maxf(-1.0, minf(1.0, distance - float(FEEL["circle_at"])))
			var mx := -uz * e.strafe + ux * radial
			var mz := ux * e.strafe + uz * radial
			var length := RulesMath.hypot(mx, mz)
			if length == 0.0:
				length = 1.0
			if not _walk(e, mx / length, mz / length, FEEL["circle_speed"], dt):
				e.strafe = -e.strafe
			elif bool((Melee.STYLES.get(e.style, Melee.STYLES["brawler"]) as Dictionary)["flanks"]):
				e.strafe = _flank_strafe(e, p)
			continue
		# Close in, stepping round walls: straight at the player; else half-left or half-right,
		# then sideways, the side it last went first.
		var move_x := ux
		var move_z := uz
		if _world.solid_distance(e.x, e.z, ux, uz, WALL_LOOKAHEAD) != null:
			var c := sqrt(0.5)
			var found := false
			for option: Array in [[c, e.strafe], [c, -e.strafe], [0.0, e.strafe], [0.0, -e.strafe]]:
				var along: float = option[0]
				var side: float = option[1]
				var across := 1.0 if along == 0.0 else c
				var mx := ux * along - uz * side * across
				var mz := uz * along + ux * side * across
				if _world.solid_distance(e.x, e.z, mx, mz, WALL_LOOKAHEAD) == null:
					move_x = mx
					move_z = mz
					if side != e.strafe:
						e.strafe = side
					found = true
					break
			if not found:
				continue
		var crowded := false
		for other in enemies:
			if other == e or other.health <= 0.0:
				continue
			var ahead := (other.x - e.x) * move_x + (other.z - e.z) * move_z
			if ahead > 0.0 and RulesMath.hypot(other.x - e.x, other.z - e.z) < 0.9:
				crowded = true
		if crowded:
			continue
		# The last steps are walked (G-1967): running up to a player one step away and stopping again
		# looked like running on the spot.
		var pace := ENEMY_SPEED if distance > CLOSE_WALK_FROM else CLOSE_WALK
		e.x += move_x * pace * dt
		e.z += move_z * pace * dt
		e.speed = pace
		e.heading = atan2(-move_x, -move_z)
	_part_bodies(dt, p)
	return _emit(events)


## A blow in the back carries this many times as far; somebody struck into joining the fight
## (`CivilianDefenders`) reels this long first, seconds.
const BEHIND_KNOCK := 2.5
const BEHIND_STUN := 0.8


## Up to HAND_MAX armed officers within HAND_REACH of a player fighting with bare hands put their
## guns up and fight hand to hand, taking turns like any brawler (G-1967): before, they only ran
## round him with their guns out.
func _pick_hand_to_hand(p: PlayerState) -> void:
	var near: Array[Enemy] = []
	var on := is_player_fighting() and not p.armed and not p.in_vehicle and not p.shielded
	for e in enemies:
		var fit := on and e.armed and e.alerted and not e.calm and e.health > 0.0 and e.floored <= 0.0 and Wanted.is_police_group(e.group)
		if fit and RulesMath.hypot(e.x - p.x, e.z - p.z) < (HAND_REACH + 1.5 if e.hand else HAND_REACH):
			near.append(e)
		e.hand = false
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool: return RulesMath.hypot(a.x - p.x, a.z - p.z) < RulesMath.hypot(b.x - p.x, b.z - p.z))
	for i in mini(HAND_MAX, near.size()):
		near[i].hand = true
		near[i].cover_for = 0.0


## Nobody stands inside anybody (G-1967): fighters on their feet are eased apart, and off the player.
func _part_bodies(dt: float, p: PlayerState) -> void:
	var step := PART_SPEED * dt
	var n := enemies.size()
	for i in n:
		var a := enemies[i]
		if a.health <= 0.0 or a.floored > 0.0:
			continue
		for j in range(i + 1, n):
			var b := enemies[j]
			if b.health <= 0.0 or b.floored > 0.0:
				continue
			var dx := b.x - a.x
			var dz := b.z - a.z
			if absf(dx) >= BODY_APART or absf(dz) >= BODY_APART:
				continue
			var d := RulesMath.hypot(dx, dz)
			if d >= BODY_APART:
				continue
			var ux := dx / d if d > 0.01 else 1.0
			var uz := dz / d if d > 0.01 else 0.0
			var push := minf(step, (BODY_APART - d) * 0.5)
			_nudge(a, -ux, -uz, push)
			_nudge(b, ux, uz, push)
		if p.in_vehicle:
			continue
		var px := a.x - p.x
		var pz := a.z - p.z
		var pd := RulesMath.hypot(px, pz)
		if pd < PLAYER_APART and pd > 0.01:
			var ux := px / pd
			var uz := pz / pd
			var push := minf(step * 1.6, PLAYER_APART - pd)
			var aside := push
			# Inside the player's body (a step or a fall put them there): out of it at once, straight
			# away or, pinned against a car or wall, along it.
			if pd < PLAYER_INSIDE:
				var out := PLAYER_INSIDE + 0.02
				push = out - pd
				aside = sqrt(out * out - pd * pd)
			if not _nudge(a, ux, uz, push) and not _nudge(a, -uz, ux, aside):
				_nudge(a, uz, -ux, aside)
	_keep_room()


func _nudge(e: Enemy, ux: float, uz: float, push: float) -> bool:
	if push > 0.0 and _world.solid_distance(e.x, e.z, ux, uz, 0.4 + push) == null:
		e.x += ux * push
		e.z += uz * push
		return true
	return false


## How far, and which way, a body at (x, z) must move to have BODY_ROOM all round: the sum of the
## shortfalls of ROOM_RAYS rays from its centre. Zero when it has room.
func _room_needed(x: float, z: float) -> Vector2:
	var out := Vector2.ZERO
	for k in ROOM_RAYS:
		var a := float(k) * TAU / float(ROOM_RAYS)
		var dx := sin(a)
		var dz := cos(a)
		var hit: Variant = _world.solid_distance(x, z, dx, dz, BODY_ROOM)
		if hit != null:
			out -= Vector2(dx, dz) * (BODY_ROOM - float(hit))
	return out


## Every fighter on their feet is eased out of any wall or vehicle their body reaches into, after
## all the step's moves (walking, circling, knock-back, parting).
func _keep_room() -> void:
	for e in enemies:
		if e.health <= 0.0 or e.floored > 0.0:
			continue
		var out := _room_needed(e.x, e.z)
		var l := out.length()
		if l < 0.001:
			continue
		# Opposite walls closer than a body's width cancel out; the step stays inside the gap.
		out = out.limit_length(BODY_ROOM)
		if _world.solid_distance(e.x, e.z, out.x / l, out.y / l, out.length() + 0.05) == null:
			e.x += out.x
			e.z += out.y


## The armed police officers whose turn it is to fire: the `police_shooters` nearest the player
## (chosen every SHOOTERS_EVERY s, not every step: a sort a step was a third of the tactics' cost).
func _choose_shooters(p: PlayerState) -> void:
	_shooters.clear()
	var armed: Array[Enemy] = []
	for e in enemies:
		if e.health > 0.0 and e.armed and e.alerted and not e.calm and Wanted.is_police_group(e.group):
			armed.append(e)
	if armed.size() > police_shooters:
		var far: Array[float] = []
		for e in armed:
			far.append((e.x - p.x) * (e.x - p.x) + (e.z - p.z) * (e.z - p.z))
		for i in mini(armed.size(), police_shooters):
			var best := i
			for j in range(i + 1, armed.size()):
				if far[j] < far[best]:
					best = j
			var te := armed[i]
			armed[i] = armed[best]
			armed[best] = te
			var tf := far[i]
			far[i] = far[best]
			far[best] = tf
	for i in mini(armed.size(), police_shooters):
		_shooters[armed[i].id] = true


## One step of an armed officer (G-1013, `PoliceTactics`): into cover when hit, else to its slot
## round the player at its gun's range, strafing there; it fires when it sees the player and it is
## its turn. Out of sight it closes in round walls. Never stands still for long.
func _police_gun(e: Enemy, p: PlayerState, distance: float, ux: float, uz: float, dt: float, events: Array[Dictionary]) -> bool:
	var gun: Dictionary = ENEMY_GUNS[e.weapon]
	var reach := float(gun["range"])
	e.look_in -= dt
	if e.look_in <= 0.0:
		e.look_in = PoliceTactics.LOOK_EVERY
		e.sees = distance < reach and _world.line_of_sight(e.x, e.z, p.x, p.z)
	e.tactic_in -= dt
	if e.cover_for > 0.0:
		e.cover_for -= dt
		var to := Vector2(e.cover_x - e.x, e.cover_z - e.z)
		if to.length() > 0.35 and not _walk_facing(e, to.x / to.length(), to.y / to.length(), PoliceTactics.RUN_SPEED, dt):
			e.cover_for = 0.0
		if e.cover_for > 0.0:
			return true
		e.tactic_in = 0.0
	if e.tactic_in <= 0.0:
		e.tactic_in = PoliceTactics.TACTIC_EVERY + float(_random.call()) * PoliceTactics.TACTIC_JITTER
		var hurt := e.since_hit < PoliceTactics.COVER_AFTER_HIT or (e.health < e.max_health * PoliceTactics.COVER_BELOW and float(_random.call()) < 0.5)
		if hurt and e.sees and _take_cover(e, p):
			return true
		var slot := PoliceTactics.flank_point(p.x, p.z, p.heading, e.id, e.weapon)
		# A good place is kept (G-1967): the slot turns with the player's facing, and running after it
		# all day looked like running about for nothing.
		if not (e.sees and distance < reach * 0.9 and distance > 3.0):
			e.goal_x = slot.x
			e.goal_z = slot.y
		else:
			e.goal_x = e.x
			e.goal_z = e.z
	if distance <= ENEMY_PUNCH_RANGE and not p.in_vehicle and e.cooldown == 0.0 and not p.shielded:
		return false
	# Fire when it is this officer's turn and the player is in sight.
	if e.sees and _shooters.has(e.id) and e.cooldown == 0.0 and distance > 1.0:
		e.cooldown = float(gun["interval"]) * (0.8 + float(_random.call()) * 0.4)
		var chance: float = float(gun["accuracy"]) * (1.0 - distance / (reach * 1.6))
		if p.speed > 3.0:
			chance *= 0.6
		if p.in_vehicle:
			chance *= 0.5
		var hit: bool = float(_random.call()) < chance and not p.shielded
		events.append({"type": "enemyShot", "fromX": e.x, "fromZ": e.z, "toX": p.x, "toZ": p.z, "hit": hit})
		if hit:
			_hurt_player(gun["damage"], events)
	# Keep moving round tactical spots, facing the actual direction of travel.
	var goal := Vector2(p.x, p.z) if not e.sees else Vector2(e.goal_x, e.goal_z)
	var to_goal := goal - Vector2(e.x, e.z)
	var far := to_goal.length()
	if not e.sees and distance < 2.5:
		_walk_facing(e, -uz * e.strafe, ux * e.strafe, float(FEEL["strafe_speed"]), dt)
	elif far > PoliceTactics.ARRIVED:
		if not _step_round_walls(e, to_goal / far, PoliceTactics.RUN_SPEED if far > 4.0 else float(FEEL["strafe_speed"]), dt):
			e.tactic_in = 0.0
	elif _walk(e, -uz * e.strafe, ux * e.strafe, HOLD_PACE, dt):
		# There: side-steps slowly round the player, facing them, gun up (never a standing target).
		e.goal_x = e.x
		e.goal_z = e.z
	else:
		e.strafe = -e.strafe
	return true


func is_player_fighting() -> bool:
	return _since_fight_act < 3.0 or _dodging > 0.0


## Cover for an officer: the nearest spot a few metres off the player cannot see (G-1013). False
## when there is none.
func _take_cover(e: Enemy, p: PlayerState) -> bool:
	for c: Array in PoliceTactics.cover_candidates(e.x, e.z):
		var at: Vector2 = c[0]
		var dir: Vector2 = c[1]
		if at.distance_to(Vector2(p.x, p.z)) < PoliceTactics.COVER_CLEAR:
			continue
		if _world.solid_distance(e.x, e.z, dir.x, dir.y, float(c[2])) != null:
			continue
		if _world.line_of_sight(at.x, at.y, p.x, p.z):
			continue
		e.cover_x = at.x
		e.cover_z = at.y
		e.cover_for = PoliceTactics.COVER_FOR + float(_random.call()) * PoliceTactics.COVER_JITTER
		return true
	return false


## Walk along `dir` (unit), or half-left, half-right, or sideways when a wall is ahead. False when
## every way is shut.
func _step_round_walls(e: Enemy, dir: Vector2, speed: float, dt: float) -> bool:
	var c := sqrt(0.5)
	for option: Array in [[1.0, 0.0], [c, e.strafe * c], [c, -e.strafe * c], [0.0, e.strafe], [0.0, -e.strafe]]:
		var along: float = option[0]
		var side: float = option[1]
		var mx := dir.x * along - dir.y * side
		var mz := dir.y * along + dir.x * side
		if _walk_facing(e, mx, mz, speed, dt):
			return true
	return false


## The way a flanker circles (G-952): round towards the player's side or back (`flank_angle` from
## where the player faces), on the side it is already on; at the flank it keeps its way.
func _flank_strafe(e: Enemy, p: PlayerState) -> float:
	var rel := wrapf(atan2(-(e.x - p.x), -(e.z - p.z)) - p.heading, -PI, PI)
	var want := float(FEEL["flank_angle"]) * (1.0 if rel >= 0.0 else -1.0)
	if absf(rel - want) < 0.2:
		return e.strafe
	# Moving with strafe +1 goes along (-uz, ux), u pointing from the enemy to the player.
	var ux := (p.x - e.x)
	var uz := (p.z - e.z)
	var ahead := wrapf(atan2(-(e.x - uz * 0.1 - p.x), -(e.z + ux * 0.1 - p.z)) - p.heading, -PI, PI)
	var closer_with_plus := absf(ahead - want) < absf(rel - want)
	return 1.0 if closer_with_plus else -1.0


## Every standing member of `e`'s group within `call_reach` comes to the fight (G-953).
func _call_friends(e: Enemy, events: Array[Dictionary]) -> void:
	var reach := float(FEEL["call_reach"])
	var any_calm := false
	for o in enemies:
		if o == e or o.group != e.group or o.health <= 0.0:
			continue
		if RulesMath.hypot(o.x - e.x, o.z - e.z) <= reach:
			o.alerted = true
			any_calm = any_calm or o.calm
	events.append({"type": "enemyCalls", "enemy": e})
	if any_calm:
		provoke(e.group, events)


func _has_warning(events: Array[Dictionary], group: String) -> bool:
	for ev in events:
		if ev["type"] == "crewWarning" and ev["group"] == group:
			return true
	return false


func _walk(e: Enemy, dx: float, dz: float, speed: float, dt: float) -> bool:
	if _world.solid_distance(e.x, e.z, dx, dz, WALL_LOOKAHEAD) != null:
		return false
	e.x += dx * speed * dt
	e.z += dz * speed * dt
	e.speed = speed
	return true


func _walk_facing(e: Enemy, dx: float, dz: float, speed: float, dt: float) -> bool:
	if not _walk(e, dx, dz, speed, dt):
		return false
	if dx * dx + dz * dz > 0.0001:
		e.heading = atan2(-dx, -dz)
	return true


func _knock_back(e: Enemy, dt: float) -> void:
	var speed := RulesMath.hypot(e.knock_x, e.knock_z)
	if speed < 0.05:
		e.knock_x = 0.0
		e.knock_z = 0.0
		return
	# The speed fades at 10/s; the step is its exact integral over dt (G-1301), so a blow carries a
	# body knock / 10 metres whatever the step length (a coarse 0.5 s step carried it 5x too far).
	var fade := exp(-dt * 10.0)
	var carry := (1.0 - fade) / 10.0
	var step := speed * carry
	if _world.solid_distance(e.x, e.z, e.knock_x / speed, e.knock_z / speed, WALL_LOOKAHEAD + step) == null:
		e.x += e.knock_x * carry
		e.z += e.knock_z * carry
	e.knock_x *= fade
	e.knock_z *= fade


func _emit(events: Array[Dictionary]) -> Array[Dictionary]:
	for ev in events:
		combat_event.emit(ev)
	return events


## punch() and shoot() append to the caller's array: emit only what they added.
func _emit_from(events: Array[Dictionary], start: int) -> void:
	for i in range(start, events.size()):
		combat_event.emit(events[i])
