class_name CivilianDefenders
extends RefCounted
## Civilians who fight back (decision G-1015; the owner's playtest of 4 Dec 2026: "some NPCs must
## fight back: a share of adult men with courage fight back with punches or grab a nearby weapon;
## shopkeepers defend; witnesses call the police"). Composition glue between the people's owners
## (`StreetReactions` for walkers and crowd adults, `Railway` for platform passengers) and the fight
## rules (`Combat`): a person who decides to fight (`NpcRules.fights_back`, `NpcRules.intervenes`)
## is lent here and becomes an ordinary `Combat` enemy in a group of their own ("civ:<n>"), with the
## health they had left and their weapon (`NpcRules.weapon_of`: fists, a bat a guard or a labourer
## grabs, or what is at hand at a stall, G-1600: a broom, a ladle, a pan), drawn as themselves
## (`Fighters.set_person`; on their platform's floor at a station). A vendor or shopkeeper fights as
## the tough vendor (`StreetToughs`, G-1601: guards, knocked out rather than killed by blows, gives up
## and runs). The fight's own rules then apply: wind-ups, blows, blocks, the finisher.
##
## Street trouble (G-1601, `StreetTrouble`): walkers who pick a fight with the player are lent the
## same way (`join_trouble`) into one shared group ("row:<n>") with a hard-case profile; they square
## up first and the player may walk away (`StreetToughs.TAUNT_LEAVE`).
## - They give up when the player is `NpcRules.GIVE_UP_BEYOND` m off or nothing has happened for
##   `NpcRules.GIVE_UP_AFTER` s, or run off (`enemyFled`): the person goes back to the street where
##   they stand (a platform passenger walks off).
## - Killed (a gun, a vehicle), they stay down like any fighter (`Fighters` keeps the body) and the
##   killing is reported (`pedestrianKilled`, seen: they were fighting in the open).
## - At most `NpcRules.DEFENDERS_MAX` defenders and `trouble_cap` trouble-makers at once (each is a
##   fighter's figure on a phone). Never a child: the owners never lend one, `NpcRules.courage_of`
##   is 0 for any minor and `Fighters.set_person` refuses one.

const GROUP := "civ:"
const TROUBLE := "row:"
## The push of the blow that turns a person into a fighter, m/s (a tenth of it in metres).
const LENT_KNOCK := 5.0

var combat: Combat
var fighters: Fighters = null
var street: StreetReactions = null
## A crime with whether it was seen: (crime: String, seen: bool). Invalid: not reported.
var report_seen: Callable = Callable()
## Trouble-makers out at once at most (`StreetTrouble` sets it from the fighters' cap).
var trouble_cap := StreetToughs.GROUP_MAX
## Defenders lent in all (tests), and trouble-makers.
var lent := 0
var lent_trouble := 0
## enemy id -> {who: StringName, id: int, person: String, group, trouble: bool, quiet: float, dead: bool, x, z, heading}
var _by_enemy: Dictionary[int, Dictionary] = {}
var _next := 1


static func make(rules: Combat, figures: Fighters) -> CivilianDefenders:
	var d := CivilianDefenders.new()
	d.combat = rules
	d.fighters = figures
	return d


func _count(trouble: bool) -> int:
	var n := 0
	for k: int in _by_enemy:
		if bool(_by_enemy[k]["trouble"]) == trouble:
			n += 1
	return n


## A person steps up to fight (the owners' `lend_to`): who &"walker", &"crowd" or &"rail", their id
## there, cast `person`, world point, floor height `y` (scene), heading, health left, weapon. False
## when no defender can be added (the cap) or they have nothing left.
func lend(who: StringName, id: int, person: String, at: Vector2, y: float, heading: float, health: float, weapon: String) -> bool:
	if _count(false) >= NpcRules.DEFENDERS_MAX or health <= 0.0 or person == "" or not _may_fight(person):
		return false
	var group := "%s%d" % [GROUP, _next]
	_next += 1
	var carries := weapon if weapon == "bat" or FightProps.is_prop(weapon) else ""
	var enemy := combat.join_group(group, EnemySpot.make(at.x, at.y, false, health, carries))
	enemy.alerted = true
	enemy.heading = heading
	# Squaring up takes a moment: no blow in the first second.
	enemy.cooldown = 1.0
	if street != null and street.blow_from != Vector2.INF and at.distance_to(street.blow_from) > 0.01:
		# The blow that made them fight: they reel from it, then turn round.
		var way := (at - street.blow_from).normalized()
		enemy.hit_dx = way.x
		enemy.hit_dz = way.y
		enemy.knock_x = way.x * LENT_KNOCK
		enemy.knock_z = way.y * LENT_KNOCK
		enemy.stun = Combat.BEHIND_STUN
		enemy.since_hit = 0.0
		enemy.cooldown = 1.4
	if StreetToughs.profile_of(person) == "vendor":
		combat.apply_profile(enemy, "vendor", carries, id, true)
	_take(enemy, who, id, person, y, group, false)
	lent += 1
	return true


## A walker who starts trouble joins `group` (G-1601) as a hard case of `profile` (their prop and
## cash from the profile, their full health): squares up, then fights. The owners' lend signature
## is kept (`StreetReactions.lend_walker`): health and weapon are theirs, unused here.
func join_trouble(group: String, profile: String, who: StringName, id: int, person: String, at: Vector2, y: float, heading: float) -> bool:
	if _count(true) >= trouble_cap or person == "" or not StreetToughs.has(profile) or not _may_fight(person):
		return false
	var enemy := combat.join_group(group, EnemySpot.make(at.x, at.y, false))
	combat.apply_profile(enemy, profile, "?", id)
	enemy.alerted = true
	enemy.heading = heading
	enemy.cooldown = 0.6
	_take(enemy, who, id, person, y, group, true)
	lent_trouble += 1
	return true


## Whether cast member `person` may be a fighter (`FightSafety.protected`: never a minor or a
## student). Without the cast to ask (no fighters' pool) nobody is: an unknown person is protected.
func _may_fight(person: String) -> bool:
	if fighters == null or fighters.pool == null or fighters.pool.manifest == null:
		return false
	return not FightSafety.protected(person, fighters.pool.manifest.entry(person))


## A new trouble group's name.
func new_trouble_group() -> String:
	var g := "%s%d" % [TROUBLE, _next]
	_next += 1
	return g


func _take(enemy: Combat.Enemy, who: StringName, id: int, person: String, y: float, group: String, trouble: bool) -> void:
	if fighters != null:
		fighters.set_person(enemy.id, person)
		if who == &"rail":
			fighters.set_floor(enemy.id, y)
	_by_enemy[enemy.id] = {"who": who, "id": id, "person": person, "group": group, "trouble": trouble, "quiet": 0.0, "dead": false, "x": enemy.x, "z": enemy.z, "heading": enemy.heading}


## The defenders' and trouble-makers' groups now (the combat wiring keeps them).
func groups() -> Array[String]:
	var out: Array[String] = []
	for k: int in _by_enemy:
		var g := str(_by_enemy[k]["group"])
		if not out.has(g):
			out.append(g)
	return out


## Trouble-makers out now.
func trouble_out() -> int:
	return _count(true)


## Defenders fighting now (tests): [{who, id, person, health, x, z, dead, group, trouble}].
func out() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for k: int in _by_enemy:
		var info := _by_enemy[k]
		var e := _enemy(k)
		list.append({"who": info["who"], "id": info["id"], "person": info["person"], "health": e.health if e != null else 0.0, "x": info["x"], "z": info["z"], "dead": info["dead"], "group": info["group"], "trouble": info["trouble"]})
	return list


func _enemy(id: int) -> Combat.Enemy:
	for e in combat.enemies:
		if e.id == id:
			return e
	return null


## Each fixed step after the fight's: deaths reported, the ones who gave up (or ran off, or were
## taken off by a new game, a knock-out, an arrest) handed back.
func step(dt: float, at: Vector2) -> void:
	var leave: Dictionary[String, bool] = {}
	for k: int in _by_enemy.keys():
		var info := _by_enemy[k]
		var e := _enemy(k)
		if e == null:
			# Taken off the field: ran off, the body went (after a death) or everyone was cleared.
			if not bool(info["dead"]):
				_give_back(info)
			_by_enemy.erase(k)
			continue
		info["x"] = e.x
		info["z"] = e.z
		info["heading"] = e.heading
		if e.health <= 0.0:
			if not bool(info["dead"]):
				info["dead"] = true
				if street != null and info["who"] != &"rail":
					street.lent_died(int(info["id"]), Vector2(e.x, e.z))
				if report_seen.is_valid():
					report_seen.call("pedestrianKilled", true)
			continue
		var busy := e.since_hit < dt * 1.5 or e.windup >= 0.0 or e.taunt > 0.0 or e.floored > 0.0 or e.fleeing >= 0.0
		info["quiet"] = 0.0 if busy else float(info["quiet"]) + dt
		var far := Vector2(e.x, e.z).distance_to(at)
		# Squaring up, the player walked away: it is let go (G-1601).
		var walked := e.taunt > 0.0 and far > StreetToughs.TAUNT_LEAVE
		if walked or far > NpcRules.GIVE_UP_BEYOND or float(info["quiet"]) > NpcRules.GIVE_UP_AFTER:
			leave[str(info["group"])] = true
	for g: String in leave:
		combat.remove_group(g)
		for k: int in _by_enemy.keys():
			if str(_by_enemy[k]["group"]) == g:
				if not bool(_by_enemy[k]["dead"]):
					_give_back(_by_enemy[k])
				_by_enemy.erase(k)


func _give_back(info: Dictionary) -> void:
	if street != null and info["who"] != &"rail":
		street.give_back(int(info["id"]), Vector2(float(info["x"]), float(info["z"])), float(info["heading"]))
