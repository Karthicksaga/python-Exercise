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
const ENEMY_GUNS := {
	"pistol": {"damage": 7.0, "range": 22.0, "interval": 1.5, "accuracy": 0.45},
	"shotgun": {"damage": 15.0, "range": 11.0, "interval": 2.2, "accuracy": 0.6},
	"smg": {"damage": 4.0, "range": 20.0, "interval": 0.55, "accuracy": 0.3},
}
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
	# Just over a stun, a light blow is traded, not a stagger (G-952): no stun, the blow under way
	# goes on.
	var trades := e.poise > 0.0 and not counter and not finisher and not bool(reaction["heavy"])
	if not trades:
		e.stun = maxf(e.stun, reaction["stun"])
		e.windup = -1.0
	e.since_hit = 0.0
	e.heavy_hit = counter or bool(reaction["heavy"])
	var away := RulesMath.hypot(e.x - fx, e.z - fz)
	if away > 0.01:
		var nx := (e.x - fx) / away
		var nz := (e.z - fz) / away
		e.hit_dx = nx
		e.hit_dz = nz
		# Knock-back travels over about a fifth of a second; each blow of the chain pushes its own
		# distance (G-1301, `MeleeFeel.knock_scale`: a jab rocks, a cross pushes a step).
		var knock := float(reaction["knock"]) * 5.0 * MeleeFeel.knock_scale(move)
		e.knock_x = nx * knock
		e.knock_z = nz * knock
	# The chain's finisher takes a standing enemy off their feet (G-950): they fall back, lie a
	# moment and get up, out of the fight meanwhile.
	var floors := finisher and e.health - amount > 0.0
	if floors:
		e.floored = float(FEEL["floored_for"])
		e.heavy_hit = true
		e.knock_x *= 1.3
		e.knock_z *= 1.3
	var band := NpcReactions.enemy_band(e.heavy_hit, counter, e.health - amount <= 0.0, floors)
	events.append({"type": "enemyHit", "enemy": e, "damage": amount, "heavy": e.heavy_hit, "counter": counter, "move": move, "weapon": weapon, "finisher": finisher, "band": band, "trades": trades})
	_damage_enemy(e, amount, events)


func _damage_enemy(e: Enemy, amount: float, events: Array[Dictionary]) -> void:
	if e.health <= 0.0:
		return
	e.health = maxf(0.0, e.health - amount)
	if e.calm:
		provoke(e.group, events)
	e.alerted = true
	if e.health > 0.0:
		return
	e.down_for = 0.0
	e.speed = 0.0
	events.append({"type": "enemyDown", "enemy": e})
	if remaining(e.group) == 0:
		events.append({"type": "groupCleared", "group": e.group})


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
		elif chain_move != "" and combo.has(chain_move):
			move = chain_move
		else:
			move = Melee.next_combo_move(_combo_last, _since_swing)
		_combo_last = "" if move == "bat" else move
		damage *= (1.0 if move == "bat" else float(FEEL["combo"][move]))
	_since_swing = 0.0
	last_swing = move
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
		_hit_enemy(best, damage, events, p.x, p.z, String(melee["id"]) if kick_kind == "" else "fists", move, finisher)
	elif not best_civilian.is_empty():
		events.append({"type": "civilianHit", "id": best_civilian["id"], "source": str(best_civilian.get("source", "")), "damage": damage, "heavy": Melee.hit_reaction(damage, move)["heavy"], "weapon": melee["id"], "move": move, "fromX": p.x, "fromZ": p.z, "toX": best_civilian["x"], "toZ": best_civilian["z"]})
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
	_dodging = maxf(0.0, _dodging - dt)
	_dodge_wait = maxf(0.0, _dodge_wait - dt)
	_counter_window = maxf(0.0, _counter_window - dt)
	if health > 0.0 and _since_hurt > REGEN_DELAY:
		health = minf(PLAYER_MAX_HEALTH, health + REGEN_RATE * dt)

	# Melee fighters take turns: a couple attack, the rest circle and wait.
	var brawlers: Array = []
	for e in enemies:
		if e.health > 0.0 and not e.calm and e.alerted and not e.armed:
			brawlers.append({"id": e.id, "distance": RulesMath.hypot(p.x - e.x, p.z - e.z)})
	_attackers = Melee.choose_attackers(brawlers, _attackers)
	_shooters_in -= dt
	if _shooters_in <= 0.0:
		_shooters_in = SHOOTERS_EVERY
		_choose_shooters(p)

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
		if e.floored > 0.0:
			# Down after the finisher: lies, gets up, then fights on.
			e.floored = maxf(0.0, e.floored - dt)
			e.windup = -1.0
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
			if distance < ENEMY_NOTICE and _world.line_of_sight(e.x, e.z, p.x, p.z):
				e.alerted = true
			else:
				continue
		if health <= 0.0 or distance < 0.01:
			continue
		e.heading = atan2(-dx, -dz)
		var ux := dx / distance
		var uz := dz / distance
		if e.stun > 0.0:
			continue
		# Badly hurt: shout for the rest of the group (G-953), who come even without seeing the player.
		if not e.called and e.health < e.max_health * float(FEEL["call_below"]):
			e.called = true
			_call_friends(e, events)

		# A wound-up punch or swing lands now, if the player is still in reach.
		if e.windup >= 0.0:
			e.windup -= dt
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
					var amount := fist * 0.7 if e.armed else float(ENEMY_MELEE.get(e.weapon, fist)) * (share if e.weapon == "fists" else 1.0)
					_hurt_player(amount, events, true, p.blocking, e, p.block_for)
			continue

		# Badly hurt: back off once (not the boss), only with open ground behind.
		if not e.retreated and e.max_health <= 150.0 and e.health < e.max_health * float(FEEL["retreat_below"]):
			e.retreated = true
			if _world.solid_distance(e.x, e.z, -ux, -uz, 3.0) == null:
				e.retreat = FEEL["retreat_for"]
		if e.retreat > 0.0:
			e.retreat -= dt
			if not _walk(e, -ux, -uz, ENEMY_SPEED * 0.8, dt):
				e.retreat = 0.0
			continue

		# Armed police flank, take cover and fire in turns (G-1013).
		if e.armed and Wanted.is_police_group(e.group) and ENEMY_GUNS.has(e.weapon):
			_police_gun(e, p, distance, ux, uz, dt, events)
			continue

		var gun: Dictionary = ENEMY_GUNS.get(e.weapon, ENEMY_GUNS["pistol"]) if e.armed else {}
		var sees := not gun.is_empty() and distance < float(gun["range"]) and _world.line_of_sight(e.x, e.z, p.x, p.z)
		if not gun.is_empty() and sees and distance > 5.0:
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
			if e.cooldown == 0.0 and not p.in_vehicle and not p.shielded and (e.armed or _attackers.has(e.id)):
				e.attacks += 1
				if e.weapon == "bat":
					e.next_move = "bat"
				else:
					# One roll a blow, as before: the cross of a brawler's one-two, else its style's move.
					var roll := float(_random.call())
					e.next_move = "cross" if e.follow_up else Melee.enemy_move(e.style, roll)
				e.follow_up = false
				var windup := float(FEEL["windup"]) + float((Melee.ENEMY_MOVES.get(e.next_move, Melee.ENEMY_MOVES["jab"]) as Dictionary)["windup"])
				# From outside the player's view the blow is telegraphed longer (fair to a player
				# who cannot see it coming; the grunt is heard).
				var bearing := atan2(-(e.x - p.x), -(e.z - p.z))
				var behind := RulesMath.angle_between(bearing, p.heading) > float(FEEL["behind_arc"])
				if behind:
					windup *= float(FEEL["behind_windup"])
				e.windup = windup
				e.windup_total = windup
				var style: Dictionary = Melee.STYLES.get(e.style, Melee.STYLES["brawler"])
				e.feint = bool(style["feints"]) and e.weapon != "bat" and e.attacks % int(FEEL["feint_every"]) == 0
				events.append({"type": "enemyWindup", "enemy": e, "move": e.next_move, "windup": windup, "behind": behind, "feint": e.feint})
			continue
		if not e.armed and not _attackers.has(e.id) and distance < float(FEEL["circle_at"]) + 3.0:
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
		e.x += move_x * ENEMY_SPEED * dt
		e.z += move_z * ENEMY_SPEED * dt
		e.speed = ENEMY_SPEED
	return _emit(events)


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
func _police_gun(e: Enemy, p: PlayerState, distance: float, ux: float, uz: float, dt: float, events: Array[Dictionary]) -> void:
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
		if to.length() > 0.35 and not _walk(e, to.x / to.length(), to.y / to.length(), PoliceTactics.RUN_SPEED, dt):
			e.cover_for = 0.0
		if e.cover_for > 0.0:
			return
		e.tactic_in = 0.0
	if e.tactic_in <= 0.0:
		e.tactic_in = PoliceTactics.TACTIC_EVERY + float(_random.call()) * PoliceTactics.TACTIC_JITTER
		var hurt := e.since_hit < PoliceTactics.COVER_AFTER_HIT or (e.health < e.max_health * PoliceTactics.COVER_BELOW and float(_random.call()) < 0.5)
		if hurt and e.sees and _take_cover(e, p):
			return
		var slot := PoliceTactics.flank_point(p.x, p.z, p.heading, e.id, e.weapon)
		e.goal_x = slot.x
		e.goal_z = slot.y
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
	# Out of sight or of range: close in on the player; else make for the slot, strafing there.
	var goal := Vector2(p.x, p.z) if not e.sees else Vector2(e.goal_x, e.goal_z)
	var to_goal := goal - Vector2(e.x, e.z)
	var far := to_goal.length()
	if not e.sees and distance < 2.5:
		_walk(e, -uz * e.strafe, ux * e.strafe, float(FEEL["strafe_speed"]), dt)
	elif far > PoliceTactics.ARRIVED:
		if not _step_round_walls(e, to_goal / far, PoliceTactics.RUN_SPEED if far > 4.0 else float(FEEL["strafe_speed"]), dt):
			e.tactic_in = 0.0
	elif not _walk(e, -uz * e.strafe, ux * e.strafe, float(FEEL["strafe_speed"]) * 0.7, dt):
		e.strafe = -e.strafe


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
		if _walk(e, mx, mz, speed, dt):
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
