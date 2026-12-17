extends Node
## The work of `cast_show.gd`. Not a test.

const STEP := 1.0 / 60.0
## Yaw that shows a person from the front and from their left side (people face -Z, the camera is at +Z).
const FRONT := PI
const SIDE := -PI * 0.5
const HERO := "hero"

var out := "user://cast"
var ids := PackedStringArray()
var far := false
var walk_tag := ""
var pool: PeoplePool
var view: SubViewport
var cam: Camera3D
var floor_mat: StandardMaterial3D


func run(args: PackedStringArray) -> void:
	var job := "sheet"
	var clip := "walk"
	var speed := -1.0
	var walk := ""
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
		elif a.begins_with("--job="):
			job = a.trim_prefix("--job=")
		elif a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
		elif a.begins_with("--speed="):
			speed = float(a.trim_prefix("--speed="))
		elif a.begins_with("--walk="):
			walk = a.trim_prefix("--walk=")
			walk_tag = "_" + walk
		elif a == "--far":
			far = true
	DirAccess.make_dir_recursive_absolute(out)
	if ids.is_empty():
		ids = PackedStringArray([HERO]) + PeopleManifest.open(PeoplePool.MANIFEST).ids()
	_stage()
	pool = PeoplePool.new()
	add_child(pool)
	var cast := PackedStringArray()
	for id in ids:
		if id != HERO:
			cast.append(id)
	# Everyone on one walk, to compare them (`LocomotionClips.walk_of`).
	if walk != "":
		for e in pool.manifest.entries:
			e["age"] = "elderly" if walk == "elderly" else "middle"
			e["sex"] = "female" if walk == "woman" else "male"
	print(await pool.prepare(cast))
	await pool.gaits_ready(cast)
	match job:
		"sheet":
			await _sheets()
		"strip":
			for id in ids:
				await _strip(id, StringName(clip), speed)
		"hands":
			await _hands()
		"walk":
			await _walk(StringName(clip), speed)
		"moves":
			await _moves()
	print("done")


func _stage() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	add_child(view)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	view.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.5, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	view.add_child(env)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 100.0
	view.add_child(cam)
	cam.current = true


func _look(size: Vector2i, centre: Vector3, height: float) -> void:
	view.size = size
	cam.size = height
	cam.position = centre + Vector3(0, 0, 20)


func _save(name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [out, name])


## A person standing at `at`: a PersonView, or the player's own figure.
func _person(id: String, at: Vector3, yaw: float) -> Node3D:
	var node: Node3D
	if id == HERO:
		var f := HumanFigure.new()
		view.add_child(f)
		print(await f.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT))
		node = f
	else:
		node = pool.make_view(id)
		view.add_child(node)
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if id != HERO:
			mi.visible = String(mi.name).ends_with("_LOD1") == far
		mi.visibility_range_begin = 0.0
		mi.visibility_range_end = 0.0
	node.position = at
	node.rotation.y = yaw
	return node


func _pose(node: Node3D, clip: StringName, speed: float, seconds: float) -> void:
	for k in maxi(1, roundi(seconds / STEP)):
		_step(node, clip, speed)


func _step(node: Node3D, clip: StringName, speed: float) -> void:
	var v := node as PersonView
	if v != null:
		v.play(clip, speed)
		v.advance(STEP, 1.0, true)
	else:
		(node as HumanFigure).advance(STEP, speed, true)


## The pace shown for a clip: the one the clip was made for.
func _pace(node: Node3D, clip: StringName, speed: float) -> float:
	if speed >= 0.0:
		return speed
	var v := node as PersonView
	if clip == &"walk":
		return v.walk_clip_speed if v != null else PlayerController.WALK_SPEED
	if clip == &"run":
		return v.run_clip_speed if v != null else PlayerController.RUN_SPEED
	return 0.0


func _tag(text: String, at: Vector3, px: int = 24) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = px
	l.pixel_size = 0.005
	l.outline_size = 6
	l.position = at
	view.add_child(l)
	return l


func _ground(at: Vector3, width: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.02, 1.5)
	m.mesh = box
	m.position = at + Vector3(0, -0.01, 0)
	view.add_child(m)
	return m


## Standing and mid-walk, from the front, the side and the back, six people a picture.
func _sheets() -> void:
	const PER := 6
	const VIEWS: Array[float] = [FRONT, SIDE, 0.0]
	var page := 0
	for start in range(0, ids.size(), PER):
		var kids: Array[Node] = []
		for i in mini(PER, ids.size() - start):
			var id := ids[start + i]
			for k in 6:
				var at := Vector3(i * 2.75 + (k % 3) * 0.86, -(k / 3) * 2.15, 0)
				var p := await _person(id, at, VIEWS[k % 3])
				var clip := &"idle" if k < 3 else &"walk"
				# (the moment of the longest step: the women's walk and the men's are not in step)
				var step := 2.15 if LocomotionClips.walk_of(pool.manifest.entry(id)) == &"woman" else 2.4
				_pose(p, clip, _pace(p, clip, -1.0), 2.17 if k < 3 else step)
				kids.append(p)
			kids.append(_tag(id, Vector3(i * 2.75 + 0.86, 1.95, 0), 26))
		for row in 2:
			kids.append(_ground(Vector3(7.5, -row * 2.15, -0.8), 18))
		_look(Vector2i(2640, 720), Vector3(7.7, -0.05, 0), 4.6)
		await _save("%s_%d" % ["far" if far else "near", page])
		for k in kids:
			k.queue_free()
		page += 1


## Standing, walking, running, sitting and a punch (a right cross at its reach), the front above the
## side, three people a picture: the check that a new person does everything the cast does.
func _moves() -> void:
	const PER := 3
	const POSES: Array[StringName] = [&"idle", &"walk", &"run", &"sit", &"cross"]
	var page := 0
	for start in range(0, ids.size(), PER):
		var kids: Array[Node] = []
		var n := mini(PER, ids.size() - start)
		for i in n:
			var id := ids[start + i]
			for k in POSES.size():
				for row in 2:
					var at := Vector3((i * POSES.size() + k) * 0.95, -row * 2.15, 0)
					var p := await _person(id, at, FRONT if row == 0 else SIDE)
					kids.append(p)
					var pose := POSES[k]
					if pose != &"cross":
						_pose(p, pose, _pace(p, pose, -1.0), 2.4 if pose != &"sit" else 1.0)
						continue
					_pose(p, &"idle", 0.0, 1.0)
					var v := p as PersonView
					if v != null:
						v.load_actions()
						for w in 600:
							if v.has_action(ActionClips.strike_clip(&"cross", 1)):
								break
							await get_tree().process_frame
					var c := p as CombatFigure
					c.play_strike(&"cross", 1)
					# (at the reach: the wind-up and half the travel)
					_pose(p, &"idle", 0.0, 0.2)
			kids.append(_tag(id, Vector3((i * POSES.size() + 2) * 0.95, 1.95, 0), 26))
		kids.append(_ground(Vector3((n * POSES.size()) * 0.475, 0.0, -0.8), n * POSES.size()))
		kids.append(_ground(Vector3((n * POSES.size()) * 0.475, -2.15, -0.8), n * POSES.size()))
		_look(Vector2i(2880, 900), Vector3((PER * POSES.size() - 1) * 0.475, -0.2, 0), 4.5)
		await _save("moves_%d" % page)
		for k in kids:
			k.queue_free()
		page += 1


## Eight moments of a stride, side above front.
func _strip(id: String, clip: StringName, speed: float) -> void:
	var kids: Array[Node] = []
	for k in 8:
		for row in 2:
			var p := await _person(id, Vector3(k * 1.0, -row * 2.1, 0), SIDE if row == 0 else FRONT)
			var pace := _pace(p, clip, speed)
			_pose(p, clip, pace, 2.0 + k * 0.133)
			kids.append(p)
	for row in 2:
		kids.append(_ground(Vector3(3.5, -row * 2.1, -0.8), 10))
	kids.append(_tag("%s %s" % [id, clip], Vector3(0.2, 2.0, 0)))
	_look(Vector2i(1720, 920), Vector3(3.5, -0.05, 0), 4.35)
	await _save("strip_%s_%s%s" % [id, clip, ("_far" if far else "") + walk_tag])
	for k in kids:
		k.queue_free()


## Waist to knee, large: standing, and four moments of the walk.
func _hands() -> void:
	const PER := 6
	var page := 0
	for start in range(0, ids.size(), PER):
		var kids: Array[Node] = []
		for i in mini(PER, ids.size() - start):
			var id := ids[start + i]
			for row in 3:
				var at := Vector3(i * 0.95, -row * 1.0, 0)
				var p := await _person(id, at, FRONT)
				var clip := &"idle" if row == 0 else &"walk"
				_pose(p, clip, _pace(p, clip, -1.0), [2.17, 2.15, 2.4][row])
				p.position.y -= 0.4
				p.position.z -= row * 4.0
				kids.append(p)
			kids.append(_tag(id, Vector3(i * 0.95, 0.98, 2), 20))
		_look(Vector2i(1700, 1080), Vector3((PER - 1) * 0.475, -0.5, 0), 3.0)
		await _save("hands_%d" % page)
		for k in kids:
			k.queue_free()
		page += 1


## The frames of a walk over a striped floor: side view above, front view below.
func _walk(clip: StringName, speed: float) -> void:
	const FPS := 30
	var people: Array[Node3D] = []
	var paces: Array[float] = []
	var stripes: Array[Node3D] = []
	var n := ids.size()
	for i in n:
		for row in 2:
			var x := i * 2.1
			var p := await _person(ids[i], Vector3(x, -row * 2.2, 0), SIDE if row == 0 else FRONT)
			people.append(p)
			paces.append(_pace(p, clip, speed))
			if row == 0:
				for k in 5:
					var s := _ground(Vector3(x - 0.8 + k * 0.4, 0, -0.2), 0.05)
					stripes.append(s)
		_tag(ids[i], Vector3(i * 2.1, 2.0, 0))
	for p in people:
		_pose(p, clip, paces[people.find(p)], 1.5)
	_look(Vector2i(440 * n, 920), Vector3((n - 1) * 1.05, -0.05, 0), 4.4)
	for f in FPS * 5:
		for k in people.size():
			for s in 2:
				_step(people[k], clip, paces[k])
		for k in stripes.size():
			var i := k / 5
			var gone := paces[i * 2] * (f + 1) / float(FPS)
			# The person faces the picture's left (their left side to the camera... see SIDE).
			var dir := (people[i * 2].global_basis * Vector3.FORWARD).x
			stripes[k].position.x = i * 2.1 - 1.0 + fposmod((k % 5) * 0.4 - dir * gone, 2.0)
		await _save("f_%04d" % f)
