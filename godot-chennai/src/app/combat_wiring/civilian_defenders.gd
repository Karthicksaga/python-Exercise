class_name CivilianDefenders
extends RefCounted
## Civilians who fight back (decision G-1015; the owner's playtest of 4 Dec 2026: "some NPCs must
## fight back: a share of adult men with courage fight back with punches or grab a nearby weapon;
## shopkeepers defend; witnesses call the police"). Composition glue between the people's owners
## (`StreetReactions` for walkers and crowd adults, `Railway` for platform passengers) and the fight
## rules (`Combat`): a person who decides to fight (`NpcRules.fights_back`, `NpcRules.intervenes`)
## is lent here and becomes an ordinary `Combat` enemy in a group of their own ("civ:<n>"), with the
## health they had left and their weapon (`NpcRules.weapon_of`: fists, or a bat a shopkeeper or a
## labourer grabs), drawn as themselves (`Fighters.set_person`; on their platform's floor at a
## station). The fight's own rules then apply: wind-ups, blows, blocks, the finisher.
## - They give up when the player is `NpcRules.GIVE_UP_BEYOND` m off or nothing has happened for
##   `NpcRules.GIVE_UP_AFTER` s: the person goes back to the street where they stand (a platform
##   passenger walks off).
## - Killed, they stay down like any fighter (`Fighters` keeps the body) and the killing is reported
##   (`pedestrianKilled`, seen: they were fighting in the open).
## - At most `NpcRules.DEFENDERS_MAX` at once (each is a fighter's figure on a phone). Never a child:
##   the owners never lend one and `NpcRules.courage_of` is 0 for any minor.

const GROUP := "civ:"

var combat: Combat
var fighters: Fighters = null
var street: StreetReactions = null
## A crime with whether it was seen: (crime: String, seen: bool). Invalid: not reported.
var report_seen: Callable = Callable()
## Defenders lent in all (tests).
var lent := 0
## group -> {who: StringName, id: int, person: String, enemy: int, quiet: float, dead: bool, x, z, heading}
var _by_group: Dictionary[String, Dictionary] = {}
var _next := 1


static func make(rules: Combat, figures: Fighters) -> CivilianDefenders:
	var d := CivilianDefenders.new()
	d.combat = rules
	d.fighters = figures
	return d


## A person steps up to fight (the owners' `lend_to`): who &"walker", &"crowd" or &"rail", their id
## there, cast `person`, world point, floor height `y` (scene), heading, health left, weapon. False
## when no defender can be added (the cap) or they have nothing left.
func lend(who: StringName, id: int, person: String, at: Vector2, y: float, heading: float, health: float, weapon: String) -> bool:
	if _by_group.size() >= NpcRules.DEFENDERS_MAX or health <= 0.0 or person == "":
		return false
	var group := "%s%d" % [GROUP, _next]
	_next += 1
	var carries := weapon if weapon == "bat" else ""
	combat.spawn_group(group, [EnemySpot.make(at.x, at.y, false, health, carries)])
	var enemy: Combat.Enemy = null
	for e in combat.enemies:
		if e.group == group:
			enemy = e
	if enemy == null:
		return false
	enemy.alerted = true
	enemy.heading = heading
	# Squaring up takes a moment: no blow in the first second.
	enemy.cooldown = 1.0
	if fighters != null:
		fighters.set_person(enemy.id, person)
		if who == &"rail":
			fighters.set_floor(enemy.id, y)
	_by_group[group] = {"who": who, "id": id, "person": person, "enemy": enemy.id, "quiet": 0.0, "dead": false, "x": at.x, "z": at.y, "heading": heading}
	lent += 1
	return true


## The defenders' groups now (the combat wiring keeps them).
func groups() -> Array[String]:
	var out: Array[String] = []
	for g: String in _by_group:
		out.append(g)
	return out


## Defenders fighting now (tests): [{who, id, person, health, x, z}].
func out() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for g: String in _by_group:
		var info := _by_group[g]
		var e := _enemy(int(info["enemy"]))
		list.append({"who": info["who"], "id": info["id"], "person": info["person"], "health": e.health if e != null else 0.0, "x": info["x"], "z": info["z"], "dead": info["dead"]})
	return list


func _enemy(id: int) -> Combat.Enemy:
	for e in combat.enemies:
		if e.id == id:
			return e
	return null


## Each fixed step after the fight's: deaths reported, the ones who gave up (or were taken off by a
## new game, a knock-out, an arrest) handed back.
func step(dt: float, at: Vector2) -> void:
	for group: String in _by_group.keys():
		var info := _by_group[group]
		var e := _enemy(int(info["enemy"]))
		if e == null:
			# Taken off the field: the body went (after a death) or everyone was cleared.
			if not bool(info["dead"]):
				_give_back(info)
			_by_group.erase(group)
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
		info["quiet"] = 0.0 if e.since_hit < dt * 1.5 or e.windup >= 0.0 else float(info["quiet"]) + dt
		if Vector2(e.x, e.z).distance_to(at) > NpcRules.GIVE_UP_BEYOND or float(info["quiet"]) > NpcRules.GIVE_UP_AFTER:
			combat.remove_group(group)
			_give_back(info)
			_by_group.erase(group)


func _give_back(info: Dictionary) -> void:
	if street != null and info["who"] != &"rail":
		street.give_back(int(info["id"]), Vector2(float(info["x"]), float(info["z"])), float(info["heading"]))
