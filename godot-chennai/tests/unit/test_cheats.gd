extends TestCase
## Cheat codes (G-940, G-941): the data (`assets/cheats/cheats.json`: unique codes and numbers, every
## key translated in both languages, every vehicle spawnable, the phone book in docs/cheats.md),
## dialling (a number or a word on the keypad letters, nothing else), the runner (unknown does
## nothing, disabled refuses, unavailable says so, a working cheat marks the save), the save flag,
## and each effect on the game's real systems that need no scene.

const SAVE := "user://test-cheats-save.json"
## Cheats whose system is not in the game yet (handoff "not wired"): they must say so.
const NOT_WIRED: Array[String] = ["armor", "storm", "backup", "riot", "lowgrav", "superpunch", "train", "kill_nearby"]


func _clean() -> void:
	for p: String in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _state() -> CheatState:
	_clean()
	var s := CheatState.new()
	s.path = SAVE
	return s


func test_the_data_is_valid() -> bool:
	var t := CheatTable.load_file()
	assert_eq(t.error, "", "cheats.json loads")
	assert_true(t.entries.size() >= 60, "the table has %d cheats" % t.entries.size())
	var problems := t.problems(func(key: String) -> bool: return Tr.catalog("en").texts.has(key) and Tr.catalog("ta").texts.has(key))
	for p in problems:
		check(false, p)
	return true


func test_every_cheat_text_is_translated() -> bool:
	var t := CheatTable.load_file()
	for e in t.entries:
		for key: String in [e.name_key, e.desc_key]:
			assert_true(Tr.catalog("en").texts.has(key), "%s in en.csv" % key)
			assert_true(Tr.catalog("ta").texts.has(key), "%s in ta.csv" % key)
			assert_true(Tr.raw(key, "ta") != Tr.raw(key, "en") or e.category in ["teleport", "spawn"], "%s has its own Tamil text" % key)
	for c in t.categories:
		assert_true(Tr.catalog("ta").texts.has(t.category_keys[c]), "category %s in Tamil" % c)
	return true


func test_every_vehicle_can_be_spawned() -> bool:
	var t := CheatTable.load_file()
	for id in VehicleCatalog.variant_ids():
		var e := t.entry("spawn_%s" % id)
		assert_true(e != null, "a SPAWN cheat for the vehicle %s" % id)
		if e != null:
			assert_eq(str(e.args.get("variant", "")), String(id), "%s spawns its own variant" % e.id)
	return true


func test_the_phone_book_lists_every_number() -> bool:
	var doc := FileAccess.get_file_as_string("res://docs/cheats.md")
	for e in CheatTable.load_file().entries:
		assert_contains(doc, e.number, "docs/cheats.md lists %s" % e.id)
		assert_contains(doc, e.code, "docs/cheats.md lists the word %s" % e.code)
	return true


func test_codes_ignore_case_and_spacing() -> bool:
	var t := CheatTable.load_file()
	var a := t.find("WANTED5")
	assert_true(a != null, "WANTED5 exists")
	assert_true(t.find("wanted5") == a and t.find("  Wanted 5 ") == a and t.find("wanted-5") == a, "case, spaces and dashes do not matter")
	assert_true(t.find("WANTED6") == null and t.find("") == null, "a wrong code finds nothing")
	return true


func test_dialling_reaches_a_cheat_by_number_or_by_word() -> bool:
	var t := CheatTable.load_file()
	var e := t.entry("wanted_5")
	assert_eq(e.code, "WANTED5", "the word code")
	assert_eq(CheatMatcher.keypad_digits("WANTED5"), "9268335", "the word on the keypad")
	assert_true(t.find_dialed("9268335") == e, "the keypad digits of the word reach it")
	assert_true(t.find_dialed(e.number) == e, "the full number reaches it")
	assert_true(t.find_dialed(e.number.substr(2)) == e, "the number without the leading 1 reaches it")
	assert_true(t.find_dialed("1-555-9999") == null and t.find_dialed("112") == null and t.find_dialed("") == null, "other numbers are not in service")
	var seen: Dictionary[String, bool] = {}
	for c in t.entries:
		assert_eq(c.number.length(), 10, "%s: 1-555-nnnn" % c.id)
		assert_false(seen.has(c.number), "%s: a number of its own" % c.id)
		seen[c.number] = true
	return true


func test_search_finds_by_code_name_and_digits() -> bool:
	var t := CheatTable.load_file()
	var shown := func(e: CheatEntry) -> String: return e.display_name()
	var r := CheatMatcher.search(t.entries, "wanted5", shown)
	assert_true(r.size() > 0 and r[0].id == "wanted_5", "WANTED5 first")
	assert_true(CheatMatcher.search(t.entries, "", shown).size() == t.entries.size(), "an empty search lists all")
	assert_true(CheatMatcher.search(t.entries, "tp", shown).size() >= 10, "TP finds the teleports")
	assert_eq(CheatMatcher.search(t.entries, "zzzzqq", shown).size(), 0, "nothing for nonsense")
	return true


func test_an_unknown_code_does_nothing() -> bool:
	var st := _state()
	var runner := CheatRunner.new(null, st)
	var calls := [0]
	for e in runner.table.entries:
		runner.handle(e.id, func(_x: CheatEntry) -> String:
			calls[0] += 1
			return "")
	assert_eq(runner.execute("XYZZY").status, CheatResult.Status.UNKNOWN, "an unknown word")
	assert_eq(runner.dial("4155550000").status, CheatResult.Status.UNKNOWN, "an unknown number")
	assert_eq(calls[0], 0, "no handler ran")
	assert_false(st.used, "the save is not marked")
	_clean()
	return true


func test_the_master_switch_refuses_everything() -> bool:
	var st := _state()
	assert_true(st.enabled, "cheats are on by default")
	var runner := CheatRunner.new(null, st)
	var calls := [0]
	runner.handle("health", func(_x: CheatEntry) -> String:
		calls[0] += 1
		return "")
	st.set_enabled(false)
	var r := runner.execute("HEALTH")
	assert_eq(r.status, CheatResult.Status.DISABLED, "refused while off")
	assert_eq(calls[0], 0, "the handler did not run")
	assert_false(st.used, "not marked")
	var again := CheatState.new()
	again.path = SAVE
	again.load_saved()
	assert_false(again.enabled, "the switch is saved")
	st.set_enabled(true)
	assert_true(runner.execute("HEALTH").ok(), "works again when on")
	_clean()
	return true


func test_an_unwired_cheat_says_not_available() -> bool:
	var st := _state()
	var runner := CheatRunner.new(null, st)
	var r := runner.execute("STORM")
	assert_eq(r.status, CheatResult.Status.UNAVAILABLE, "no handler: not available")
	assert_eq(r.message_key, "cheat.unavailable", "with its message")
	runner.handle("storm", func(_x: CheatEntry) -> String: return CheatRunner.UNAVAILABLE)
	assert_eq(runner.execute("STORM").status, CheatResult.Status.UNAVAILABLE, "a handler whose system is missing says so too")
	runner.handle("health", func(_x: CheatEntry) -> String: return "cheat.need_vehicle")
	assert_eq(runner.execute("HEALTH").status, CheatResult.Status.FAILED, "a refusal is a failure")
	assert_false(st.used, "neither marks the save")
	_clean()
	return true


func test_a_cheat_marks_the_save_and_it_survives_a_reload() -> bool:
	var st := _state()
	assert_true(st.counts_for_stats(), "clean at first")
	var runner := CheatRunner.new(null, st)
	runner.handle("health", func(_x: CheatEntry) -> String: return "")
	var r := runner.execute("health")
	assert_true(r.ok() and r.message_key == "cheat.activated", "activated")
	assert_true(st.used and st.count == 1 and st.ids == ["health"], "marked")
	assert_false(st.counts_for_stats(), "stats ignore this save now")
	var back := CheatState.new()
	back.path = SAVE
	back.load_saved()
	assert_true(back.used and back.count == 1 and back.ids == ["health"], "the mark is in the file")
	assert_false(back.hints, "hints are off by default")
	back.set_hints(true)
	var third := CheatState.new()
	third.path = SAVE
	third.load_saved()
	assert_true(third.hints and third.used, "hints are saved and the mark stays")
	third.clear_used()
	assert_true(third.counts_for_stats() and third.enabled, "a new game clears the mark, not the switch")
	# Another section of the save file is kept.
	var store := SaveStore.new(SAVE).read()
	store.set_section("other-section", {"x": 1})
	store.write()
	third.mark_used("rain")
	assert_true(SaveStore.new(SAVE).read().section("other-section") != null, "other sections stay")
	_clean()
	return true


func test_no_cheat_adds_or_hurts_a_person() -> bool:
	var t := CheatTable.load_file()
	for e in t.entries:
		assert_false(e.needs in ["people", "children", "crowd"], "%s drives no people system" % e.id)
		assert_false(e.id.contains("child") or e.id.contains("kid") or e.id.contains("minor"), "%s names no child" % e.id)
	return true


# --- Effects on real systems that need no scene -----------------------------------------------------

func test_health_and_godmode_on_the_real_combat() -> bool:
	var c := Combat.new()
	c.hurt(60.0)
	assert_near(c.health, 40.0, 0.01, "hurt")
	CheatEffects.heal(c)
	assert_near(c.health, 100.0, 0.01, "HEALTH refills")
	CheatEffects.set_godmode(c, true)
	var events := c.hurt(80.0)
	assert_true(events.is_empty() and c.health == 100.0, "nothing hurts with GODMODE")
	CheatEffects.set_godmode(c, false)
	c.hurt(30.0)
	assert_near(c.health, 70.0, 0.01, "hurts again when off")
	CheatEffects.knock_out(c)
	assert_eq(c.health, 0.0, "SUICIDE takes it all")
	return true


func test_weapons_on_the_real_arsenal() -> bool:
	var a := Arsenal.new()
	assert_false(a.has("shotgun"), "no shotgun at first")
	CheatEffects.give_all_weapons(a)
	for id in Weapons.GUNS:
		assert_true(a.has(id) and a.ammo_of(id) == int(Weapons.spec(id)["max_ammo"]), "%s with full ammo" % id)
	assert_true(a.has("bat"), "the bat")
	a.set_ammo("smg", 0.0)
	CheatEffects.refill_ammo(a)
	assert_eq(a.ammo_of("smg"), 360, "AMMO refills")
	return true


func test_wanted_police_clock_and_weather() -> bool:
	var police := PoliceWiring.make(Combat.new())
	for n in range(1, 6):
		CheatEffects.set_wanted(police, n)
		assert_eq(police.wanted.stars, n, "WANTED%d" % n)
	CheatEffects.set_wanted(police, 0)
	assert_eq(police.wanted.stars, 0, "NOWANTED")
	police.free()
	var clock := GameClock.new()
	CheatEffects.set_hour(clock, 22.0)
	assert_near(clock.hour, 22.0, 0.001, "NIGHT")
	CheatEffects.set_clock_rate(clock, 0.0)
	clock.advance(100.0)
	assert_near(clock.hour, 22.0, 0.001, "TIMESTOP")
	CheatEffects.set_clock_rate(clock, 20.0)
	clock.advance(12.0)
	assert_near(clock.hour, 23.0, 0.01, "TIMEFAST: an hour in 12 seconds")
	return true


func test_money_on_the_real_runner() -> bool:
	var runner := MissionRunner.new([])
	CheatEffects.add_money(runner, 10000.0)
	CheatEffects.add_money(runner, 1000000.0)
	assert_eq(runner.balance(), 1010000, "MONEY and RICH")
	return true


func test_vehicle_cheats_on_a_real_vehicle() -> bool:
	var v := Vehicle.create(&"hatch_a")
	root.add_child(v)
	var base := v.spec.max_speed
	var force := v.spec.engine_force
	CheatEffects.boost(v, CheatEffects.FAST_FORCE, CheatEffects.FAST_SPEED)
	assert_near(v.spec.max_speed, base * CheatEffects.FAST_SPEED, 0.001, "FASTCAR: a higher top speed")
	CheatEffects.boost(v, CheatEffects.NITRO_FORCE, CheatEffects.NITRO_SPEED)
	assert_near(v.spec.engine_force, force * CheatEffects.NITRO_FORCE, 0.01, "NITRO does not stack on FASTCAR")
	assert_true(CheatEffects.is_boosted(v), "boosted")
	CheatEffects.restore_spec(v)
	assert_near(v.spec.max_speed, base, 0.001, "restored")
	assert_true(v.type.spec.max_speed == base, "the kind's own spec was never changed")
	v.add_damage(40.0)
	assert_true(v.body.health < VehicleHealth.MAX, "dented")
	CheatEffects.repair(v)
	assert_eq(v.body.health, VehicleHealth.MAX, "REPAIRCAR")
	CheatEffects.wreck(v)
	assert_true(v.wrecked(), "EXPLODECAR destroys it")
	CheatEffects.repair(v)
	assert_false(v.wrecked(), "and it can be repaired")
	var b := Vehicle.create(&"super_gt")
	root.add_child(b)
	b.global_position = Vector3(10, 0, 0)
	var spare := Vehicle.create(&"taxi")
	root.add_child(spare)
	spare.global_position = Vector3(0, 0, 100)
	var nodes: Array[Node] = [v, b, spare]
	var n := CheatEffects.explode_near(nodes, Vector3.ZERO, 40.0, v)
	assert_eq(n, 1, "explodes only the vehicle in reach, not the one driven")
	assert_true(b.wrecked() and not v.wrecked() and not spare.wrecked(), "which ones")
	return true
