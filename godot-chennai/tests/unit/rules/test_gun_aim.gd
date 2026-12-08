## Who an aimed gun locks on to (G-1031, `GunAim`), and the rules' shot taking the wiring's choice.
extends "res://tests/unit/rules/combat_helpers.gd"


func _sees(blocked_x: float = INF) -> Callable:
	return func(x: float, _z: float) -> bool: return x != blocked_x


func _enemies(at: Array) -> Combat:
	var combat := Combat.new(open(), always(0.5))
	var spots: Array = []
	for p: Vector2 in at:
		spots.append(spot(p.x, p.y, false))
	combat.spawn_group("a", spots)
	return combat


func test_the_assist_takes_the_enemy_nearest_the_aim_within_the_guns_cone() -> bool:
	var pistol := Weapons.spec("pistol")
	# Ahead (north) 10 m, one 0.2 rad off the aim, one 0.4 rad off, one well outside the 0.5 cone.
	var c := _enemies([Vector2(-10.0 * sin(0.4), -10.0 * cos(0.4)), Vector2(-10.0 * sin(0.2), -10.0 * cos(0.2)), Vector2(-10.0 * sin(0.9), -10.0 * cos(0.9))])
	var got := GunAim.pick(0, 0, 0.0, pistol, c.enemies, -1, _sees())
	not_nil(got, "someone in the cone")
	eq(got.id, c.enemies[1].id, "the one nearest the aim")
	# Aimed at the third (0.9 rad): it is taken.
	eq(GunAim.pick(0, 0, 0.9, pistol, c.enemies, -1, _sees()).id, c.enemies[2].id, "aimed at the third")
	# Aimed the other way: nobody.
	is_nil(GunAim.pick(0, 0, PI, pistol, c.enemies, -1, _sees()), "nobody behind")
	# A wider assist (cone_scale) reaches further round.
	is_nil(GunAim.pick(0, 0, -0.45, pistol, c.enemies, -1, _sees()), "0.65 rad off is outside the pistol's cone")
	not_nil(GunAim.pick(0, 0, -0.45, pistol, c.enemies, -1, _sees(), 1.5), "but inside a 1.5x cone")
	return true


func test_out_of_range_hidden_down_and_calm_people_are_not_assisted() -> bool:
	var shotgun := Weapons.spec("shotgun")
	var c := _enemies([Vector2(0, -20), Vector2(5, -6)])
	is_nil(GunAim.pick(0, 0, 0.0, shotgun, c.enemies, -1, _sees()), "20 m is past the shotgun's 14 m")
	var pistol := Weapons.spec("pistol")
	eq(GunAim.pick(0, 0, 0.0, pistol, c.enemies, -1, _sees()).id, c.enemies[0].id, "in the pistol's range")
	is_nil(GunAim.pick(0, 0, 0.0, pistol, c.enemies, -1, _sees(0.0)), "a wall between")
	c.enemies[0].health = 0.0
	is_nil(GunAim.pick(0, 0, 0.0, pistol, c.enemies, -1, _sees()), "nobody standing ahead")
	c.enemies[0].health = 100.0
	c.enemies[0].calm = true
	is_nil(GunAim.pick(0, 0, 0.05 + GunAim.CALM_CONE, pistol, c.enemies, -1, _sees()), "a calm one a little off the aim is left alone")
	eq(GunAim.pick(0, 0, 0.0, pistol, c.enemies, -1, _sees()).id, c.enemies[0].id, "but taken when aimed at exactly")
	return true


func test_the_lock_wins_within_its_cone_and_lets_go_outside_it() -> bool:
	var pistol := Weapons.spec("pistol")
	# One dead ahead, the locked one 0.7 rad to the left.
	var c := _enemies([Vector2(0, -10), Vector2(-10.0 * sin(0.7), -10.0 * cos(0.7))])
	var lock := c.enemies[1].id
	eq(GunAim.pick(0, 0, 0.0, pistol, c.enemies, lock, _sees()).id, lock, "the lock, though another is nearer the aim")
	eq(GunAim.pick(0, 0, -0.3, pistol, c.enemies, lock, _sees()).id, c.enemies[0].id, "1.0 rad from the aim: the lock lets go")
	c.enemies[1].floored = 1.0
	eq(GunAim.pick(0, 0, 0.0, pistol, c.enemies, lock, _sees()).id, c.enemies[0].id, "a floored lock is not aimed at")
	return true


func test_the_shot_goes_to_the_aimed_enemy_and_without_assist_along_the_heading() -> bool:
	var c := _enemies([Vector2(0, -10), Vector2(-4, -9)])
	c.arsenal.give("pistol", 10)
	c.arsenal.select("pistol")
	var events: Array[Dictionary] = []
	var shot := c.shoot(player(), events, [], c.enemies[1], false)
	ok(bool(shot["fired"]), "fired")
	eq((shot["hit"] as Combat.Enemy).id, c.enemies[1].id, "the aimed one, not the one dead ahead")
	lt(c.enemies[1].health, 100.0, "hurt")
	# No aimed enemy and no assist: along the heading (east), nobody there.
	for i in 20:
		c.update(0.05, player({"heading": -PI / 2.0}))
	var miss := c.shoot(player({"heading": -PI / 2.0}), events, [], null, false)
	ok(bool(miss["fired"]), "fired again")
	is_nil(miss["hit"], "nobody east")
	gt(float(miss["to_x"]), 10.0, "the shot flew east")
	return true


## G-1342: with no fighting enemy, an adult civilian close to the crosshair is the aim; one further
## off is never swung onto.
func test_a_civilian_near_the_crosshair_is_the_aim_one_far_off_is_not() -> bool:
	var sees := func(_x: float, _z: float) -> bool: return true
	var people: Array = [{"id": 4, "x": 0.5, "z": -10.0}, {"id": 5, "x": 6.0, "z": -10.0}]
	var c := GunAim.pick_civilian(0.0, 0.0, 0.0, 30.0, people, 0.12, sees)
	eq(int(c.get("id", -1)), 4, "the one 3 degrees off the aim")
	var none := GunAim.pick_civilian(0.0, 0.0, 0.0, 30.0, [people[1]], 0.12, sees)
	ok(none.is_empty(), "nobody 31 degrees off")
	var hidden := GunAim.pick_civilian(0.0, 0.0, 0.0, 30.0, people, 0.12, func(_x: float, _z: float) -> bool: return false)
	ok(hidden.is_empty(), "nobody behind a wall")
	var far := GunAim.pick_civilian(0.0, 0.0, 0.0, 5.0, people, 0.12, sees)
	ok(far.is_empty(), "nobody beyond the gun's range")
	return true
