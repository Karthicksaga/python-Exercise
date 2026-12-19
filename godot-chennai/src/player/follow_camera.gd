class_name FollowCamera
extends Node3D
## Third-person orbit camera that also chases vehicles (port of the Three.js `FollowCamera`
## with the chase-camera rules of `chennai-game-design` §5 and MIGRATION_PROMPT §10; G-65).
##
## - Drag to look: `look(dx, dy)` in UI units turns yaw and pitch (pitch clamped).
## - Follows a target's feet smoothly (frame-rate independent, `1 - exp(-rate * dt)`), snapping
##   on the first step and after a jump of more than 8 m (respawn, teleport).
## - Looks ahead along the target's velocity, more the faster it goes (on foot a little, in a
##   vehicle up to 7 m), eased so a sudden stop glides back; faded out while the player looks
##   around.
## - Collision: a sphere is swept from the focus towards the camera. A wall or anything thick
##   pulls the camera in at once (never inside or behind geometry); a thin obstacle (a pole, a
##   person) the camera could see past eases it in slowly instead of snapping, and it eases back
##   out when the view clears. Either way the camera is never left inside a collider.
## - `chase(...)` each step while driving: swing behind the direction of travel, pull back and
##   widen a little with speed.
##
## - Shake on impacts (`add_trauma`, `game-feel` trauma, G-274): the lens is offset and rolled by
##   trauma² so taps barely move it and crashes punch; trauma decays to 0 in 1/`SHAKE_DECAY` s.
##   Visual only (never moves the rig or the probe), and `shake_strength` 0 (reduced motion)
##   turns it off.
##
## Runs in the physics step after the target has moved (`process_physics_priority`), so
## following a 60 Hz body never jitters (TD-6).

## Radians per UI unit dragged (the Three.js value per CSS pixel).
const SENSITIVITY := 0.0055
const MIN_PITCH := -0.2
const MAX_PITCH := 1.15
## Distance behind a person on foot, metres, and the closest it comes.
## MIN_DISTANCE 0.9→1.6: prevents the camera from diving into the player's back
## when a wall is directly behind the player (the probe sphere was clipping the body).
const DISTANCE := 5.6
const MIN_DISTANCE := 1.6
## The closest a wall brings it, and how much it rises per metre nearer than MIN_DISTANCE (it then
## looks down over the person's head; the figure is hidden only nearer than HIDE_TARGET_DISTANCE).
const WALL_MIN := 0.35
const WALL_LIFT := 1.1
var _lift := 0.0
## On foot, if a wall pinches the camera closer than this (m), hide the player's figure so the
## near plane never clips inside the player's skull/eyes.
const HIDE_TARGET_DISTANCE := 1.15
## Height above the feet that the camera looks at (about the shoulders).
## LOOK_HEIGHT 1.5→1.65: raises the focus above the shoulder blades so at min distance
## the view is still above the collar, not into the torso.
const LOOK_HEIGHT := 1.65
const FOLLOW_RATE := 14.0
const SNAP_DISTANCE := 8.0
## Look-ahead: seconds of travel ahead on foot and in a vehicle, at most this far, eased at this rate.
const LEAD_TIME_FOOT := 0.15
const LEAD_TIME_CHASE := 0.3
const MAX_LEAD := 7.0
const LEAD_RATE := 2.5
## After the player drags the view, no trailing and no look-ahead for this long, seconds.
const LOOK_HOLD := 1.5
## Chase: extra distance (m) and field of view (degrees) at top speed; trail travel above this (m/s).
const SPEED_REACH := 1.4
const SPEED_FOV := 7.0
const TRAVEL_TRAIL_FROM := 3.0
const TRAIL_RATE := 2.6
## Collision: probe radius (larger than the near plane's half size), gap kept from a hit, metres.
const PROBE_RADIUS := 0.28
const MARGIN := 0.15
## An obstacle along the view thinner than this is a pole or a person, not a wall, metres.
const THIN := 0.8
## Half the width an obstacle must have across the view to count as a wall, metres (`_wide`).
const WIDE := 0.7
## Easing in front of a thin obstacle and back out when the view clears, per second.
const EASE_IN_THIN := 2.5
const EASE_OUT := 4.0
const BASE_FOV := 60.0
## Physics layers that block the view (world, people, vehicles; not the player).
const VIEW_MASK := 1 | 4 | 8

## Heading: 0 looks towards -Z (north). The camera sits behind the focus.
var yaw: float = 0.0
var pitch: float = 0.32
## How far behind the target the camera wants to be (vehicles set more).
var reach: float = DISTANCE
## The followed body (its feet are its origin) and bodies the view ignores.
var target: Node3D = null
var exclude: Array[RID] = []
## Current distance from the focus, metres.
var distance: float = DISTANCE
## Why the camera is in, for tests: &"clear", &"thin" or &"wall".
var blocked: StringName = &"clear"
var camera: Camera3D = null
var _focus: Vector3 = Vector3.ZERO
var _lead: Vector3 = Vector3.ZERO
var _pace: float = 0.0
var _since_look: float = 10.0
var _primed: bool = false
var _last_target: Vector3 = Vector3.ZERO
var _velocity: Vector3 = Vector3.ZERO
var _chasing: Dictionary = {}
var _probe: SphereShape3D = SphereShape3D.new()
var _eye_probe: SphereShape3D = SphereShape3D.new()
var _hidden_figure: Node3D = null
## 0..1: how far the chase view has risen to look at the ground behind a reversing vehicle.
var _reverse_k: float = 0.0
const FOV_PUNCH_DECAY := 18.0
var _fov_punch: float = 0.0

## Aiming a gun (G-1031): 0 the orbit, 1 over the right shoulder, closer, a little narrower and kept
## near level, so the crosshair at the screen's centre looks past the player at what they aim at.
## Set each step by the fight; eased at AIM_RATE. On foot only.
var aim_mode: float = 0.0
const AIM_SHOULDER := 0.62
const AIM_REACH := 3.3
const AIM_FOV := 6.0
## While aiming the view looks down at most this much (radians): the crosshair stays on the street
## ahead, not the ground at the player's feet.
const AIM_PITCH_MAX := 0.05
const AIM_RATE := 10.0
## The look is this much as fast at full aim (G-1342: a thumb can hold the crosshair on someone).
const AIM_LOOK_SCALE := 0.55
## Recoil: the view kicks up (radians) and settles at RECOIL_RATE (1/s); none with shake off.
const RECOIL_RATE := 12.0
const RECOIL_MAX := 0.2
var _aim_k: float = 0.0
var _recoil: float = 0.0
## Where the camera orbits this step: the focus, moved over the shoulder while aiming.
var _pivot: Vector3 = Vector3.ZERO


## How far into the aiming view the camera is, 0..1.
func aim_amount() -> float:
	return _aim_k


## A gun's kick: the view tips up by `radians` and eases back.
func add_recoil(radians: float) -> void:
	if shake_strength <= 0.0:
		return
	_recoil = minf(RECOIL_MAX, _recoil + maxf(0.0, radians) * _shake_k())


## Aim assist (G-1031): eases the heading towards `target_yaw` at `rate` (1/s), unless the player has
## dragged the view in the last moment (their aim wins).
func assist_yaw(target_yaw: float, rate: float, dt: float) -> void:
	if _since_look < 0.35:
		return
	yaw += wrapf(target_yaw - yaw, -PI, PI) * (1.0 - exp(-rate * dt))

## Driving views (G-605, the owner's Marina prototype): CAMERA cycles Chase, Bonnet, Helmet
## (two-wheelers only) and Top-down. Only while chasing a vehicle; on foot the camera is always
## the orbit. Reversing (`rear`) turns the eye views round (a reversing camera); the chase view does
## not swing round on its own any more (owner, 28 Nov 2026: only the LOOK BACK hold turns it), it
## rises and looks down at the ground behind the vehicle instead (`REVERSE_RISE`).
const VIEW_CHASE := &"chase"
const VIEW_BONNET := &"bonnet"
const VIEW_HELMET := &"helmet"
const VIEW_TOP := &"top"
## The driver's view (G-1100): at the driver's eyes inside the vehicle, the player's own body,
## arms and hands on the wheel or bars in sight, the head hidden; offered on every vehicle.
const VIEW_DRIVER := &"driver"
const VIEWS: Array[StringName] = [&"chase", &"driver", &"bonnet", &"helmet", &"top"]
## Reversing faster than this (m/s) turns the view round; it turns back above REAR_OFF forwards.
const REAR_ON := 0.8
const REAR_OFF := 0.3
## Chase view while reversing: the camera climbs this much pitch (radians) and aims this far
## behind the vehicle and this far down, eased in and out at REVERSE_RATE per second.
const REVERSE_RISE := 0.38
const REVERSE_AIM_BACK := 2.0
const REVERSE_AIM_DOWN := 1.0
const REVERSE_RATE := 3.0
## Top-down: height above the vehicle (m) at rest, more with speed, and the gap behind it.
const TOP_HEIGHT := 24.0
const TOP_SPEED_HEIGHT := 10.0
const TOP_BACK := 6.0
## Eye heights above the driver's hips (m): a car's bonnet view sits forward of the driver.
const EYE_ABOVE_HIPS := 0.72
const BONNET_FORWARD := 1.1
const HELMET_ROLL := 0.18
## Eye views inside the body (G-750, the video review: on an auto rickshaw the bonnet eye sat
## 0.2 m ahead of the chassis, so nosing into a bus put the camera inside the bus): the bonnet eye
## stays this far behind the body's front face; looking back in the bonnet view, the eye moves to
## this far behind the rear face (a reversing camera; from the front it looked back through the
## vehicle's own cabin, which filled the screen while reversing). Metres.
const BONNET_INSET := 0.35
const REAR_EYE_OUT := 0.3
## An eye found inside something else (a wall, another vehicle) is pulled towards the driver's
## head in steps this long, at most this many.
const EYE_PULL_STEP := 0.15
const EYE_PULL_TRIES := 16
## Mouse-wheel zoom (desktop): a multiplier on the follow distance.
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.8
const ZOOM_STEP := 1.12

var view: StringName = VIEW_CHASE
## The vehicle's driver hips in the chassis frame (from `VehicleType.driver`), for the eye views.
var driver_seat: Vector3 = Vector3(0.0, 0.6, 0.0)
var two_wheeler: bool = false
## The seated rider's figure: hidden in the helmet view, whose eye is inside its head.
var rider_figure: Node3D = null
## Looking back because the vehicle reverses (all views but top-down).
var rear: bool = false
var auto_rear: bool = true
## The gear the driver has engaged, when the composition root knows it: 1 reverse, 0 a forward
## gear, -1 unknown (the speed alone decides). In a forward gear a vehicle bouncing back off a
## wall is not reversing, and the view stays ahead (G-750: in the video it flipped back and forth
## at every bump against a road-works barricade).
var reverse_gear: int = -1
## The driven body's extent in its own frame (the union of its chassis boxes), for the eye views;
## an empty box: unknown (the eyes are placed from the seat alone).
var body_box: AABB = AABB()
## The bonnet view's eyes in the chassis frame and its near plane, measured on the vehicle by the
## composition root (`BonnetView`); NAN: the old place ahead of the driver.
var bonnet_eye: Vector3 = Vector3(NAN, 0.0, 0.0)
var bonnet_near: float = BASE_NEAR
## Held LOOK BACK while driving (G-725): set each step by the composition root.
var look_back: bool = false
var _looked_back: bool = false
## Follow-distance multiplier (mouse wheel); 1 on phones.
var zoom: float = 1.0
var _view_heading: float = 0.0
var _view_roll: float = 0.0

## The driver's view (G-1100), set by the composition root for the vehicle driven: the node whose
## frame carries the eyes (the vehicle's drawn model, so a two-wheeler's bank and a dented body's
## sag are felt), the eyes in that frame, the lens, the look stick's reach (yaw either way, pitch up
## and down, radians), the resting tilt down, the share of the frame's roll kept, and the near plane.
var driver_frame: Node3D = null
var driver_eye: Vector3 = Vector3(0.0, 1.2, 0.0)
var driver_fov: float = 70.0
var driver_yaw_limit: float = 1.4
var driver_pitch_up: float = 0.35
var driver_pitch_down: float = 0.55
var driver_tilt: float = 0.07
var driver_roll_share: float = 0.0
var driver_near: float = 0.05
## A two-wheeler's bank is shared from this speed, fully from the next (m/s, G-1145).
const DRIVER_BANK_FROM := 1.0
const DRIVER_BANK_FULL := 4.0
## The head turned by the look stick in the driver's view (yaw, pitch; radians), eased back ahead
## after LOOK_HOLD without a drag; and how far round the head is turned to look back (0..1).
var driver_look: Vector2 = Vector2.ZERO
var _driver_back: float = 0.0
## The near plane outside the driver's view.
const BASE_NEAR := 0.35
## How fast the head comes back ahead (1/s), and turns round to look back.
const DRIVER_RECENTRE := 2.0
const DRIVER_BACK_RATE := 9.0
## Looking back from the driver's seat turns the head this far (radians; the rest of the half turn
## is the shoulders, which the figure's seat pose does).
const DRIVER_BACK_TURN := 2.7


## The views a vehicle offers: Helmet only on a two-wheeler.
static func views_for(on_two_wheels: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	for v: StringName in VIEWS:
		if v != VIEW_HELMET or on_two_wheels:
			out.append(v)
	return out


## Sets the view (one this vehicle offers, else Chase).
func set_view(v: StringName) -> void:
	_restore_target_figure()
	view = v if views_for(two_wheeler).has(v) else VIEW_CHASE
	driver_look = Vector2.ZERO
	_driver_back = 0.0
	if view != VIEW_DRIVER:
		_driver_off()
	_primed = false


## True while the driver's view is drawn (the view chosen and a vehicle chased this step).
func in_driver_view() -> bool:
	return view == VIEW_DRIVER and _driver_on


var _driver_on: bool = false


## Out of the driver's view: the usual near plane and the rider's head back.
func _driver_off() -> void:
	if not _driver_on:
		return
	_driver_on = false
	camera.near = BASE_NEAR
	if rider_figure != null and is_instance_valid(rider_figure):
		var fig := rider_figure as HumanFigure
		if fig != null:
			fig.set_head_hidden(false)


## CAMERA: the next view this vehicle offers; returns it.
func cycle_view() -> StringName:
	var list := views_for(two_wheeler)
	var i := list.find(view)
	set_view(list[(i + 1) % list.size()])
	return view


## Mouse wheel: `steps` > 0 pulls the camera in, < 0 out.
func zoom_by(steps: float) -> void:
	zoom = clampf(zoom / pow(ZOOM_STEP, steps), ZOOM_MIN, ZOOM_MAX)


## Trauma lost per second; the lens offset (metres) and roll (radians) at full trauma.
const SHAKE_DECAY := 1.6
const SHAKE_OFFSET := 0.16
const SHAKE_ROLL := 0.04
## 0..1 how hard the camera is shaking (impacts add to it).
var trauma: float = 0.0
## The player's shake setting: 1 full, 0 off (reduced motion).
var shake_strength: float = 1.0
var _shake_clock: float = 0.0


func _init() -> void:
	top_level = true
	process_physics_priority = 100
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = BASE_FOV
	camera.near = 0.35
	camera.far = 750.0
	add_child(camera)
	_probe.radius = PROBE_RADIUS


## Follows `body` (a CharacterBody3D or any physics body: its own collider is ignored).
func follow(body: Node3D) -> void:
	_restore_target_figure()
	target = body
	exclude.clear()
	var co := body as CollisionObject3D
	if co != null:
		exclude.append(co.get_rid())
	_primed = false


func _set_target_figure_hidden(hide_figure: bool) -> void:
	if hide_figure:
		if _hidden_figure != null or target == null:
			return
		_hide_figure(_target_figure())
	else:
		_restore_target_figure()


## The followed body's own figure (a person on foot), or null (a vehicle has none).
func _target_figure() -> Node3D:
	var value: Variant = target.get(&"figure")
	return value as Node3D if value is Node3D else null


func _hide_figure(fig: Node3D) -> void:
	if _hidden_figure == null and fig != null and fig.visible:
		fig.visible = false
		_hidden_figure = fig


func _restore_target_figure() -> void:
	if _hidden_figure != null and is_instance_valid(_hidden_figure):
		_hidden_figure.visible = true
	_hidden_figure = null


## Applies a drag of (dx, dy) UI units: right turns the view right, down tilts it up.
func look(dx: float, dy: float) -> void:
	if dx != 0.0 or dy != 0.0:
		_since_look = 0.0
	if view == VIEW_DRIVER and _driver_on:
		# The driver's head turns within its reach; drag down looks down, as the orbit's drag down
		# tips the view down. The chase view's heading is left where it was.
		driver_look.x = clampf(driver_look.x - dx * SENSITIVITY, -driver_yaw_limit, driver_yaw_limit)
		driver_look.y = clampf(driver_look.y - dy * SENSITIVITY, -driver_pitch_down, driver_pitch_up)
		return
	# Slower while aiming a gun (G-1342), so a drag can settle the crosshair on someone.
	var k := lerpf(1.0, AIM_LOOK_SCALE, _aim_k)
	yaw -= dx * SENSITIVITY * k
	pitch = clampf(pitch + dy * SENSITIVITY * k, MIN_PITCH, MAX_PITCH)


## An impact: adds to the trauma (hits add, they don't reset), at most 1.
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + maxf(0.0, amount), 0.0, 1.0)


## Brief FOV kick on heavy combat hits (snaps in, decays smoothly).
func add_hit_punch(degrees: float) -> void:
	if shake_strength <= 0.0:
		return
	_fov_punch = clampf(_fov_punch + maxf(0.0, degrees), 0.0, 6.0)


## How much of a shake shows: the wiring's `shake_strength` (0 with reduced motion) times the
## player's Screen shake setting (`CameraSettings`, G-1206).
func _shake_k() -> float:
	return clampf(shake_strength, 0.0, 1.0) * CameraSettings.shared().shake_k()


## The lens offset now (metres, x right and y up): 0 at rest.
func shake_offset() -> Vector2:
	return Vector2(camera.h_offset, camera.v_offset)


func _shake(dt: float) -> void:
	if trauma <= 0.0 and camera.h_offset == 0.0 and camera.v_offset == 0.0:
		return
	trauma = maxf(0.0, trauma - SHAKE_DECAY * dt)
	_shake_clock += dt
	var k := trauma * trauma * _shake_k()
	var t := _shake_clock
	# Three incommensurate sines per axis: noise-like, no allocation, no Noise resource.
	camera.h_offset = SHAKE_OFFSET * k * (sin(t * 37.0) * 0.6 + sin(t * 61.0 + 1.3) * 0.4)
	camera.v_offset = SHAKE_OFFSET * k * (sin(t * 43.0 + 0.7) * 0.6 + sin(t * 71.0 + 2.1) * 0.4)
	camera.rotation.z = SHAKE_ROLL * k * (sin(t * 29.0 + 2.9) * 0.7 + sin(t * 53.0) * 0.3)


## Hard cut to the target (after a respawn or a teleport).
func snap() -> void:
	_primed = false


## Chase a vehicle this step (call before the step's update, while driving): `velocity` m/s,
## `heading` the way it points (yaw), `forward_speed` along it (negative reversing).
func chase(velocity: Vector3, heading: float, forward_speed: float, top_speed: float, dt: float) -> void:
	_chasing = {"velocity": velocity, "top": top_speed, "heading": heading}
	# LOOK BACK held (G-725, pad LB or R3, key V): every view looks behind at once; let go, ahead again.
	if look_back or _looked_back:
		var first := look_back != _looked_back
		_looked_back = look_back
		if look_back:
			rear = true
			yaw = heading + PI
			return
		if first:
			rear = false
			yaw = heading
			_since_look = LOOK_HOLD
	if forward_speed < -REAR_ON and auto_rear and reverse_gear != 0:
		rear = true
	elif forward_speed > REAR_OFF or not auto_rear or reverse_gear == 0:
		rear = false
	if (absf(forward_speed) <= 1.5 and not rear) or _since_look < LOOK_HOLD:
		return
	# Forwards at speed, follow the travel so a drift shows the car sliding; else the nose.
	# Reversing: the camera stays behind the vehicle (no swing round), see `update`.
	var travel := atan2(-velocity.x, -velocity.z) if forward_speed > TRAVEL_TRAIL_FROM else heading
	yaw += wrapf(travel - yaw, -PI, PI) * minf(1.0, dt * TRAIL_RATE)


func _physics_process(dt: float) -> void:
	if target != null and target.is_inside_tree():
		update(dt)


## The unit vector from the focus to the camera.
func direction() -> Vector3:
	var p := minf(pitch + REVERSE_RISE * _reverse_k, 1.3)
	if _aim_k > 0.0:
		p = lerpf(p, minf(p, AIM_PITCH_MAX), _aim_k)
	return Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p))


func focus() -> Vector3:
	return _focus


func update(dt: float) -> void:
	_since_look += dt
	var chase_now := _chasing
	_chasing = {}
	var feet := target.global_position
	var aim := feet + Vector3(0.0, LOOK_HEIGHT, 0.0)
	var snapping := not _primed or Vector2(feet.x - _focus.x, feet.z - _focus.z).length() > SNAP_DISTANCE
	if snapping:
		_focus = aim
		_lead = Vector3.ZERO
		_velocity = Vector3.ZERO
		distance = reach
	else:
		var follow_k := 1.0 - exp(-FOLLOW_RATE * CameraSettings.shared().follow_k() * dt)
		# A vehicle's height is followed more softly, so suspension bumps don't shake the view.
		var follow_y := 1.0 - exp(-5.0 * dt) if not chase_now.is_empty() else follow_k
		_focus.x += (aim.x - _focus.x) * follow_k
		_focus.z += (aim.z - _focus.z) * follow_k
		_focus.y += (aim.y - _focus.y) * follow_y
		if dt > 0.0:
			_velocity = (feet - _last_target) / dt
	_last_target = feet
	_primed = true

	# Look ahead along the travel; eased, and faded out while the player looks around.
	var lead := Vector3.ZERO
	var pace := 0.0
	var moving := Vector3(_velocity.x, 0.0, _velocity.z)
	if not chase_now.is_empty():
		moving = chase_now["velocity"]
		moving.y = 0.0
		pace = minf(1.0, moving.length() / maxf(1.0, float(chase_now["top"])))
	if _since_look >= LOOK_HOLD:
		lead = moving * (LEAD_TIME_FOOT if chase_now.is_empty() else LEAD_TIME_CHASE)
		if lead.length() > MAX_LEAD:
			lead = lead.normalized() * MAX_LEAD
	var ease := 1.0 if snapping else 1.0 - exp(-LEAD_RATE * dt)
	_lead += (lead - _lead) * ease
	_pace += (pace - _pace) * ease
	_fov_punch = move_toward(_fov_punch, 0.0, FOV_PUNCH_DECAY * dt)
	# Aiming (G-1031) eases in and out; only on foot.
	var aim_want := clampf(aim_mode, 0.0, 1.0) if chase_now.is_empty() else 0.0
	_aim_k = aim_want if snapping else _aim_k + (aim_want - _aim_k) * (1.0 - exp(-AIM_RATE * dt))
	if absf(_aim_k - aim_want) < 0.002:
		_aim_k = aim_want
	_recoil = maxf(0.0, _recoil - _recoil * (1.0 - exp(-RECOIL_RATE * dt)) - 0.0005)
	camera.fov = CameraSettings.shared().fov + SPEED_FOV * _pace * _pace + _fov_punch * _shake_k() - AIM_FOV * _aim_k
	if not chase_now.is_empty() and view == VIEW_DRIVER and driver_frame != null and is_instance_valid(driver_frame) and driver_frame.is_inside_tree():
		_restore_target_figure()
		_driver_update(dt, snapping, chase_now["velocity"] as Vector3)
		_shake(dt)
		return
	_driver_off()
	camera.near = bonnet_near if view == VIEW_BONNET and not chase_now.is_empty() and not rear and not is_nan(bonnet_eye.x) else BASE_NEAR
	if not chase_now.is_empty() and view != VIEW_CHASE and view != VIEW_DRIVER:
		if view == VIEW_HELMET:
			_hide_figure(rider_figure)
		else:
			_restore_target_figure()
		_view_update(dt, chase_now, snapping)
		_shake(dt)
		return
	var reversing := rear and not _looked_back and not chase_now.is_empty()
	_reverse_k += ((1.0 if reversing else 0.0) - _reverse_k) * (1.0 if snapping else 1.0 - exp(-REVERSE_RATE * dt))
	# The rider hidden by the helmet view comes back as soon as the view is not the eye any more.
	if _hidden_figure != null and _hidden_figure != _target_figure():
		_restore_target_figure()
	var want := (reach + (SPEED_REACH * _pace if not chase_now.is_empty() else 0.0)) * zoom * CameraSettings.shared().distance
	_pivot = _focus
	if _aim_k > 0.0:
		want = lerpf(want, AIM_REACH, _aim_k)
		# Over the right shoulder, but never through a wall on that side.
		var side := Vector3(cos(yaw), 0.0, -sin(yaw))
		var off := AIM_SHOULDER * _aim_k
		var side_hit := _sweep(_focus, side, off + PROBE_RADIUS)
		if side_hit >= 0.0:
			off = clampf(side_hit - PROBE_RADIUS - MARGIN, 0.0, off)
		_pivot = _focus + side * off

	var dir := direction()
	var hit := _sweep(_pivot, dir, want)
	var before_sweep := distance
	if hit < 0.0:
		blocked = &"clear"
		distance += (want - distance) * (1.0 - exp(-EASE_OUT * dt))
		distance = minf(distance, want)
	else:
		var allowed := maxf(MIN_DISTANCE, hit - MARGIN)
		var thin := _thin(dir, want, hit)
		if not thin:
			# A wall nearer than MIN_DISTANCE: in front of it, the player's figure hidden when it is
			# too near (HIDE_TARGET_DISTANCE), never behind it inside the building (17 Dec 2026).
			allowed = maxf(WALL_MIN, hit - MARGIN)
		if thin:
			# A pole or a person: ease in, don't snap; the view clears again as they pass.
			blocked = &"thin"
			if allowed < distance:
				distance += (allowed - distance) * (1.0 - exp(-EASE_IN_THIN * dt))
			else:
				distance += (allowed - distance) * (1.0 - exp(-EASE_OUT * dt))
		else:
			blocked = &"wall"
			distance = allowed if allowed < distance else distance + (allowed - distance) * (1.0 - exp(-EASE_OUT * dt))
	# Never left inside a collider, whatever the easing. While easing past a thin obstacle, stay
	# on the clear side rather than popping across its whole diameter in a single step.
	if _inside(_pivot + dir * distance):
		if blocked == &"thin" and distance < before_sweep and not _inside(_pivot + dir * before_sweep):
			distance = before_sweep
		else:
			distance = maxf(WALL_MIN, (hit if hit >= 0.0 else distance) - MARGIN)
			var tries := 0
			while _inside(_pivot + dir * distance) and distance > 0.3 and tries < 20:
				distance -= 0.1
				tries += 1
	# A wall nearer than MIN_DISTANCE behind a person on foot: the camera rises as it comes in and looks
	# down over their head, so they stay in view (never under a ceiling or a balcony above).
	var lift := 0.0
	if chase_now.is_empty() and distance < MIN_DISTANCE:
		lift = (MIN_DISTANCE - distance) * WALL_LIFT
		var up_hit := _sweep(_pivot + dir * distance, Vector3.UP, lift + PROBE_RADIUS)
		if up_hit >= 0.0:
			lift = maxf(0.0, up_hit - PROBE_RADIUS - MARGIN)
	_lift += (lift - _lift) * (1.0 if snapping else 1.0 - exp(-EASE_OUT * 2.0 * dt))
	global_position = _pivot + dir * distance + Vector3.UP * _lift
	if chase_now.is_empty():
		var near := global_position.distance_to(_pivot)
		if near < HIDE_TARGET_DISTANCE:
			_set_target_figure_hidden(true)
		elif near >= HIDE_TARGET_DISTANCE + 0.1:
			_set_target_figure_hidden(false)
	else:
		_set_target_figure_hidden(false)
	# Reversing, the look-ahead would point back past the camera and push the vehicle off the top
	# of the view (seen in the screenshots): it fades out as the view rises.
	var lead_k := (1.0 - _reverse_k) * (1.0 - _aim_k)
	var look_at_point := _pivot + Vector3(_lead.x, 0.0, _lead.z) * lead_k
	if _reverse_k > 0.0 and not chase_now.is_empty():
		# Reversing: aim at the ground just behind the vehicle (its back is towards the camera).
		var h := float(chase_now.get("heading", yaw))
		var back := Vector3(sin(h), 0.0, cos(h))
		look_at_point += (back * REVERSE_AIM_BACK + Vector3(0.0, -REVERSE_AIM_DOWN, 0.0)) * _reverse_k
	if global_position.distance_to(look_at_point) > 0.01:
		look_at(look_at_point, Vector3.UP)
	camera.rotation.x = _recoil
	if snapping:
		reset_physics_interpolation()
	_shake(dt)


## Bonnet, Helmet and Top-down: placed from the vehicle's own frame, no orbit and no sweep (the
## eye views sit inside or on the vehicle, the top view high above the street).
func _view_update(dt: float, chase_now: Dictionary, snapping: bool) -> void:
	camera.rotation.x = 0.0
	var heading := float(chase_now.get("heading", yaw))
	var k := 1.0 if snapping else 1.0 - exp(-8.0 * dt)
	var turn := wrapf(heading - _view_heading, -PI, PI)
	_view_heading = heading if snapping else _view_heading + turn * k
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	if view == VIEW_TOP:
		var up := TOP_HEIGHT + TOP_SPEED_HEIGHT * _pace
		distance = up
		blocked = &"clear"
		var smooth_fwd := Vector3(-sin(_view_heading), 0.0, -cos(_view_heading))
		global_position = _focus - smooth_fwd * TOP_BACK + Vector3(0.0, up, 0.0)
		look_at(_focus + smooth_fwd * 2.0, smooth_fwd)
		camera.rotation.z = 0.0
		if snapping:
			reset_physics_interpolation()
		return
	var seat := driver_seat
	var head := Vector3(seat.x, seat.y + EYE_ABOVE_HIPS, seat.z)
	var local := Vector3(0.0 if view == VIEW_BONNET else seat.x, head.y, seat.z - (BONNET_FORWARD if view == VIEW_BONNET else 0.0))
	if view == VIEW_BONNET and body_box.size != Vector3.ZERO:
		if rear:
			# Looking back: a reversing camera just behind the rear face, not the cabin from the front.
			local.z = body_box.end.z + REAR_EYE_OUT
		else:
			local.z = maxf(local.z, body_box.position.z + BONNET_INSET)
			if not is_nan(bonnet_eye.x):
				local = bonnet_eye
	var eye := _clear_eye(target.global_transform * local, target.global_transform * head)
	distance = 0.0
	blocked = &"clear"
	global_position = eye
	var look_dir := -forward if rear else forward
	look_at(eye + look_dir * 10.0 + Vector3(0.0, -0.6, 0.0), Vector3.UP)
	# Helmet: the view leans into the turn as a rider does.
	var lean := 0.0
	if view == VIEW_HELMET and dt > 0.0:
		lean = clampf(turn, -HELMET_ROLL, HELMET_ROLL)
	_view_roll += (lean - _view_roll) * (1.0 - exp(-6.0 * dt))
	# A positive turn is to the left, and a positive roll about FORWARD tips the view right; looking
	# back, the vehicle's left is on the view's right.
	rotate_object_local(Vector3.FORWARD, _view_roll if rear else -_view_roll)
	if snapping:
		reset_physics_interpolation()


## The driver's view (G-1100): the camera at `driver_eye` in `driver_frame` (the vehicle's model),
## facing its nose with the frame's pitch and a share of its roll, the head turned by the look stick
## within its reach and eased back ahead after LOOK_HOLD, turned round while looking back. The
## rider's head is hidden (the camera is inside it) and the near plane comes in so the hands on the
## wheel are drawn; the body, arms and hands stay visible. No sweep: the eye is inside the cabin
## (`DriverView` keeps it under the roof).
func _driver_update(dt: float, snapping: bool, velocity: Vector3) -> void:
	if not _driver_on:
		_driver_on = true
		snapping = true
	camera.near = driver_near
	camera.rotation.x = 0.0
	if rider_figure != null and is_instance_valid(rider_figure):
		var fig := rider_figure as HumanFigure
		if fig != null:
			fig.set_head_hidden(true)
	var frame := driver_frame.global_transform
	var eye := frame * driver_eye
	var b := frame.basis.orthonormalized()
	var fwd := -b.z
	var heading := atan2(-fwd.x, -fwd.z)
	var body_pitch := asin(clampf(fwd.y, -1.0, 1.0))
	# The frame's roll about its nose: the angle from the level right to its right. Only a bank in
	# motion is shared: a rider stopped on a foot keeps the head level (G-1145: the stopped
	# motorbike's view leaned with its rest on the foot).
	var level_right := Vector3(cos(heading), 0.0, -sin(heading))
	var roll := atan2(level_right.cross(b.x).dot(fwd), level_right.dot(b.x))
	roll *= smoothstep(DRIVER_BANK_FROM, DRIVER_BANK_FULL, Vector2(velocity.x, velocity.z).length())
	if _since_look >= LOOK_HOLD:
		driver_look = driver_look.lerp(Vector2.ZERO, 1.0 - exp(-DRIVER_RECENTRE * dt))
	var back_want := 1.0 if rear else 0.0
	_driver_back = back_want if snapping else _driver_back + (back_want - _driver_back) * (1.0 - exp(-DRIVER_BACK_RATE * dt))
	# Over the shoulder the seat pose turns (`Driving`): a car driver on the right looks back through
	# the cabin (left), a rider on the centre line over the right shoulder.
	var turn := driver_look.x + DRIVER_BACK_TURN * smoothstep(0.0, 1.0, _driver_back) * (1.0 if driver_eye.x > 0.05 else -1.0)
	var look_pitch := driver_look.y - driver_tilt
	var view_basis := Basis.from_euler(Vector3(body_pitch * cos(turn) + look_pitch, heading + turn, 0.0))
	view_basis = Basis(view_basis.z, -roll * driver_roll_share * cos(turn)) * view_basis
	distance = 0.0
	blocked = &"clear"
	global_transform = Transform3D(view_basis, eye)
	camera.fov = driver_fov + SPEED_FOV * 0.5 * _pace * _pace + _fov_punch * clampf(shake_strength, 0.0, 1.0)
	if snapping:
		reset_physics_interpolation()


## An eye view's place, never inside a wall or another vehicle (the followed body itself is
## excluded): pulled from `eye` towards the driver's `head` until the near plane is clear.
func _clear_eye(eye: Vector3, head: Vector3) -> Vector3:
	if not is_inside_tree() or not _eye_inside(eye):
		return eye
	var to_head := head - eye
	var steps := mini(EYE_PULL_TRIES, ceili(to_head.length() / EYE_PULL_STEP))
	for i in range(1, steps + 1):
		var p := eye + to_head * (float(i) / float(steps))
		if not _eye_inside(p):
			return p
	return head


## True when a sphere the size of the near plane at `at` overlaps a view blocker.
func _eye_inside(at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	_eye_probe.radius = camera.near * 0.6
	q.shape = _eye_probe
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = VIEW_MASK
	q.exclude = exclude
	return not space.intersect_shape(q, 1).is_empty()


## Distance along `dir` from `from` at which the probe sphere first touches a view blocker,
## or -1 when it reaches `length` clear.
func _sweep(from: Vector3, dir: Vector3, length: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = dir * length
	q.collision_mask = VIEW_MASK
	q.exclude = exclude
	var r := space.cast_motion(q)
	if r.is_empty() or r[0] >= 1.0:
		return -1.0
	return r[0] * length


## True when the obstacles between the focus and the wanted camera place are thin (seen past):
## a tree collider, or an obstacle thinner than THIN without a wall behind within THIN.
func _thin(dir: Vector3, want: float, hit: float) -> bool:
	if _is_tree_hit(dir, hit):
		return true
	if _wide(dir, hit):
		return false
	var place := _pivot + dir * want
	if _inside(place):
		return false
	var max_sweep := minf(want, hit + THIN + _probe.radius * 2.0 + 0.1)
	var probe_end := _pivot + dir * max_sweep
	if max_sweep < want and _inside(probe_end):
		return false
	var back := _sweep(probe_end, -dir, max_sweep)
	if back < 0.0:
		return true
	var exit := max_sweep - back
	return exit - hit < THIN


## True when the obstacle also stands WIDE to each side of the view's line (a wall, not a pole or a
## person). A building's wall is one face of its collider, so seen from outside it measured as thin as
## a sheet and the camera eased into the building behind the player (owner, 17 Dec 2026).
func _wide(dir: Vector3, hit: float) -> bool:
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.1:
		return false
	side = side.normalized() * WIDE
	var space := get_world_3d().direct_space_state
	var reach := hit + _probe.radius + 0.4
	for s: Vector3 in [side, -side]:
		var q := PhysicsRayQueryParameters3D.create(_pivot + s, _pivot + s + dir * reach, VIEW_MASK, exclude)
		var r := space.intersect_ray(q)
		if r.is_empty() or (r["collider"] is Node and (r["collider"] as Node).is_in_group(&"tree_collider")):
			return false
	return true


func _is_tree_hit(dir: Vector3, hit: float) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, _pivot + dir * (hit + _probe.radius + 0.05))
	q.collision_mask = VIEW_MASK
	q.exclude = exclude
	var hits := space.intersect_shape(q, 2)
	if hits.is_empty():
		return false
	for h: Dictionary in hits:
		var node := h.get("collider") as Node
		if node == null or not node.is_in_group(&"tree_collider"):
			return false
	return true


func _inside(at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = VIEW_MASK
	q.exclude = exclude
	return not space.intersect_shape(q, 1).is_empty()
