extends TestCase
## The respawn flow in play (owner, 6 Dec 2026; G-1170), headless on the fight's flat ground with
## the real content: health 0 -> slow motion -> KNOCKED OUT -> black (time scale back to 1) -> the
## panel -> WAKE UP -> at the hospital, the bill paid, not wanted, control back; busted -> the frozen
## frame -> WALK OUT -> outside the station, the fine paid, the weapons gone; the opening's wake-up
## at NEW GAME; the time scale put back when the flow is cut short. Waits in game time.

const SAVE := "user://test-respawn-flow.json"
const WEAPONS := "user://test-respawn-weapons.json"
const INTRO := "user://test-respawn-intro.cfg"

var g: CombatGround


func before_each() -> void:
	Engine.time_scale = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	var s := g.layer.session
	s.store.set_section(SaveStore.PROGRESS, {"completed": [], "money": 5000})
	s.store.write()
	s.reload()
	await wait_physics_frames(2)


func _cw() -> CombatWiring:
	return g.combat


func _flow() -> RespawnFlow:
	var f := _cw()._respawn_flow()
	# The test machine's accessibility setting must not decide which path is tested.
	f.reduced_motion = false
	f.ko_screen.reduced_motion = false
	f.busted_screen.reduced_motion = false
	f.wake.reduced_motion = false
	return f


## The player's world position (the flow recentres the floating origin when it moves them).
func _player() -> Vector2:
	return WorldOrigin.to_world(g.rig.body.global_position)


## Where the game's hospital wakes the player: the forecourt of its built compound (G-1350),
## outside the entrance, no longer the content's own point.
func _hospital() -> Vector2:
	for site in HospitalSites.all():
		if site.place == "hospital":
			return site.wake()
	return Vector2.INF


func test_knocked_out_slows_falls_fades_and_wakes_at_the_hospital() -> bool:
	var f := _flow()
	g.put(3000.0, 120.0)
	await wait_physics_frames(2)
	_cw().police.set_stars(2)
	var bills: Array[int] = []
	_cw().knocked_out.connect(func(b: int) -> void: bills.append(b))
	_cw()._handle(_cw().combat.hurt(500.0), _player())
	assert_eq(f.state, &"ko_fall", "knocked out: the fall")
	assert_near(Engine.time_scale, RespawnFlow.SLOW_SCALE, 0.001, "slow motion")
	assert_true(f.ko_screen.visible, "KNOCKED OUT shows")
	assert_true(_cw().combat.invulnerable, "nothing hurts a downed player")
	assert_false(g.rig.controls.visible, "no fight buttons over it")
	assert_false(g.layer.hud.visible, "the HUD steps aside")
	assert_eq(bills.size(), 0, "no bill yet")
	assert_true(await wait_until(func() -> bool: return f.state == &"ko_panel", 60 * 20), "black, then the panel (%s)" % f.state)
	assert_near(Engine.time_scale, 1.0, 0.0001, "the time scale is back once the fade starts")
	assert_true(f.ko_screen.ring.is_closed(), "the screen is black behind the panel")
	assert_eq(_cw().police.wanted.stars, 0, "not wanted")
	assert_near(_cw().combat.health, 100.0, 0.01, "health back")
	assert_contains(f.place_text, "Sugam Hospital", "the panel names the hospital")
	assert_true(f.ko_screen.wake_button.is_visible_in_tree(), "WAKE UP")
	assert_eq(g.layer.session.runner.balance(), 5000, "nothing charged before waking")
	f.ko_screen.wake_button.pressed.emit()
	assert_true(await wait_until(func() -> bool: return f.state == &"", 60 * 20), "awake and in control (%s)" % f.state)
	assert_true(bills.size() == 1 and bills[0] == 100, "the hospital bill, once (%s)" % [bills])
	assert_eq(g.layer.session.runner.balance(), 4900, "₹100 charged")
	assert_true(_player().distance_to(_hospital()) < 3.0, "at the hospital (%s, hospital %s)" % [_player(), _hospital()])
	assert_true(f.placed_at.distance_to(_hospital()) < 3.0, "placed on open ground beside it")
	assert_eq(_cw().police.wanted.stars, 0, "still not wanted")
	assert_contains(g.layer.hud.toast_title.text, "Knocked out", "the toast")
	assert_false(_cw().combat.invulnerable, "can be hurt again")
	assert_true(g.rig.body.is_physics_processing(), "the body moves again")
	assert_true(g.rig.controls.visible, "the buttons are back")
	assert_true(g.layer.hud.visible, "the HUD is back")
	assert_false(g.rig.reads_devices, "the ground's own setting is put back (it drives the body itself)")
	assert_near(Engine.time_scale, 1.0, 0.0001, "normal time")
	return true


## A swimmer who drowns (G-2453) dies the way anyone does: `player_died(&"drowned")` runs the same
## knock-out with DROWNED as its title, the hospital, the bill and the wanted level cleared; with
## god mode on nothing happens and the caller is told so.
func test_drowning_takes_the_same_death_path_titled_drowned() -> bool:
	var f := _flow()
	g.put(3000.0, 120.0)
	await wait_physics_frames(2)
	_cw().police.set_stars(1)
	_cw().combat.invulnerable = true
	assert_false(_cw().player_died(&"drowned"), "god mode: no death")
	assert_eq(f.state, &"", "no flow")
	_cw().combat.invulnerable = false
	var bills: Array[int] = []
	_cw().knocked_out.connect(func(b: int) -> void: bills.append(b))
	assert_true(_cw().player_died(&"drowned"), "the player is going down")
	assert_eq(f.state, &"ko_fall", "the same fall")
	assert_eq(f.ko_screen.title.text, "Drowned", "titled DROWNED")
	assert_eq(f.ko_screen.subtitle.text, Tr.raw("ko.title_drowned", "ta"), "and in Tamil")
	assert_false(_cw().player_died(&"drowned"), "once: a respawn is already running")
	assert_true(await wait_until(func() -> bool: return f.state == &"ko_panel", 60 * 20), "black, then the panel (%s)" % f.state)
	assert_eq(_cw().police.wanted.stars, 0, "not wanted")
	f.ko_screen.wake_button.pressed.emit()
	assert_true(await wait_until(func() -> bool: return f.state == &"", 60 * 20), "awake (%s)" % f.state)
	assert_true(bills.size() == 1 and bills[0] == 100, "the hospital bill (%s)" % [bills])
	assert_true(_player().distance_to(_hospital()) < 3.0, "at the hospital (%s)" % _player())
	assert_contains(g.layer.hud.toast_title.text, "Drowned", "the toast says why")
	# The next beating is KNOCKED OUT again.
	_cw()._handle(_cw().combat.hurt(500.0), _player())
	assert_eq(f.ko_screen.title.text, "Knocked out", "the title goes back")
	return true


func test_busted_freezes_the_frame_then_walks_out_at_the_station() -> bool:
	var f := _flow()
	_cw().combat.arsenal.give("pistol", 12)
	var session := g.layer.session
	if not session.content.jobs.is_empty():
		session.take_job(session.content.jobs[0].id, 10.0)
	g.put(500.0, 500.0)
	await wait_physics_frames(2)
	var fines: Array[int] = []
	_cw().busted.connect(func(fine: int, _st: int) -> void: fines.append(fine))
	var station := Vector2(820.0, 530.0)
	_cw().police.busted.emit(500, 1, station, 0.5)
	assert_true(fines.size() == 1 and fines[0] == 500, "busted at once (%s)" % [fines])
	assert_eq(f.state, &"busted_panel", "the panel")
	assert_true(tree.paused, "the frame is frozen")
	assert_true(f.busted_screen.visible, "BUSTED shows")
	assert_eq(g.layer.session.runner.balance(), 4500, "the fine")
	assert_eq(_cw().combat.arsenal.ammo_of("pistol"), 0, "weapons taken")
	assert_false(_cw().combat.arsenal.has("pistol") and _cw().combat.arsenal.ammo_of("pistol") > 0, "no loaded gun")
	assert_true(session.jobs.job() == null, "interrupted job cleared on bust")
	assert_eq(_cw().police.job_refusal(false), "", "jobs board is open after bust")
	await wait_frames(10)
	assert_true(_player().distance_to(Vector2(500, 500)) < 1.0, "still where they were while the panel shows")
	f.busted_screen.walk_button.pressed.emit()
	assert_false(tree.paused, "WALK OUT: running again")
	assert_true(await wait_until(func() -> bool: return f.state == &"", 60 * 20), "walked out (%s)" % f.state)
	assert_true(_player().distance_to(station) < 3.0, "outside the station (%s)" % _player())
	assert_contains(g.layer.hud.toast_title.text, "Busted", "the fine toast")
	assert_eq(_cw().police.wanted.stars, 0, "not wanted")
	assert_true(g.rig.controls.visible, "the buttons are back")
	return true


func test_the_opening_wake_up_plays_once_after_new_game_and_can_be_skipped() -> bool:
	var settings := IntroSettings.new(INTRO)
	settings.set_full(true)
	IntroSettings.use_shared(settings)
	var f := _flow()
	var cam := g.rig.camera
	var pitch := cam.pitch
	_cw().new_game()
	f._on_main_state(&"play")
	assert_eq(f.state, &"opening", "the wake-up plays on the first frame of play")
	assert_true(f.wake.playing(), "eyes opening")
	assert_near(cam.pitch, RespawnFlow.BED_PITCH, 0.001, "the camera starts at bed height")
	assert_true(g.layer.hud.toast_showing(), "the first message")
	await wait_frames(20)
	assert_true(cam.pitch > RespawnFlow.BED_PITCH, "the camera rises")
	# Any press skips it.
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	f.wake._input(key)
	assert_eq(f.state, &"", "skipped")
	assert_near(cam.pitch, pitch, 0.001, "the camera where it was")
	f._on_main_state(&"play")
	assert_eq(f.state, &"", "only once")
	# The short opening is a plain fade.
	settings.set_full(false)
	_cw().new_game()
	f._on_main_state(&"play")
	assert_eq(f.state, &"opening", "the short opening still wakes")
	assert_near(cam.pitch, pitch, 0.001, "no camera move")
	assert_true(await wait_until(func() -> bool: return f.state == &"", 60 * 5), "the plain fade ends by itself")
	IntroSettings.use_shared(null)
	return true


func test_the_time_scale_is_put_back_when_the_flow_is_cut_short() -> bool:
	var f := _flow()
	g.put(10.0, 10.0)
	await wait_physics_frames(2)
	_cw()._handle(_cw().combat.hurt(500.0), _player())
	assert_near(Engine.time_scale, RespawnFlow.SLOW_SCALE, 0.001, "slow motion")
	f._on_main_state(&"title")
	assert_near(Engine.time_scale, 1.0, 0.0001, "back to normal when the game leaves play")
	assert_eq(f.state, &"", "and nothing left on screen")
	assert_false(f.ko_screen.visible, "no panel")
	_cw().combat.revive()
	_cw()._handle(_cw().combat.hurt(500.0), _player())
	assert_near(Engine.time_scale, RespawnFlow.SLOW_SCALE, 0.001, "slow motion again")
	g.queue_free()
	await wait_frames(3)
	assert_near(Engine.time_scale, 1.0, 0.0001, "and when the scene goes")
	assert_false(tree.paused, "never left paused")
	return true


## A hollow house (walls only, as the city's are) round the spot the player would be put: never
## inside it (owner, 7 Dec: "I'm stuck inside the home", G-1351).
func test_never_woken_inside_walls() -> bool:
	var f := _flow()
	var at := _hospital()
	var house := StaticBody3D.new()
	house.collision_layer = PhysicsLayers.WORLD
	for wall: Array in [[Vector3(0, 1.5, -4), Vector3(8.2, 3, 0.2)], [Vector3(0, 1.5, 4), Vector3(8.2, 3, 0.2)], [Vector3(-4, 1.5, 0), Vector3(0.2, 3, 8.2)], [Vector3(4, 1.5, 0), Vector3(0.2, 3, 8.2)]]:
		var shape := BoxShape3D.new()
		shape.size = wall[1] as Vector3
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = wall[0] as Vector3
		house.add_child(cs)
	g.put(3000.0, 120.0)
	await wait_physics_frames(2)
	WorldOrigin.recentre(at.x, at.y)
	g.add_child(house)
	house.global_position = WorldOrigin.to_scene_xz(at.x, at.y, 0.0)
	await wait_physics_frames(3)
	var spot := f._find_spot(at)
	var local := Vector2(spot.x, spot.z) - at
	assert_true(absf(local.x) > 4.0 or absf(local.y) > 4.0, "outside the walls, not in the room (%s)" % local)
	house.queue_free()
	return true
