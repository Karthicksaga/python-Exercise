extends TestCase
## The player's drawn body stays out of walls it slides along (G-1451, owner 7 Dec 2026: "In some
## places I am going inside, my legs and arms are going inside the home"). On the test ground the
## stick pushes the player into the long east wall (its face at x = 6) at 60 and 30 degrees, walking
## and running, and the drawn figure's skinned vertices (`SkinPoints`) are measured every physics
## step; sliding along the wall the figure faces the way it goes; pushed straight in (90 degrees) the
## body still meets the wall; a 0.9 m doorway and a 15 cm kerb still let the player through. Before
## the fix the skin went 0.20-0.28 m into the wall walking and 0.12-0.30 m running at these angles
## (`collision_audit.gd --mode=body --before`, 8 Dec 2026). Straight in, the stopping pose still
## reaches 0.11-0.17 m in, as before: not tested here (the gait's stop). All in game time.

const WALL_X := 6.0
## The deepest any skin vertex may go into the wall (the shoulders' and hands' skin is measured on a
## thinned set of vertices, so a little is left for the ones in between).
const MAX_IN := 0.03

var ground: PlayerTestGround
var rig: PlayerRig
var body: PlayerController
var skin: SkinPoints


func before_each() -> void:
	ground = PlayerTestGround.new()
	root.add_child(ground)
	rig = ground.rig
	body = rig.body
	var error := await rig.load_figure()
	check(error == "", "figure loads: %s" % error)
	rig.reads_devices = false
	rig.place(Vector3(0, 0.1, 18), 0.0)
	await wait_physics_frames(20)
	skin = SkinPoints.of(body.figure.skeleton, 3)
	check(skin.vertex_count() > 500, "the figure's skin is measured (%d vertices)" % skin.vertex_count())


## Pushes into the east wall at `deg` degrees to it for `seconds`; returns [deepest skin vertex past
## the wall's face (m), the body axis' least distance to it (m), facing . north at the end].
func _push(deg: float, run: bool, seconds: float) -> Array:
	var a := deg_to_rad(deg)
	var d := Vector3(sin(a), 0.0, -cos(a))
	var cam_yaw := atan2(-d.x, -d.z)
	rig.place(Vector3(4.6, 0.05, 7.0 if deg < 80.0 else 0.0), cam_yaw)
	await wait_physics_frames(20)
	var deepest := -INF
	var closest := INF
	for f in roundi(seconds * 60.0):
		body.input = PlayerInput.make(Vector2(0, 1.0 if run else 0.8), cam_yaw, false, run)
		await tree.physics_frame
		closest = minf(closest, WALL_X - body.global_position.x)
		for p in skin.points():
			var h := p.y - body.global_position.y
			if h < 0.03 or h > 2.0 or absf(p.z) > 10.0:
				continue
			deepest = maxf(deepest, p.x - WALL_X)
	var north := body.facing().dot(Vector3(0, 0, -1))
	body.input = PlayerInput.new()
	return [deepest, closest, north]


func test_walking_into_a_wall_keeps_arms_and_legs_out() -> bool:
	for deg: float in [60.0, 30.0]:
		var r := await _push(deg, false, 2.5)
		print("    walk at %2.0f deg: skin %.3f m past the wall, axis %.2f m from it" % [deg, float(r[0]), float(r[1])])
		assert_true(float(r[0]) <= MAX_IN, "walking at %.0f degrees the skin stays out of the wall (%.3f m in)" % [deg, float(r[0])])
		assert_true(float(r[1]) >= PlayerController.RADIUS - 0.01, "and the body is stopped by it (axis %.2f m away)" % float(r[1]))
	return true


func test_running_into_a_wall_keeps_arms_and_legs_out() -> bool:
	for deg: float in [60.0, 30.0]:
		var r := await _push(deg, true, 1.6)
		print("    run at %2.0f deg: skin %.3f m past the wall, axis %.2f m from it" % [deg, float(r[0]), float(r[1])])
		assert_true(float(r[0]) <= MAX_IN, "running at %.0f degrees the skin stays out of the wall (%.3f m in)" % [deg, float(r[0])])
	return true


func test_pushed_straight_in_the_body_still_meets_the_wall() -> bool:
	var r := await _push(90.0, false, 2.5)
	print("    walk at 90 deg: skin %.3f m past the wall, axis %.2f m from it" % [float(r[0]), float(r[1])])
	assert_true(float(r[1]) < PlayerController.RADIUS + 0.03, "a point by a wall can be reached (axis %.2f m away)" % float(r[1]))
	return true


func test_sliding_along_a_wall_faces_the_way_it_goes() -> bool:
	var start_z := 7.0
	var r := await _push(30.0, false, 2.0)
	assert_true(body.global_position.z < start_z - 1.2, "it slides north along the wall (z %.2f)" % body.global_position.z)
	assert_true(float(r[2]) > 0.9, "facing along the wall, not into it (facing . north %.2f)" % float(r[2]))
	return true


func test_a_doorway_and_a_kerb_still_let_the_player_through() -> bool:
	# A 0.9 m doorway in a wall across the open ground south of the blocks.
	ground.add_box("DoorLeft", Vector3(-1.45, 1.5, 30.0), Vector3(2.0, 3.0, 0.3), Color.GRAY)
	ground.add_box("DoorRight", Vector3(1.45, 1.5, 30.0), Vector3(2.0, 3.0, 0.3), Color.GRAY)
	await wait_physics_frames(2)
	rig.place(Vector3(0.0, 0.05, 33.0), 0.0)
	await wait_physics_frames(10)
	for f in 240:
		body.input = PlayerInput.make(Vector2(0, 0.8), 0.0, false, false)
		await tree.physics_frame
	assert_true(body.global_position.z < 28.0, "through the 0.9 m doorway (z %.2f)" % body.global_position.z)
	# The 15 cm kerb (x -8..0, z 3..5) is still stepped onto from the south.
	rig.place(Vector3(-4.0, 0.05, 8.0), 0.0)
	await wait_physics_frames(10)
	for f in 180:
		body.input = PlayerInput.make(Vector2(0, 0.8), 0.0, false, false)
		await tree.physics_frame
	body.input = PlayerInput.new()
	assert_true(body.global_position.z < 4.6, "up onto the kerb and along it (z %.2f)" % body.global_position.z)
	return true
