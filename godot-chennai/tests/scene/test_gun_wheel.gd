extends TestCase
## The weapon wheel and quick switches in the fight (13 Dec 2026, GTA-style): the wheel shows hands
## free and only the guns picked up, a held weapon pill opens it and the finger picks a sector, the
## game slows while it is open, number keys and the mouse wheel switch, the HUD shows the gun and its
## rounds, and the wheel's sectors are touch targets inside a phone's screen.

const SAVE := "user://test-gun-wheel.json"
const WEAPONS := "user://test-gun-wheel-weapons.json"
const FINGER := 3

var g: CombatGround


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	g.rig.reads_devices = true
	g.put(500.0, 500.0)
	await wait_physics_frames(3)


func after_each() -> void:
	Engine.time_scale = 1.0
	for a: StringName in [&"weapon_slot_3", &"weapon_slot_0", &"weapon_reload"]:
		Input.action_release(a)


func _cw() -> CombatWiring:
	return g.combat


func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = FINGER
	e.position = at
	e.pressed = down
	g.rig.controls._input(e)


func _drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = FINGER
	e.position = at
	g.rig.controls._input(e)


func test_the_wheel_shows_hands_free_and_only_guns_picked_up() -> bool:
	var a := _cw().combat.arsenal
	eq_list(_cw().arms.wheel_entries(), [""], "nothing picked up: only hands free (the empty starting pistol does not show)")
	a.give("shotgun", 6)
	a.give("pistol", 12)
	a.give("hunting_rifle", 5)
	eq_list(_cw().arms.wheel_entries(), ["", "pistol", "shotgun", "hunting_rifle"], "hands free, then the guns picked up by slot")
	return true


func eq_list(got: Array[String], want: Array, label: String) -> void:
	assert_eq(str(got), str(want), label)


func test_holding_the_weapon_pill_opens_the_wheel_and_the_finger_picks() -> bool:
	var a := _cw().combat.arsenal
	a.give("pistol", 12)
	a.give("shotgun", 6)
	await wait_physics_frames(2)
	var ctl := g.rig.controls
	check(await wait_until(func() -> bool: return ctl.fight_button(&"weapon").is_visible_in_tree(), 60), "the weapon pill shows")
	var pill := ctl.weapon_button_centre()
	_touch(pill, true)
	# The pill held past the hold time (backdated: tests do not wait on the wall clock).
	ctl.hold_weapon(WeaponWheel.HOLD_TIME + 0.05, pill)
	assert_true(await wait_until(func() -> bool: return _cw().switcher.is_open(), 30), "held, the wheel opens")
	assert_true(_cw().hud.wheel.visible, "the wheel is on screen")
	assert_true(absf(Engine.time_scale - WeaponWheel.TIME_SCALE) < 0.01, "the game slows while it is open (%.2f)" % Engine.time_scale)
	var view := _cw().hud.wheel
	var at := view.entries.find("shotgun")
	assert_true(at > 0, "the shotgun is on the wheel")
	_drag(view.sector_point(at))
	await wait_physics_frames(2)
	assert_eq(view.lit, at, "the finger lights the shotgun's sector")
	_touch(view.sector_point(at), false)
	await wait_physics_frames(2)
	assert_false(_cw().switcher.is_open(), "letting go closes it")
	assert_eq(_cw().arms.drawn, "shotgun", "and takes out the shotgun")
	assert_true(absf(Engine.time_scale - 1.0) < 0.01, "full speed again")
	# A quick tap (let go before the hold time) steps to the next weapon instead.
	_touch(pill, true)
	_touch(pill, false)
	await wait_physics_frames(2)
	assert_false(_cw().switcher.is_open(), "a tap does not open the wheel")
	assert_eq(_cw().arms.drawn, "", "after the shotgun, a tap puts it away")
	return true


func test_number_keys_mouse_wheel_and_reload() -> bool:
	var a := _cw().combat.arsenal
	a.give("pistol", 30)
	a.give("shotgun", 6)
	a.give("coach_gun", 4)
	await wait_physics_frames(2)
	Input.action_press(&"weapon_slot_3")
	await wait_physics_frames(2)
	Input.action_release(&"weapon_slot_3")
	await wait_physics_frames(1)
	assert_eq(_cw().arms.drawn, "shotgun", "3: the first shotgun")
	Input.action_press(&"weapon_slot_3")
	await wait_physics_frames(2)
	Input.action_release(&"weapon_slot_3")
	await wait_physics_frames(1)
	assert_eq(_cw().arms.drawn, "coach_gun", "3 again: the double barrel")
	var sw := _cw().switcher
	sw.desktop = true
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	sw._input(wheel)
	assert_eq(_cw().arms.drawn, "shotgun", "the mouse wheel up: back to the shotgun")
	Input.action_press(&"weapon_slot_0")
	await wait_physics_frames(2)
	Input.action_release(&"weapon_slot_0")
	await wait_physics_frames(1)
	assert_eq(_cw().arms.drawn, "", "0: hands free")
	# The HUD badge: the gun and its rounds.
	_cw().arms.take_out("pistol")
	await wait_physics_frames(2)
	await wait_frames(2)
	var badge := _cw().hud.badge
	assert_true(badge.visible and badge.weapon == "pistol", "the badge shows the pistol")
	assert_eq(badge.text(), "12 | 18", "a magazine of 12 and 18 more")
	a.select("pistol")
	for i in 3:
		a.try_fire()
		a.tick(1.0)
	Input.action_press(&"weapon_reload")
	await wait_physics_frames(2)
	Input.action_release(&"weapon_reload")
	assert_eq(a.reloading(), "pistol", "L reloads")
	await wait_frames(2)
	assert_eq(badge.text(), Tr.t("hud.reload"), "the badge says RELOAD")
	assert_true(await wait_until(func() -> bool: return a.reloading() == "", 300), "the reload ends in game time")
	return true


func test_the_wheel_fits_a_phone_screen_with_finger_sized_sectors() -> bool:
	var a := _cw().combat.arsenal
	for id in Weapons.guns():
		a.give(id, 5)
	a.give("bat")
	var list := _cw().arms.wheel_entries()
	assert_eq(list.size(), Weapons.guns().size() + 2, "fists, the bat and every gun")
	var view := _cw().hud.wheel
	for size: Vector2 in [Vector2(915, 412), Vector2(640, 320), Vector2(1830, 824)]:
		view.set_anchors_preset(Control.PRESET_TOP_LEFT)
		view.position = Vector2.ZERO
		view.size = size
		view.open(list, 0)
		var screen := Rect2(Vector2.ZERO, size)
		var gap := INF
		for i in list.size():
			var p := view.sector_point(i)
			assert_true(screen.grow(-24.0).has_point(p), "%s: sector %d inside the screen (%s)" % [size, i, p])
			gap = minf(gap, p.distance_to(view.sector_point((i + 1) % list.size())))
		assert_true(gap >= UiTheme.MIN_TARGET, "%s: sectors at least %.0f px apart (%.1f)" % [size, UiTheme.MIN_TARGET, gap])
		view.close()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	return true
