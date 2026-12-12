extends TestCase
## What a helicopter round does where it lands (G-1920), through the existing combat rules
## (`CombatWiring.air_shot` -> `Combat.blast`): a fighter at the impact is hurt, one 6 m away is
## not. (Police reporting is `PoliceWiring.gunfire`, covered by the police tests.)

const SAVE := "user://test-heli-gun.json"
const WEAPONS := "user://test-heli-gun-weapons.json"

var g: CombatGround


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS, false)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	await wait_physics_frames(2)


func test_a_round_hurts_the_fighter_it_lands_on_and_is_gunfire() -> bool:
	g.to_stage("bike-thieves", 3400)
	await wait_physics_frames(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	assert_true(await wait_until(func() -> bool: return g.combat.combat.enemies.size() >= 3, 240), "three thieves")
	var hit: Combat.Enemy = g.combat.combat.enemies[0]
	var far: Combat.Enemy = g.combat.combat.enemies[1]
	far.x = hit.x + 6.0
	far.z = hit.z
	var hit_before := hit.health
	var far_before := far.health
	var from := WorldOrigin.to_scene_xz(hit.x, hit.z + 40.0, 30.0)
	var at := WorldOrigin.to_scene_xz(hit.x, hit.z, 0.0)
	g.combat.air_shot(from, at)
	assert_true(hit.health < hit_before, "the fighter at the impact is hurt (%.0f -> %.0f)" % [hit_before, hit.health])
	assert_eq(far.health, far_before, "one 6 m away is not")
	var near := hit.health
	g.combat.air_shot(from, at)
	assert_true(hit.health < near, "a second round hurts again")
	return true


func test_a_round_beyond_the_range_does_no_damage() -> bool:
	g.to_stage("bike-thieves", 3400)
	await wait_physics_frames(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	assert_true(await wait_until(func() -> bool: return g.combat.combat.enemies.size() >= 3, 240), "three thieves")
	var e: Combat.Enemy = g.combat.combat.enemies[0]
	var before := e.health
	var from := WorldOrigin.to_scene_xz(e.x, e.z + HeliGun.RANGE + 30.0, 5.0)
	g.combat.air_shot(from, WorldOrigin.to_scene_xz(e.x, e.z, 0.0))
	assert_eq(e.health, before, "out of range: no damage")
	return true
