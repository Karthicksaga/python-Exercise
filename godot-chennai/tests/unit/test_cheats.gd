extends TestCase
## The Kaipesi phone's cheat codes (G-952, `Cheats`): which code gives which power, how long the
## timed ones last, and what they ask of the player.


func test_codes_turn_powers_on_and_timed_ones_wear_off() -> bool:
	var c := Cheats.new()
	assert_false(bool(c.enter("9999")["ok"]), "an unknown code does nothing")
	assert_eq(c.used, 0, "and is not counted")
	var r := c.enter("2580")
	assert_true(bool(r["ok"]), "2580 is a code")
	assert_eq(str(r["id"]), "kaapi", "Kaapi Rush")
	assert_near(c.run_scale(), Cheats.RUN_SCALE, 0.001, "running is faster")
	assert_near(c.gravity_scale(), 1.0, 0.001, "gravity unchanged")
	c.enter("5050")
	assert_near(c.gravity_scale(), Cheats.MOON_GRAVITY, 0.001, "Moon Jump lowers gravity")
	assert_eq(c.step(44.0), [] as Array[String], "nothing ends early")
	assert_eq(c.step(2.0), ["moon"] as Array[String], "Moon Jump ends after 45 s")
	assert_true(c.is_on("kaapi"), "Kaapi Rush still on")
	c.enter("2580")
	c.step(59.0)
	assert_true(c.is_on("kaapi"), "dialled again: the full minute again")
	c.step(1.5)
	assert_near(c.run_scale(), 1.0, 0.001, "then back to normal")
	assert_eq(c.used, 3, "three good codes counted")
	return true


func test_every_code_is_unique_and_named_in_both_languages() -> bool:
	var seen: Dictionary = {}
	for row in Cheats.TABLE:
		var code := str(row["code"])
		assert_false(seen.has(code), "%s used once" % code)
		seen[code] = true
		assert_true(code.length() <= Cheats.MAX_DIGITS and code.is_valid_int(), "%s is digits" % code)
		assert_true(Tr.has_key(str(row["key"])) and Tr.has_key(str(row["detail"])), "%s has its words" % code)
		assert_eq(Cheats.key_of(str(row["id"])), str(row["key"]), "key_of %s" % str(row["id"]))
	var once := Cheats.new()
	assert_near(float(once.enter("0000")["seconds"]), 0.0, 0.001, "Lie Low happens once")
	assert_true(once.active.is_empty(), "and leaves no timer")
	once.clear()
	assert_eq(once.used, 0, "NEW GAME forgets")
	return true
