## The guns as data and switching them the GTA way (13 Dec 2026): every `GunStats` row is whole and
## sane, magazines and reloads, the wheel's entries and quick switches, the police and gangs using
## the same data, and every gun's name in both language catalogs.
extends "res://tests/unit/rules/combat_helpers.gd"

const HOLDS: Array[StringName] = [&"sidearm", &"long", &"compact"]


func test_about_eight_guns_each_row_whole_and_grounded() -> bool:
	var guns := Weapons.guns()
	ge(guns.size(), 8, "about eight guns")
	for id in guns:
		var g := Weapons.stats(id)
		not_nil(g, "%s has a resource" % id)
		ok(g.id == id, "%s: its id" % id)
		ok(HOLDS.has(g.hold), "%s: a known hold (%s)" % [id, g.hold])
		ok(g.slot >= 2 and g.slot < WeaponWheel.SLOT_COUNT, "%s: a gun slot" % id)
		ok(g.hands == (1 if g.hold == &"sidearm" else 2), "%s: one hand only for a sidearm" % id)
		ok(g.holster == (&"hip" if g.hands == 1 else &"back"), "%s: one-handed on the hip, long on the back" % id)
		ok(g.magazine >= 1 and g.magazine <= g.max_ammo, "%s: a magazine within what is carried" % id)
		ok(g.clip >= 1 and g.clip <= g.max_ammo, "%s: a pickup's rounds" % id)
		gt(g.reload_time, 0.3, "%s: a reload takes time" % id)
		gt(g.damage, 0.0, "%s: damage" % id)
		gt(g.range_m, 5.0, "%s: range" % id)
		gt(g.interval, 0.04, "%s: a fire interval" % id)
		ok(g.pellets >= 1, "%s: pellets" % id)
		gt(g.muzzle.z, 0.1, "%s: the muzzle ahead of the grip" % id)
		ok((g.foregrip == Vector3.ZERO) == (g.hands == 1), "%s: a fore-end exactly when two-handed" % id)
		if g.hands == 2:
			ok(g.foregrip.z > 0.1 and g.foregrip.z < g.muzzle.z, "%s: the fore-end between grip and muzzle" % id)
		gt(g.npc_damage, 0.0, "%s: npc damage" % id)
		gt(g.npc_range, 0.0, "%s: npc range" % id)
		gt(g.police_range, 0.0, "%s: police range" % id)
		ok(g.drop_ammo >= 1, "%s: drops rounds" % id)
		gt(g.sound_pitch, 0.3, "%s: a sound pitch" % id)
		ok(g.sound != "", "%s: a sound" % id)
		var words := ("%s %s" % [g.id, g.display_name]).to_lower()
		for banned: String in ["knife", "blade", "bayonet", "sword", "machete", "laser", "plasma"]:
			ok(not words.contains(banned), "%s: nothing sharp or sci-fi (%s)" % [id, banned])
	return true


func test_the_guns_are_in_wheel_order_and_every_table_reads_the_data() -> bool:
	var guns := Weapons.guns()
	for i in range(1, guns.size()):
		le(Weapons.stats(guns[i - 1]).slot, Weapons.stats(guns[i]).slot, "%s before %s" % [guns[i - 1], guns[i]])
	for id in guns:
		ok(Combat.ENEMY_GUNS.has(id), "%s: an officer or fighter can fire it" % id)
		ok(PoliceTactics.RANGE.has(id), "%s: a police range" % id)
		ok(PoliceResponse.DROP_AMMO.has(id), "%s: drop rounds" % id)
		ok(GunPlay.RECOIL.has(id) and GunPlay.TRAUMA.has(id) and GunPlay.FLASH.has(id), "%s: its feel" % id)
		ok(WeaponModels.GUNS.has(StringName(id)) and WeaponModels.MUZZLE.has(StringName(id)), "%s: a model and muzzle" % id)
		ok(AimPose.KICK.has(StringName(id)) and AimPose.hold_of(StringName(id)) != &"", "%s: a hold and kick" % id)
		eq(float(Combat.ENEMY_GUNS[id]["damage"]), Weapons.stats(id).npc_damage, "%s: the npc table is the data" % id)
	return true


func test_the_police_bring_service_rifles_at_five_stars_only() -> bool:
	var at_five: Array[String] = []
	for slot in 16:
		at_five.append(PoliceResponse.weapon_for(5, slot))
		ok(PoliceResponse.weapon_for(3, slot) != "service_rifle", "no rifles at three stars")
		ok(PoliceResponse.weapon_for(4, slot) != "service_rifle", "no rifles at four stars")
	ok(at_five.has("service_rifle"), "service rifles at five stars")
	for s: int in [3, 4, 5]:
		for slot in 16:
			ok(Weapons.is_gun(PoliceResponse.weapon_for(s, slot)), "every officer's weapon is a gun of the catalog")
	ok(Weapons.stats("service_rifle").police_issue, "the service rifle is police issue")
	return true


func test_a_magazine_empties_then_the_gun_reloads_in_its_time() -> bool:
	var a := Arsenal.new()
	a.give("pistol", 30)
	a.select("pistol")
	var mag := a.magazine_of("pistol")
	eq(mag, 12, "a 12-round magazine")
	eq(a.loaded("pistol"), 12, "picked up loaded")
	eq(a.reserve("pistol"), 18, "the rest carried")
	for i in mag:
		no(a.try_fire().is_empty(), "shot %d" % (i + 1))
		# No wait after the last shot: the reload it starts is timed below from its beginning.
		if i < mag - 1:
			a.tick(1.0)
	eq(a.loaded("pistol"), 0, "empty")
	eq(a.ammo_of("pistol"), 18, "every round fired was counted")
	eq(a.reloading(), "pistol", "the last round started the reload")
	eq(a.try_fire(), {}, "nothing fires while reloading")
	var t: float = Weapons.spec("pistol")["reload"]
	a.tick(t - 0.05)
	eq(a.reloading(), "pistol", "still reloading just before its time")
	lt(a.reload_progress(), 1.0, "part way")
	a.tick(0.1)
	eq(a.reloading(), "", "reloaded")
	eq(a.loaded("pistol"), 12, "a full magazine")
	eq(a.reserve("pistol"), 6, "from the reserve")
	no(a.try_fire().is_empty(), "fires again")
	return true


func test_a_manual_reload_and_switching_away_stops_it() -> bool:
	var a := Arsenal.new()
	a.give("smg", 90)
	a.give("pistol", 24)
	a.select("smg")
	for i in 5:
		a.try_fire()
		a.tick(0.2)
	eq(a.loaded("smg"), 25, "five gone")
	ok(a.reload(), "R reloads a magazine that is not full")
	no(a.reload(), "not twice")
	a.select("pistol")
	eq(a.reloading(), "", "switching away stops the reload")
	eq(a.loaded("smg"), 25, "and the smg kept what it had")
	a.select("smg")
	ok(a.reload(), "reload again")
	a.tick(5.0)
	eq(a.loaded("smg"), 30, "full")
	no(a.reload(), "a full magazine does not reload")
	return true


func test_the_country_pistol_is_one_shot_then_reload() -> bool:
	var a := Arsenal.new()
	a.give("country_pistol")
	a.select("country_pistol")
	eq(a.loaded("country_pistol"), 1, "one round in")
	no(a.try_fire().is_empty(), "it fires")
	eq(a.reloading(), "country_pistol", "and must be opened and loaded")
	a.tick(0.5)
	eq(a.try_fire(), {}, "not before it is loaded")
	a.tick(3.0)
	no(a.try_fire().is_empty(), "then fires again")
	return true


func test_a_save_keeps_the_new_guns_and_loads_them_loaded() -> bool:
	var a := Arsenal.new()
	a.give("hunting_rifle", 9)
	a.select("hunting_rifle")
	var b := Arsenal.new()
	b.load_save(JSON.parse_string(JSON.stringify(a.save())))
	ok(b.has("hunting_rifle"), "kept")
	eq(b.ammo_of("hunting_rifle"), 9, "its rounds")
	eq(b.loaded("hunting_rifle"), 5, "a full magazine")
	eq(str(b.gun()["id"]), "hunting_rifle", "in hand")
	return true


func test_the_wheel_shows_hands_free_and_only_what_can_be_drawn_in_slot_order() -> bool:
	var drawable: Array[String] = ["pistol", "shotgun", "smg", "service_rifle", "bat"]
	var list := WeaponWheel.entries(drawable)
	eq(list, ["", "bat", "pistol", "shotgun", "smg", "service_rifle"], "fists first, then by slot")
	var none: Array[String] = []
	eq(WeaponWheel.entries(none), [""], "only hands free with nothing to draw")
	ok(not list.has("revolver"), "a gun not picked up does not show")
	return true


func test_number_keys_pick_a_slot_and_step_within_it() -> bool:
	var list := WeaponWheel.entries(["pistol", "revolver", "country_pistol", "carbine", "service_rifle"] as Array[String])
	eq(WeaponWheel.pick_slot(list, "", 2), "pistol", "2: the first one-handed gun")
	eq(WeaponWheel.pick_slot(list, "pistol", 2), "revolver", "2 again: the next")
	eq(WeaponWheel.pick_slot(list, "revolver", 2), "country_pistol", "and the next")
	eq(WeaponWheel.pick_slot(list, "country_pistol", 2), "pistol", "round again")
	eq(WeaponWheel.pick_slot(list, "pistol", 5), "carbine", "5: a rifle")
	eq(WeaponWheel.pick_slot(list, "pistol", 3), "pistol", "an empty slot keeps the gun in hand")
	eq(WeaponWheel.pick_slot(list, "pistol", 0), "", "0: hands free")
	return true


func test_stepping_wraps_both_ways() -> bool:
	var list: Array[String] = ["", "pistol", "shotgun"]
	eq(WeaponWheel.step(list, "", 1), "pistol")
	eq(WeaponWheel.step(list, "shotgun", 1), "", "after the last, hands free")
	eq(WeaponWheel.step(list, "", -1), "shotgun", "back from hands free")
	eq(WeaponWheel.step(list, "gone", 1), "", "unknown: the first")
	return true


func test_the_pointer_picks_the_sector_under_it() -> bool:
	eq(WeaponWheel.sector_at(Vector2(0, -100), 100.0, 4), 0, "up: the first")
	eq(WeaponWheel.sector_at(Vector2(100, 0), 100.0, 4), 1, "right: the second")
	eq(WeaponWheel.sector_at(Vector2(0, 100), 100.0, 4), 2, "down")
	eq(WeaponWheel.sector_at(Vector2(-100, 0), 100.0, 4), 3, "left")
	eq(WeaponWheel.sector_at(Vector2(5, 5), 100.0, 4), -1, "the middle picks nothing")
	for n: int in [3, 6, 11]:
		for i: int in n:
			eq(WeaponWheel.sector_at(WeaponWheel.sector_dir(i, n) * 70.0, 100.0, n), i, "sector %d of %d" % [i, n])
	return true


func test_every_gun_is_named_in_both_languages() -> bool:
	for file: String in ["res://assets/i18n/en.csv", "res://assets/i18n/ta.csv"]:
		var text := FileAccess.get_file_as_string(file)
		var keys := {}
		for line: String in text.split("\n"):
			keys[line.get_slice(",", 0)] = true
		for id in Weapons.guns():
			ok(keys.has("weapon.%s" % id), "%s: weapon.%s" % [file, id])
			ok(keys.has("weapon_short.%s" % id), "%s: weapon_short.%s" % [file, id])
		for k: String in ["weapon.fists", "weapon.bat", "hud.reload", "wheel.hands_free"]:
			ok(keys.has(k), "%s: %s" % [file, k])
	return true
