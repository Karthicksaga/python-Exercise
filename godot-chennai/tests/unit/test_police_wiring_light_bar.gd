extends TestCase
## The abandoned police car's light bar turns off with the siren (detail-audit `FINDINGS.md` item
## 2, approved fix): `PoliceWiring._process` used to flash every active run's light bar
## unconditionally, gated only on `r.unit.active`, so a unit in `PoliceFleet`'s "abandoned" state
## (the whole crew dead, `police_fleet.gd:150-153`) kept strobing forever even though the siren
## audio already stopped for it (`nearest` is only measured in state "chase"). `_process` is
## called directly so the test stays in game time, never the wall clock.

const STEP := 1.0 / 60.0


func _police() -> PoliceWiring:
	var p := PoliceWiring.make(Combat.new(CombatWorld.new()))
	root.add_child(p)
	return p


## Flash `p` for `frames` calls of `dt`, returning which colours its one tracked car's light bar
## showed across them (-1 while off, else 0 red or 1 blue; `PoliceWiring.beacon_states`).
func _colours_seen(p: PoliceWiring, dt: float, frames: int) -> Array[int]:
	var seen: Array[int] = []
	for i in frames:
		p._process(dt)
		for s: Dictionary in p.beacon_states():
			var c := int(s["colour"])
			if not seen.has(c):
				seen.append(c)
	return seen


func test_an_abandoned_units_light_bar_turns_off_with_the_siren() -> bool:
	var p := _police()
	p.set_stars(2)
	var u := p.fleet.dispatch(2, func(_u: PoliceFleet.Unit) -> bool: return false)
	assert_true(u != null, "a unit is dispatched")
	# A car view for it, built the same way `_new_view` does (its own flashing stays off: this
	# fleet drives its views itself).
	var v := TrafficVehicleView.make(&"police", 0.0, false, true)
	v.auto_flash_beacons = false
	root.add_child(v)
	v.set_shown(true)
	var r := PoliceWiring.Run.new()
	r.unit = u
	r.view = v
	p._runs[u.id] = r
	var out := p.fleet.deploy(u, 2, 0)
	assert_true(not out.is_empty(), "officers get out")
	var group := str(out["group"])
	var spots: Array = [EnemySpot.make(-1.0, -10.0, bool(out["armed"])), EnemySpot.make(1.0, -10.0, bool(out["armed"]))]
	p.combat.spawn_group(group, spots)
	assert_eq(p.combat.enemies.size(), 2, "two officers out")
	# Flashing while the car is parked with living officers out (the pre-existing behaviour).
	var before := _colours_seen(p, STEP * 6.0, 30)
	assert_eq(p.beacon_states().size(), 1, "one car tracked")
	assert_true(before.has(0) and before.has(1), "the light bar strobes red and blue while the crew is out")
	# The whole crew dies: the fleet abandons the car (same rule as `test_police_fleet.gd`).
	for e: Combat.Enemy in p.combat.enemies:
		if e.group == group:
			e.health = 0.0
	assert_eq(p.fleet.step_parked(u, PoliceFleet.living(p.combat, group), false), "abandon", "the empty car is abandoned")
	assert_eq(u.state, "abandoned", "the unit is abandoned")
	var after := _colours_seen(p, STEP * 6.0, 30)
	assert_eq(after, [-1] as Array[int], "the abandoned car's light bar stays off every frame, never red or blue")
	p.queue_free()
	return true


func test_a_chasing_cars_light_bar_still_flashes_as_before() -> bool:
	# The fix must not silence a car that is still actively chasing (no regression on the
	# existing flashing behaviour for "chase" and "parked" states).
	var p := _police()
	p.set_stars(1)
	var u := p.fleet.dispatch(1, func(_u: PoliceFleet.Unit) -> bool: return false)
	assert_true(u != null, "a unit is dispatched")
	var v := TrafficVehicleView.make(&"police", 0.0, false, true)
	v.auto_flash_beacons = false
	root.add_child(v)
	v.set_shown(true)
	var r := PoliceWiring.Run.new()
	r.unit = u
	r.view = v
	p._runs[u.id] = r
	assert_eq(u.state, "chase", "chasing")
	var seen := _colours_seen(p, STEP * 6.0, 30)
	assert_true(seen.has(0) and seen.has(1), "a chasing car still strobes red and blue")
	p.queue_free()
	return true
