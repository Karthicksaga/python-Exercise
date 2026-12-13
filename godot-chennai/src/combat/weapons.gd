## The weapon table (port of `combat/src/Weapons.ts`): what each weapon does. Game-design
## estimates, chosen so each weapon has a clear role against 100-health enemies; none is a
## measured real-world figure. A spec is a Dictionary with the keys below.
##
## The guns are data (13 Dec 2026, the owner: "more guns ... similar to the GTA style"): one
## `GunStats` resource each, listed in wheel order by `GunCatalog` (`assets/combat/guns/`), read
## once and turned into the spec Dictionary every caller already used, with the gun's own keys
## added (`magazine`, `reload`, `slot`, `hold`, `hands`, `holster`, the feel, the model points and
## the `npc` numbers). The two hand weapons (fists, the bat) stay here; street props are
## `FightProps`.
class_name Weapons
extends RefCounted

## Hand weapons (not guns), in the order the old table had them.
const MELEE := {
	# Punch 34, 1.9 m, 0.45 s (the values from before there was a weapon table).
	"fists": {"id": "fists", "name": "Fists", "kind": "melee", "damage": 34.0, "range": 1.9, "interval": 0.45, "pellets": 1, "spread": 0.0, "aim_assist": 1.2, "falloff_from": 1.0, "falloff_to": 1.0, "max_ammo": 0, "clip": 0, "price": 0, "slot": 0},
	# A cricket bat: two swings knock someone down.
	"bat": {"id": "bat", "name": "Cricket bat", "kind": "melee", "damage": 50.0, "range": 2.3, "interval": 0.7, "pellets": 1, "spread": 0.0, "aim_assist": 1.2, "falloff_from": 1.0, "falloff_to": 1.0, "max_ammo": 0, "clip": 0, "price": 300, "slot": 1},
}

static var _table: Dictionary = {}
static var _guns: Array[String] = []
static var _ids: Array[String] = []
static var _stats: Dictionary[String, GunStats] = {}


## Every weapon's spec by id (the hand weapons and every gun of the catalog).
static func table() -> Dictionary:
	_ensure()
	return _table


## Every weapon id: the hand weapons, then the guns in wheel order.
static func ids() -> Array[String]:
	_ensure()
	return _ids


## Guns in wheel order (slot, then the catalog's order): the order the weapon button cycles.
static func guns() -> Array[String]:
	_ensure()
	return _guns


## A gun's resource (null for anything else).
static func stats(id: String) -> GunStats:
	_ensure()
	return _stats.get(id) as GunStats


static func _ensure() -> void:
	if not _table.is_empty():
		return
	var table := MELEE.duplicate(true)
	var ids: Array[String] = ["fists", "bat"]
	var guns: Array[String] = []
	var stats: Dictionary[String, GunStats] = {}
	var catalog := load(GunCatalog.PATH) as GunCatalog
	var rows: Array[GunStats] = []
	if catalog != null:
		rows.assign(catalog.guns)
	else:
		push_error("Weapons: the gun catalog %s did not load" % GunCatalog.PATH)
	# Stable by slot: the catalog's order within a slot.
	var order: Array[int] = []
	for i in rows.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return rows[a].slot < rows[b].slot or (rows[a].slot == rows[b].slot and a < b))
	for i in order:
		var g := rows[i]
		if g == null or g.id == "" or table.has(g.id):
			continue
		table[g.id] = gun_spec(g)
		stats[g.id] = g
		guns.append(g.id)
		ids.append(g.id)
	_stats = stats
	_guns = guns
	_ids = ids
	_table = table


## A gun resource as the rules' spec Dictionary.
static func gun_spec(g: GunStats) -> Dictionary:
	return {
		"id": g.id, "name": g.display_name, "kind": "gun", "damage": g.damage, "range": g.range_m,
		"interval": g.interval, "pellets": g.pellets, "spread": g.spread, "aim_assist": g.aim_assist,
		"falloff_from": g.falloff_from, "falloff_to": g.falloff_to, "max_ammo": g.max_ammo, "clip": g.clip,
		"price": g.price, "magazine": maxi(1, g.magazine), "reload": g.reload_time, "slot": g.slot,
		"hold": g.hold, "hands": g.hands, "holster": g.holster, "police_issue": g.police_issue,
		"npc": {"damage": g.npc_damage, "range": g.npc_range, "interval": g.npc_interval, "accuracy": g.npc_accuracy},
	}


## A weapon's spec; a street prop's comes from `FightProps` (G-1600).
static func spec(id: String) -> Dictionary:
	if FightProps.is_prop(id):
		return FightProps.spec(id)
	return table()[id]


## A weapon of the table or a street prop (G-1600).
static func is_weapon(id: Variant) -> bool:
	return (id is String or id is StringName) and (table().has(str(id)) or FightProps.is_prop(id))


static func is_gun(id: String) -> bool:
	return table().has(id) and table()[id]["kind"] == "gun"


## The rules for a gun in a fighter's or officer's hand ({damage, range, interval, accuracy}) by id,
## every gun of the catalog (`Combat.ENEMY_GUNS`).
static func enemy_guns() -> Dictionary:
	var out := {}
	for id in guns():
		out[id] = (spec(id)["npc"] as Dictionary).duplicate()
	return out


## Wheel slot of a weapon id (0 fists, 1 bat or a street prop, 2..6 the guns').
static func slot_of(id: String) -> int:
	if id == "" or id == "fists":
		return 0
	if FightProps.is_prop(id) or id == "bat":
		return 1
	return int(spec(id).get("slot", 2)) if is_gun(id) else 1


## Share of the damage that lands at a distance: 1 near, down to `falloff_to` at the range, 0 beyond.
static func damage_factor(w: Dictionary, distance: float) -> float:
	var r: float = w["range"]
	if distance > r:
		return 0.0
	var full: float = r * float(w["falloff_from"])
	if distance <= full:
		return 1.0
	var t := (distance - full) / maxf(1e-6, r - full)
	return 1.0 + (float(w["falloff_to"]) - 1.0) * t


## Damage of one hit (one pellet) at a distance, in whole health points.
static func hit_damage(w: Dictionary, distance: float) -> int:
	return RulesMath.js_round_int(float(w["damage"]) * damage_factor(w, distance))


## A pellet's direction: the aim plus a stray within the spread. `roll` in [0, 1).
static func stray_angle(w: Dictionary, aim: float, roll: float) -> float:
	return aim + (roll * 2.0 - 1.0) * float(w["spread"])
