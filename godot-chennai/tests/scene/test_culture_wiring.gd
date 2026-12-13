extends TestCase
## Culture in the game, on a flat ground with the real player (G-480…G-489): arriving at a place
## writes the journal and saves it, the temple visit works through the ACTION button (sandals, lamp,
## the walk round), swimming starts at the water's edge and ends on the shore, there is no rope line
## at sea, a pond can be swum, and out of energy the swimmer struggles, can be saved near the shore,
## and drowns down the death path (G-2450…G-2453). Waits in game time.

const SAVE := "user://test-culture-wiring.json"
const HALF := 1500.0

## A test place: a stop near the start, a temple 400 m east with its zone, a sea to the west.
const JSON_TEXT := """
{
  "format": 1,
  "stops": [
    {"id": "ripon-building", "kind": "civic", "position": [100, 0], "radius": 30},
    {"id": "kapaleeshwarar-temple", "kind": "temple", "position": [400, 0], "radius": 75, "on_foot": true, "activity": "temple_visit"}
  ],
  "peace_zones": [
    {"id": "kapaleeshwarar", "stop": "kapaleeshwarar-temple", "centre": [400, 0], "radius": 75, "walk_radius": 62,
     "rules": {"violence": false, "wanted": false, "crash_effects": false, "horn": false, "boarding": false, "take_over": false, "run": false, "swim": false}}
  ],
  "temple_visit": {"zone": "kapaleeshwarar", "stand": [430, 0], "stand_reach": 4.5, "lamp": [415, 10], "lamp_reach": 3.5,
    "circle": {"centre": [400, 0], "r_min": 12, "r_max": 34, "turns": 0.9, "clockwise": true}, "barefoot_step_gain": 0.45, "threshold": 26},
  "swim": {"kinds": ["sea", "river", "water", "swimming_pool", "flood"], "entry_reach": 4.5, "sea_limit": 0, "edge_margin": 60, "bank_margin": 0.45, "speed": 1.7,
    "stamina_seconds": 20, "recover_seconds": 10, "idle_drain": 0.3, "min_entry_stamina": 0.2, "exit_reach": 3.0, "low_energy": 0.25,
    "drown_seconds": 5.0, "rescue_reach": 1.5, "struggle_speed": 0.3, "sea_surface": 0.01, "river_surface": -0.75, "area_surface": -0.75,
    "min_area": 25, "min_width": 2.5, "pool_surface": 0.05, "flood_swim_depth": 0.9, "flood_auto_depth": 1.3,
    "flood_scale": 10.0, "auto_depth": 0.5, "no_swim_zones": []}
}
"""

var rig: PlayerRig
var driving: Driving
var wiring: CultureWiring
var toasts: Array[String] = []
## The death path's calls (`CultureWiring.die`), and what it answers.
var deaths: Array[StringName] = []
var die_answer: bool = true
var _old_origin: Vector2


func before_each() -> void:
	_old_origin = Vector2(WorldOrigin.origin_x, WorldOrigin.origin_z)
	WorldOrigin.recentre(0.0, 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	toasts.clear()
	deaths.clear()
	die_answer = true
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HALF * 2.0, 1.0, HALF * 2.0)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	root.add_child(ground)
	rig = PlayerRig.new()
	rig.name = "PlayerRig"
	rig.reads_devices = false
	root.add_child(rig)
	driving = Driving.new()
	driving.name = "Driving"
	driving.rider = PlayerRiderLink.make(rig.body)
	root.add_child(driving)
	var data := CultureData.parse(JSON_TEXT)
	wiring = CultureWiring.make(null, rig, driving, data, SAVE)
	wiring.toast = func(title: String, detail: String, _seconds: float) -> void: toasts.append("%s|%s" % [title, detail])
	# A sea along x = -200: land to the east of it.
	var sea := WorldSea.new()
	sea.coast = PackedVector2Array([Vector2(-200, 3000), Vector2(-200, -3000)])
	sea.outline = PackedVector2Array([Vector2(-6000, -3000), Vector2(-200, -3000), Vector2(-200, 3000), Vector2(-6000, 3000)])
	wiring.water.sea = sea
	# A pond 40 m a side north of the start (0..40, 200..240), as one chunk square's patch.
	var pond := WorldArea.new()
	pond.kind = &"water"
	pond.outline = PackedVector2Array([Vector2(0, 200), Vector2(40, 200), Vector2(40, 240), Vector2(0, 240)])
	var patches := SwimWater.patches_of([pond] as Array[WorldArea], Rect2(-125.0, 125.0, 250.0, 250.0), data.swim)
	# A pool 10 x 16 m at (150..160, 200..216), drawn flat at ground level (G-2456).
	var pool := WorldArea.new()
	pool.kind = &"swimming_pool"
	pool.outline = PackedVector2Array([Vector2(150, 200), Vector2(160, 200), Vector2(160, 216), Vector2(150, 216)])
	patches.append_array(SwimWater.patches_of([pool] as Array[WorldArea], Rect2(148.0, 198.0, 14.0, 20.0), data.swim))
	# Monsoon flood water south of z = -300: 1.6 m deep beyond z = -320, 1.0 m between (G-2457).
	wiring.water.flood = func(p: Vector2) -> float:
		if p.y > -300.0:
			return 0.0
		return 1.6 if p.y < -320.0 else 1.0
	wiring.water.areas = func(_p: Vector2, _r: float) -> Array: return patches
	wiring.die = func(cause: StringName) -> bool:
		deaths.append(cause)
		return die_answer
	root.add_child(wiring)
	await wait_physics_frames(2)


func _restore() -> void:
	Sound.set_calm(0.0)
	Sound.step_gain = 1.0
	WorldOrigin.recentre(_old_origin.x, _old_origin.y)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _put(x: float, z: float) -> void:
	rig.place(Vector3(x, 0.05, z), 0.0)


func _toasted(text: String) -> bool:
	for t in toasts:
		if t.contains(text):
			return true
	return false


func test_arriving_at_a_place_writes_the_journal_toasts_and_saves() -> bool:
	assert_eq(wiring.journal.count(), 0, "an empty journal")
	_put(100.0, 10.0)
	var seen := await wait_until(func() -> bool: return wiring.journal.has_visited("ripon-building"), 60)
	assert_true(seen, "standing at the place writes it")
	assert_true(_toasted("Added to your heritage journal") and _toasted("Ripon Building"), "with a toast naming it: %s" % str(toasts))
	assert_true(HeritageJournal.load_from(SaveStore.new(SAVE).read()).has_visited("ripon-building"), "and the save has it")
	var count := toasts.size()
	_put(-50.0, 0.0)
	await wait_physics_frames(30)
	_put(100.0, 10.0)
	await wait_physics_frames(30)
	assert_eq(toasts.size(), count, "returning is not announced again")
	assert_eq(wiring.journal.visits("ripon-building"), 1, "(the first arrival counts once)")
	# The temple needs a walk: it is not written by driving past in a vehicle.
	assert_false(wiring.journal.has_visited("kapaleeshwarar-temple"), "the temple is not visited yet")
	return true


func test_the_temple_visit_through_the_action_button() -> bool:
	var context := rig.controls.action_context
	_put(430.0, 0.0)
	await wait_physics_frames(20)
	assert_true(wiring.visit.inside, "inside the temple's grounds")
	assert_true(wiring.journal.has_visited("kapaleeshwarar-temple"), "the temple is in the journal on arrival on foot")
	assert_true(_toasted("Kapaleeshwarar Temple"), "welcomed")
	assert_eq(rig.body.run_scale, PlayerController.WALK_SPEED / PlayerController.RUN_SPEED, "walking pace only inside")
	assert_eq(context.label(), "REMOVE SLIPPERS", "the ACTION button offers the stand")
	assert_true(context.trigger(), "pressed")
	assert_true(wiring.visit.shoes_off and wiring.props.pair_shown(), "the sandals are on the stand")
	assert_eq(Sound.step_gain, 0.45, "barefoot steps are softer")
	assert_eq(context.label(), "", "nothing else here")
	_put(415.0, 10.0)
	await wait_physics_frames(10)
	assert_eq(context.label(), "LIGHT LAMP", "the lamp is offered at the lamp")
	assert_true(context.trigger(), "lit")
	assert_true(wiring.visit.lamp_lit and wiring.props.lit(), "the flame shows")
	# The walk round, clockwise, 20 m from the middle.
	for i in 400:
		var a := TAU * 0.95 * float(i) / 400.0
		_put(400.0 + cos(a) * 20.0, sin(a) * 20.0)
		await wait_physics_frames(1)
		if wiring.visit.done:
			break
	assert_true(wiring.visit.done, "the walk round was counted")
	assert_true(wiring.journal.is_done("kapaleeshwarar-temple"), "the journal says the visit was done")
	assert_true(_toasted("walked round the shrines"), "and says so")
	assert_true(HeritageJournal.load_from(SaveStore.new(SAVE).read()).is_done("kapaleeshwarar-temple"), "saved")
	# Out of the grounds: sandals back, normal speed and sound.
	_put(400.0 + 300.0, 0.0)
	await wait_physics_frames(10)
	assert_false(wiring.visit.shoes_off, "sandals back on")
	assert_eq(rig.body.run_scale, 1.0, "running again")
	assert_eq(Sound.step_gain, 1.0, "shoes on")
	assert_true(wiring.props.lit(), "the lamp stays lit")
	return true


## Slippers off before the temple proper (G-1916): walking in with them on stops at the threshold
## (26 m from the middle here) with a word; once they are on the stand the way is open.
func test_slippers_come_off_before_the_threshold() -> bool:
	var context := rig.controls.action_context
	_put(430.0, 0.0)
	await wait_physics_frames(10)
	assert_false(wiring.visit.shoes_off, "slippers on at the stand")
	# Walk west towards the shrines in small steps, slippers still on.
	for i in 80:
		_put(WorldOrigin.to_world(rig.body.global_position).x - 0.25, 0.0)
		await wait_physics_frames(1)
	var at := WorldOrigin.to_world(rig.body.global_position)
	assert_true(at.distance_to(Vector2(400.0, 0.0)) >= 26.0, "held at the threshold (%s)" % at)
	assert_true(int(wiring.stats["held"]) > 0, "the hold happened")
	assert_true(_toasted("Slippers off first"), "and says why")
	assert_eq(context.label(), "REMOVE SLIPPERS", "the stand is in reach from the line")
	assert_true(context.trigger(), "slippers off")
	# Now the same walk goes in.
	var held := int(wiring.stats["held"])
	for i in 80:
		_put(WorldOrigin.to_world(rig.body.global_position).x - 0.25, 0.0)
		await wait_physics_frames(1)
	at = WorldOrigin.to_world(rig.body.global_position)
	assert_true(at.distance_to(Vector2(400.0, 0.0)) < 15.0, "inside the temple proper (%s)" % at)
	assert_eq(int(wiring.stats["held"]), held, "not held barefoot")
	return true


func test_a_peace_zone_is_calm_and_keeps_its_rules() -> bool:
	_put(400.0, 20.0)
	await wait_physics_frames(10)
	var here := Vector2(400.0, 20.0)
	assert_false(wiring.peace.allows("violence", here), "no violence")
	assert_false(wiring.allow_violence(here), "the hook for the combat runtime says no")
	assert_true(_toasted("peaceful place"), "with a quiet word")
	assert_true(wiring.allow_violence(Vector2(0.0, 0.0)), "outside it is the city")
	var calm := float(Sound._calm)
	assert_true(calm > 0.5, "the city's sound calms inside (%.2f)" % calm)
	_put(0.0, 0.0)
	await wait_physics_frames(10)
	assert_eq(float(Sound._calm), 0.0, "and is the city's again outside")
	return true


func test_swimming_starts_at_the_edge_has_no_rope_line_and_gets_out_only_near_the_shore() -> bool:
	var context := rig.controls.action_context
	_put(-190.0, 0.0)
	await wait_physics_frames(20)
	assert_eq(context.label(), "", "10 m from the water: no swimming offered")
	_put(-197.0, 0.0)
	await wait_physics_frames(20)
	assert_eq(context.label(), "SWIM", "at the edge: SWIM")
	assert_true(context.trigger(), "pressed")
	assert_true(rig.body.swimming and wiring.swim.swimming, "swimming")
	assert_eq(rig.body.collision_layer, 0, "no collision while swimming")
	assert_eq(context.label(), "GET OUT", "GET OUT near the shore")
	assert_true(rig.body.global_position.y < 0.5, "on the surface")
	await wait_physics_frames(2)
	assert_true(wiring.swim_hud.visible, "the energy plate shows (from the next step)")
	# Swim out to sea (west): past where the old rope line was, nothing holds the swimmer back.
	# Facing west (yaw +90 degrees), stick forward.
	rig.body.input = PlayerInput.make(Vector2(0.0, 1.0), PI / 2.0)
	await wait_game_seconds(8.0)
	var out := WorldOrigin.to_world(rig.body.global_position)
	assert_true(wiring.swim.swimming, "still swimming")
	assert_true(out.x < -200.0 - 8.0, "out to sea (%.1f)" % out.x)
	assert_eq(context.label(), "", "no GET OUT out at sea: swim back")
	assert_false(_toasted("rope line"), "no rope line")
	# Back to the beach: out by itself, standing.
	rig.body.input = PlayerInput.make(Vector2(0.0, 1.0), -PI / 2.0)
	var ashore := await wait_until(func() -> bool: return not rig.body.swimming, 60 * 20)
	assert_true(ashore, "swam back and got out")
	var feet := WorldOrigin.to_world(rig.body.global_position)
	assert_true(feet.x > -200.0, "on the land side (%.1f)" % feet.x)
	rig.body.input = PlayerInput.make(Vector2.ZERO, 0.0)
	await wait_physics_frames(5)
	assert_true(rig.body.collision_layer != 0, "solid again")
	assert_true(rig.body.global_position.y > -0.1, "standing on the ground")
	assert_eq(deaths.size(), 0, "nobody died")
	return true


func test_a_pond_can_be_swum_and_out_of_energy_the_swimmer_drowns() -> bool:
	var context := rig.controls.action_context
	_put(43.0, 220.0)
	await wait_physics_frames(20)
	assert_eq(context.label(), "SWIM", "SWIM at the pond's edge")
	context.trigger()
	assert_true(rig.body.swimming, "swimming in the pond")
	assert_near(rig.body.global_position.y, -0.75, 0.01, "at the pond's water level")
	# Swim to the middle, then tread water there until the energy runs out.
	rig.body.input = PlayerInput.make(Vector2(0.0, 1.0), PI / 2.0)
	await wait_game_seconds(8.0)
	rig.body.input = PlayerInput.make(Vector2.ZERO, 0.0)
	wiring.swim.stamina = 0.3
	assert_true(await wait_until(func() -> bool: return wiring.swim.low(), 60 * 30), "energy low")
	await wait_physics_frames(2)
	assert_true(_toasted("Energy low"), "warned (%s)" % [toasts])
	assert_eq(wiring.swim_hud.mood, &"low", "the plate turns red")
	assert_true(await wait_until(func() -> bool: return wiring.swim.struggling, 60 * 60), "exhausted")
	var frames := 0
	await wait_physics_frames(2)
	assert_true(_toasted("You are exhausted"), "told so")
	assert_eq(wiring.swim_hud.mood, &"struggling", "the plate flashes EXHAUSTED")
	assert_eq(deaths.size(), 0, "not dead yet: the grace time")
	frames = 2
	while rig.body.swimming and frames < 60 * 10:
		await wait_physics_frames(1)
		frames += 1
	assert_near(frames / 60.0, 5.0, 0.1, "drowned after the grace time (%.2f s)" % (frames / 60.0))
	assert_eq(deaths, [&"drowned"] as Array[StringName], "the death path fired, cause drowned")
	assert_eq(wiring.stats["drowned"], 1, "one drowning")
	assert_false(rig.body.swimming, "no longer swimming")
	assert_false(wiring.swim_hud.visible, "the plate is gone")
	return true


func test_a_struggling_swimmer_near_the_shore_gets_out_and_lives() -> bool:
	var context := rig.controls.action_context
	_put(43.0, 220.0)
	await wait_physics_frames(20)
	context.trigger()
	assert_true(rig.body.swimming, "in the pond")
	wiring.swim.stamina = 0.0001
	await wait_physics_frames(3)
	assert_true(wiring.swim.struggling, "exhausted 1 m from the shore")
	assert_eq(context.label(), "GET OUT", "GET OUT still offered within 1.5 m")
	# Struggling east, onto the bank.
	rig.body.input = PlayerInput.make(Vector2(0.0, 1.0), -PI / 2.0)
	var out := await wait_until(func() -> bool: return not rig.body.swimming, 60 * 4)
	rig.body.input = PlayerInput.make(Vector2.ZERO, 0.0)
	assert_true(out, "out of the water inside the grace time")
	assert_eq(deaths.size(), 0, "saved")
	assert_eq(wiring.stats["saved"], 1, "counted as saved")
	assert_true(WorldOrigin.to_world(rig.body.global_position).x > 40.0, "on the bank")
	# Resting on land brings the energy back.
	await wait_game_seconds(11.0)
	assert_near(wiring.swim.stamina, 1.0, 0.01, "rested")
	return true


func test_a_drowning_the_death_path_refuses_is_pulled_out() -> bool:
	die_answer = false
	_put(43.0, 220.0)
	await wait_physics_frames(20)
	rig.controls.action_context.trigger()
	rig.body.input = PlayerInput.make(Vector2(0.0, 1.0), PI / 2.0)
	await wait_game_seconds(6.0)
	rig.body.input = PlayerInput.make(Vector2.ZERO, 0.0)
	wiring.swim.stamina = 0.0001
	var gone := await wait_until(func() -> bool: return not rig.body.swimming, 60 * 8)
	assert_true(gone, "drowned")
	assert_eq(deaths, [&"drowned"] as Array[StringName], "the death path was asked")
	assert_true(_toasted("Pulled out"), "pulled out instead")
	await wait_physics_frames(5)
	var feet := WorldOrigin.to_world(rig.body.global_position)
	assert_false(feet.x > 0.0 and feet.x < 40.0 and feet.y > 200.0 and feet.y < 240.0, "on land, not in the pond (%s)" % feet)
	assert_true(rig.body.global_position.y > -0.1, "standing on the ground")
	return true


func test_get_out_by_the_button_and_by_swimming_to_the_shore() -> bool:
	var context := rig.controls.action_context
	_put(-197.0, 0.0)
	await wait_physics_frames(20)
	context.trigger()
	assert_true(rig.body.swimming, "in")
	await wait_physics_frames(5)
	assert_true(context.trigger(), "GET OUT pressed")
	await wait_physics_frames(3)
	assert_false(rig.body.swimming, "out")
	assert_true(WorldOrigin.to_world(rig.body.global_position).x > -200.0, "on the land side")
	_put(-197.0, 0.0)
	await wait_physics_frames(20)
	context.trigger()
	await wait_physics_frames(5)
	# Facing east, back to the land.
	rig.body.input = PlayerInput.make(Vector2(0.0, 1.0), -PI / 2.0)
	var out := await wait_until(func() -> bool: return not rig.body.swimming, 60 * 20)
	assert_true(out, "swimming back at the beach gets out by itself")
	return true


func test_walking_onto_a_pool_starts_a_swim_at_its_level() -> bool:
	_put(155.0, 195.0)
	await wait_physics_frames(10)
	assert_false(rig.body.swimming, "beside the pool")
	# Walk onto it: the pool is to the south (+Z); camera yaw 0, so the stick pulled back.
	rig.body.input = PlayerInput.make(Vector2(0.0, -1.0), 0.0)
	var in_pool := await wait_until(func() -> bool: return rig.body.swimming, 60 * 6)
	rig.body.input = PlayerInput.make(Vector2.ZERO, 0.0)
	assert_true(in_pool, "walked in and swimming")
	assert_eq(wiring.stats.get("walked_in", 0), 1, "started by walking in")
	assert_near(rig.body.global_position.y, 0.05, 0.02, "at the pool's level")
	assert_eq(wiring.swim.here.kind if wiring.swim.here != null else &"", &"swimming_pool", "in the pool")
	return true


func test_standing_on_a_causeway_over_deeper_water_does_not_start_a_swim() -> bool:
	# The pond's surface is 0.75 m below the ground: feet at ground level inside it are on a deck
	# or causeway over it, not in it.
	_put(20.0, 220.0)
	await wait_physics_frames(30)
	assert_false(rig.body.swimming, "no swim from above the water")
	assert_eq(wiring.stats.get("walked_in", 0), 0, "nothing started")
	return true


func test_deep_flood_water_starts_a_swim_and_shallower_offers_swim() -> bool:
	var context := rig.controls.action_context
	_put(0.0, -310.0)
	await wait_physics_frames(20)
	assert_false(rig.body.swimming, "1.0 m of flood: wading")
	assert_eq(context.label(), "SWIM", "SWIM offered in water 1.0 m deep")
	_put(0.0, -340.0)
	var swam := await wait_until(func() -> bool: return rig.body.swimming, 60 * 2)
	assert_true(swam, "1.6 m of flood: swimming by itself")
	assert_near(rig.body.global_position.y, 1.6, 0.05, "on the flood's surface")
	assert_eq(context.label(), "", "too deep to stand: no GET OUT")
	return true

