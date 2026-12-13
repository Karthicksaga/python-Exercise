## The player's weapons (port of `Arsenal` in `combat/src/Weapons.ts`): owned weapons, rounds per
## gun, the gun in hand and the time to the next shot or swing. Saved as {owned, ammo, gun}
## (`cow-weapons-v1`).
##
## Magazines (13 Dec 2026, GTA-style guns): `ammo_of` is every round carried, as before; `loaded`
## is how many of them are in the gun (at most its `magazine`). A gun that was empty is loaded at
## once when rounds come (a picked-up gun comes loaded); the last round fired starts the reload
## (the gun's `reload` seconds), as does `reload()`. Nothing fires while reloading; switching guns
## stops a reload (the rounds stay in the reserve).
class_name Arsenal
extends RefCounted

var _owned: Array[String] = ["fists", "pistol"]
var _rounds: Dictionary = {}
var _current := "pistol"
## Rounds in each gun's magazine (id -> int), never more than `ammo_of`.
var _mag: Dictionary = {}
## The gun being reloaded ("" none) and the seconds left.
var _reloading := ""
var _reload_left := 0.0
var _gun_cooldown := 0.0
var _melee_cooldown := 0.0
## Whether an owned bat is in hand for HIT (owner, 7 Dec 2026: hands free until a weapon is drawn).
## True by default so the rules on their own swing the bat once owned (TD-27); the game's
## `ArmsWiring` sets it from what the player has drawn.
var bat_drawn := true
## A street prop in the hand (G-1600, `FightProps`): "" none. Held, not owned: never saved, dropped
## when something else is drawn; `prop_uses` hits left before it breaks (0: never). `prop_drawn`
## as `bat_drawn` (the game's `ArmsWiring` sets it).
var prop := ""
var prop_uses := 0
var prop_drawn := true
## Combat-skill bonuses updated by `Combat` (Level 2+: faster swings; Level 5: extra prop uses).
var melee_speed_mult := 1.0
var prop_bonus_uses := 0


func has(id: String) -> bool:
	return _owned.has(id)


## The gun in hand (spec).
func gun() -> Dictionary:
	return Weapons.spec(_current)


## What HIT swings: the bat once owned and drawn (`bat_drawn`), else the fists.
func melee() -> Dictionary:
	if prop != "" and prop_drawn:
		return Weapons.spec(prop)
	return Weapons.spec("bat") if _owned.has("bat") and bat_drawn else Weapons.spec("fists")


func ammo_of(id: String) -> int:
	return _rounds.get(id, 0)


func set_ammo(id: String, rounds: float) -> void:
	var before := ammo_of(id)
	var now := maxi(0, mini(int(Weapons.spec(id)["max_ammo"]), floori(rounds)))
	_rounds[id] = now
	if not Weapons.is_gun(id):
		return
	var in_gun := int(_mag.get(id, 0))
	if before == 0 and _reloading != id:
		in_gun = mini(magazine_of(id), now)
	_mag[id] = mini(in_gun, now)


## Rounds in gun `id`'s magazine now.
func loaded(id: String) -> int:
	return mini(int(_mag.get(id, 0)), ammo_of(id))


## Rounds carried for gun `id` outside its magazine.
func reserve(id: String) -> int:
	return ammo_of(id) - loaded(id)


## The magazine's size of gun `id` (1 for anything without one).
func magazine_of(id: String) -> int:
	return maxi(1, int(Weapons.spec(id).get("magazine", 1))) if Weapons.is_gun(id) else 1


## The gun being reloaded now ("" none).
func reloading() -> String:
	return _reloading


## 0 at the start of the reload .. 1 done; 1 when not reloading.
func reload_progress() -> float:
	if _reloading == "":
		return 1.0
	var t := float(Weapons.spec(_reloading).get("reload", 1.0))
	return clampf(1.0 - _reload_left / maxf(0.01, t), 0.0, 1.0)


## Reload the gun in hand (R on the pad's side, the reload key): false when it is full, empty of
## spare rounds or already reloading.
func reload() -> bool:
	var id := _current
	if _reloading != "" or not Weapons.is_gun(id) or loaded(id) >= magazine_of(id) or reserve(id) <= 0:
		return false
	_reloading = id
	_reload_left = float(Weapons.spec(id).get("reload", 1.0))
	return true


## Add a weapon (or rounds for one owned). Returns the rounds actually added. `rounds` < 0: a clip.
func give(id: String, rounds: int = -1) -> int:
	if FightProps.is_prop(id):
		take_prop(id)
		return 0
	if not _owned.has(id):
		_owned.append(id)
	var w := Weapons.spec(id)
	if w["kind"] == "melee":
		return 0
	var before := ammo_of(id)
	set_ammo(id, before + (int(w["clip"]) if rounds < 0 else rounds))
	return ammo_of(id) - before


## Guns owned, in button order.
func guns() -> Array[String]:
	var out: Array[String] = []
	for id in Weapons.guns():
		if _owned.has(id):
			out.append(id)
	return out


## Seconds until the next swing may land (0: ready).
func melee_ready_in() -> float:
	return _melee_cooldown


## Next owned gun; a short pause before it fires stops switching beating the fire rate.
func cycle() -> String:
	var list := guns()
	var at := list.find(_current)
	_set_current(list[(at + 1) % list.size()] if list.size() > 0 else "pistol")
	_gun_cooldown = maxf(_gun_cooldown, 0.25)
	return _current


func select(id: String) -> bool:
	if not _owned.has(id) or not Weapons.is_gun(id):
		return false
	_set_current(id)
	return true


## Another gun in hand: a reload under way stops (its rounds stay in the reserve).
func _set_current(id: String) -> void:
	if id != _current and _reloading != "":
		_reloading = ""
		_reload_left = 0.0
	_current = id


func tick(dt: float) -> void:
	_gun_cooldown = maxf(0.0, _gun_cooldown - dt)
	_melee_cooldown = maxf(0.0, _melee_cooldown - dt)
	if _reloading != "":
		_reload_left -= dt
		if _reload_left <= 0.0:
			_mag[_reloading] = mini(magazine_of(_reloading), ammo_of(_reloading))
			_reloading = ""
			_reload_left = 0.0


## Fire the gun in hand if ready and loaded (one round). Returns its spec, or {} for no shot. An
## empty magazine with rounds in reserve starts the reload instead.
func try_fire() -> Dictionary:
	var g := gun()
	var id := str(g["id"])
	if _gun_cooldown > 0.0 or ammo_of(id) <= 0 or _reloading != "":
		return {}
	if loaded(id) <= 0:
		reload()
		return {}
	_gun_cooldown = g["interval"]
	# Read before the round leaves `ammo_of`: `loaded` is capped by it, so reading after took two.
	var in_gun := loaded(id)
	_rounds[id] = ammo_of(id) - 1
	_mag[id] = in_gun - 1
	if int(_mag[id]) <= 0 and ammo_of(id) > 0:
		reload()
	return g


## Swing or punch if recovered. Returns the spec, or {}.
func try_swing() -> Dictionary:
	if _melee_cooldown > 0.0:
		return {}
	var m := melee()
	_melee_cooldown = float(m["interval"]) * melee_speed_mult
	return m


## Takes street prop `id` in hand (the one held before is let go: the caller drops it). Returns
## the prop that was held, "" none.
func take_prop(id: String) -> String:
	var before := prop
	prop = id
	var base := FightProps.uses(id)
	prop_uses = (base + prop_bonus_uses) if base > 0 else 0
	prop_drawn = true
	return before


## Lets go of the prop in hand; returns it ("" none).
func drop_prop() -> String:
	var before := prop
	prop = ""
	prop_uses = 0
	return before


## A blow with the prop landed: it wears. True when it broke (it is gone from the hand).
func wear_prop() -> bool:
	if prop == "" or prop_uses <= 0:
		return false
	prop_uses -= 1
	if prop_uses > 0:
		return false
	prop = ""
	return true


func save() -> Dictionary:
	var ammo := {}
	for id in Weapons.guns():
		if ammo_of(id) > 0:
			ammo[id] = ammo_of(id)
	return {"owned": _owned.duplicate(), "ammo": ammo, "gun": _current}


## Restore a save; anything unknown or damaged is ignored.
func load_save(data: Variant) -> void:
	reset()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var owned: Variant = d.get("owned")
	if owned is Array:
		for id: Variant in owned:
			if Weapons.is_weapon(id) and not FightProps.is_prop(id) and not _owned.has(str(id)):
				_owned.append(str(id))
	var ammo_value: Variant = d.get("ammo")
	if ammo_value is Dictionary:
		var ammo: Dictionary = ammo_value
		for id: Variant in ammo:
			var rounds: Variant = ammo[id]
			if Weapons.is_weapon(id) and (rounds is int or rounds is float):
				set_ammo(str(id), rounds)
	if Weapons.is_weapon(d.get("gun")):
		select(str(d["gun"]))


func reset() -> void:
	_owned = ["fists", "pistol"]
	_rounds.clear()
	_mag.clear()
	_reloading = ""
	_reload_left = 0.0
	_current = "pistol"
	_gun_cooldown = 0.0
	_melee_cooldown = 0.0
	prop = ""
	prop_uses = 0
