class_name VehicleChecks
extends RefCounted
## One vehicle checked step by step (owner, December 2026: test the foundation for every vehicle): get in,
## seated, steering and driving, cameras, get out, theft, looks. Used by `tests/tools/vehicle_matrix.gd`
## (the table and the pictures) and `tests/scene/test_vehicle_matrix.gd` (the regression test), so both
## measure the same thing. Everything is measured on the drawn model and the drawn figures in a
## `VehicleYard`; waits are game time.
##
## `run(id)` fills `rows`: check name -> {"r": "PASS" | "FAIL" | "NA", "v": what was measured}.

## The checks in table order.
const CHECKS: PackedStringArray = [
	"a1_door", "a2_hand_on_door", "a3_body_clear",
	"b1_hips", "b2_head", "b3_feet", "b4_hands",
	"c1_wheel_turns", "c2_hands_follow", "c3_front_wheels", "c4_wheel_at_speed", "c5_turns", "c6_brakes", "c7_reverse", "c8_settles", "c9_weight",
	"d1_chase", "d2_bonnet", "d3_driver", "d4_helmet", "d5_top", "d6_stable", "d7_wheel_in_view",
	"e1_door", "e2_lands_clear",
	"f1_door", "f2_grab", "f3_dragged", "f4_thrown", "f5_player_in", "f6_same_car", "f7_other_side",
	"f8_driver_clear", "f9_player_clear", "f10_order", "f11_other_clear", "f12_wall",
	"f13_hands", "f14_facing", "f15_lies_clear", "f16_seated_in",
	"g1_same_look", "g2_wheels", "g3_lights", "g4_interior",
]
## Left out, with the reason.
const LEFT_OUT: Dictionary[StringName, String] = {&"gang": "the hatchback's model and handling in another paint"}

## Limits (degrees, metres, shares). Never loosened to get a pass: fix the vehicle.
const DOOR_OPEN := 35.0
const DOOR_SHUT := 3.0
const HAND_DOOR := 0.16
const HAND_WHEEL := 0.04
const HAND_TURNED := 0.06
const ANKLE := 0.04
const HIP_OVER := Vector2(0.0, 0.32)
const WHEEL_STILL := 40.0
const BAR_STILL := 15.0
const WHEEL_SPEED := 12.0
const ROAD_WHEEL := 15.0
const SPEED_TEST := 9.0
const TURN_MIN := 0.2
const JITTER := 0.02
## The heavy ones pull away and brake more slowly than a car.
const HEAVY: Array[StringName] = [&"goods_carrier", &"bus", &"bus_lowfloor", &"bus_mofussil"]
const ROAD_EYE := 0.2
const ROAD_DRIVER := 0.1
const ROAD_FAR := 0.25
const OWN_BONNET := Vector2(0.02, 0.5)
const DRIVER_BLOCK := 0.7
const CHASE_BLOCK := 0.5
const EYE_STEP := 0.06
const CHASE_STEP := 0.5
const HEAD_BACK := 0.03
const LANDS := 0.15
const GRAB := 0.14
const DRAG := 0.8
const DOWN := 0.45
## The pull's pose (owner's review of 12 Dec): both palms on the driver while the grip is on, elbows
## under the shoulders, the chest square to the door; the driver lies beside the door, his hips
## LIE_OUT and every main joint LIMB_OUT out of the body's outline and not behind the door by more
## than LIE_BACK; the player sits with his feet in the footwell and hands on the wheel as the door shuts.
const HOLD := 0.15
const GRIPPED := 0.9
const FACE := 20.0
const LIE_OUT := 0.9
const LIMB_OUT := 0.3
const LIE_BACK := 1.2
const FOOTWELL := 0.15
const HAND_IN := 0.1
const LOOK_RGB := 0.1
const LOOK_SHAPE := 0.9
const OPEN_AREA := 0.5
const SEE_THROUGH := 0.04

var tree: SceneTree
var yard: VehicleYard
var stage: TheftStage
var rows: Dictionary[String, Dictionary] = {}
## Rendered runs: awaited with (moment, vehicle) at each step worth a picture; unset headless.
var on_moment: Callable = Callable()
var _v: Vehicle
var _t: VehicleType
## Open ground south of the yard's road (its houses stand along it).
var _home := Vector3(0, 0, 250)


func put(check: String, ok: bool, text: String) -> void:
	rows[check] = {"r": "PASS" if ok else "FAIL", "v": text}


func na(check: String, why: String) -> void:
	rows[check] = {"r": "NA", "v": why}


func fails() -> PackedStringArray:
	var out := PackedStringArray()
	for c in CHECKS:
		if not rows.has(c) or String(rows[c]["r"]) == "FAIL":
			out.append(c)
	return out


## Whether a model has no door to open by design (an auto, a two-wheeler, the open racing car).
static func doorless(t: VehicleType) -> bool:
	return t.entry.door == "none"


# ---- Waiting --------------------------------------------------------------------------------------

func _steps(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _until(cond: Callable, most: int) -> bool:
	for i in most:
		if cond.call() == true:
			return true
		await tree.physics_frame
	return cond.call() == true


func _moment(what: String) -> void:
	if on_moment.is_valid() and is_instance_valid(_v):
		await on_moment.call(what, _v)


# ---- The drawn body -------------------------------------------------------------------------------

## The triangles drawn of `m` in its own frame: `lod` 0 near (with everything fitted: lamps, signs,
## the driver's-view wheel), 1 the far model alone. `doors`: 1 everything, 0 without the door leaves,
## -1 the leaves only. `colours` not null: filled with each triangle's colour.
static func faces(m: VehicleModel, lod: int = 0, doors: int = 1, colours: Variant = null) -> PackedVector3Array:
	var out := PackedVector3Array()
	var images: Dictionary[Texture2D, Image] = {}
	var tints: Array[Color] = []
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible or String(mi.name) == "Stand":
			continue
		var at_lod := 0
		var up := mi.get_parent()
		while up != null and up != m:
			var s := String(up.name)
			if s.begins_with("Lod"):
				at_lod = int(s.trim_prefix("Lod"))
			up = up.get_parent()
		if at_lod != lod:
			continue
		var door := m.is_door_part(mi)
		if (doors == 0 and door) or (doors == -1 and not door):
			continue
		var xf := m.relative(mi)
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty():
				continue
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				idx = arr[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				for i in pts.size():
					idx.append(i)
			for i in idx:
				out.append(xf * pts[i])
			if colours == null:
				continue
			var mat := mi.get_active_material(s) as StandardMaterial3D
			var tint := mat.albedo_color if mat != null else Color.WHITE
			var img: Image = null
			if mat != null and mat.albedo_texture != null:
				if not images.has(mat.albedo_texture):
					var got := mat.albedo_texture.get_image()
					if got != null and got.is_compressed():
						got.decompress()
					images[mat.albedo_texture] = got
				img = images[mat.albedo_texture]
			var uv := PackedVector2Array()
			if arr[Mesh.ARRAY_TEX_UV] != null:
				uv = arr[Mesh.ARRAY_TEX_UV]
			for f in range(0, idx.size() - 2, 3):
				var c := tint
				if img != null and not uv.is_empty():
					var p := (uv[idx[f]] + uv[idx[f + 1]] + uv[idx[f + 2]]) / 3.0
					var px := img.get_pixel(clampi(int(fposmod(p.x, 1.0) * img.get_width()), 0, img.get_width() - 1), clampi(int(fposmod(p.y, 1.0) * img.get_height()), 0, img.get_height() - 1))
					c = Color(px.r * tint.r, px.g * tint.g, px.b * tint.b)
				tints.append(c)
	if colours is Array:
		(colours as Array).assign(tints)
	return out


static func solid(f: PackedVector3Array) -> TriangleMesh:
	var tm := TriangleMesh.new()
	if f.is_empty() or not tm.create_from_faces(f):
		return null
	return tm


static func crosses(tm: TriangleMesh, a: Vector3, b: Vector3) -> bool:
	return tm != null and a.distance_squared_to(b) > 1e-8 and not tm.intersect_segment(a, b).is_empty()


## Distance from `p` to the nearest of `f`'s triangles.
static func nearest(f: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	var i := 0
	while i + 2 < f.size():
		var a := f[i]
		var b := f[i + 1]
		var c := f[i + 2]
		i += 3
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-14:
			continue
		n = n.normalized()
		var off := (p - a).dot(n)
		if absf(off) >= best:
			continue
		var q := p - n * off
		if (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0:
			best = absf(off)
		else:
			best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)))
			best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)))
			best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a)))
	return best


func _fig() -> HumanFigure:
	return yard.rig.body.figure


## A figure's point in the vehicle model's frame.
func _joint(fig: Node3D, p: Vector3) -> Vector3:
	return _v.model.global_transform.affine_inverse() * (fig.global_transform * p)


func _body_joint(i: int) -> Vector3:
	return _joint(_fig(), _fig().poser.at(i))


func _palm(side: int) -> Vector3:
	return _joint(_fig(), _fig().poser.palm(side))


# ---- The run --------------------------------------------------------------------------------------

## `parts`: which of the steps a to g to do (a tool's quick look; the tests do all).
func run(id: StringName, parts: String = "abcdefg") -> void:
	rows.clear()
	yard.controls.visible = false
	yard.driving.reads_devices = false
	_v = yard.spawn(id, _home, 0.0, &"ride")
	_t = _v.type
	yard.rider.place(_home + Vector3(8, 0.05, 0), 0.0)
	await _steps(40)
	if parts.contains("g"):
		_looks()
		await _moment("far")
	if not parts.lstrip("fg").is_empty():
		await _get_in()
		if yard.driving.mode() == &"driving":
			if parts.contains("b"):
				_seated()
				await _moment("seated")
			if parts.contains("c"):
				await _steering()
				await _drive()
			if parts.contains("d"):
				await _cameras()
			await _get_out()
		else:
			for c in CHECKS:
				if not rows.has(c) and not c.begins_with("f"):
					put(c, false, "could not get in")
	if is_instance_valid(_v):
		yard.vehicles.erase(_v.id)
		_v.queue_free()
	await _steps(3)
	if parts.contains("f"):
		await _theft(id)


# ---- a. Get in ------------------------------------------------------------------------------------

func _get_in() -> void:
	var e := _t.entry
	yard.rider.place(_v.ground_point(Vector2(float(e.side) * (absf(e.point.x) + 1.2), e.point.y + 0.3)), 0.0)
	await _steps(2)
	if not yard.driving.enter(_v):
		put("a1_door", false, "could not start getting in")
		return
	await _watch_boarding("a")


## Follows a boarding step by step until it is over: the door, and getting in, the hand and the body.
func _watch_boarding(k: String) -> void:
	var leaf := yard.driving._leaf
	var widest := 0.0
	var hand := INF
	var head_hits := 0
	var hip_hits := 0
	var body := solid(faces(_v.model, 0, 0))
	var last_head := Vector3.INF
	var last_hip := Vector3.INF
	var opened := false
	for i in 1500:
		if yard.driving.boarding == null:
			break
		var b := yard.driving.boarding
		var phase := b.phase()
		widest = maxf(widest, _leaf_angle(leaf))
		if phase == &"open" and i % 3 == 0:
			var now := faces(_v.model, 0, -1)
			for s in 2:
				hand = minf(hand, nearest(now, _palm(s)))
		if phase != &"approach":
			var head := _body_joint(PoseRig.HEAD)
			var hip := _body_joint(PoseRig.HIPS)
			if last_head != Vector3.INF:
				head_hits += 1 if crosses(body, last_head, head) else 0
				hip_hits += 1 if crosses(body, last_hip, hip) else 0
			last_head = head
			last_hip = hip
		if not opened and b.door() > 0.95:
			opened = true
			await _moment("door_open" if k == "a" else "door_out")
		await tree.physics_frame
	await _steps(30)
	var shut := _leaf_angle(leaf)
	if doorless(_t):
		na(k + "1_door", "no door on this kind")
	else:
		put(k + "1_door", widest >= DOOR_OPEN and shut <= DOOR_SHUT, "opens %.0f deg, shuts to %.0f" % [widest, shut])
	if k != "a":
		return
	if doorless(_t):
		na("a2_hand_on_door", "no door on this kind")
	elif not _t.entry.aisle.is_empty():
		na("a2_hand_on_door", "a bus's folding door opens by itself")
	else:
		put("a2_hand_on_door", hand <= HAND_DOOR, "palm %.2f m from the leaf" % hand if not is_inf(hand) else "no door leaf")
	put("a3_body_clear", head_hits == 0 and hip_hits == 0, "head through %d, hips through %d" % [head_hits, hip_hits])


func _leaf_angle(leaf: int) -> float:
	var worst := 0.0
	var m := _v.model
	for i in m._doors.size():
		if m._door_leaf[i] == leaf:
			worst = maxf(worst, rad_to_deg((m._doors[i].basis * m._door_rest[i].inverse()).get_rotation_quaternion().get_angle()))
	return worst


# ---- b. Seated ------------------------------------------------------------------------------------

func _seated() -> void:
	var tm := solid(faces(_v.model))
	var hip := _body_joint(PoseRig.HIPS)
	var want := _t.driver - _v.model.position
	var miss := Vector2(hip.x - want.x, hip.z - want.z).length()
	var open := _t.leans or _t.open_seat or _t.kind == &"auto"
	var under := tm.intersect_segment(hip + Vector3(0, 0.02, 0), hip - Vector3(0, 1.2, 0))
	var over := hip.y - (under["position"] as Vector3).y if not under.is_empty() else INF
	put("b1_hips", miss <= 0.1 and (not open or (over >= HIP_OVER.x and over <= HIP_OVER.y)), "%.2f m off the seat, %s over it" % [miss, "%.2f m" % over if not is_inf(over) else "nothing"])
	if _t.leans or _t.kind == &"race":
		na("b2_head", "no roof")
	else:
		# From the head joint up: the first triangle is the roof. The crown is 0.2 m over the joint.
		var head := _body_joint(PoseRig.HEAD)
		var roof := tm.intersect_segment(head, head + Vector3(0, 2.5, 0))
		var gap := (roof["position"] as Vector3).y - head.y - 0.2 if not roof.is_empty() else -1.0
		put("b2_head", gap >= 0.0, "crown %+.2f m under the roof" % gap if not roof.is_empty() else "no roof over the head")
	var seat := yard.rider.seat_for(_t)
	var ankle := 0.0
	var floor_ok := true
	for s in 2:
		var a := _fig().poser.at(PoseRig.FOOT[s])
		ankle = maxf(ankle, a.distance_to(seat.ankle_target(s)))
		var p := _joint(_fig(), a)
		if not _t.leans and tm.intersect_segment(p, p - Vector3(0, 0.6, 0)).is_empty():
			floor_ok = false
	put("b3_feet", ankle <= ANKLE and floor_ok, "%.2f m off the pedals, %s" % [ankle, "floor under" if floor_ok else "through the floor"])
	var miss_hand := _hand_miss()
	put("b4_hands", miss_hand <= HAND_WHEEL, "palm %.3f m from the rim" % miss_hand)


## The worse palm's distance from its place on the drawn wheel or bar.
func _hand_miss() -> float:
	var worst := 0.0
	for s in 2:
		worst = maxf(worst, _palm(s).distance_to(_v.model.drawn_grip(_t, s, SeatPose.MAX_HAND_TURN)))
	return worst


# ---- c. Steering and driving ----------------------------------------------------------------------

## How far the drawn wheel or bar is turned now (degrees, + left).
func _drawn_turn() -> float:
	var q := _v.model.steering_turn(_t).basis.get_rotation_quaternion()
	var d := rad_to_deg(q.get_angle())
	return d * (1.0 if q.get_axis().dot(_t.pose.steer_axis) >= 0.0 else -1.0)


func _bars() -> bool:
	return _t.leans or _t.kind == &"auto"


## The drawn front wheels' angle (degrees, + left): the one that turns least; 0 when one is missing.
func _road_wheels() -> float:
	var least := INF
	for i in _t.spec.wheels.size():
		if not _t.spec.wheels[i].steers:
			continue
		var w := _v.model._wheels[i] if i < _v.model._wheels.size() else null
		if w == null:
			return 0.0
		var axle := w.basis.x.normalized()
		var yaw := rad_to_deg(atan2(-axle.z, axle.x))
		if absf(yaw) < absf(least):
			least = yaw
	return least if not is_inf(least) else 0.0


func _steering() -> void:
	var turned: Array[float] = []
	var road: Array[float] = []
	var hand := 0.0
	for dir: float in [1.0, -1.0]:
		yard.driving.steer = dir
		await _steps(50)
		turned.append(_drawn_turn())
		hand = maxf(hand, _hand_miss())
		road.append(_road_wheels())
		await _moment("steer_a" if turned.size() == 1 else "steer_b")
	yard.driving.steer = 0.0
	await _steps(40)
	var need := BAR_STILL if _bars() else WHEEL_STILL
	if _t.pose.steer_ratio == 0.0:
		put("c1_wheel_turns", false, "the bars are part of the body: they cannot turn")
	else:
		put("c1_wheel_turns", minf(absf(turned[0]), absf(turned[1])) >= need and turned[0] * turned[1] < 0.0, "%+.0f / %+.0f deg" % [turned[0], turned[1]])
	put("c2_hands_follow", hand <= HAND_TURNED, "palm %.3f m from the rim" % hand)
	put("c3_front_wheels", minf(absf(road[0]), absf(road[1])) >= ROAD_WHEEL and road[0] * road[1] < 0.0 and (_t.pose.steer_ratio == 0.0 or road[0] * turned[0] > 0.0), "%+.0f / %+.0f deg" % [road[0], road[1]])


func _rest() -> void:
	yard.driving.gas = false
	yard.driving.steer = 0.0
	yard.driving.brake = true
	await _until(func() -> bool: return absf(_v.forward_speed()) < 0.4, 900)
	yard.driving.brake = false


func _restart() -> void:
	_v.place(_home, 0.0)
	_v.linear_velocity = Vector3.ZERO
	_v.angular_velocity = Vector3.ZERO
	await _steps(30)


func _drive() -> void:
	var d := yard.driving
	await _restart()
	d.gas = true
	await _until(func() -> bool: return _v.forward_speed() >= SPEED_TEST, 900)
	var reached := _v.forward_speed()
	# Which way +1 steers is the sign of the drawn front wheels: + left.
	var yaw0 := _v.yaw()
	d.steer = 1.0
	await _steps(45)
	var at_speed := absf(_drawn_turn())
	var way := signf(_road_wheels())
	await _steps(45)
	var one := wrapf(_v.yaw() - yaw0, -PI, PI)
	var tip := _v.global_basis.y.y
	d.steer = -1.0
	await _steps(60)
	var yaw1 := _v.yaw()
	await _steps(60)
	var two := wrapf(_v.yaw() - yaw1, -PI, PI)
	tip = minf(tip, _v.global_basis.y.y)
	d.steer = 0.0
	if _t.pose.steer_ratio == 0.0:
		put("c4_wheel_at_speed", false, "the bars are part of the body")
	else:
		put("c4_wheel_at_speed", at_speed >= (BAR_STILL * 0.4 if _bars() else WHEEL_SPEED), "%.0f deg at %.0f m/s" % [at_speed, reached])
	put("c5_turns", one * way > TURN_MIN and two * way < -TURN_MIN and tip > 0.95, "%+.0f / %+.0f deg, upright %.2f" % [rad_to_deg(one), rad_to_deg(two), tip])
	# Brake from speed.
	await _steps(30)
	await _until(func() -> bool: return _v.forward_speed() >= SPEED_TEST, 600)
	d.gas = false
	var v0 := _v.forward_speed()
	var dive := 0.0
	var frames := 0
	d.brake = true
	while _v.forward_speed() > 0.4 and frames < 600:
		await tree.physics_frame
		frames += 1
		dive = maxf(dive, absf(_v.model.rotation.x))
	d.brake = false
	var rate := v0 / maxf(frames / 60.0, 0.01)
	var heavy := HEAVY.has(_v.variant.id)
	var band := Vector2(2.5, 7.0) if heavy else Vector2(4.0, 11.0)
	put("c6_brakes", frames < 600 and rate >= band.x and rate <= band.y, "%.1f m/s2" % rate)
	# Weight: how hard it pulls away, how far the body leans in a bend and dips under the brakes.
	await _rest()
	await _restart()
	d.gas = true
	var t5 := 0
	while _v.forward_speed() < 5.0 and t5 < 900:
		await tree.physics_frame
		t5 += 1
	await _until(func() -> bool: return _v.forward_speed() >= SPEED_TEST, 600)
	var lean := 0.0
	d.steer = 1.0
	for i in 50:
		await tree.physics_frame
		lean = maxf(lean, absf(_v.model.rotation.z))
	d.steer = 0.0
	d.gas = false
	var accel := 5.0 / maxf(t5 / 60.0, 0.01)
	var pull := Vector2(0.8, 3.0) if heavy else Vector2(1.5, 9.0)
	var roll := 0.4 if not _t.leans and _t.kind != &"race" else 0.0
	put("c9_weight", accel >= pull.x and accel <= pull.y and rad_to_deg(lean) >= roll and rad_to_deg(dive) >= roll, "pulls %.1f m/s2, leans %.1f, dips %.1f deg" % [accel, rad_to_deg(lean), rad_to_deg(dive)])
	await _rest()
	await _steps(30)
	# Reverse.
	var from := _v.global_position
	var heading := _v.yaw()
	d.select_gear("R")
	d.gas = true
	await _steps(120)
	d.gas = false
	var back := (_v.global_position - from).dot(Vector3(sin(heading), 0, cos(heading)))
	put("c7_reverse", back > 1.0, "%.1f m back in 2 s" % back)
	await _rest()
	d.select_gear("D")
	await _steps(90)
	var lo := INF
	var hi := -INF
	var start := _v.global_position
	for i in 60:
		await tree.physics_frame
		lo = minf(lo, _v.global_position.y)
		hi = maxf(hi, _v.global_position.y)
	var crept := Vector2(_v.global_position.x - start.x, _v.global_position.z - start.z).length()
	put("c8_settles", hi - lo < JITTER and crept < 0.05 and _v.global_basis.y.y > 0.98, "%.3f m up and down, %.3f m creep" % [hi - lo, crept])


# ---- d. Cameras -----------------------------------------------------------------------------------

const VIEW_CHECK := {&"chase": "d1_chase", &"bonnet": "d2_bonnet", &"driver": "d3_driver", &"helmet": "d4_helmet", &"top": "d5_top"}


func _cameras() -> void:
	var fc := yard.camera()
	fc.camera.make_current()
	var wander := PackedStringArray()
	var steady := true
	for view: StringName in FollowCamera.VIEWS:
		var check: String = VIEW_CHECK[view]
		if not FollowCamera.views_for(_t.leans).has(view):
			na(check, "two-wheelers only")
			continue
		await _restart()
		fc.yaw = _v.yaw()
		fc.set_view(view)
		await _steps(100)
		_judge_view(view, check, fc)
		await _moment("view_" + String(view))
		# Turning, then braking: how far the eye moves against the vehicle from one step to the next.
		var worst := 0.0
		var last := Vector3.INF
		yard.driving.gas = true
		for i in 150:
			yard.driving.steer = 1.0 if i > 60 and i < 120 else 0.0
			if i == 120:
				yard.driving.gas = false
				yard.driving.brake = true
			await tree.physics_frame
			# The camera has moved for this step only once every node's step is over.
			await tree.process_frame
			var eye := _v.model.global_transform.affine_inverse() * fc.camera.global_position
			if last != Vector3.INF:
				worst = maxf(worst, eye.distance_to(last))
			last = eye
		if worst > (EYE_STEP if view != &"chase" and view != &"top" else CHASE_STEP):
			steady = false
		wander.append("%s %.2f" % [view, worst])
		await _rest()
		if view == &"driver":
			await _wheel_seen(fc)
	fc.set_view(FollowCamera.VIEW_CHASE)
	put("d6_stable", steady, "metres a step: " + ", ".join(wander))


## Rays through the picture: [share blocked by the vehicle, share on open road, nearest hit].
func _look_through(fc: FollowCamera) -> PackedFloat32Array:
	var inv := _v.model.global_transform.affine_inverse()
	var cam := fc.camera
	var tm := solid(faces(_v.model))
	var tan_v := tan(deg_to_rad(cam.fov) * 0.5)
	var aspect := 915.0 / 412.0
	var blocked := 0
	var road := 0
	var total := 0
	var near := INF
	var eye := cam.global_position
	for iy in 12:
		for ix in 22:
			var x := ((ix + 0.5) / 22.0 * 2.0 - 1.0) * aspect * tan_v
			var y := (1.0 - (iy + 0.5) / 12.0 * 2.0) * tan_v
			var dir := (cam.global_basis * Vector3(x, y, -1.0)).normalized()
			total += 1
			var hit := tm.intersect_segment(inv * (eye + dir * cam.near), inv * (eye + dir * 80.0))
			if not hit.is_empty():
				blocked += 1
				near = minf(near, (hit["position"] as Vector3).distance_to(inv * eye))
			elif dir.y < -0.02 and eye.y / -dir.y < 120.0:
				road += 1
	return PackedFloat32Array([float(blocked) / total, float(road) / total, near])


func _judge_view(view: StringName, check: String, fc: FollowCamera) -> void:
	var s := _look_through(fc)
	var eye := fc.camera.global_position
	var text := "own body %.0f%%, road %.0f%%" % [s[0] * 100.0, s[1] * 100.0]
	var ok := eye.y > 0.25
	match view:
		&"chase":
			ok = ok and s[0] <= CHASE_BLOCK and s[0] > 0.0 and s[1] >= ROAD_EYE
		&"top":
			ok = ok and s[1] >= ROAD_FAR and _in_picture(fc, _v.global_position)
		&"bonnet":
			ok = ok and s[0] >= OWN_BONNET.x and s[0] <= OWN_BONNET.y and s[1] >= ROAD_EYE
		&"helmet":
			ok = ok and s[1] >= ROAD_EYE and s[0] <= DRIVER_BLOCK
		&"driver":
			ok = ok and s[1] >= ROAD_DRIVER and s[0] <= DRIVER_BLOCK
			# The player's own hidden head stays behind the eyes, so the shoulders are not in them.
			var back := _head_behind(fc)
			text += ", eyes %.2f m ahead of the neck" % back
			ok = ok and back >= HEAD_BACK
	put(check, ok, text)


## Whether the scene point `p` is in the picture.
func _in_picture(fc: FollowCamera, p: Vector3) -> bool:
	var c := fc.camera.global_transform.affine_inverse() * p
	var tan_v := tan(deg_to_rad(fc.camera.fov) * 0.5)
	return c.z < -0.02 and absf(c.y / c.z) < tan_v and absf(c.x / c.z) < 915.0 / 412.0 * tan_v


## How far the eyes are ahead of the head joint (metres, the vehicle's frame).
func _head_behind(fc: FollowCamera) -> float:
	var eye := _v.model.global_transform.affine_inverse() * fc.camera.global_position
	return _body_joint(PoseRig.HEAD).z - eye.z


## In the driver's view at full lock: is the rim in the picture and turned, and the head still behind.
func _wheel_seen(fc: FollowCamera) -> void:
	var m := _v.model
	var seen := 0
	var least := INF
	var head := INF
	for dir: float in [1.0, -1.0]:
		yard.driving.steer = dir
		await _steps(50)
		await tree.process_frame
		head = minf(head, _head_behind(fc))
		least = minf(least, absf(_drawn_turn()))
		await _moment("driver_a" if dir > 0.0 else "driver_b")
	yard.driving.steer = 0.0
	await _steps(40)
	var hub := _t.driver - m.position + _t.pose.hub
	if m.cockpit() != null:
		hub = m.cockpit().wheel.position
	var tan_v := tan(deg_to_rad(fc.camera.fov) * 0.5)
	for i in 12:
		var a := TAU * i / 12.0
		var c := fc.camera.global_transform.affine_inverse() * (m.global_transform * (hub + Vector3(cos(a) * 0.17, sin(a) * 0.17, 0.0)))
		if c.z < -0.02 and absf(c.y / c.z) < tan_v and absf(c.x / c.z) < 915.0 / 412.0 * tan_v:
			seen += 1
	var need := BAR_STILL if _bars() else WHEEL_STILL
	put("d7_wheel_in_view", seen >= 4 and least >= need and head >= HEAD_BACK, "%d of 12 rim points, %.0f deg, eyes %.2f m ahead of the neck at full lock" % [seen, least, head])


# ---- e. Get out -----------------------------------------------------------------------------------

func _get_out() -> void:
	await _rest()
	await _restart()
	yard.driving.exit()
	await _watch_boarding("e")
	var feet := yard.rider.position()
	var local := _v.global_transform.affine_inverse() * feet
	var h := _t.spec.half_extents
	var clear := maxf(absf(local.x) - h.x, absf(local.z) - h.z)
	put("e2_lands_clear", yard.driving.mode() == &"foot" and clear >= LANDS and absf(feet.y) < 0.12, "%.2f m clear, feet %.2f m up" % [clear, feet.y])


# ---- f. Theft -------------------------------------------------------------------------------------

const THEFT: PackedStringArray = ["f1_door", "f2_grab", "f3_dragged", "f4_thrown", "f5_player_in", "f6_same_car", "f7_other_side", "f8_driver_clear", "f9_player_clear", "f10_order", "f11_other_clear", "f12_wall", "f13_hands", "f14_facing", "f15_lies_clear", "f16_seated_in"]

## A bone this far through bodywork counts (metres).
const THROUGH := 0.03
## The bones looked at, as joint pairs.
const LIMBS: Array[Vector2i] = [
	Vector2i(PoseRig.HIPS, PoseRig.SPINE2), Vector2i(PoseRig.SPINE2, PoseRig.HEAD),
	Vector2i(PoseRig.SPINE2, 7), Vector2i(7, 8), Vector2i(8, 9), Vector2i(PoseRig.SPINE2, 11), Vector2i(11, 12), Vector2i(12, 13),
	Vector2i(14, 15), Vector2i(15, 16), Vector2i(18, 19), Vector2i(19, 20),
]
const LIMB_NAMES: PackedStringArray = ["trunk", "neck", "left shoulder", "left upper arm", "left forearm", "right shoulder", "right upper arm", "right forearm", "left thigh", "left shin", "right thigh", "right shin"]


## One figure's bones against the drawn vehicle, step by step: the steps with a bone through it, the
## deepest and which bone. A bone already through something where he sits (a knee at the dashboard, a
## hand on the wheel) is the seat's matter (step b): not counted while he is still in the seat.
class Watch:
	extends RefCounted
	var frames := 0
	var deepest := 0.0
	var what := ""
	var resting: Dictionary[int, bool] = {}
	var tally: Dictionary[String, int] = {}
	## Steps while he sits down: (bone, depth) of each, judged by `settle` once he sits.
	var later: Array[PackedVector2Array] = []
	## What each counted bone went into (`VehicleChecks._part_hit`): part -> bone-frames.
	var hits: Dictionary[String, int] = {}
	var later_parts: Array[PackedStringArray] = []

	## `at_rest`: the bones that go through something as he sits for good (step b's matter).
	func settle(at_rest: Dictionary[int, bool], names: PackedStringArray) -> void:
		for si in later.size():
			var step := later[si]
			var hit := false
			for qi in step.size():
				var q := step[qi]
				if at_rest.has(int(q.x)):
					continue
				hit = true
				if si < later_parts.size() and qi < later_parts[si].size():
					hits[later_parts[si][qi]] = int(hits.get(later_parts[si][qi], 0)) + 1
				tally[names[int(q.x)]] = int(tally.get(names[int(q.x)], 0)) + 1
				if q.y > deepest:
					deepest = q.y
					what = "%s, sitting down" % names[int(q.x)]
			if hit:
				frames += 1
		later.clear()
		later_parts.clear()

	func text() -> String:
		var parts := PackedStringArray()
		for k in tally:
			parts.append("%s %d" % [k, tally[k]])
		var into := PackedStringArray()
		for k in hits:
			into.append("%s %d" % [k, hits[k]])
		return "%d frames through, %.2f m deep%s" % [frames, deepest, " (%s; %s; into: %s)" % [what, ", ".join(parts), ", ".join(into)] if frames > 0 else ""]


var _shell: TriangleMesh
var _leaves: Array[Dictionary] = []


func _load_shell() -> void:
	_shell = solid(faces(_v.model, 0, 0))
	_leaves.clear()
	for d in _v.model._doors:
		var pts := PackedVector3Array()
		var parts: Array[Node] = [d]
		parts.append_array(d.find_children("*", "MeshInstance3D", true, false))
		var inverse := _v.model.relative(d).affine_inverse()
		for n in parts:
			var mi := n as MeshInstance3D
			if mi != null and mi.mesh != null:
				var xf := inverse * _v.model.relative(mi)
				for q in mi.mesh.get_faces():
					pts.append(xf * q)
		var tm := solid(pts)
		if tm != null:
			_leaves.append({"node": d, "mesh": tm})


## How deep a bone (model frame) is through the bodywork and the door leaves, metres (0 clear).
func _depth(a: Vector3, b: Vector3) -> float:
	var worst := _depth_in(_shell, a, b)
	for l in _leaves:
		var inv := _v.model.relative(l["node"] as Node3D).affine_inverse()
		worst = maxf(worst, _depth_in(l["mesh"] as TriangleMesh, inv * a, inv * b))
	return worst


## Which part of the vehicle a bone (model frame) goes into, by where it meets the drawn triangles:
## "leaf" (a door leaf), "frame" (the doorway's pillars and top), "sill", "seat", "dash" (the dash and
## footwell ahead of the seat), "cabin" (anything else inside), "body" (the outer body elsewhere).
func _part_hit(a: Vector3, b: Vector3) -> String:
	var shell := _depth_in(_shell, a, b)
	for l in _leaves:
		var inv := _v.model.relative(l["node"] as Node3D).affine_inverse()
		if _depth_in(l["mesh"] as TriangleMesh, inv * a, inv * b) > shell:
			return "leaf"
	var h := _shell.intersect_segment(a, b) if _shell != null else {}
	if h.is_empty():
		return "body"
	var q: Vector3 = h["position"]
	var half := _t.spec.half_extents
	var seat := _t.driver - _v.model.position
	var box := _v.model.door_box(yard.driving._leaf) if not doorless(_t) else AABB()
	if absf(q.x) >= half.x - 0.12:
		if box.size != Vector3.ZERO and q.z > box.position.z - 0.12 and q.z < box.end.z + 0.12 and q.y > box.position.y - 0.12 and q.y < box.end.y + 0.12:
			if q.y < box.position.y + 0.15:
				return "sill"
			return "frame"
		return "body"
	if q.z < seat.z - 0.3 and q.y < seat.y + 0.5:
		return "dash"
	if absf(q.z - seat.z) <= 0.45 and q.y < seat.y + 0.8:
		return "seat"
	return "cabin"


static func _depth_in(tm: TriangleMesh, a: Vector3, b: Vector3) -> float:
	if tm == null or a.distance_squared_to(b) < 1e-8:
		return 0.0
	var h := tm.intersect_segment(a, b)
	if h.is_empty():
		return 0.0
	var q: Vector3 = h["position"]
	var n: Vector3 = h["normal"]
	return minf(absf((a - q).dot(n)), absf((b - q).dot(n)))


func _note_rest(w: Watch, fig: Node3D, rig: PoseRig) -> void:
	for i in LIMBS.size():
		if _depth(_joint(fig, rig.at(LIMBS[i].x)), _joint(fig, rig.at(LIMBS[i].y))) > 0.0:
			w.resting[i] = true


func _look(w: Watch, fig: Node3D, rig: PoseRig, seated: bool, note: String, wait: bool = false) -> void:
	var hit := false
	var held := PackedVector2Array()
	var held_parts := PackedStringArray()
	for i in LIMBS.size():
		if seated and w.resting.has(i):
			continue
		var d := _depth(_joint(fig, rig.at(LIMBS[i].x)), _joint(fig, rig.at(LIMBS[i].y)))
		if d > THROUGH and wait:
			held.append(Vector2(i, d))
			held_parts.append(_part_hit(_joint(fig, rig.at(LIMBS[i].x)), _joint(fig, rig.at(LIMBS[i].y))))
		elif d > THROUGH:
			hit = true
			var part := _part_hit(_joint(fig, rig.at(LIMBS[i].x)), _joint(fig, rig.at(LIMBS[i].y)))
			w.hits[part] = int(w.hits.get(part, 0)) + 1
			var key := "%s/%s" % [LIMB_NAMES[i], note.get_slice(" ", 0)]
			w.tally[key] = int(w.tally.get(key, 0)) + 1
			if d > w.deepest:
				w.deepest = d
				var h := _joint(fig, (rig.at(LIMBS[i].x) + rig.at(LIMBS[i].y)) * 0.5)
				w.what = "%s at (%.2f %.2f %.2f), %s" % [LIMB_NAMES[i], h.x, h.y, h.z, note]
	if hit:
		w.frames += 1
	if not held.is_empty():
		w.later.append(held)
		w.later_parts.append(held_parts)


func _theft(id: StringName) -> void:
	var why := ""
	if id == &"ambulance":
		why = "an ambulance is never taken (a game rule)"
	elif id == &"race_car":
		why = "never driven in traffic"
	if why != "":
		for c in THEFT:
			na(c, why)
		return
	await _steal(id, 1 if _t.kind == &"bus" else _t.entry.side, true)
	if _t.kind == &"bus":
		na("f7_other_side", "the kerb side's door is the passengers' BOARD")
	else:
		await _steal(id, -_t.entry.side, false)
	if _t.kind == &"bus":
		na("f11_other_clear", "only its own door")
	await _beside_wall(id)


## A wall close along the side the driver comes out of: never through it. Doorless ones are taken from
## the other side; the rest refuse (or throw him short of the wall).
func _beside_wall(id: StringName) -> void:
	var side := _t.entry.side
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 4.0, 16.0)
	cs.shape = box
	wall.add_child(cs)
	yard.add_child(wall)
	var gap := 0.55
	wall.global_position = _home + Vector3(side * (_t.spec.half_extents.x + gap + 0.15), 2.0, 0)
	var request := stage.put(id, _home, 0.0)
	# From the nose of it: nobody stands in the gap.
	yard.rider.place(_home + Vector3(side * (_t.spec.half_extents.x - 0.3), 0.02, -_t.spec.half_extents.z - 0.5), 0.0)
	var jack := stage.jack
	await _steps(5)
	if jack.vehicle == null:
		jack.request(request)
		await _steps(5)
	_v = jack.vehicle
	var started := false
	var bad := 0
	if _v != null:
		started = yard.driving.boarding != null or yard.driving.enter(_v)
		var face := (_home.x + side * (_t.spec.half_extents.x + gap))
		for i in 900:
			if not started or yard.driving.mode() != &"boarding":
				break
			var hips: Array[Vector3] = [_fig().global_transform * _fig().poser.at(PoseRig.HIPS)]
			var d := stage.driver()
			if d != null and is_instance_valid(d):
				hips.append(d.global_transform * d.poser.at(PoseRig.HIPS))
			for h in hips:
				if (h.x - face) * side > 0.0:
					bad += 1
			await tree.physics_frame
	put("f12_wall", bad == 0, "%s, %d frames in the wall" % ["taken" if started else "refused", bad])
	await _until(func() -> bool: return jack._reaction_phase == &"", 900)
	if yard.driving.mode() == &"driving":
		yard.driving.exit()
	await _until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 900)
	stage.clear()
	wall.queue_free()
	await _steps(5)


func _steal(id: StringName, side: int, first: bool) -> void:
	var at := _home
	var request := stage.put(id, at, 0.0)
	var view: TrafficVehicleView = stage.life.views.back() if id != &"police" else null
	yard.rider.place(at + Vector3(float(side) * (_t.spec.half_extents.x + 1.0), 0.02, _t.driver.z if _t.kind == &"bus" else _t.entry.point.y + 0.4), 0.0)
	var jack := stage.jack
	var swaps := int(jack.stats["swapped"])
	jack.pull_log.clear()
	# A stopped vehicle in reach becomes drivable by itself and GET IN is offered; else it is asked for.
	await _until(func() -> bool: return int(jack.stats["swapped"]) > swaps, 30)
	if jack.vehicle == null:
		jack.request(request)
		await _until(func() -> bool: return int(jack.stats["swapped"]) > swaps, 30)
	_v = jack.vehicle
	if _v != null and yard.driving.boarding == null:
		yard.driving.enter(_v)
	if _v == null or yard.driving.boarding == null:
		_theft_failed(first, "the game would not take it: %s, %s" % ["no swap" if _v == null else "would not get in", yard.driving.mode()])
		return
	var driver := stage.driver()
	if driver == null:
		_theft_failed(first, "no driver at the wheel")
		return
	# The driver's clip is made on a worker in real time; a headless run's game time must not outrun it.
	var until := Time.get_ticks_msec() + 25000
	yard.driving.boarding.paused = true
	var pairs: Array[StringName] = [PullOut.pair_name(1, _t.kind == &"bus", _t.leans), PullOut.pair_name(-1, _t.kind == &"bus", _t.leans)]
	while not (driver.has_move(PullOut.clip_name(1 if side > 0 else -1)) and driver.has_move(pairs[0]) and driver.has_move(pairs[1])) and Time.get_ticks_msec() < until:
		await tree.physics_frame
	yard.driving.boarding.paused = false
	var model := _v.type.model
	var leaf := yard.driving._leaf
	var seat := driver.global_transform * driver.poser.at(PoseRig.HIPS)
	var widest := 0.0
	var grab := INF
	var far := 0.0
	var down := INF
	var lies := 0.0
	var through := 0
	_load_shell()
	var body := _shell
	var last := Vector3.INF
	var shot := {}
	var him := Watch.new()
	var me := Watch.new()
	_note_rest(him, driver, driver.poser)
	var leaf_then := -1.0
	var near_me := INF
	var leaf_after := -1.0
	var hold := 0.0
	var elbow := -INF
	var turned := 0.0
	var gripped := 0
	var lie := {}
	var sat_in := {}
	var in_x := Vector3.ZERO
	for i in 1800:
		if not is_instance_valid(_v):
			break
		if yard.driving.boarding != null and yard.driving.boarding.phase() != &"approach":
			var bp := yard.driving.boarding
			_look(me, _fig(), _fig().poser, false, "%s %.0f%%" % [bp.phase(), bp.phase_progress() * 100.0], bp.seated() > 0.0)
		widest = maxf(widest, _leaf_angle(leaf))
		var phase := yard.driving.boarding.phase() if yard.driving.boarding != null else &""
		if is_instance_valid(driver) and stage.driver() == driver:
			var hip := driver.global_transform * driver.poser.at(PoseRig.HIPS)
			var local := _v.global_transform.affine_inverse() * hip
			if phase == &"pull" or jack._reaction_phase != &"":
				var gone := Vector2(hip.x - seat.x, hip.z - seat.z).length()
				far = maxf(far, gone)
				if gone > 0.2 and leaf_then < 0.0:
					leaf_then = _leaf_angle(leaf)
				if jack._reaction_phase in [&"pull", &"wait_clip", &"down"]:
					_look(him, driver, driver.poser, gone < 0.25, "clip %.2f s" % jack._pull_t)
				if jack._reaction_phase == &"down" or jack._pull_t >= PullOut.LANDED_AT:
					near_me = minf(near_me, Vector2(hip.x - _fig().global_position.x, hip.z - _fig().global_position.z).length())
				if hip.y - at.y < down:
					down = hip.y - at.y
					lies = maxf(absf(local.x) - _t.spec.half_extents.x, absf(local.z) - _t.spec.half_extents.z)
				if jack.grip_weight >= GRIPPED and _fig() != null:
					gripped += 1
					var near := _near_driver(driver)
					var fig := _fig()
					for s in 2:
						var palm := fig.global_transform * fig.poser.palm(s)
						hold = maxf(hold, _dist_to(near, palm))
						elbow = maxf(elbow, fig.poser.at(PoseRig.FOREARM[s]).y - fig.poser.at(PoseRig.ARM[s]).y)
					var ahead := -fig.global_basis.z
					# Square to the side he stands on (a bus's door is not on the side he was put down on).
					var out_x := signf(_v.global_basis.x.dot(fig.global_position - _v.global_position))
					var inward := -_v.global_basis.x * out_x
					turned = maxf(turned, absf(rad_to_deg(Vector2(ahead.x, ahead.z).angle_to(Vector2(inward.x, inward.z)))))
				if jack._reaction_phase == &"down" and lie.is_empty():
					lie = _lying(driver)
				if phase == &"pull":
					for s in 2:
						var palm := _fig().global_transform * _fig().poser.palm(s)
						for j: int in [PoseRig.ARM[0], PoseRig.ARM[1], PoseRig.FOREARM[0], PoseRig.FOREARM[1], PoseRig.HAND[0], PoseRig.HAND[1]]:
							grab = minf(grab, palm.distance_to(driver.global_transform * driver.poser.at(j)))
				var chest := _joint(driver, driver.poser.at(PoseRig.SPINE2))
				if last != Vector3.INF and not _t.leans and crosses(body, last, chest):
					through += 1
				last = chest
			if jack._reaction_phase == &"pull" and not shot.has("pull") and jack._pull_t > 2.35:
				shot["pull"] = true
				await _moment("theft_pull" if first else "theft2_pull")
			if jack._reaction_phase == &"down" and not shot.has("down"):
				shot["down"] = true
				await _moment("theft_down" if first else "theft2_down")
		if not shot.has("in_seat") and yard.driving.boarding != null and yard.driving.boarding.direction == "in" and (yard.driving.boarding.phase() == &"close" or (yard.driving.boarding.phase() == &"sit" and yard.driving.boarding.phase_progress() >= 0.97)):
			shot["in_seat"] = true
			await _moment("theft_in_seat" if first else "theft2_in_seat")
		if sat_in.is_empty() and leaf_then >= 0.0 and yard.driving.boarding != null and yard.driving.boarding.phase() in [&"sit", &"close"] and not doorless(_t) and _leaf_angle(leaf) <= DOOR_SHUT:
			sat_in = _in_footwell()
			print("[theft] %s seated: boarding %s, driver %s at clip %.2f s" % [id, yard.driving.boarding.phase() if yard.driving.boarding != null else &"done", jack._reaction_phase, jack._pull_t])
			await _moment("theft_seated" if first else "theft2_seated")
		if yard.driving.mode() == &"driving":
			if sat_in.is_empty():
				sat_in = _in_footwell()
				print("[theft] %s seated: boarding %s, driver %s at clip %.2f s" % [id, yard.driving.boarding.phase() if yard.driving.boarding != null else &"done", jack._reaction_phase, jack._pull_t])
				await _moment("theft_seated" if first else "theft2_seated")
			# A thrown driver still in the air when the player sits (an auto, a bike): wait for him to lie
			# down (his place and his picture).
			if not lie.is_empty() or not (jack._reaction_phase in [&"pull", &"wait_clip"]):
				break
		await tree.physics_frame
	# He may still be in the air when the player is away (a bike, an auto): wait for him to lie still.
	if not shot.has("down") and is_instance_valid(driver):
		await _until(func() -> bool: return jack._reaction_phase != &"pull" and jack._reaction_phase != &"wait_clip", 120)
		if jack._reaction_phase == &"down":
			if lie.is_empty():
				lie = _lying(driver)
			shot["down"] = true
			await _moment("theft_down" if first else "theft2_down")
	if lie.is_empty() and is_instance_valid(driver) and jack._reaction_phase == &"down":
		lie = _lying(driver)
	await _steps(5)
	var inside := is_instance_valid(_v) and yard.driving.mode() == &"driving" and yard.driving.vehicle == _v
	var same := is_instance_valid(_v) and _v.variant.id == id and _v.type.model == model
	var paint := ""
	if view != null and same:
		same = view.variant.paint.is_equal_approx(_v.variant.paint) and view.variant.type.model == _v.type.model
		paint = "%s to %s" % [view.variant.paint.to_html(false), _v.variant.paint.to_html(false)]
	if is_instance_valid(_v):
		var sat := Watch.new()
		_note_rest(sat, _fig(), _fig().poser)
		me.settle(sat.resting, LIMB_NAMES)
	leaf_after = _leaf_angle(leaf) if is_instance_valid(_v) else 99.0
	var clipped := jack.pull_log.has(&"clip")
	var ok_order := doorless(_t) or (leaf_then >= DOOR_OPEN and leaf_after <= DOOR_SHUT)
	var ok_door := doorless(_t) or widest >= DOOR_OPEN
	if first:
		if doorless(_t):
			na("f1_door", "no door on this kind")
		else:
			put("f1_door", ok_door, "opens %.0f deg" % widest)
		put("f2_grab", grab <= GRAB and clipped, "hand %.2f m from his arm%s" % [grab, "" if clipped else ", not on the clip"])
		put("f3_dragged", far >= DRAG and through == 0, "%.1f m, chest through the body %d times" % [far, through])
		put("f4_thrown", down <= DOWN and lies >= 0.0, "hips %.2f m up, %.2f m outside" % [down, lies])
		put("f5_player_in", inside, "driving" if inside else "not driving: %s" % yard.driving.mode())
		put("f6_same_car", same, "%s %s" % [model, paint])
		put("f8_driver_clear", clipped and him.frames == 0, him.text())
		put("f9_player_clear", me.frames == 0, me.text())
		put("f13_hands", gripped > 0 and hold <= HOLD and elbow <= 0.0, "palms up to %.2f m from him over %d frames, elbow %+.2f m to the shoulder" % [hold, gripped, elbow] if gripped > 0 else "never gripped")
		put("f14_facing", gripped > 0 and turned <= FACE, "chest up to %.0f deg off the door" % turned)
		if lie.is_empty():
			put("f15_lies_clear", false, "never lay down")
		else:
			put("f15_lies_clear", float(lie["out"]) >= LIE_OUT and float(lie["limb"]) >= LIMB_OUT and float(lie["back"]) <= LIE_BACK, "hips %.2f m out, nearest limb %.2f m out, %.2f m behind the door" % [lie["out"], lie["limb"], lie["back"]])
		if sat_in.is_empty():
			put("f16_seated_in", false, "never sat")
		else:
			put("f16_seated_in", float(sat_in["feet"]) <= FOOTWELL and float(sat_in["hands"]) <= HAND_IN, "feet %.2f m from the footwell, palms %.2f m from the wheel as the door shuts" % [sat_in["feet"], sat_in["hands"]])
		put("f10_order", ok_order and near_me > 0.35, "door %.0f deg as he leaves the seat, %.0f after; lands %.2f m from the player" % [leaf_then, leaf_after, near_me])
	else:
		put("f7_other_side", grab <= GRAB and clipped and far >= DRAG and through == 0 and down <= DOWN and inside and same and ok_door, "door %.0f deg, hand %.2f m, %.1f m, hips %.2f m up, through %d%s" % [widest, grab, far, down, through, "" if inside else ", not driving"])
		put("f11_other_clear", him.frames == 0 and me.frames == 0 and ok_order, "driver %s; player %s; door %.0f deg" % [him.text(), me.text(), leaf_then])
	# Let him run off, get out, clear up.
	await _until(func() -> bool: return jack._reaction_phase == &"", 900)
	if yard.driving.mode() == &"driving":
		yard.driving.exit()
	await _until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 900)
	stage.clear()
	await _steps(5)


## The pulled driver's body as points along his bones (world).
func _near_driver(driver: Node3D) -> PackedVector3Array:
	var r: PoseRig = driver.get("poser")
	var out := PackedVector3Array()
	var chain: Array[PackedInt32Array] = [
		PackedInt32Array([PoseRig.HIPS, PoseRig.SPINE, PoseRig.SPINE1, PoseRig.SPINE2, PoseRig.NECK, PoseRig.HEAD]),
		PackedInt32Array([PoseRig.SPINE2, PoseRig.SHOULDER[0], PoseRig.ARM[0], PoseRig.FOREARM[0], PoseRig.HAND[0]]),
		PackedInt32Array([PoseRig.SPINE2, PoseRig.SHOULDER[1], PoseRig.ARM[1], PoseRig.FOREARM[1], PoseRig.HAND[1]]),
	]
	for c in chain:
		for k in c.size() - 1:
			var a := driver.global_transform * r.at(c[k])
			var b := driver.global_transform * r.at(c[k + 1])
			for u in 5:
				out.append(a.lerp(b, u / 4.0))
	return out


## Distance from `p` to the body surface: the nearest bone point less a body's half-thickness (0.08).
static func _dist_to(points: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for q in points:
		best = minf(best, q.distance_to(p))
	return maxf(0.0, best - 0.08)


## Where the driver lies: hips out of the body's side, the nearest main joint out of the outline, and
## how far behind the door's middle (vehicle frame, metres).
func _lying(driver: Node3D) -> Dictionary:
	var r: PoseRig = driver.get("poser")
	var h := _t.spec.half_extents
	var inv := _v.global_transform.affine_inverse()
	var hip := inv * (driver.global_transform * r.at(PoseRig.HIPS))
	var limb := INF
	for j: int in [PoseRig.HIPS, PoseRig.SPINE2, PoseRig.HEAD, PoseRig.HAND[0], PoseRig.HAND[1], PoseRig.FOREARM[0], PoseRig.FOREARM[1], PoseRig.LEG[0], PoseRig.LEG[1], PoseRig.FOOT[0], PoseRig.FOOT[1]]:
		var p := inv * (driver.global_transform * r.at(j))
		limb = minf(limb, maxf(absf(p.x) - h.x, absf(p.z) - h.z))
	return {"out": absf(hip.x) - h.x, "limb": limb, "back": hip.z - _t.entry.point.y}


## The player's feet and hands against their seated places (as b3 and b4) now.
func _in_footwell() -> Dictionary:
	var seat := yard.rider.seat_for(_t)
	var feet := 0.0
	for s in 2:
		feet = maxf(feet, _fig().poser.at(PoseRig.FOOT[s]).distance_to(seat.ankle_target(s)))
	return {"feet": feet, "hands": _hand_miss()}


func _theft_failed(first: bool, why: String) -> void:
	if not first:
		put("f7_other_side", false, why)
		return
	for c in THEFT:
		put(c, false, why)


# ---- g. Looks -------------------------------------------------------------------------------------

func _looks() -> void:
	var m := _v.model
	var manifest := VehicleCatalog.manifest_for(_t)
	if manifest == null or manifest.lods().size() < 2:
		na("g1_same_look", "one model at every distance")
	else:
		var near_c: Array = []
		var far_c: Array = []
		var d := _compare(faces(m, 0, 1, near_c), near_c, faces(m, 1, 1, far_c), far_c)
		put("g1_same_look", d[0] <= LOOK_RGB and d[1] >= LOOK_SHAPE, "colour %.3f apart, outline %.0f%% the same" % [d[0], d[1] * 100.0])
	var drawn := 0
	for w in m._wheels:
		if w != null:
			drawn += 1
	put("g2_wheels", drawn == _t.spec.wheels.size(), "%d of %d drawn" % [drawn, _t.spec.wheels.size()])
	# The lamps glow on the body: the place the beams are drawn from is near a drawn surface.
	var shape := VehicleLights.lamp_shape(_t)
	var all := faces(m)
	var front := nearest(all, Vector3(shape.z, shape.w, shape.x))
	var rear := nearest(all, Vector3(shape.z, VehicleLights.tail_height(_t), shape.y))
	put("g3_lights", front <= 0.4 and rear <= 0.4, "head lamps %.2f m, tail lamps %.2f m off the body" % [front, rear])
	if doorless(_t):
		na("g4_interior", "no door on this kind")
	else:
		_interior()


## Two looks from both sides and both ends: [mean colour distance, share of rays that agree].
static func _compare(fa: PackedVector3Array, ca: Array, fb: PackedVector3Array, cb: Array) -> PackedFloat32Array:
	var ta := solid(fa)
	var tb := solid(fb)
	if ta == null or tb == null:
		return PackedFloat32Array([1.0, 0.0])
	var box := AABB(fa[0], Vector3.ZERO)
	for p in fa:
		box = box.expand(p)
	var diff := 0.0
	var both := 0
	var any := 0
	for side in 4:
		var sums: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		var counts: Array[int] = [0, 0]
		for iu in 40:
			for iv in 20:
				var u := (iu + 0.5) / 40.0
				var y := box.position.y + (iv + 0.5) / 20.0 * box.size.y
				var sg := 1.0 if side % 2 == 0 else -1.0
				var from := Vector3(sg * 6.0, y, box.position.z + u * box.size.z)
				var to := Vector3(-sg * 6.0, y, from.z)
				if side >= 2:
					from = Vector3(box.position.x + u * box.size.x, y, sg * 14.0)
					to = Vector3(from.x, y, -sg * 14.0)
				var hits: Array[Dictionary] = [ta.intersect_segment(from, to), tb.intersect_segment(from, to)]
				for k in 2:
					if hits[k].is_empty():
						continue
					var c: Color = (ca if k == 0 else cb)[int(hits[k]["face_index"])]
					sums[k] += Vector3(c.r, c.g, c.b)
					counts[k] += 1
				if not hits[0].is_empty() or not hits[1].is_empty():
					any += 1
					both += 1 if not hits[0].is_empty() and not hits[1].is_empty() else 0
		diff = maxf(diff, (sums[0] / maxf(1.0, counts[0])).distance_to(sums[1] / maxf(1.0, counts[1])))
	return PackedFloat32Array([diff, float(both) / maxf(1.0, any)])


## The driver's doorway with the leaf away: it is an opening (the body's skin is not still there), and
## looking in there is something to see, not the street on the far side.
func _interior() -> void:
	var m := _v.model
	var leaf := PackedVector3Array()
	for i in m._doors.size():
		if m._door_leaf[i] != 0:
			continue
		var parts: Array[Node] = [m._doors[i]]
		parts.append_array(m._doors[i].find_children("*", "MeshInstance3D", true, false))
		for n in parts:
			var mi := n as MeshInstance3D
			if mi != null and mi.mesh != null:
				var xf := m.relative(mi)
				for p in mi.mesh.get_faces():
					leaf.append(xf * p)
	if leaf.is_empty():
		put("g4_interior", false, "no door leaf")
		return
	var door := solid(leaf)
	var rest := faces(m, 0, 0)
	for i in m._doors.size():
		# The other doors stand shut.
		if m._door_leaf[i] == 0:
			continue
		var others: Array[Node] = [m._doors[i]]
		others.append_array(m._doors[i].find_children("*", "MeshInstance3D", true, false))
		for n in others:
			var mi := n as MeshInstance3D
			if mi != null and mi.mesh != null:
				var xf := m.relative(mi)
				for p in mi.mesh.get_faces():
					rest.append(xf * p)
	var body := solid(rest)
	var box := AABB(leaf[0], Vector3.ZERO)
	for p in leaf:
		box = box.expand(p)
	var side := float(_t.entry.side)
	var area := 0
	var open := 0
	var through := 0
	for iz in 14:
		for iy in 16:
			var from := Vector3(side * 4.0, box.position.y + (iy + 0.5) / 16.0 * box.size.y, box.position.z + (iz + 0.5) / 14.0 * box.size.z)
			var to := Vector3(-side * 4.0, from.y, from.z)
			var hd := door.intersect_segment(from, to)
			if hd.is_empty():
				continue
			area += 1
			var hb := body.intersect_segment(from, to)
			if hb.is_empty():
				open += 1
				through += 1
			elif ((hd["position"] as Vector3).x - (hb["position"] as Vector3).x) * side > 0.1:
				open += 1
	put("g4_interior", area > 0 and float(open) / maxf(1.0, area) >= OPEN_AREA and float(through) / maxf(1.0, area) <= SEE_THROUGH, "%.0f%% of the doorway open, %.0f%% see-through" % [100.0 * open / maxf(1.0, area), 100.0 * through / maxf(1.0, area)])
