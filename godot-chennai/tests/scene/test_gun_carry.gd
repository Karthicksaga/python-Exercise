extends TestCase
## Every gun held, drawn, put away and reloaded on the real player model (13 Dec 2026, GTA-style
## guns), measured on the skeleton in game time: the grip in the right palm (no floating gun), both
## hands on a two-handed gun (the left palm on its fore-end while aiming), one-handed guns on the
## right hip and long guns on the back when put away, the draw out of the holster, the put-away back
## into it, and the reload's hands.

const DT := 1.0 / 60.0
## The owner's limits: the left palm within 5 cm of the fore-end, no gun more than 2 cm off the palm.
const FORE_LIMIT := 0.05
const PALM_LIMIT := 0.02

var figure: HumanFigure


func before_each() -> void:
	figure = HumanFigure.new()
	root.add_child(figure)
	var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	check(error == "", "player model loads: %s" % error)
	_steps(20)


func after_each() -> void:
	if is_instance_valid(figure):
		figure.queue_free()


func _steps(n: int, aim: Vector3 = Vector3.ZERO) -> void:
	for i in n:
		if aim != Vector3.ZERO:
			figure.aim_gun(aim, 0.2)
		figure.advance(DT, 0.0, true)


func _palm(side: int) -> Vector3:
	return figure.to_global(figure.poser.palm(side))


## The grip's distance from the right palm's surface point the hold aims for.
func _grip_off() -> float:
	return WeaponModels.grip_global(figure).origin.distance_to(_palm(1))


func test_every_gun_sits_in_the_palm_lowered_and_aimed() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	for id: StringName in WeaponModels.GUNS:
		WeaponModels.attach(figure, id)
		_steps(40)
		check(_grip_off() < PALM_LIMIT, "%s lowered: the grip %.3f m from the palm" % [id, _grip_off()])
		_steps(30, Vector3.FORWARD)
		check(_grip_off() < PALM_LIMIT, "%s aimed: the grip %.3f m from the palm" % [id, _grip_off()])
		_steps(40)
	return true


func test_two_handed_guns_have_the_left_palm_on_the_fore_end_while_aiming() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	var checked := 0
	for id: StringName in WeaponModels.GUNS:
		if AimPose.hold_of(id) == &"sidearm":
			continue
		WeaponModels.attach(figure, id)
		for want: Vector2 in [Vector2(0.0, 0.0), Vector2(0.0, 0.3), Vector2(0.4, -0.2)]:
			var aim := Basis(Vector3.UP, want.x) * Basis(Vector3.RIGHT, want.y) * Vector3.FORWARD
			_steps(30, aim)
			var fore := WeaponModels.foregrip(figure)
			check(fore != Vector3.INF, "%s has a fore-end" % id)
			var d := _palm(0).distance_to(fore)
			check(d < FORE_LIMIT, "%s aimed at turn %.1f pitch %.1f: the left palm %.3f m from the fore-end" % [id, want.x, want.y, d])
		_steps(40)
		var low := _palm(0).distance_to(WeaponModels.foregrip(figure))
		check(low < FORE_LIMIT * 2.0, "%s lowered: both hands still on it (%.3f m)" % [id, low])
		checked += 1
	check(checked >= 5, "five or more two-handed guns checked (%d)" % checked)
	return true


func test_put_away_guns_go_on_the_hip_and_the_back() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	WeaponModels.set_holstered(figure, &"hip", &"revolver")
	WeaponModels.set_holstered(figure, &"back", &"service_rifle")
	_steps(2)
	check(WeaponModels.holstered(figure, &"hip") == &"revolver" and WeaponModels.holster_shown(figure, &"hip"), "the revolver on the hip")
	check(WeaponModels.holstered(figure, &"back") == &"service_rifle" and WeaponModels.holster_shown(figure, &"back"), "the rifle on the back")
	var hip := figure.to_local(WeaponModels.holster_global(figure, &"hip").origin)
	var hips := figure.poser.at(PoseRig.HIPS)
	check(hip.x > hips.x + 0.08 and absf(hip.y - hips.y) < 0.2, "the hip gun at the right hip (%s, hips %s)" % [hip, hips])
	var back := WeaponModels.holster_global(figure, &"back")
	var back_mid := figure.to_local(back * (WeaponModels.MUZZLE[&"service_rifle"] * 0.4))
	var spine := figure.poser.at(PoseRig.SPINE2)
	check(back_mid.z > spine.z + 0.08, "the rifle behind the back (%s, spine %s)" % [back_mid, spine])
	var muzzle := figure.to_local(back * WeaponModels.MUZZLE[&"service_rifle"])
	check(muzzle.y > spine.y, "its muzzle up over the shoulder (%s)" % muzzle)
	# In the hand, the holster copy hides; put away, it comes back after the stow.
	WeaponModels.attach(figure, &"service_rifle")
	_steps(2)
	check(not WeaponModels.holster_shown(figure, &"back"), "drawn: not on the back as well")
	check(WeaponModels.holster_shown(figure, &"hip"), "the revolver stays on the hip")
	_steps(30)
	WeaponModels.stow(figure)
	check(WeaponModels.held(figure) == &"service_rifle", "the hand takes it back first")
	await wait_game_seconds(WeaponModels.STOW_TIME + 0.15)
	check(WeaponModels.held(figure) == &"", "then it leaves the hand")
	check(WeaponModels.holster_shown(figure, &"back"), "and is on the back again")
	return true


func test_a_long_gun_comes_out_of_the_holster_over_the_draw_time() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	WeaponModels.attach(figure, &"carbine")
	_steps(2)
	var pose := figure.aim_pose()
	check(pose != null and pose.draw < 0.5, "drawing at first (%.2f)" % (pose.draw if pose != null else -1.0))
	var early := WeaponModels.barrel(figure)
	_steps(int(ceil(AimPose.DRAW_TIME / DT)) + 4)
	check(figure.aim_pose().draw >= 1.0, "drawn after %.2f s" % AimPose.DRAW_TIME)
	var ready := WeaponModels.barrel(figure)
	check(early.angle_to(ready) > 0.5, "the barrel turned from the holster to the ready (%.2f rad)" % early.angle_to(ready))
	check(ready.y < -0.2, "and points down in front (%s)" % ready)
	return true


func test_a_long_gun_reload_takes_the_left_hand_to_the_magazine_and_back() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	WeaponModels.attach(figure, &"service_rifle")
	_steps(40)
	var before := _palm(0).distance_to(WeaponModels.foregrip(figure))
	figure.play_reload(1.0)
	_steps(30)
	var mid := _palm(0).distance_to(WeaponModels.foregrip(figure))
	check(mid > before + 0.06, "mid-reload the left hand is off the fore-end (%.3f -> %.3f m)" % [before, mid])
	_steps(50)
	var after := _palm(0).distance_to(WeaponModels.foregrip(figure))
	check(after < FORE_LIMIT * 2.0, "and back on it after (%.3f m)" % after)
	return true
