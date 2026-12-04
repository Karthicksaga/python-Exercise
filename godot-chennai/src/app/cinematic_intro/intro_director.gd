class_name IntroDirector
extends Node
## Runs the opening film's camera (decision G-985) from an `IntroTimeline`: one camera, one
## continuous move. DARK (nothing to film yet) → GLIDE (the crane down the street) → HOLD (the slow
## drift the title menu sits on) → SETTLE (the ease into the follow camera behind the player) →
## DONE, the frame the follow camera takes over and `handed_off` is emitted.
##
## Its own `Camera3D` with a handheld wobble (`IntroTimeline.shake`, none with reduced motion),
## depth of field only where the preset and the renderer allow it (High, not Compatibility), and
## the time of day of the film (`hour()`, the wiring sets the clock). It loads nothing and builds
## nothing: a frame is a few dozen arithmetic operations (`stats`).

signal handed_off

## Seconds a skip's dip through black takes (out and back).
const DIP := 0.45
## Depth of field on High: things beyond this many metres soften (the crane looks down the street).
const DOF_FAR := 70.0
const DOF_TRANSITION := 60.0
const DOF_AMOUNT := 0.05

var timeline: IntroTimeline
var camera: Camera3D
## The start in world metres, the street's heading, the feet's scene height.
var anchor: Vector2 = Vector2.ZERO
var heading: float = 0.0
var feet_height: float = 0.0
var phase: int = IntroTimeline.Phase.DARK
## Seconds in the current phase, and since the film began.
var phase_time: float = 0.0
var film_time: float = 0.0
## Depth of field on (High, and a renderer that draws it).
var depth_of_field: bool = false
## The camera the settle ends on (the follow camera behind the player).
var follow: Camera3D = null
## Main-thread script time of the director's frame (µs).
var stats: Dictionary = {"steps": 0, "total_usec": 0, "max_usec": 0}
## The black of a skip's dip, 0..1 (the overlay draws it).
var dip: float = 0.0

var _attributes: CameraAttributesPractical
var _settle_from: Transform3D
var _settle_fov: float = 50.0
var _glide_u: float = 0.0
var _hold_time: float = 0.0
var _dip_time: float = -1.0


static func make(film: IntroTimeline) -> IntroDirector:
	var d := IntroDirector.new()
	d.name = "IntroDirector"
	d.timeline = film
	return d


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "IntroCamera"
	camera.near = 0.3
	camera.far = 900.0
	camera.fov = IntroTimeline.FOV_GLIDE
	_attributes = CameraAttributesPractical.new()
	camera.attributes = _attributes
	add_child(camera)
	camera.add_to_group(WorldOrigin.GROUP)
	set_process(false)


## The film can start: the streets round `point` (world metres) are in, the street runs along
## `yaw` (0 looks north), the player's feet are at scene height `feet`. The camera takes over.
func begin_glide(point: Vector2, yaw: float, feet: float) -> void:
	anchor = point
	heading = yaw
	feet_height = feet
	_enter(IntroTimeline.Phase.GLIDE if timeline.glide > 0.0 else IntroTimeline.Phase.HOLD)
	_attributes.dof_blur_far_enabled = depth_of_field
	_attributes.dof_blur_far_distance = DOF_FAR
	_attributes.dof_blur_far_transition = DOF_TRANSITION
	_attributes.dof_blur_amount = DOF_AMOUNT
	_place()
	camera.make_current()
	set_process(true)


## The player asked to skip: the crane cuts (through a short dip to black) to the hold; the
## settle ends at once. Returns true when something was skipped.
func skip() -> bool:
	match phase:
		IntroTimeline.Phase.GLIDE:
			_dip_time = 0.0
			return true
		IntroTimeline.Phase.SETTLE:
			phase_time = timeline.settle
			step(0.0)
			return true
	return false


## CONTINUE or NEW GAME: ease from where the camera is to `target` (the follow camera).
func begin_settle(target: Camera3D) -> void:
	if phase == IntroTimeline.Phase.SETTLE or phase == IntroTimeline.Phase.DONE:
		return
	follow = target
	_settle_from = camera.global_transform
	_settle_fov = camera.fov
	_dip_time = -1.0
	dip = 0.0
	_enter(IntroTimeline.Phase.SETTLE)
	set_process(true)


func is_settling() -> bool:
	return phase == IntroTimeline.Phase.SETTLE


func is_done() -> bool:
	return phase == IntroTimeline.Phase.DONE


func phase_name() -> StringName:
	return IntroTimeline.PHASE_NAMES[phase]


## The glide's progress 0..1 (1 from the hold on).
func glide_progress() -> float:
	return _glide_u


func hold_time() -> float:
	return _hold_time


## The hour the film shows now.
func hour() -> float:
	return timeline.hour_at(_glide_u, _hold_time)


func _process(dt: float) -> void:
	step(dt)


## One frame of the film. `dt` is the frame's time, capped so a slow frame slows the film instead
## of making it jump.
func step(frame_dt: float) -> void:
	var started := Time.get_ticks_usec()
	var dt := minf(frame_dt, 1.0 / 15.0)
	film_time += dt
	phase_time += dt
	_advance_dip(dt)
	match phase:
		IntroTimeline.Phase.GLIDE:
			_glide_u = clampf(phase_time / maxf(timeline.glide, 0.001), 0.0, 1.0)
			if _glide_u >= 1.0:
				_enter(IntroTimeline.Phase.HOLD)
		IntroTimeline.Phase.HOLD:
			_glide_u = 1.0
			_hold_time = phase_time
	if phase == IntroTimeline.Phase.SETTLE:
		_settle()
	elif phase != IntroTimeline.Phase.DONE and phase != IntroTimeline.Phase.DARK:
		_place()
	var spent := Time.get_ticks_usec() - started
	stats["steps"] = int(stats["steps"]) + 1
	stats["total_usec"] = int(stats["total_usec"]) + spent
	stats["max_usec"] = maxi(int(stats["max_usec"]), spent)
	if spent > 2000:
		stats["over_2ms"] = int(stats.get("over_2ms", 0)) + 1


func _enter(next: int) -> void:
	phase = next
	phase_time = 0.0
	if next == IntroTimeline.Phase.HOLD:
		_glide_u = 1.0


## A skip's dip: black comes up over the first half; at its darkest the crane jumps to the hold.
func _advance_dip(dt: float) -> void:
	if _dip_time < 0.0:
		dip = 0.0
		return
	_dip_time += dt
	var half := DIP * 0.5
	if _dip_time >= half and phase == IntroTimeline.Phase.GLIDE:
		_enter(IntroTimeline.Phase.HOLD)
	dip = clampf(_dip_time / half, 0.0, 1.0) if _dip_time < half else clampf(1.0 - (_dip_time - half) / half, 0.0, 1.0)
	if _dip_time >= DIP:
		_dip_time = -1.0
		dip = 0.0


## The camera on the glide or the hold, with the handheld wobble.
func current_pose() -> Dictionary:
	if phase == IntroTimeline.Phase.GLIDE:
		return timeline.glide_pose(_glide_u)
	return timeline.hold_pose(_hold_time)


func _place() -> void:
	var pose := current_pose()
	var points := IntroTimeline.world_pose(anchor, heading, pose)
	var eye := WorldOrigin.to_scene(Vector2(points[0].x, points[0].z), feet_height + points[0].y)
	var look := WorldOrigin.to_scene(Vector2(points[1].x, points[1].z), feet_height + points[1].y)
	if eye.distance_to(look) < 0.01:
		return
	var amount := 1.0 if phase == IntroTimeline.Phase.GLIDE else 0.7
	_apply(Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye), timeline.shake(film_time, amount), timeline.fov_at(_glide_u))
	_set_dof(depth_of_field, DOF_AMOUNT)


## The settle: position and turn ease together from where the camera was to the follow camera;
## the wobble and the depth of field fade out; on the last frame the follow camera takes over.
func _settle() -> void:
	var target := follow.global_transform if follow != null and is_instance_valid(follow) else _settle_from
	var target_fov := follow.fov if follow != null and is_instance_valid(follow) else _settle_fov
	var u := 1.0 if timeline.settle <= 0.0 else clampf(phase_time / timeline.settle, 0.0, 1.0)
	if u >= 1.0:
		camera.global_transform = target
		camera.fov = target_fov
		_set_dof(false, 0.0)
		phase = IntroTimeline.Phase.DONE
		phase_time = 0.0
		set_process(false)
		if follow != null and is_instance_valid(follow):
			follow.make_current()
		handed_off.emit()
		return
	var e := IntroTimeline.ease(u)
	var from_q := _settle_from.basis.get_rotation_quaternion()
	var to_q := target.basis.get_rotation_quaternion()
	var origin := _settle_from.origin.lerp(target.origin, e)
	_apply(Transform3D(Basis(from_q.slerp(to_q, e)), origin), timeline.shake(film_time, 0.7 * (1.0 - e)), lerpf(_settle_fov, target_fov, e))
	_set_dof(depth_of_field and e < 0.98, DOF_AMOUNT * (1.0 - e))


## One transform write a frame (the wobble turns the basis in the camera's own frame first), and the
## field of view only when it changed: each write is a call into the renderer.
func _apply(xform: Transform3D, wobble: Vector2, fov: float) -> void:
	var b := xform.basis
	if wobble != Vector2.ZERO:
		b = b * Basis(Vector3.UP, wobble.x) * Basis(Vector3.RIGHT, wobble.y)
	camera.global_transform = Transform3D(b, xform.origin)
	if absf(camera.fov - fov) > 0.001:
		camera.fov = fov


## Depth of field, written only when it changes (and never where it is off).
func _set_dof(on: bool, amount: float) -> void:
	if _attributes.dof_blur_far_enabled != on:
		_attributes.dof_blur_far_enabled = on
	if on and absf(_attributes.dof_blur_amount - amount) > 0.001:
		_attributes.dof_blur_amount = amount
