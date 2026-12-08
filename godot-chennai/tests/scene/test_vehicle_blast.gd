extends TestCase
## A vehicle's blast in play (G-1320…G-1324; the owner's play test of 7 Dec 2026: "when I hit the car
## into props or a street light it burns, then a blast; when the blast happens I expect the player
## to die and come back from the hospital; this is for all the blasts; the car should blast and it
## should disappear"), headless on the fight's flat ground with `DrivingWiring` wired to
## `CombatWiring.blast` as `Main` does: the player inside is knocked out (the existing flow, once);
## one who got out and stands near is knocked out too; one who ran 12 m is safe; 8 m is a wound;
## the car is gone with its collision and nobody drives it; a car beside it goes up a moment later
## (a chain) while one further off is untouched; a traffic car disappears the same way; reduced
## motion draws no flash and does not shake. Waits in game time.

const SAVE := "user://test-vehicle-blast.json"
const WEAPONS := "user://test-vehicle-blast-weapons.json"

var g: CombatGround
var wiring: DrivingWiring
var died := 0
var booms: Array[Node3D] = []
var warnings := 0
var _made := 0


func before_each() -> void:
	Engine.time_scale = 1.0
	died = 0
	booms.clear()
	warnings = 0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	# As `Main` wires it (`PlayWiring` makes the driving wiring, `_add_combat` connects the blast).
	wiring = DrivingWiring.wire(g.driving, null, g.rig)
	wiring.reduced_motion = false
	g.add_child(wiring)
	wiring.exploded.connect(g.combat.blast)
	wiring.exploded.connect(func(n: Node3D, _at: Vector3) -> void: booms.append(n))
	wiring.fire_warning.connect(func(_at: Vector3) -> void: warnings += 1)
	g.combat.combat.combat_event.connect(func(ev: Dictionary) -> void:
		if str(ev["type"]) == "playerDied":
			died += 1)
	var f := g.combat._respawn_flow()
	f.reduced_motion = false
	f.ko_screen.reduced_motion = false
	f.wake.reduced_motion = false
	await wait_physics_frames(2)


func _car(at: Vector3, variant: StringName = &"hatchback") -> Vehicle:
	_made += 1
	var v := Vehicle.create(variant, StringName("blast_%d" % _made))
	v.place(at, 0.0)
	g.add_child(v)
	await wait_physics_frames(20)
	return v


func _board(v: Vehicle) -> bool:
	g.driving.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), 0.0)
	await wait_physics_frames(1)
	check(g.driving.enter(v), "enter %s" % v.id)
	return await wait_until(func() -> bool: return g.driving.mode() == &"driving", 60 * 8)


## Hits until the bonnet is alight (as the owner's poles did).
static func _ignite(v: Vehicle) -> void:
	while v.body.stage() < VehicleHealth.Stage.BURNING:
		v.add_damage(50.0)


func _flow() -> RespawnFlow:
	return g.combat._respawn_flow()


## Scene distance on the ground from the player's body to `p`.
func _player_to(p: Vector3) -> float:
	var b := g.rig.body.global_position
	return Vector2(b.x - p.x, b.z - p.z).length()


func test_the_driver_still_inside_is_knocked_out_once_and_the_car_is_gone() -> bool:
	var car := await _car(Vector3(0, 0, -20))
	await _board(car)
	_ignite(car)
	await wait_physics_frames(2)
	assert_eq(warnings, 1, "the driver is warned once (sound; the toast is the controls')")
	var frames := 0
	while booms.is_empty() and frames < 60 * 15:
		await tree.physics_frame
		frames += 1
	var seconds := frames / 60.0
	assert_eq(booms.size(), 1, "it blew up")
	assert_true(seconds >= 8.0 and seconds <= 12.0, "8-12 s after the fire started (%.1f s)" % seconds)
	assert_eq(died, 1, "the driver inside is knocked out")
	assert_true(bool(g.combat.last_blast["inside"]), "as the one inside")
	assert_true(_flow().state.begins_with("ko"), "the knock-out flow runs (%s)" % _flow().state)
	assert_false(car.visible, "the car is gone at once")
	assert_eq(car.collision_layer, 0, "with its collision")
	assert_false(car.is_in_group(Vehicle.GROUP), "nobody can find it to get in")
	await wait_physics_frames(3)
	assert_true(g.driving.vehicle == null and g.driving.mode() != &"driving", "nobody drives an invisible car (%s)" % g.driving.mode())
	assert_eq(wiring.explosions.active(), 1, "the fireball, smoke and scorch are drawn")
	await wait_physics_frames(120)
	assert_eq(died, 1, "knocked out once, not again")
	return true


## The flames reach whoever stays in the seat (G-990, G-1380): the player's real health falls, not
## only the rider link's, which nothing reads.
func test_staying_in_a_burning_car_burns_the_player() -> bool:
	var car := await _car(Vector3(0, 0, -20))
	await _board(car)
	var health := g.combat.combat.health
	await wait_game_seconds(1.0)
	assert_near(g.combat.combat.health, health, 0.01, "no fire, no harm")
	_ignite(car)
	await wait_game_seconds(3.0)
	var lost := health - g.combat.combat.health
	assert_near(lost, VehicleHealth.DRIVER_BURN * 3.0, VehicleHealth.DRIVER_BURN * CombatWiring.BURN_TICK + 0.5, "burned %.1f in 3 s" % lost)
	return true


func test_getting_out_and_running_12_m_saves_the_player() -> bool:
	var car := await _car(Vector3(0, 0, -20))
	await _board(car)
	_ignite(car)
	wiring.get_out()
	assert_true(await wait_until(func() -> bool: return g.driving.mode() == &"foot", 60 * 4), "out of the car")
	# Ran clear: 12 m from the car.
	g.put(car.global_position.x + 12.0, car.global_position.z)
	await wait_physics_frames(2)
	assert_true(await wait_until(func() -> bool: return not booms.is_empty(), 60 * 15), "the car still blows up")
	await wait_physics_frames(2)
	assert_near(_player_to(car.global_position), 12.0, 0.6, "the player stood 12 m off")
	assert_eq(died, 0, "and lives")
	assert_near(g.combat.combat.health, Combat.PLAYER_MAX_HEALTH, 0.01, "unhurt")
	assert_eq(_flow().state, &"", "no knock-out")
	assert_false(car.visible, "the car is gone all the same")
	return true


func test_standing_4_m_from_the_burning_car_is_still_deadly() -> bool:
	var car := await _car(Vector3(0, 0, -20))
	await _board(car)
	_ignite(car)
	wiring.get_out()
	assert_true(await wait_until(func() -> bool: return g.driving.mode() == &"foot", 60 * 4), "out of the car")
	g.put(car.global_position.x + 4.0, car.global_position.z)
	assert_true(await wait_until(func() -> bool: return not booms.is_empty(), 60 * 15), "it blows up")
	assert_false(bool(g.combat.last_blast["inside"]), "not inside")
	assert_eq(died, 1, "4 m away: knocked out")
	assert_true(_flow().state.begins_with("ko"), "the flow runs")
	return true


func test_8_m_away_is_a_wound_not_a_knock_out() -> bool:
	var car := await _car(Vector3(0, 0, -20))
	g.put(car.global_position.x + 8.0, car.global_position.z)
	await wait_physics_frames(2)
	_ignite(car)
	assert_true(await wait_until(func() -> bool: return not booms.is_empty(), 60 * 15), "it blows up")
	var h := g.combat.combat.health
	assert_eq(died, 0, "alive")
	assert_true(h > 20.0 and h < 70.0, "badly hurt (%.0f)" % h)
	return true


func test_a_car_beside_it_goes_up_a_moment_later_and_one_further_off_does_not() -> bool:
	var a := await _car(Vector3(0, 0, -20))
	var b := await _car(Vector3(3.5, 0, -20))
	var c := await _car(Vector3(25, 0, -20))
	g.put(0.0, 40.0)
	await wait_physics_frames(2)
	_ignite(a)
	assert_true(await wait_until(func() -> bool: return not booms.is_empty(), 60 * 15), "the first car blows up")
	await wait_physics_frames(2)
	assert_eq(b.body.stage(), VehicleHealth.Stage.BURNING, "the car beside it caught fire")
	assert_true(b.body.burn_left() <= BlastRules.FUSE_FAR + 0.1, "on a short fuse (%.1f s)" % b.body.burn_left())
	var frames := 0
	while booms.size() < 2 and frames < 60 * 6:
		await tree.physics_frame
		frames += 1
	assert_eq(booms.size(), 2, "a chain: it went up too")
	assert_true(frames / 60.0 >= BlastRules.FUSE_NEAR - 0.2, "a moment later, not at once (%.1f s)" % (frames / 60.0))
	assert_false(b.visible, "gone too")
	assert_eq(c.body.stage(), VehicleHealth.Stage.CLEAN, "25 m off: untouched")
	assert_true(c.visible, "and still there")
	assert_eq(died, 0, "the player 60 m off is safe")
	return true


func test_a_traffic_car_blows_up_and_disappears_with_its_boxes() -> bool:
	var view := TrafficVehicleView.make(&"hatchback", 0.3)
	g.add_child(view)
	view.global_position = Vector3(0, view.ride_height(), -20)
	view.set_shown(true)
	g.put(0.0, 30.0)
	await wait_physics_frames(4)
	assert_true(view.is_solid(), "solid before")
	while view.body == null or view.body.stage() < VehicleHealth.Stage.BURNING:
		view.take_hit(50.0)
	assert_true(await wait_until(func() -> bool: return not booms.is_empty(), 60 * 15), "it blows up")
	await wait_physics_frames(1)
	assert_eq(booms[0], view, "the traffic car")
	assert_false(view.visible, "gone at once")
	assert_false(view.is_solid(), "and nothing to bump into")
	assert_eq(view.body.fade(), 1.0, "its owner hands it back at the AI's next step (fade done)")
	assert_eq(died, 0, "the player 50 m off is safe")
	return true


func test_reduced_motion_has_no_flash_no_ring_and_no_shake() -> bool:
	wiring.reduced_motion = true
	var car := await _car(Vector3(0, 0, -20))
	g.put(0.0, -2.0)
	await wait_physics_frames(2)
	_ignite(car)
	assert_true(await wait_until(func() -> bool: return not booms.is_empty(), 60 * 15), "it blows up")
	await wait_frames(2)
	var b := wiring.explosions.budget
	assert_eq(wiring.explosions.drawn(0), b.blast_sprites + (ExplosionFx.EMBERS if b.embers else 0), "only the plain fireball and embers: no flash, no ring")
	assert_eq(g.rig.camera.shake_strength, 0.0, "no shake")
	assert_eq(died, 0, "18 m off: safe")
	return true
