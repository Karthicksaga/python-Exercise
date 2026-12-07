extends TestCase
## The crew inside a police car can be hurt and gets out (G-1161; the owner's play test of 6 Dec
## 2026: "when I hit a police van with punches or bullets, the police inside are not injured at
## all"). `PoliceFleet`'s rules for the officers in the seats, then `PoliceWiring` with a real car
## view and no city: rounds into the car wear its body down and hit the officers inside, after a few
## the crew bails out hurt; a car set on fire lets everyone out; a hard crash hurts them and brings
## them out; a blow on the car's side brings them out; a wreck that has faded never drives on.
## Game time: the rules are stepped 1/60 s.

const STEP := 1.0 / 60.0


func test_the_officers_inside_have_their_own_health() -> bool:
	var fleet := PoliceFleet.new()
	var u := fleet.dispatch(3, func(_u: PoliceFleet.Unit) -> bool: return false)
	assert_eq(u.inside.size(), u.crew, "one health per officer in the seats")
	var shot := float(Weapons.spec("pistol")["damage"])
	assert_eq(fleet.shoot_cabin(u, shot, 0.9), 0, "a round the body stops (roll above the cabin share) hits nobody")
	assert_eq(fleet.shoot_cabin(u, shot, 0.1), 1, "a round through the glass wounds the officer it reaches")
	assert_near(u.inside[0], PoliceResponse.OFFICER_HEALTH - shot, 0.001, "they keep the wound")
	fleet.shoot_cabin(u, shot, 0.1)
	var crew := u.crew
	assert_eq(fleet.shoot_cabin(u, shot, 0.1), 2, "the third round into the same seat kills")
	assert_eq(u.crew, crew - 1, "struck off the crew")
	var out := fleet.bail(u, 3)
	assert_eq(int(out["count"]), u.crew, "everyone left inside gets out")
	assert_eq((out["health"] as Array).size(), int(out["count"]), "each with their own health")
	assert_true(fleet.bail(u, 3).is_empty(), "nobody left inside to bail")
	# Back in the car, the living keep their wounds.
	fleet.recall(u, [40.0] as Array[float])
	assert_true(u.inside.has(40.0), "a wounded officer gets back in wounded")
	# A crash hurts everyone inside; nobody left alive: the car is abandoned.
	fleet.hurt_cabin(u, 1000.0)
	assert_eq(u.crew, 0, "a crash that empties them kills everyone inside")
	assert_eq(u.state, "abandoned", "an empty car is abandoned")
	return true


func _police() -> PoliceWiring:
	var p := PoliceWiring.make(Combat.new(CombatWorld.new()))
	p.load_models = false
	p.car_cap = 1
	root.add_child(p)
	p.set_stars(3)
	return p


## A unit with a car view standing at world (0, -20), heading north, as `_dispatch` makes one.
func _car(p: PoliceWiring) -> PoliceWiring.Run:
	var u := p.fleet.dispatch(3, func(_u: PoliceFleet.Unit) -> bool: return false)
	var v := TrafficVehicleView.make(&"police", 0.0, false, true)
	v.auto_flash_beacons = false
	root.add_child(v)
	v.set_shown(true)
	var r := PoliceWiring.Run.new()
	r.unit = u
	r.view = v
	r.pursuer = Pursuer.new(0.0, -20.0, 0.0)
	v.set_pose(WorldOrigin.to_scene_xz(0.0, -20.0, 0.0), 0.0, 0.0, 0.0, 999.0)
	p._runs[u.id] = r
	return r


## The player on foot, walking slowly 30 m east of the car (never still: never arrested).
func _me(t: float) -> Dictionary:
	return {"x": 30.0 + sin(t), "z": -20.0, "speed": 1.5, "vx": 0.0, "vz": 0.0, "on_foot": true, "vehicle_id": "", "vehicle_kind": "", "half_length": 0.0, "impact": 0.0, "allowed_kinds": []}


func _of_group(p: PoliceWiring, group: String) -> Array[Combat.Enemy]:
	var out: Array[Combat.Enemy] = []
	for e in p.combat.enemies:
		if e.group == group:
			out.append(e)
	return out


func test_rounds_into_a_police_car_hurt_the_crew_and_bring_them_out_hurt() -> bool:
	var p := _police()
	var r := _car(p)
	var shot := float(Weapons.spec("pistol")["damage"])
	assert_true(p.shoot_car(r.view, shot, 0.1), "a round into the police car is the police's")
	var other := Node3D.new()
	assert_false(p.shoot_car(other, shot, 0.1), "anything else is not")
	other.free()
	assert_true(r.view.body != null and r.view.body.health < VehicleHealth.MAX, "the body took the round (%.1f)" % (r.view.body.health if r.view.body != null else -1.0))
	assert_eq(p.cabin_hits, 1, "and it wounded an officer inside")
	assert_eq(r.unit.out, 0, "one round: they stay in")
	p.shoot_car(r.view, shot, 0.5)
	p.shoot_car(r.view, shot, 0.9)
	assert_eq(p.cabin_hits, 2, "the second wounded the other, the third hit only the car")
	assert_true(r.unit.out > 0 and r.unit.group != "", "after %d rounds the crew bails out" % PoliceFleet.BAIL_AFTER_ROUNDS)
	var out := _of_group(p, r.unit.group)
	assert_eq(out.size(), 2, "both get out")
	for e in out:
		assert_near(e.health, PoliceResponse.OFFICER_HEALTH - shot, 0.001, "hurt in the car, out hurt")
		assert_true(e.armed and Weapons.is_gun(e.weapon), "guns out at three stars")
	# Enough rounds set the car on fire, as a crash would.
	for i in 40:
		p.shoot_car(r.view, shot, 0.95)
	assert_true(r.view.disabled(), "about %d pistol rounds set it on fire" % roundi((VehicleHealth.MAX - VehicleHealth.FLAMES_BELOW) / ((VehicleHealth.MAX - VehicleHealth.FLAMES_BELOW) / 8.0 / VehicleHealth.SHOTS_PER_HIT)))
	r.view.queue_free()
	p.queue_free()
	return true


func test_a_police_car_on_fire_lets_everyone_out_and_its_wreck_never_drives_on() -> bool:
	var p := _police()
	var r := _car(p)
	while not r.view.disabled():
		r.view.take_hit(60.0)
	var t := 0.0
	for i in 3:
		t += STEP
		p.step(STEP, _me(t))
	assert_true(r.unit.group != "", "the crew got out of the burning car (before: they vanished with it)")
	var group := r.unit.group
	assert_eq(_of_group(p, group).size(), 2, "both officers are on foot")
	# The wreck burns out and fades; the officers stay on foot and the car never moves again.
	var at := r.pursuer.position()
	for i in roundi((r.view.body.durability.burn_seconds + VehicleHealth.WRECK_STAY + VehicleHealth.FADE_TIME + 2.0) / STEP):
		t += STEP
		if r.view != null:
			r.view.step_body(STEP)
		p.step(STEP, _me(t))
		p.combat.update(STEP, Combat.PlayerState.make(float(_me(t)["x"]), -20.0, 0.0))
		p.combat.health = Combat.PLAYER_MAX_HEALTH
	assert_true(r.view == null and r.wrecked, "the faded wreck is gone")
	assert_true(r.pursuer.position().distance_to(at) < 0.01, "and never drove on unseen")
	assert_true(PoliceFleet.living(p.combat, group) > 0, "its officers still stand")
	p.queue_free()
	return true


func test_a_hard_crash_hurts_the_crew_and_brings_them_out() -> bool:
	var p := _police()
	var r := _car(p)
	r.view.take_hit(20.0)
	var t := STEP
	p.step(STEP, _me(t))
	assert_eq(r.unit.out, 0, "a light knock: they stay in")
	assert_true(r.unit.inside[0] < PoliceResponse.OFFICER_HEALTH, "but they felt it (%.1f)" % r.unit.inside[0])
	r.view.take_hit(45.0)
	t += STEP
	p.step(STEP, _me(t))
	assert_true(r.unit.out > 0, "a hard crash brings them out")
	for e in _of_group(p, r.unit.group):
		assert_true(e.health < PoliceResponse.OFFICER_HEALTH, "hurt (%.1f)" % e.health)
	r.view.queue_free()
	p.queue_free()
	return true


func test_a_blow_on_the_car_brings_the_crew_out() -> bool:
	var p := _police()
	var r := _car(p)
	var half := PoliceWiring.car_half()
	assert_false(p.strike_car(Vector2(half.x + 3.0, -20.0), PI / 2.0, 2.2), "out of reach: nothing")
	assert_false(p.strike_car(Vector2(half.x + 1.0, -20.0), -PI / 2.0, 2.2), "facing away: nothing")
	# Beside the car's right side, facing it (west is heading +PI/2).
	assert_true(p.strike_car(Vector2(half.x + 1.0, -20.0), PI / 2.0, 2.2), "a punch on the car's side lands on it")
	assert_true(r.unit.out > 0, "the crew gets out")
	for e in _of_group(p, r.unit.group):
		assert_near(e.health, PoliceResponse.OFFICER_HEALTH, 0.001, "a fist on a car hurts nobody inside")
	assert_true(p.wanted.stars >= 3, "still wanted")
	r.view.queue_free()
	p.queue_free()
	return true
