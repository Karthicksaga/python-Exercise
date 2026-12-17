class_name Fighters
extends Node3D
## The visible side of the fight (port of `apps/game/src/Fighters.ts`, G-416): a figure of the
## cast for every enemy and officer the combat rules hold, placed between the last two fixed
## steps, walking at their speed, a blow drawn when they wind up (`CombatFx.strike`), a fall when
## they go down (`PersonView.play_fall`, the knockdown API), and bullet tracers. Enemies are grown
## men of the street cast (never a child or teen: `CastPicker.is_minor`), officers the police
## people; a gang member wears a band in the gang's colour round the arm.
##
## Views are made during loading (`prepare`) and reused: nothing is instantiated in play unless
## more fighters are out than were warmed. At most `cap` figures are drawn (the nearest); the rest
## of the rules' enemies still fight (quality presets lower it: Low draws fewer).
##
## **The dead stay dead (G-1011, G-1160).** A fighter whose health reaches 0 falls (`play_fall`) and
## lies; when the rules drop it (`Combat.DOWN_TIME`, a recalled crew, a cleared group) its figure
## stays as a body where it fell for as long as the camera is within `NpcRules.BODY_GONE_BEYOND`,
## is held still (no skeleton updates once settled), and only once the camera is further away fades
## over `NpcRules.BODY_FADE` and goes back to the free views, reset (`PersonView.reset_body`):
## before G-1011 the lying view went straight back and the next officer was drawn with it, lying
## and sliding along ("police I kill sleep on the ground and move"); before G-1160 a body faded
## after 45 s with the player standing by, and the next officer (two faces in the police cast)
## read as the dead one back. At most `NpcRules.BODIES_MAX` bodies are kept; past it the one
## furthest from the camera goes first. A body never gets up.
## Civilians who fight back (G-1015) are drawn as themselves (`set_person`), on their platform's
## floor at a station (`set_floor`).

## The brawler and the third officer are the owner's own characters (G-2606); a boss stays the last, older man.
const ENEMY_CAST: PackedStringArray = ["young-man", "electrician", "delivery-rider", "brawler", "middle-aged-man"]
const POLICE_CAST: PackedStringArray = ["police-constable", "police-inspector", "police-officer"]
## Views made ahead of play per person; the police people more (up to ten officers at five stars).
const WARM := 3
const POLICE_WARM := 5
## Figures drawn at most (High); `cap` may lower it.
const CAP := 18
## Tracers drawn at once and their life, seconds.
const TRACERS := 12
const TRACER_LIFE := 0.07

var combat: Combat
var pool: PeoplePool = null
var cap: int = CAP
## Hit-stop: the figures hold their pose while true.
var frozen: bool = false
## False: no figures at all (headless rules tests on a flat ground).
var load_models: bool = true
## Ground height under a world point (scene y), or 0 when unknown.
var ground_y: Callable = Callable()
var _views: Dictionary[int, PersonView] = {}
var _free: Dictionary[String, Array] = {}
var _prev: Dictionary[int, Vector3] = {}
var _now: Dictionary[int, Vector3] = {}
var _down: Dictionary[int, bool] = {}
var _bands: Dictionary[int, MeshInstance3D] = {}
var _tracers: Array[MeshInstance3D] = []
var _tracer_life: PackedFloat32Array = PackedFloat32Array()
var _next_tracer := 0
var _band_mesh: BoxMesh = null
var _band_materials: Dictionary[int, StandardMaterial3D] = {}
## Physics frames since the last fixed step (interpolation).
var _since := 0.0
var _step_dt := 1.0 / 60.0
## The pace and heading each fighter is drawn with, eased (G-1967).
var _pace: Dictionary[int, float] = {}
## ... and which way it really goes (m/s, eased the same).
var _going: Dictionary[int, Vector2] = {}
var _yaw: Dictionary[int, float] = {}
const PACE_RATE := 9.0
const YAW_RATE := 11.0
const TURN_TO_WALK := 1.45
const BACKING := 2.2
var _minors: Dictionary = {}
## Enemies knocked off their feet by a finisher, and whether their get-up has started (G-950).
var _floored: Dictionary[int, bool] = {}
var _lock_id := -1
var _lock_ring: MeshInstance3D = null
## Who a fighter is drawn as when not the usual cast (a civilian who fought back), and the floor
## height (scene y) of one fighting off the street (a platform).
var _person_of: Dictionary[int, String] = {}
var _floor_of: Dictionary[int, float] = {}
## Bodies left by fighters the rules dropped (G-1011).
var _bodies: Array[Body] = []
## Bodies made in all (tests).
var bodies_made := 0
## Where the camera was at the last frame (world metres): bodies past the cap go furthest first.
var _eye_world := Vector2.ZERO


class Body:
	extends RefCounted
	var view: PersonView
	## Where it lies: world metres and the ground's scene height, and its heading.
	var x := 0.0
	var z := 0.0
	var y := 0.0
	var heading := 0.0
	var t := 0.0
	var scale := 1.0
	## Seconds fading out, or -1 while it lies there (G-1160).
	var fading := -1.0


static func make(rules: Combat, people: PeoplePool) -> Fighters:
	var f := Fighters.new()
	f.name = "Fighters"
	f.combat = rules
	f.pool = people
	return f


## Loading work: the cast's scenes and the warm views. "" or the error.
func prepare() -> String:
	_build_tracers()
	if not load_models:
		return ""
	if pool == null:
		pool = PeoplePool.new()
		add_child(pool)
	var ids := PackedStringArray()
	ids.append_array(ENEMY_CAST)
	ids.append_array(POLICE_CAST)
	var err := await pool.prepare(ids)
	if err != "":
		return err
	await pool.gaits_ready(ids)
	for id in ids:
		var e := pool.manifest.entry(id)
		if CastPicker.is_minor(e) or (not POLICE_CAST.has(id) and FightSafety.protected(id, e)):
			_minors[id] = true
			continue
		for i in (POLICE_WARM if POLICE_CAST.has(id) else WARM):
			var v := pool.make_view(id)
			if v != null:
				v.visible = false
				add_child(v)
				_give_back(v)
	return ""


func _build_tracers() -> void:
	if not _tracers.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.035, 0.035, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#ffe08a")
	mesh.material = mat
	for i in TRACERS:
		var t := MeshInstance3D.new()
		t.mesh = mesh
		t.visible = false
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		_tracers.append(t)
		_tracer_life.append(0.0)


## Who plays an enemy: officers the police people, a civilian who fought back themselves
## (`set_person`), everyone else a grown man of the street cast.
func person_for(e: Combat.Enemy) -> String:
	if _person_of.has(e.id):
		return _person_of[e.id]
	var cast := POLICE_CAST if Wanted.is_police_group(e.group) else ENEMY_CAST
	var id := cast[e.id % cast.size()]
	# A boss is the older man of the cast.
	if e.max_health > 150.0 and not Wanted.is_police_group(e.group):
		id = ENEMY_CAST[ENEMY_CAST.size() - 1]
	return id


## A civilian who fought back is drawn as cast member `person` (G-1015); never a minor.
func set_person(enemy_id: int, person: String) -> void:
	if pool != null and pool.manifest != null and CastPicker.is_minor(pool.manifest.entry(person)):
		return
	_person_of[enemy_id] = person


## A fighter standing on a floor off the street (a platform: scene height `y`), G-1015.
func set_floor(enemy_id: int, y: float) -> void:
	_floor_of[enemy_id] = y


func _take(id: String) -> PersonView:
	if _minors.has(id) or pool == null:
		return null
	if not pool.has_person(id) and pool.manifest != null and pool.manifest.model_path(id) != "":
		# A civilian fighter whose person was not loaded with the fighters' cast: the street pool
		# has it loaded (it was drawn there); otherwise nobody is drawn.
		return null
	var list: Array = _free.get(id, [])
	if not list.is_empty():
		var reused := list.pop_back() as PersonView
		reused.reset_body()
		return reused
	var v := pool.make_view(id)
	if v != null:
		add_child(v)
	return v


func _give_back(v: PersonView) -> void:
	v.reset_body()
	v.visible = false
	if not _free.has(v.person_id):
		_free[v.person_id] = []
	_free[v.person_id].append(v)


## The way `e` is drawn facing (radians): the way the rules turn them, but one who works round the
## player turns most of the way they walk. The walk clip only goes forwards: drawn facing the player
## it ran on the spot while the body slid sideways (the owner, 11 Dec 2026: constables do so).
func drawn_heading(e: Combat.Enemy) -> float:
	var v := _going.get(e.id, Vector2.ZERO) as Vector2
	if v.length() < 0.35 or float(_pace.get(e.id, 0.0)) < 0.3 or e.windup >= 0.0 or e.stun > 0.0 or e.floored > 0.0:
		return e.heading
	var view: PersonView = _views.get(e.id)
	if view != null and CombatFx.striking(view):
		return e.heading
	var off := angle_difference(e.heading, atan2(-v.x, -v.y))
	# Backing off, they keep facing the player.
	return e.heading if absf(off) > BACKING else e.heading + clampf(off, -TURN_TO_WALK, TURN_TO_WALK)


## After each fixed step of the rules: note where everyone is (drawn in between by `_process`).
func after_step(dt: float) -> void:
	_step_dt = maxf(0.001, dt)
	_since = 0.0
	var alive: Dictionary[int, bool] = {}
	for e in combat.enemies:
		alive[e.id] = true
		var p := Vector3(e.x, 0.0, e.z)
		var was: Vector3 = _now.get(e.id, p)
		_prev[e.id] = was
		# The legs move as fast as the body really goes, never on the spot (blocked, pushed or parted).
		var moved := Vector2(e.x - was.x, e.z - was.z).length() / _step_dt
		# ... but one rocked by a blow from in front slides on planted feet; from behind they stumble on.
		var going := moved
		if e.stun > 0.0 and (e.x - was.x) * -sin(e.heading) + (e.z - was.z) * -cos(e.heading) <= 0.0:
			going = minf(moved, e.speed)
		_pace[e.id] = lerpf(_pace.get(e.id, 0.0), going, 1.0 - exp(-_step_dt * PACE_RATE))
		var gone := Vector2(e.x - was.x, e.z - was.z) / _step_dt
		_going[e.id] = (_going.get(e.id, Vector2.ZERO) as Vector2).lerp(gone, 1.0 - exp(-_step_dt * PACE_RATE))
		_now[e.id] = Vector3(e.x, e.heading, e.z)
	for id: int in _now.keys():
		if not alive.has(id):
			var p_now: Vector3 = _now[id]
			var died := _down.has(id)
			_now.erase(id)
			_pace.erase(id)
			_going.erase(id)
			_yaw.erase(id)
			_prev.erase(id)
			_down.erase(id)
			_floored.erase(id)
			_person_of.erase(id)
			var floor_y: float = _floor_of.get(id, NAN)
			_floor_of.erase(id)
			var v: PersonView = _views.get(id)
			if v != null:
				_views.erase(id)
				_hide_band(id)
				CombatFx.hold(v, &"")
				if died and v.visible:
					# Dead: the figure stays where it fell as a body (G-1011), never handed on lying.
					_keep_body(v, p_now.x, p_now.z, p_now.y, floor_y)
				else:
					_give_back(v)


## A dead fighter's figure kept as a body where it fell (world x, z, heading), on `floor_y` (scene
## height; NAN: the ground there). The oldest body fades first past `NpcRules.BODIES_MAX`.
func _keep_body(v: PersonView, x: float, z: float, heading: float, floor_y: float = NAN) -> void:
	var b := Body.new()
	b.view = v
	b.x = x
	b.z = z
	b.heading = heading
	b.scale = v.scale.x
	b.y = floor_y if not is_nan(floor_y) else (float(ground_y.call(x, z)) if ground_y.is_valid() else 0.0)
	_bodies.append(b)
	bodies_made += 1
	var lying := 0
	var furthest: Body = null
	var best := -1.0
	for o in _bodies:
		if o.fading < 0.0:
			lying += 1
			var gap := Vector2(o.x, o.z).distance_to(_eye_world)
			if gap > best:
				best = gap
				furthest = o
	if lying > NpcRules.BODIES_MAX and furthest != null:
		furthest.fading = 0.0


## The bodies lie still where they fell while the camera is near; once it is further than
## `NpcRules.BODY_GONE_BEYOND` they fade and go back to the free views (G-1160).
func _bodies_step(dt: float, eye: Vector3) -> void:
	_eye_world = WorldOrigin.to_world(eye)
	for i in range(_bodies.size() - 1, -1, -1):
		var b := _bodies[i]
		b.t += dt
		var v := b.view
		v.global_transform = Transform3D(Basis(Vector3.UP, b.heading).scaled(Vector3.ONE * b.scale), WorldOrigin.to_scene_xz(b.x, b.z, b.y))
		if b.t < NpcRules.BODY_SETTLE:
			# Still settling from the fall; then held as it lies (no skeleton cost).
			v.advance(0.0 if frozen else dt, eye.distance_to(v.global_position), true)
		if b.fading < 0.0 and Vector2(b.x, b.z).distance_to(_eye_world) > NpcRules.BODY_GONE_BEYOND:
			b.fading = 0.0
		if b.fading >= 0.0:
			b.fading += dt
			v.set_fade(1.0 - b.fading / NpcRules.BODY_FADE)
			if b.fading >= NpcRules.BODY_FADE:
				_bodies.remove_at(i)
				_give_back(v)


## Bodies lying now (tests): [{x, z, person, lying, fade}].
func bodies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in _bodies:
		out.append({"x": b.x, "z": b.z, "person": b.view.person_id, "lying": b.view.is_lying(), "t": b.t})
	return out


func _process(dt: float) -> void:
	_since += dt
	for i in _tracers.size():
		if _tracer_life[i] > 0.0:
			_tracer_life[i] -= dt
			if _tracer_life[i] <= 0.0:
				_tracers[i].visible = false
	if not load_models or combat == null:
		return
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else Vector3.ZERO
	_bodies_step(dt, eye)
	var t := clampf(_since / _step_dt, 0.0, 1.0)
	# The nearest `cap` are drawn.
	var order: Array[Combat.Enemy] = combat.enemies.duplicate()
	if order.size() > cap:
		var me := WorldOrigin.to_world(eye)
		order.sort_custom(func(a: Combat.Enemy, b: Combat.Enemy) -> bool: return Vector2(a.x, a.z).distance_squared_to(me) < Vector2(b.x, b.z).distance_squared_to(me))
	for i in order.size():
		var e := order[i]
		var v: PersonView = _views.get(e.id)
		if i >= cap:
			if v != null:
				v.visible = false
			continue
		if v == null:
			v = _take(person_for(e))
			if v == null:
				continue
			_views[e.id] = v
			v.visible = true
			v.play(&"idle")
			# The fight's clips (G-629), retargeted in the background while the crew squares up.
			v.load_actions()
			if Strikes.strike_kind(e.weapon) == "bat":
				# The bat, or a street prop (G-1600).
				CombatFx.hold(v, StringName(e.weapon))
			if e.tint >= 0 and not Wanted.is_police_group(e.group):
				_band(e.id, v, e.tint)
			if e.stun > 0.0 and e.since_hit < 0.3:
				# Struck just before they joined the fight (`CivilianDefenders`).
				CombatFx.flinch(v, WorldOrigin.to_scene_xz(e.x - e.hit_dx, e.z - e.hit_dz, 1.2), 1.4)
			v.scale = Vector3.ONE * (1.12 if e.max_health > 150.0 else 1.0)
		v.visible = true
		var a: Vector3 = _prev.get(e.id, Vector3(e.x, 0, e.z))
		var b: Vector3 = _now.get(e.id, Vector3(e.x, e.heading, e.z))
		var x := lerpf(a.x, b.x, t)
		var z := lerpf(a.z, b.z, t)
		var y: float = _floor_of[e.id] if _floor_of.has(e.id) else (float(ground_y.call(x, z)) if ground_y.is_valid() else 0.0)
		var yaw: float = lerp_angle(float(_yaw.get(e.id, e.heading)), drawn_heading(e), 1.0 - exp(-dt * YAW_RATE)) if e.health > 0.0 else float(_yaw.get(e.id, e.heading))
		_yaw[e.id] = yaw
		v.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(v.scale), WorldOrigin.to_scene_xz(x, z, y))
		if e.health <= 0.0:
			if not _down.has(e.id):
				_down[e.id] = true
				var hdir := Vector3(e.hit_dx, 0.0, e.hit_dz)
				if hdir.length_squared() < 0.01:
					hdir = Vector3(-sin(e.heading), 0.0, -cos(e.heading)) * -1.0
				var speed := 4.4 if e.heavy_hit else 3.0
				var lift := 1.7 if e.heavy_hit else 1.3
				var away := hdir.normalized() * speed + Vector3(0.0, lift, 0.0)
				v.play(&"idle")
				v.play_fall(away, true)
				CombatFx.hold(v, &"")
		elif e.floored > 0.0 or _floored.has(e.id):
			_floor_step(e, v)
		else:
			var pace: float = _pace.get(e.id, 0.0)
			var gait: StringName = &"idle" if pace < 0.3 else (&"walk" if pace < 2.6 else &"run")
			if not CombatFx.striking(v) and not v.is_kicking():
				v.play(gait, pace)
			if e.armed and Weapons.is_gun(e.weapon):
				# Police carry their gun in hand once alerted, moving or not (G-1012: "they must carry
				# and use guns"); others draw it when they stop to shoot.
				var out := e.alerted and not e.hand and (e.speed == 0.0 or Wanted.is_police_group(e.group))
				CombatFx.hold(v, StringName(e.weapon) if out else &"")
			elif not e.armed:
				# A prop let go (given up, knocked out, a chappal thrown) leaves the hand (G-1600).
				CombatFx.hold(v, StringName(e.weapon) if Strikes.strike_kind(e.weapon) == "bat" else &"")
		v.advance(0.0 if frozen else dt, eye.distance_to(v.global_position), true)
	_draw_lock_ring()


## Knocked down by the chain's finisher (G-950): thrown back off the feet, lying, then the get-up
## (the `get_up` clip where the person has it) timed to end as the rules let them fight again.
func _floor_step(e: Combat.Enemy, v: PersonView) -> void:
	if not _floored.has(e.id):
		_floored[e.id] = false
		var hdir := Vector3(e.hit_dx, 0.0, e.hit_dz)
		if hdir.length_squared() < 0.01:
			hdir = Vector3(sin(e.heading), 0.0, cos(e.heading))
		CombatFx.cancel(v)
		v.play(&"idle")
		v.play_fall(hdir.normalized() * 3.6 + Vector3(0.0, 1.5, 0.0))
		return
	if not _floored[e.id] and e.floored <= Knockdown.GETUP_TIME:
		_floored[e.id] = true
		v.play_getup()
	elif _floored[e.id] and e.floored <= 0.0 and v.knockdown_state() == &"":
		_floored.erase(e.id)


func _draw_lock_ring() -> void:
	var v: PersonView = _views.get(_lock_id) if _lock_id >= 0 else null
	if v == null or not v.visible or _down.has(_lock_id) or _floored.has(_lock_id):
		if _lock_ring != null:
			_lock_ring.visible = false
		return
	if _lock_ring == null:
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.42
		mesh.outer_radius = 0.48
		mesh.rings = 24
		mesh.ring_segments = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.82, 0.38, 0.55)
		mesh.material = mat
		_lock_ring = MeshInstance3D.new()
		_lock_ring.mesh = mesh
		_lock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lock_ring.scale = Vector3(1.0, 0.08, 1.0)
		add_child(_lock_ring)
	_lock_ring.visible = true
	_lock_ring.global_position = v.global_position + Vector3(0.0, 0.03, 0.0)


## An enemy winds up a punch, kick, or bat swing: drawn so it lands when the rules land it
## (`e.windup` seconds from now, G-954), with the move its style chose (G-952).
func windup(e: Combat.Enemy) -> void:
	var v: PersonView = _views.get(e.id)
	if v == null:
		return
	var w := e.windup if e.windup > 0.0 else -1.0
	if Strikes.strike_kind(e.weapon) == "bat":
		CombatFx.strike(v, &"bat", 1, w)
		return
	var m := e.next_move
	if m == "front_kick" or m == "low_kick":
		CombatFx.kick(v, StringName(m), 1, w)
	elif m == "cross":
		CombatFx.strike(v, &"cross", 1, w)
	elif m == "hook":
		# The combat file's hook is thrown with the right hand.
		CombatFx.strike(v, &"hook", 1, w)
	else:
		CombatFx.strike(v, &"jab", 0 if (e.id % 2 == 0) else 1, w)


## An enemy breaks off a blow half way (a feint, G-952).
func feint(e: Combat.Enemy) -> void:
	CombatFx.feint(_views.get(e.id))


## Which enemy the player's blows are locked on (G-951): a faint ring at its feet; -1 none.
func mark_lock(id: int) -> void:
	_lock_id = id


## The enemy marked as locked (tests), -1 none.
func marked_lock() -> int:
	return _lock_id if _lock_ring != null and _lock_ring.visible else -1


## The figure of an enemy (tests, effects), or null.
func view_of(e: Combat.Enemy) -> PersonView:
	return _views.get(e.id)


func shown() -> int:
	var n := 0
	for id: int in _views:
		if _views[id].visible:
			n += 1
	return n


## The person ids drawn now (tests: never a minor).
func people() -> PackedStringArray:
	var out := PackedStringArray()
	for id: int in _views:
		out.append(_views[id].person_id)
	return out


## A bullet's path for a moment (world metres, at chest height above `y`).
func tracer(from: Vector2, to: Vector2, y: float) -> void:
	var length := from.distance_to(to)
	if length < 0.5 or _tracers.is_empty():
		return
	var t := _tracers[_next_tracer]
	_tracer_life[_next_tracer] = TRACER_LIFE
	_next_tracer = (_next_tracer + 1) % _tracers.size()
	var mid := (from + to) * 0.5
	t.global_transform = Transform3D(Basis(Vector3.UP, atan2(to.x - from.x, to.y - from.y)).scaled(Vector3(1, 1, length)), WorldOrigin.to_scene_xz(mid.x, mid.y, y + 1.36))
	t.visible = true


func tracers_shown() -> int:
	var n := 0
	for t in _tracers:
		if t.visible:
			n += 1
	return n


## A band in the gang's colour round the left upper arm.
func _band(id: int, v: PersonView, tint: int) -> void:
	if v.poser == null:
		return
	if _band_mesh == null:
		_band_mesh = BoxMesh.new()
		_band_mesh.size = Vector3(0.13, 0.07, 0.13)
	var mat: StandardMaterial3D = _band_materials.get(tint)
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_color = Color.hex((tint << 8) | 0xff)
		mat.roughness = 0.8
		_band_materials[tint] = mat
	var mi: MeshInstance3D = _bands.get(id)
	if mi == null:
		mi = MeshInstance3D.new()
		mi.mesh = _band_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bands[id] = mi
	mi.material_override = mat
	var attach := v.poser.skeleton.get_node_or_null(^"GangBand") as BoneAttachment3D
	if attach == null:
		attach = BoneAttachment3D.new()
		attach.name = "GangBand"
		v.poser.skeleton.add_child(attach)
		attach.bone_idx = v.poser.bone(PoseRig.ARM[0])
	if mi.get_parent() != null:
		mi.get_parent().remove_child(mi)
	attach.add_child(mi)
	# Halfway down the upper arm (the bone points along its own +Y).
	var length := v.poser.pose(PoseRig.ARM[0]).origin.distance_to(v.poser.pose(PoseRig.FOREARM[0]).origin)
	mi.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / maxf(0.001, v.poser.to_fig.basis.get_scale().x)), Vector3(0, length * 0.45, 0))


func _hide_band(id: int) -> void:
	var mi: MeshInstance3D = _bands.get(id)
	if mi != null and mi.get_parent() != null:
		mi.get_parent().remove_child(mi)
