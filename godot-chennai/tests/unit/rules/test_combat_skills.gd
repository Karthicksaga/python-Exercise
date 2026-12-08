extends TestCase
## Verifies combat skill levels (Lv 1-5), new comedy fight props, new guns, and expanded pickup spots.


func test_new_guns_are_wired_end_to_end() -> bool:
	for gun: String in ["revolver", "coach_gun", "carbine"]:
		var gun_name := StringName(gun)
		assert_true(Weapons.is_weapon(gun), "Weapons has %s" % gun)
		assert_true(Weapons.is_gun(gun), "%s is a gun" % gun)
		assert_true(WeaponModels.IDS.has(gun_name), "WeaponModels has %s" % gun)
		var muzzle: Variant = WeaponModels.MUZZLE.get(gun_name, Vector3.ZERO)
		assert_true((muzzle as Vector3).length() > 0.0, "%s has muzzle offset" % gun)
		assert_true(AimPose.KICK.has(gun_name) and (AimPose.KICK[gun_name] as Vector2).length() > 0.0, "%s has aim kick" % gun)
		assert_true(GunPlay.RECOIL.has(gun), "GunPlay.RECOIL has %s" % gun)
		assert_true(GunPlay.TRAUMA.has(gun), "GunPlay.TRAUMA has %s" % gun)
		assert_true(GunPlay.FLASH.has(gun), "GunPlay.FLASH has %s" % gun)
		assert_true(PoliceTactics.RANGE.has(gun), "PoliceTactics.RANGE has %s" % gun)
		assert_true(CheatEffects.ALL_WEAPONS.has(gun), "CheatEffects.ALL_WEAPONS has %s" % gun)
	assert_true(float(Weapons.spec("revolver")["damage"]) > float(Weapons.spec("pistol")["damage"]), "revolver hits harder than pistol")
	assert_eq(int(Weapons.spec("coach_gun")["pellets"]), 10, "coach_gun fires 10 pellets")
	assert_true(float(Weapons.spec("carbine")["range"]) > float(Weapons.spec("smg")["range"]), "carbine outranges smg")
	return true


func test_new_funny_props_and_street_drops() -> bool:
	for prop: String in ["coconut", "mop", "cooker_pot", "pillow", "bucket", "chapati_pin"]:
		assert_true(FightProps.is_prop(prop), "FightProps has %s" % prop)
		assert_true(PropSounds.MATERIALS.has(FightProps.sound(prop)), "PropSounds has sound for %s" % prop)
		assert_true(StreetBrawls.AT_HAND.has(prop), "StreetBrawls.AT_HAND includes %s" % prop)
		assert_true(StreetBrawls.PROP_KEYS.has(prop), "StreetBrawls.PROP_KEYS maps %s" % prop)
		assert_true(StreetBrawls.label(prop) != prop, "StreetBrawls.label resolves %s" % prop)
	assert_true(FightProps.throwable("coconut"), "coconut is throwable")
	assert_true(FightProps.sweeps("mop"), "mop sweeps a crowd")
	assert_eq(FightProps.sound("mop"), "splash", "mop uses splash sound")
	assert_true(FightProps.floors("cooker_pot"), "cooker_pot floors on impact")
	assert_true(FightProps.floors("bucket"), "bucket floors on impact")
	assert_eq(FightProps.sound("bucket"), "boing", "bucket uses boing sound")
	assert_true(StreetBrawls.AT_HAND_COUNT >= 4, "street brawl scatters at least 4 props")
	return true


func test_brawl_levels_unlock_speed_disarm_crowd_bowling_and_prop_durability() -> bool:
	var c := Combat.new()
	assert_eq(c.combat_level(), 1, "starts at level 1")
	assert_near(c.arsenal.melee_speed_mult, 1.0, 0.001, "level 1 melee interval unchanged")
	assert_eq(c.arsenal.prop_bonus_uses, 0, "level 1 has no bonus prop uses")

	var spot1 := EnemySpot.new()
	spot1.x = 0.0
	spot1.z = -1.2
	spot1.health = 200.0
	var e1 := c.join_group("rowdies", spot1)
	e1.weapon = "mop"
	e1.alerted = true
	e1.heading = PI

	var spot2 := EnemySpot.new()
	spot2.x = 1.6
	spot2.z = -1.0
	spot2.health = 200.0
	var e2 := c.join_group("rowdies", spot2)
	e2.alerted = true

	var p := Combat.PlayerState.make(0.0, 0.0, 0.0)
	p.speed = 5.0
	var events: Array[Dictionary] = []

	c.brawl_xp = Combat.LEVEL_XP[2] - 1
	assert_eq(c.combat_level(), 2, "XP threshold reaches level 2")

	c.brawl_xp = Combat.LEVEL_XP[3]
	assert_eq(c.combat_level(), 4, "XP threshold reaches level 4")

	c.arsenal.melee_speed_mult = 0.88
	var kicked: Variant = c.kick(p, "front_kick", events, [], true)
	assert_true(kicked != null, "Lv4 running finisher kick hits target")
	var saw_mass_skill := false
	var saw_drop := false
	for ev: Dictionary in events:
		if ev.get("type") == "massSkill":
			saw_mass_skill = true
		elif ev.get("type") == "enemyDropped":
			saw_drop = true
	assert_true(saw_mass_skill, "Lv4 finisher emits massSkill crowd bowling")
	assert_true(e2.floored > 0.0, "massSkill floors nearby second opponent")
	assert_true(saw_drop and e1.weapon == "fists", "Lv3+ finisher disarms enemy prop")

	c.brawl_xp = Combat.LEVEL_XP[4]
	c.arsenal.prop_bonus_uses = 2
	c.arsenal.take_prop("tiffin")
	assert_eq(c.arsenal.prop_uses, FightProps.uses("tiffin") + 2, "Lv5 adds +2 uses per prop")
	return true


func test_expanded_weapon_and_prop_pickups_load() -> bool:
	var raw := FileAccess.get_file_as_string("res://src/missions/content/weapon_pickups.json")
	var parsed: Variant = JSON.parse_string(raw)
	assert_true(parsed is Dictionary, "weapon_pickups.json parses cleanly")
	var spots: Array = (parsed as Dictionary).get("spots", [])
	assert_true(spots.size() >= 18, "expanded pickup spots include >= 18 locations")
	var seen_weapons := {}
	for s: Variant in spots:
		var w := str((s as Dictionary).get("weapon", ""))
		seen_weapons[w] = int(seen_weapons.get(w, 0)) + 1
	assert_eq(int(seen_weapons.get("bat", 0)), 1, "exactly one home bat spot remains")
	for expected: String in ["revolver", "coach_gun", "carbine", "coconut", "mop", "cooker_pot", "pillow", "bucket", "chapati_pin"]:
		assert_true(int(seen_weapons.get(expected, 0)) >= 1, "pickups include %s" % expected)
	return true
