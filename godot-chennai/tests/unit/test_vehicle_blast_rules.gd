extends TestCase
## A vehicle's blast and the fire before it (G-1320…G-1324; the owner's play test of 7 Dec 2026:
## "when the blast happens I expect the player to die and come back from the hospital; this is for
## all the blasts; the car should blast and it should disappear"): who the blast kills by distance,
## the fire's time from the first flame to the blast, the vehicle gone at once, the chain fuse,
## a lamp pole denting the body like a wall, the enemies a blast kills, the presets' counts.

const STEP := 1.0 / 60.0


func test_the_blast_kills_inside_and_near_wounds_further_and_spares_the_far() -> bool:
	assert_true(BlastRules.lethal(30.0, true), "inside the vehicle: always lethal")
	assert_true(BlastRules.person_damage(30.0, true) >= BlastRules.LETHAL, "inside: more than any health")
	for d: float in [0.0, 2.0, 4.0, 6.0]:
		assert_true(BlastRules.person_damage(d) > Combat.PLAYER_MAX_HEALTH, "%.0f m: lethal (%.0f)" % [d, BlastRules.person_damage(d)])
	var at7 := BlastRules.person_damage(7.0)
	var at9 := BlastRules.person_damage(9.0)
	assert_true(at7 < Combat.PLAYER_MAX_HEALTH and at7 > at9, "7 m: badly hurt, not dead (%.0f)" % at7)
	assert_true(at9 >= BlastRules.WOUND_EDGE and at9 < 40.0, "9 m: a wound (%.0f)" % at9)
	assert_eq(BlastRules.person_damage(10.0), 0.0, "10 m: nothing")
	assert_eq(BlastRules.person_damage(12.0), 0.0, "12 m (ran away): safe")
	var last := INF
	for i in 21:
		var d := 6.0 + 0.2 * i
		var v := BlastRules.person_damage(d)
		assert_true(v <= last, "falls off with distance (%.1f m)" % d)
		last = v
	assert_true(BlastRules.shake(1.0) > BlastRules.shake(20.0), "the shake falls with distance")
	assert_true(BlastRules.haptics(40.0).is_empty(), "no buzz far off")
	assert_eq(float(BlastRules.haptics(0.0)["strong"]), 1.0, "a strong buzz at the blast")
	return true


## Seconds from the first flame to the end of the fire, health stepped in game time.
static func _burn_time(h: VehicleHealth) -> float:
	var t := 0.0
	while h.stage() == VehicleHealth.Stage.BURNING and t < 60.0:
		h.step(STEP)
		t += STEP
	return t


func test_the_fire_lasts_the_kinds_time_from_the_first_flame_whatever_health_it_caught_at() -> bool:
	for k in VehicleCatalog.kinds():
		var d := VehicleCatalog.type(k).durability
		# Steady hits, and one hard crash that sets a sound body alight at once (it caught at 15).
		var steady := VehicleHealth.new(d)
		while steady.stage() < VehicleHealth.Stage.BURNING:
			steady.hit(VehicleHealth.REFERENCE_KMH)
		var hard := VehicleHealth.new(d)
		hard.hit(250.0)
		assert_eq(hard.stage(), VehicleHealth.Stage.BURNING, "%s: alight after one hard crash" % k)
		assert_true(hard.health < VehicleHealth.FLAMES_BELOW, "%s caught fire below the flame mark (%.0f)" % [k, hard.health])
		for h: VehicleHealth in [steady, hard]:
			var t := _burn_time(h)
			assert_near(t, d.burn_seconds, 0.05, "%s burns its %.0f s from the first flame (%.2f)" % [k, d.burn_seconds, t])
		if d.explodes:
			assert_true(d.burn_seconds >= 8.0 and d.burn_seconds <= 12.0, "%s: time to get out, 8-12 s (%.0f)" % [k, d.burn_seconds])
	return true


func test_an_exploded_vehicle_is_gone_at_once_and_a_burned_out_one_stands() -> bool:
	var car := VehicleHealth.new(VehicleCatalog.type(&"car").durability)
	car.hit(200.0)
	car.hit(200.0)
	assert_eq(car.consume_events().back(), &"exploded", "the car exploded")
	assert_true(car.gone(), "gone")
	assert_eq(car.fade(), 1.0, "faded at once: its node is put away in the same step")
	assert_false(car.smouldering(), "no smoulder on a car that is not there (the blast's smoke is the effect's)")
	var bike := VehicleHealth.new(VehicleCatalog.type(&"bike").durability)
	bike.hit(200.0)
	bike.hit(200.0)
	assert_false(bike.gone(), "a burned-out bike is not gone")
	assert_eq(bike.fade(), 0.0, "its wreck stands")
	assert_true(bike.smouldering(), "and smoulders")
	return true


func test_a_blast_sets_a_near_vehicle_alight_on_a_short_fuse() -> bool:
	var d := VehicleCatalog.type(&"car").durability
	assert_true(BlastRules.chain_fuse(0.5) < BlastRules.chain_fuse(4.5), "nearer goes up sooner")
	assert_eq(BlastRules.chain_fuse(BlastRules.CHAIN_REACH + 0.5), -1.0, "beyond the chain's reach: no fire")
	assert_true(BlastRules.dent_kmh(3.0) > BlastRules.dent_kmh(9.0), "dented more near")
	var h := VehicleHealth.new(d)
	assert_true(h.blast_fuse(2.0), "a clean car is set alight")
	assert_eq(h.stage(), VehicleHealth.Stage.BURNING, "burning")
	assert_true(h.consume_events().has(&"ignited"), "and says so")
	assert_near(_burn_time(h), 2.0, 0.05, "it goes up when the fuse has burned")
	assert_true(h.gone(), "exploded (a car): a chain reaction")
	assert_false(h.blast_fuse(1.0), "a wreck takes nothing")
	var long := VehicleHealth.new(d)
	while long.stage() < VehicleHealth.Stage.BURNING:
		long.hit(VehicleHealth.REFERENCE_KMH)
	assert_true(long.blast_fuse(1.5), "a long fire is cut short by a blast")
	assert_near(long.burn_left(), 1.5, 0.01, "to the fuse")
	assert_false(long.blast_fuse(3.0), "a later, longer fuse does not lengthen it")
	return true


func test_a_lamp_pole_that_gives_way_still_dents_the_body_like_a_wall() -> bool:
	var i := CrashRules.Impact.new()
	i.approach = Vector2(0, -50.0 / 3.6)
	i.normal = Vector3(0, 0, 1)
	i.gives_way = true
	i.other_mass = float(Knockables.KINDS[&"pole"]["mass"])
	var felt := 13.0
	assert_near(VehicleHealth.body_kmh(i, felt), 50.0, 0.01, "a pole at 50 km/h: the body meets it at 50")
	i.other_mass = float(Knockables.KINDS[&"crates"]["mass"])
	assert_near(VehicleHealth.body_kmh(i, felt), felt, 0.01, "crates: only what the driver felt")
	i.gives_way = false
	i.other_mass = INF
	assert_eq(VehicleHealth.body_kmh(i, 30.0), 30.0, "a wall: the felt severity")
	assert_eq(VehicleHealth.body_kmh(null, 30.0), 30.0, "no measured hit: the severity")
	# "A couple of hits": a hatchback into lamp poles at city speed burns after a few.
	var d := VehicleCatalog.variant(&"hatchback").type.durability
	for kmh: float in [50.0, 60.0]:
		var h := VehicleHealth.new(d)
		var n := 0
		while h.stage() < VehicleHealth.Stage.BURNING and n < 30:
			h.hit(kmh)
			n += 1
		assert_true(n >= 2 and n <= 4, "poles at %.0f km/h: alight on hit %d" % [kmh, n])
	return true


func test_enemies_and_officers_near_a_blast_die_and_further_ones_reel() -> bool:
	var c := Combat.new(null, SeededRandom.new(5))
	var spots: Array = []
	for x: float in [3.0, 8.0, 14.0]:
		var s := EnemySpot.new()
		s.x = x
		s.z = 0.0
		spots.append(s)
	c.spawn_group("test", spots)
	var events := c.blast(0.0, 0.0, BlastRules.WOUND_REACH, func(m: float) -> float: return BlastRules.person_damage(m))
	var by_x: Dictionary = {}
	for e in c.enemies:
		by_x[roundi(e.x)] = e
	assert_eq((by_x[3] as Combat.Enemy).health, 0.0, "3 m: dead")
	assert_true((by_x[8] as Combat.Enemy).health > 0.0, "8 m: alive")
	assert_true((by_x[8] as Combat.Enemy).health < (by_x[14] as Combat.Enemy).health, "8 m: hurt")
	assert_eq((by_x[14] as Combat.Enemy).health, (by_x[14] as Combat.Enemy).max_health, "14 m: untouched")
	var downs := 0
	for ev in events:
		if str(ev["type"]) == "enemyDown":
			downs += 1
	assert_eq(downs, 1, "one body")
	return true


func test_presets_cap_the_fire_and_the_blast() -> bool:
	var low := FireBudget.from_values(QualitySettings.values(QualitySettings.LOW))
	var mid := FireBudget.from_values(QualitySettings.values(QualitySettings.MEDIUM))
	var high := FireBudget.from_values(QualitySettings.values(QualitySettings.HIGH))
	assert_eq(low.fire_sets, 1, "Low: one fire drawn")
	assert_eq(low.fire_smoke, 4, "Low: four smoke puffs a fire")
	assert_eq(low.blasts, 1, "Low: one blast at once")
	assert_eq(low.blast_sprites, 3, "Low: three fireball sprites")
	assert_eq(low.debris, 6, "Low: six debris chunks")
	assert_false(low.fire_light or low.embers, "Low: no fire light, no embers")
	assert_true(high.blast_sprites <= 6 and high.blast_sprites >= mid.blast_sprites and mid.blast_sprites >= low.blast_sprites, "3-6 fireball sprites, more on higher presets")
	for k: String in ["fire_sets", "fire_smoke", "blasts", "debris"]:
		assert_true(int(low.get(k)) <= int(mid.get(k)) and int(mid.get(k)) <= int(high.get(k)), "%s rises Low → High" % k)
	return true
