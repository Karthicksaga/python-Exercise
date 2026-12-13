extends TestCase
## The helicopter's nose gun rules (G-1920): rounds drain one a trigger pull, the cooldown spaces
## them 0.1 s apart, an empty belt does not fire, rearming fills it, and a round's damage falls off
## with distance and splashes only a little way round where it lands.


func test_a_round_drains_the_belt_and_waits_for_the_cooldown() -> bool:
	var g := HeliGun.new()
	assert_eq(g.ammo, HeliGun.MAX_AMMO, "full belt")
	assert_true(g.try_fire(), "the first round leaves")
	assert_eq(g.ammo, HeliGun.MAX_AMMO - 1, "one round gone")
	assert_false(g.try_fire(), "not again at once")
	g.tick(HeliGun.INTERVAL * 0.5)
	assert_false(g.try_fire(), "not at half the interval")
	g.tick(HeliGun.INTERVAL * 0.5)
	assert_true(g.try_fire(), "ready after the interval")
	assert_eq(g.ammo, HeliGun.MAX_AMMO - 2, "two rounds gone")
	return true


func test_an_empty_belt_does_not_fire_and_rearming_fills_it() -> bool:
	var g := HeliGun.new()
	g.ammo = 1
	assert_true(g.try_fire(), "the last round")
	g.tick(1.0)
	assert_false(g.ready(), "empty: not ready")
	assert_false(g.try_fire(), "empty: no round")
	assert_eq(g.ammo, 0, "never below zero")
	g.rearm()
	assert_eq(g.ammo, HeliGun.MAX_AMMO, "rearmed")
	assert_true(g.try_fire(), "fires again")
	return true


func test_damage_falls_with_range_and_splash_is_small() -> bool:
	assert_near(HeliGun.damage_at_range(5.0), HeliGun.DAMAGE, 0.001, "full damage near")
	assert_near(HeliGun.damage_at_range(HeliGun.RANGE), HeliGun.DAMAGE * HeliGun.FALLOFF_TO, 0.001, "half at the range")
	assert_near(HeliGun.damage_at_range(HeliGun.RANGE + 1.0), 0.0, 0.001, "nothing beyond it")
	assert_near(HeliGun.splash(12.0, 0.5), 12.0, 0.001, "full at the impact")
	assert_true(HeliGun.splash(12.0, 1.7) < 12.0 and HeliGun.splash(12.0, 1.7) > 0.0, "less at the edge")
	assert_near(HeliGun.splash(12.0, HeliGun.SPLASH), 0.0, 0.001, "none outside")
	return true
