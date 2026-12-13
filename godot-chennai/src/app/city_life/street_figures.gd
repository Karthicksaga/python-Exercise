extends RefCounted
## How the street's people move as drawn (the owner, 11 Dec 2026: "the NPC position is moving"). The
## AI gives each person a place and a heading 30 times a second; here their figure goes there on its
## own feet: never faster than a run, never sideways on a standing pose, never round to a new heading
## in one frame. Whatever moves someone (their walk, a step aside, a blow) is walked, facing the way
## they go; the gait follows how fast the figure really moves.
##
## It also holds the bodies of the people beside the player (`Crowd bodies`): the player on foot is
## stopped by a person standing there and goes round, so nobody has to be pushed out of the way.

## Fastest a figure is moved to where its person is, m/s (more for one who runs); further off than
## JUMP they are put there (a person put somewhere else by the AI, out of sight).
const TOP := 3.4
const JUMP := 3.0
const TURN := 6.0
## A figure this near in front of its person does not step back to them (metres).
const SETTLE := 0.06
## Slower than this a figure stands; at least as fast as LEAVE it starts to walk.
const STANDS := 0.12
const LEAVE := 0.28
## Moving this far off the heading (radians) they turn the way they go; straight back is stepped back.
const OFF_LINE := 0.6
const BACKWARDS := 2.3
const BACK_PACE := 1.7
## A blow's stumble: seconds and the lean of the whole body (radians at strength 1).
const STUMBLE := 0.7
const LEAN := 0.24

const BODIES := 10
const BODY_RADIUS := 0.25
const BODY_HEIGHT := 1.6
const BODY_REACH := 2.2
## The player pushing at somebody this long is let past: they step aside.
const LET_PAST := 1.2
const ASIDE := 0.75


class Shown:
	extends RefCounted
	var pos := Vector2.ZERO
	var yaw := 0.0
	var vel := Vector2.ZERO
	var y := 0.0
	var frame := 0
	## Stumbling: seconds left, the way (world, unit), how hard, and whether off a blow from in front.
	var lean_left := 0.0
	var lean_way := Vector2.ZERO
	var lean := 0.0
	var backwards := false


var _shown: Dictionary[int, Shown] = {}
var _frame := 0
var _bodies: Array[StaticBody3D] = []
var _body_of: Dictionary[int, StaticBody3D] = {}
var _pressed: Dictionary[int, float] = {}
## People to let the player past at the next step: key -> metres to step (world). Taken by `CityLife`.
var asides: Dictionary[int, Vector2] = {}


func begin_frame() -> void:
	_frame += 1


func end_frame() -> void:
	if _frame % 120 == 0:
		for key: int in _shown.keys():
			if _shown[key].frame < _frame - 1:
				_shown.erase(key)


## Where figure `key` is drawn now (a person at `pos` facing `yaw`, pacing `pace` m/s).
func move(key: int, pos: Vector2, yaw: float, pace: float, dt: float) -> Shown:
	var s: Shown = _shown.get(key)
	if s == null:
		s = Shown.new()
		_shown[key] = s
		s.frame = -10
	if s.frame < _frame - 1 or s.pos.distance_squared_to(pos) > JUMP * JUMP or dt <= 0.0:
		if s.frame != _frame:
			s.pos = pos
			s.yaw = yaw
			s.vel = Vector2.ZERO
			s.frame = _frame
		return s
	s.frame = _frame
	var off_by := pos - s.pos
	if off_by.length_squared() < SETTLE * SETTLE and off_by.dot(Vector2(-sin(s.yaw), -cos(s.yaw))) < 0.0:
		# Drawn a little ahead of somebody who has just stopped (the AI's next step tells): they wait
		# there, rather than tremble back and on again.
		off_by = Vector2.ZERO
	var step := off_by.limit_length(maxf(TOP, pace * 1.5) * dt)
	s.vel = s.vel.lerp(step / dt, 1.0 - exp(-14.0 * dt))
	s.pos += step
	s.lean_left = maxf(0.0, s.lean_left - dt)
	var want := yaw
	var speed := s.vel.length()
	if speed > LEAVE and s.lean_left <= 0.0:
		var way := atan2(-s.vel.x, -s.vel.y)
		var off := absf(angle_difference(yaw, way))
		if off > OFF_LINE and not (off > BACKWARDS and speed < BACK_PACE):
			want = way
	s.yaw = rotate_toward(s.yaw, want, TURN * dt)
	return s


## Places `fig` at scene point `at` as `s` is drawn, and plays its gait (`rest` standing still).
func draw(fig: PersonView, s: Shown, at: Vector3, rest: StringName, phase: float) -> void:
	s.y = at.y
	var basis := Basis(Vector3.UP, s.yaw)
	if s.lean_left > 0.0:
		var u := 1.0 - s.lean_left / STUMBLE
		var axis := Vector3.UP.cross(Vector3(s.lean_way.x, 0.0, s.lean_way.y)).normalized()
		basis = Basis(axis, LEAN * s.lean * sin(PI * sqrt(u))) * basis
	fig.global_transform = Transform3D(basis, at)
	var speed := s.vel.length()
	if s.lean_left > 0.0 and s.backwards:
		# Rocked back on the heels: the hit clip has the legs.
		fig.play(rest, 0.0, phase)
	elif speed > fig.run_from():
		fig.play(&"run", speed, phase)
	elif speed > (STANDS if fig.clip == &"walk" or fig.clip == &"run" else LEAVE):
		fig.play(&"walk", speed, phase)
	else:
		fig.play(rest, 0.0, phase)


## Figure `key` is struck: it stumbles along `way` (world, unit), `strength` hard.
func stumble(key: int, way: Vector2, strength: float) -> void:
	var s: Shown = _shown.get(key)
	if s == null or way == Vector2.ZERO:
		return
	s.lean_left = STUMBLE
	s.lean_way = way
	s.lean = strength
	s.backwards = way.dot(Vector2(-sin(s.yaw), -cos(s.yaw))) < 0.45


## Whether figure `key` is drawn this frame, and how.
func shown(key: int) -> Shown:
	var s: Shown = _shown.get(key)
	return s if s != null and s.frame >= _frame - 1 else null


## The bodies of the people beside the player `player` (null: none are solid), under `holder`.
func hold_bodies(holder: Node3D, player: PlayerController, dt: float) -> void:
	var want: Dictionary[int, bool] = {}
	if player != null and player.is_solid() and player.vehicle == null:
		player.collision_mask |= PhysicsLayers.BYSTANDERS
		var me := WorldOrigin.to_world(player.global_position)
		var touched: Dictionary[int, bool] = {}
		for i in player.get_slide_collision_count():
			var met := player.get_slide_collision(i).get_collider()
			if met is StaticBody3D and (met as StaticBody3D).has_meta(&"person"):
				touched[int((met as StaticBody3D).get_meta(&"person"))] = true
		for key: int in _shown:
			var s := _shown[key]
			if s.frame < _frame - 1 or absf(s.y - player.global_position.y) > 1.2:
				continue
			var d := s.pos.distance_to(me)
			# Never made solid round the player: only once they are apart.
			if d < BODY_REACH and (_body_of.has(key) or d > PlayerController.RADIUS + BODY_RADIUS):
				want[key] = true
		for key: int in _pressed.keys():
			if not touched.has(key):
				_pressed.erase(key)
		for key: int in touched:
			_pressed[key] = float(_pressed.get(key, 0.0)) + dt
			if _pressed[key] > LET_PAST and _shown.has(key):
				_pressed.erase(key)
				var to := _shown[key].pos - me
				var side := Vector2(-to.y, to.x).normalized()
				asides[key] = (side if side.dot(Vector2(player.velocity.x, player.velocity.z)) <= 0.0 else -side) * ASIDE
	for key: int in _body_of.keys():
		if not want.has(key):
			var b := _body_of[key]
			_body_of.erase(key)
			b.collision_layer = 0
			_bodies.append(b)
	for key: int in want:
		var b: StaticBody3D = _body_of.get(key)
		if b == null:
			if _body_of.size() >= BODIES:
				continue
			b = _bodies.pop_back() if not _bodies.is_empty() else _make_body(holder)
			b.set_meta(&"person", key)
			_body_of[key] = b
		var s := _shown[key]
		b.global_position = WorldOrigin.to_scene(s.pos, s.y + BODY_HEIGHT * 0.5)
		b.collision_layer = PhysicsLayers.BYSTANDERS


func _make_body(holder: Node3D) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = "Bystander"
	b.collision_layer = 0
	b.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = BODY_RADIUS
	shape.height = BODY_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	b.add_child(col)
	holder.add_child(b)
	return b
