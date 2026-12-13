extends TestCase
## The helicopter's FIRE (G-1920; the owner: "Helicopter fire button not work"): before this the
## flight controls had no FIRE at all (the walking FIRE hides in the air), so nothing could shoot.
## Through the real controls and keys: the held button fires the nose gun, ammo drains, the cooldown
## spaces the rounds, a tracer is drawn from the nose to where the round ends, it does nothing on
## foot, the key `player_fire` (R) works, a peace zone refuses it, an empty belt says so, and boarding
## rearms. Game time only; no models.

const PAD := Vector3(20.0, 0.0, 12.0)

var shots: Array[Vector3] = []
var toasts: Array[String] = []


func _setup() -> Array:
	var yard := VehicleYard.new()
	root.add_child(yard)
	await wait_physics_frames(2)
	var f := FlightWiring.make(null, yard.rig, yard.driving)
	f.load_models = false
	yard.add_child(f)
	var err: String = await f.prepare(yard.controls.get_parent())
	check(err == "", "prepared (%s)" % err)
	f.fx = GunFx.new()
	f.fx.auto_advance = false
	yard.add_child(f.fx)
	shots.clear()
	toasts.clear()
	f.on_shot = func(_from: Vector3, to: Vector3, _met: Object) -> void: shots.append(to)
	f.toast = func(t: String, _d: String, _s: float) -> void: toasts.append(t)
	f.set_pad(PAD, 0.0)
	f.active = true
	await wait_physics_frames(5)
	return [yard, f]


func _board(yard: VehicleYard, f: FlightWiring) -> void:
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	check(f.board(), "boards")
	await wait_physics_frames(3)


func test_the_fire_button_fires_the_gun_and_drains_ammo() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	await _board(yard, f)
	check(f.controls.fire_button.is_visible_in_tree(), "FIRE shows while flying")
	var before := f.gun.ammo
	# A finger on the plate, the way a thumb does it (not the handler).
	var down := InputEventScreenTouch.new()
	down.index = 3
	down.pressed = true
	f.controls.fire_button._gui_input(down)
	check(f.controls.fire_held(), "the button is held")
	await wait_game_seconds(0.35)
	var up := InputEventScreenTouch.new()
	up.index = 3
	up.pressed = false
	f.controls.fire_button._gui_input(up)
	check(not f.controls.fire_held(), "let go")
	var fired := before - f.gun.ammo
	check(fired >= 3 and fired <= 5, "about four rounds in 0.35 s at ten a second (%d)" % fired)
	check(f.shots_fired == fired and shots.size() == fired, "each round reported (%d, %d)" % [f.shots_fired, shots.size()])
	check(f.controls.ammo_label.text == str(f.gun.ammo), "the count on the button (%s)" % f.controls.ammo_label.text)
	var tr := f.fx.last_tracer
	check(tr.size() == 2, "a tracer was drawn")
	if tr.size() == 2:
		check(tr[0].distance_to(f.heli.global_position) < 4.0, "from the nose (%s)" % tr[0])
		check(tr[1].distance_to(tr[0]) > 3.0, "to where it ends")
		check(f.last_end.y < 1.0, "the aim reaches the ground ahead (%s)" % f.last_end)
	var left := f.gun.ammo
	await wait_game_seconds(0.5)
	check(f.gun.ammo == left, "nothing more fires after the thumb lifts")
	return true


func test_the_cooldown_spaces_the_rounds() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	await _board(yard, f)
	f.controls.fire_button.set_held(true)
	await wait_game_seconds(1.0)
	f.controls.fire_button.set_held(false)
	check(f.shots_fired >= 9 and f.shots_fired <= 11, "ten rounds in a second, not one a frame (%d)" % f.shots_fired)
	return true


func test_the_key_also_fires() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	await _board(yard, f)
	Input.action_press(&"player_fire")
	await wait_game_seconds(0.3)
	Input.action_release(&"player_fire")
	check(f.shots_fired >= 2, "the fire key fires (%d)" % f.shots_fired)
	return true


func test_nothing_fires_on_foot() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	check(not f.flying(), "on foot")
	f.controls.fire_button.set_held(true)
	Input.action_press(&"player_fire")
	await wait_game_seconds(0.4)
	Input.action_release(&"player_fire")
	f.controls.fire_button.set_held(false)
	check(f.shots_fired == 0 and shots.is_empty(), "no helicopter rounds on foot (%d)" % f.shots_fired)
	check(f.gun.ammo == HeliGun.MAX_AMMO, "the belt is untouched")
	return true


func test_a_peace_zone_refuses_and_keeps_the_belt() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	var asked := [0]
	f.may_fire = func(_p: Vector2) -> bool:
		asked[0] += 1
		return false
	await _board(yard, f)
	f.controls.fire_button.set_held(true)
	await wait_game_seconds(0.5)
	f.controls.fire_button.set_held(false)
	check(asked[0] >= 1, "the zone was asked")
	check(f.shots_fired == 0 and f.gun.ammo == HeliGun.MAX_AMMO, "no round, no ammo spent")
	check(asked[0] <= 3, "not asked every step (%d)" % asked[0])
	return true


func test_an_empty_belt_says_so_once_and_boarding_rearms() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	await _board(yard, f)
	f.gun.ammo = 2
	f.controls.fire_button.set_held(true)
	await wait_game_seconds(0.6)
	f.controls.fire_button.set_held(false)
	check(f.shots_fired == 2 and f.gun.ammo == 0, "two rounds, then empty (%d)" % f.shots_fired)
	check(toasts.count(Tr.t("flight.no_ammo")) == 1, "out of ammo said once (%s)" % [toasts])
	f.put_back()
	await wait_physics_frames(3)
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	check(f.board(), "boards again")
	check(f.gun.ammo == HeliGun.MAX_AMMO, "rearmed on boarding")
	return true
