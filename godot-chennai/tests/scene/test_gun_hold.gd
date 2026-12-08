extends TestCase
## Guns and clubs held and aimed on the real player model (G-1031, the owner's playtest: "the gun is
## not properly held in the hand"), measured on the skeleton in game time: each weapon sits on the
## right hand bone, lowered until aimed; aimed, the barrel points along the aim (up, down and round),
## the pistol takes both hands, the shotgun's stock is in the shoulder, a shot kicks the muzzle up
## and it settles; the bat rests on the shoulder.

const DT := 1.0 / 60.0
## Degrees the barrel may stray from the aim once raised.
const AIM_TOLERANCE := 9.0

var figure: HumanFigure


func before_each() -> void:
	figure = HumanFigure.new()
	root.add_child(figure)
	var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	check(error == "", "player model loads: %s" % error)
	_steps(20)


func _steps(n: int, aim: Vector3 = Vector3.ZERO) -> void:
	for i in n:
		if aim != Vector3.ZERO:
			figure.aim_gun(aim, 0.2)
		figure.advance(DT, 0.0, true)


func _palm(side: int) -> Vector3:
	return figure.to_global(figure.poser.palm(side))


func _dir(turn: float, pitch: float) -> Vector3:
	return Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD


func test_each_gun_sits_in_the_right_hand_lowered_until_aimed() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	for id: StringName in WeaponModels.GUNS:
		WeaponModels.attach(figure, id)
		_steps(30)
		# The pistol is drawn on the Mixamo draw clip and then held on its idle clip (G-1344): check
		# the hold once the draw is over (at most 2 s), not mid-draw with the hand at the hip.
		var by_clip := figure.has_action(&"pistol_idle") and id == &"pistol"
		if by_clip:
			for i in 120:
				if figure.upper == &"pistol_idle":
					break
				_steps(1)
			check(figure.upper == &"pistol_idle", "%s: drawn, then held on the idle clip (%s)" % [id, figure.upper])
			_steps(20)
		var grip := WeaponModels.grip_global(figure)
		var d := grip.origin.distance_to(_palm(1))
		check(d < 0.04, "%s: the grip in the right palm (%.3f m)" % [id, d])
		var barrel := WeaponModels.barrel(figure)
		# The procedural low hold points the barrel steeply down; the motion-captured pistol idle is a
		# two-handed low ready, the barrel down and forward across the body (about 16 degrees below level
		# and 30 to the left, measured 7 Dec 2026). Both point down in front, never up or back.
		var down := -0.2 if by_clip else -0.3
		check(barrel.y < down and barrel.z < 0.0, "%s: lowered, pointing down in front (%s)" % [id, barrel])
		var m := WeaponModels.muzzle(figure)
		check(m.z < -0.1 and m.y > 0.55 and m.y < 1.3, "%s: the muzzle low in front (%s)" % [id, m])
		check(figure.aim_pose() != null and figure.aim_pose().raise == 0.0, "%s: not raised" % id)
		# The muzzle is the barrel's end: beyond the grip along the barrel.
		var along := (m - grip.origin).dot(barrel)
		check(along > 0.12, "%s: the muzzle %.2f m along the barrel" % [id, along])
	return true


func test_aimed_the_barrel_follows_the_aim_up_down_and_round() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	for id: StringName in WeaponModels.GUNS:
		WeaponModels.attach(figure, id)
		for want: Vector2 in [Vector2(0.0, 0.0), Vector2(0.0, 0.35), Vector2(0.0, -0.3), Vector2(0.5, 0.0), Vector2(-0.5, 0.1)]:
			var aim := _dir(want.x, want.y)
			_steps(24, aim)
			var barrel := WeaponModels.barrel(figure)
			var off := rad_to_deg(barrel.angle_to(aim))
			check(off < AIM_TOLERANCE, "%s aimed at turn %.2f pitch %.2f: the barrel %.1f degrees off" % [id, want.x, want.y, off])
		_steps(24, Vector3.FORWARD)
		var m := WeaponModels.muzzle(figure)
		check(m.z < -0.4 and m.y > 1.15 and m.y < 1.7, "%s aimed ahead: the muzzle in front at chest to eye height (%s)" % [id, m])
		check(figure.aim_pose().last_miss < 0.05, "%s: the hands reach the gun (%.3f m)" % [id, figure.aim_pose().last_miss])
		# Let go: back to the lowered hold.
		_steps(40)
		check(figure.aim_pose().raise == 0.0 and WeaponModels.barrel(figure).y < -0.3, "%s: lowered again" % id)
	return true


func test_the_pistol_takes_both_hands_the_shotgun_the_shoulder_and_the_smg_both() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	WeaponModels.attach(figure, &"pistol")
	_steps(30)
	check(_palm(0).distance_to(_palm(1)) > 0.25, "the pistol lowered in one hand (left palm %.2f m away)" % _palm(0).distance_to(_palm(1)))
	_steps(24, Vector3.FORWARD)
	var cup := _palm(0).distance_to(_palm(1))
	check(cup < 0.1, "aimed, the left hand cups the right (%.3f m)" % cup)
	WeaponModels.attach(figure, &"shotgun")
	_steps(24, Vector3.FORWARD)
	var grip := WeaponModels.grip_global(figure)
	var butt := grip * Vector3(0.0, -0.005, -0.31)
	var shoulder := figure.to_global(figure.poser.at(PoseRig.ARM[1]))
	check(butt.distance_to(shoulder) < 0.16, "the shotgun's stock in the shoulder (%.3f m)" % butt.distance_to(shoulder))
	var fore := grip * Vector3(0.0, 0.022, 0.34)
	check(_palm(0).distance_to(fore) < 0.09, "the left hand on the fore-end (%.3f m)" % _palm(0).distance_to(fore))
	WeaponModels.attach(figure, &"smg")
	_steps(30)
	var front := WeaponModels.grip_global(figure) * Vector3(0.0, 0.0, 0.17)
	check(_palm(0).distance_to(front) < 0.1, "the SMG in both hands even lowered (%.3f m)" % _palm(0).distance_to(front))
	return true


func test_a_shot_kicks_the_muzzle_up_and_it_settles() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	WeaponModels.attach(figure, &"pistol")
	_steps(30, Vector3.FORWARD)
	var before := WeaponModels.barrel(figure).y
	figure.gun_kick()
	_steps(3, Vector3.FORWARD)
	var kicked := WeaponModels.barrel(figure).y
	check(kicked > before + 0.04, "the muzzle climbs (barrel y %.3f -> %.3f)" % [before, kicked])
	_steps(20, Vector3.FORWARD)
	var after := WeaponModels.barrel(figure).y
	check(absf(after - before) < 0.02, "and settles (%.3f)" % after)
	return true


func test_the_bat_rests_on_the_shoulder_and_the_swing_takes_over() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	WeaponModels.attach(figure, &"bat")
	_steps(30)
	var grip := WeaponModels.grip_global(figure)
	var shoulder := figure.to_global(figure.poser.at(PoseRig.ARM[1]))
	var tip := grip * Vector3(0.0, 0.0, 0.8)
	check(tip.y > shoulder.y + 0.15 and tip.z > shoulder.z, "the blade up and back over the shoulder (tip %s, shoulder %s)" % [tip, shoulder])
	check(grip.origin.y < shoulder.y and grip.origin.distance_to(shoulder) < 0.45, "the hand at the chest's side (%s)" % grip.origin)
	# A swing: the hold lets go while the blow is drawn.
	figure.play_strike(&"bat", 1)
	_steps(12)
	check(figure.aim_pose().amount < 0.5, "the swing has the arms (hold %.2f)" % figure.aim_pose().amount)
	_steps(60)
	check(figure.aim_pose().amount == 1.0, "back on the shoulder after the swing")
	return true


## The Mixamo `pistol_shoot` and `reload` clips (baked, unused until G-1381): a shot plays the
## first over the legs while the solved aim keeps the barrel on the target; a reload takes the hands
## off the aim for its length and hands them back.
func test_a_shot_and_a_reload_play_their_clips() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	check(figure.has_action(&"pistol_shoot") and figure.has_action(&"reload"), "the clips are on the figure")
	WeaponModels.attach(figure, &"pistol")
	_steps(150)
	_steps(30, Vector3.FORWARD)
	figure.gun_kick()
	_steps(3, Vector3.FORWARD)
	assert_eq(figure.action, &"pistol_shoot", "the shot's clip")
	assert_eq(HumanFigure.layer_of(&"pistol_shoot"), "blow", "over the gait's legs")
	_steps(30, Vector3.FORWARD)
	var off := rad_to_deg(WeaponModels.barrel(figure).angle_to(figure.global_basis * Vector3.FORWARD))
	assert_true(off < AIM_TOLERANCE, "the barrel stays on the aim (%.1f degrees)" % off)
	_steps(40, Vector3.FORWARD)
	assert_eq(figure.action, &"", "and the clip ends")
	figure.play_reload()
	_steps(30)
	assert_eq(figure.action, &"reload", "reloading")
	assert_true(figure.aim_pose().amount < 0.2, "the clip has the hands (hold %.2f)" % figure.aim_pose().amount)
	var d := WeaponModels.grip_global(figure).origin.distance_to(_palm(1))
	assert_true(d < 0.04, "the gun stays in the right palm (%.3f m)" % d)
	_steps(60 * 4)
	assert_eq(figure.action, &"", "done")
	_steps(30, Vector3.FORWARD)
	assert_true(figure.aim_pose().amount > 0.99, "the hold is back")
	return true
