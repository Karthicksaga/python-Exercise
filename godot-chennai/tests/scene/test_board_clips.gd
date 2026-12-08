extends YardTest
## Getting in and out of a car on the recorded clips (G-1371; the owner, 7 Dec 2026: the door's
## opening and closing looked bad, people should visibly get in and out). On the real player figure
## in the yard, in game time: the clip plays, the door opens wide while the hand is on it and is shut
## when the driver drives, the feet stay on the ground until the clip sits, the first time is the
## full clip and the next the quick one (suggestion 2026-12-07, option A), and getting out plays its
## clip and leaves the player on foot beside the car.

## Feet this far off the ground at most while the clip stands (metres; the clip's own toe-off).
const FEET_ON_GROUND := 0.05


func before_each() -> void:
	await super.before_each()
	await yard.load_player()
	var f := yard.rig.body.figure
	await wait_until(func() -> bool: return f.has_action(&"car_enter_r") or not MoveClips.available(), 60 * 20)


func _enter(car: Vehicle) -> Dictionary:
	var e := car.type.entry
	yard.rider.place(car.ground_point(Boarding.with_room(e, car.type.spec.half_extents.x).point + Vector2(float(e.side) * 0.3, -0.6)), 0.0)
	await wait_physics_frames(2)
	check(yard.driving.enter(car), "getting in starts")
	var f := yard.rig.body.figure
	var out := {"clip": false, "door": 0.0, "feet": 0.0, "time": 0.0, "duration": 0.0, "door_at_drive": 1.0}
	var b := yard.driving.boarding
	if b != null:
		out["duration"] = b.duration() - b.duration_of(&"approach")
	for i in 60 * 10:
		var bb := yard.driving.boarding
		if bb != null and bb.on_clip():
			out["clip"] = bool(out["clip"]) or f.action == BoardClips.clip_name(true, e.side)
			out["time"] = float(out["time"]) + 1.0 / 60.0
			if bb.seated() <= 0.0:
				out["feet"] = maxf(float(out["feet"]), absf(f.feet_height()))
		out["door"] = maxf(float(out["door"]), car.door())
		if yard.driving.mode() == &"driving" and yard.driving.boarding == null:
			out["door_at_drive"] = car.door()
			break
		await wait_physics_frames(1)
	return out


func test_getting_in_plays_the_clip_with_the_door_in_time() -> bool:
	if not check(MoveClips.available() and yard.rig.body.figure.has_action(&"car_enter_r"), "the car clips are on the player"):
		return true
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	var first := await _enter(car)
	assert_eq(yard.driving.mode(), &"driving", "seated and driving at the end")
	assert_true(bool(first["clip"]), "the getting-in clip played")
	assert_true(float(first["door"]) > 0.8, "the door opened wide (%.2f)" % float(first["door"]))
	assert_near(float(first["door_at_drive"]), 0.0, 0.001, "the door is shut when driving starts")
	print("    first entry: %.2f s after the walk, feet up to %.3f m off the ground while standing" % [float(first["duration"]), float(first["feet"])])
	assert_true(float(first["feet"]) < FEET_ON_GROUND, "the feet stay on the ground until the clip sits (%.3f m)" % float(first["feet"]))
	# Getting out plays its clip, then the player is on foot beside the car.
	assert_true(yard.driving.exit(), "getting out starts")
	var f := yard.rig.body.figure
	var saw_exit := false
	for i in 60 * 6:
		saw_exit = saw_exit or f.action == BoardClips.clip_name(false, car.type.entry.side)
		if yard.driving.mode() == &"foot" and yard.driving.boarding == null:
			break
		await wait_physics_frames(1)
	assert_true(saw_exit, "the getting-out clip played")
	assert_eq(yard.driving.mode(), &"foot", "on foot")
	assert_eq(f.body_turn, 0.0, "the body faces its own way again")
	var away := Vector2(yard.rider.position().x - car.global_position.x, yard.rider.position().z - car.global_position.z).length()
	assert_true(away > car.type.spec.half_extents.x, "beside the car, not in it (%.2f m from its centre)" % away)
	await wait_physics_frames(30)
	# The second time is the quick clip (option A).
	var second := await _enter(car)
	print("    second entry: %.2f s after the walk" % float(second["duration"]))
	assert_true(bool(second["clip"]), "the clip plays again")
	assert_true(float(second["duration"]) < float(first["duration"]) * 0.65, "the second entry is the quick one (%.2f s, first %.2f s)" % [float(second["duration"]), float(first["duration"])])
	assert_eq(yard.driving.mode(), &"driving", "seated again")
	return true
