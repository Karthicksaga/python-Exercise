extends SceneTree
## Frame strips of the player's gaits and action clips (G-625…G-628) for review: walk, jog and
## sprint through one stride, a saree outfit's gentle run, the three blows (the middle frame is
## the contact frame, when the damage lands), the hit reactions, the jump, the phone and picking
## something up. Needs a renderer (not --headless); write to a scratch folder:
##
##     godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 480x480 \
##       --fixed-fps 60 --script res://tests/tools/movement_shots.gd -- --out=D:/tmp-build/movement
##
## Writes `<out>/strip_<case>.png` (frames side by side, each labelled in the console output).
## `--only=walk,jog,sprint,saree,jab,cross,hook,hits,walk_jab,jump,phone,pick_up,carry,street,getup,postures`.
## `getup`: a shove from the front, lying, then getting up on the get-up clip (G-628, fix round 2),
## and the same on the key poses (`getup_poses`, a figure without action clips) for comparison.

const DT := 1.0 / 60.0
const SAREE := "homemaker"

var out := "user://movement"
var only := PackedStringArray()
var cam: Camera3D
var figure: HumanFigure


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	_stage()
	figure = HumanFigure.new()
	root.add_child(figure)
	var err := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, 1.75)
	if err != "":
		printerr(err)
		quit(1)
		return
	for g: Array in [["walk", 1.4], ["jog", 4.0], ["sprint", 6.2]]:
		if _want(g[0]):
			await _gait(figure, g[0], g[1])
	for k: Array in [["jab", 0], ["cross", 1], ["hook", 0]]:
		if _want(k[0]):
			await _strike(StringName(k[0]), k[1])
	if _want("hits"):
		await _hits()
	if _want("walk_jab"):
		await _walk_jab()
	if _want("jump"):
		await _jump()
	if _want("phone"):
		await _phone()
	if _want("pick_up"):
		await _clip_strip(&"pick_up", 6, "pick_up")
	if _want("carry"):
		await _carry()
	if _want("street"):
		await _street()
	if _want("getup"):
		await _getup(figure, "getup")
		var plain := HumanFigure.new()
		plain.wants_actions = false
		root.add_child(plain)
		figure.visible = false
		if await plain.load_model(PeopleManifest.DEFAULT_PLAYER, 1.75) == "":
			await _getup(plain, "getup_poses")
		plain.queue_free()
		figure.visible = true
	if _want("getup_street"):
		await _getup_street()
	if _want("postures"):
		await _postures()
	if _want("saree"):
		var m := PeopleManifest.open("res://assets/people/people.json")
		var woman := HumanFigure.new()
		root.add_child(woman)
		figure.visible = false
		woman.gentle_run = true
		var e := await woman.load_model(m.model_path(SAREE), m.height(SAREE))
		if e == "":
			await _gait(woman, "saree_run", 6.2)
			woman.gentle_run = false
			await _gait(woman, "saree_if_sprinting", 6.2)
		woman.queue_free()
		figure.visible = true
	quit()


func _want(name: String) -> bool:
	return only.is_empty() or only.has(name) or (name.begins_with("saree") and only.has("saree"))


func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.82, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.75)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.57, 0.53)
	ground.material_override = mat
	root.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 35
	root.add_child(cam)


func _view(side: bool) -> void:
	# The figure faces -Z: a side view looks from +X, a three-quarter view from the front right.
	if side:
		cam.position = Vector3(4.2, 1.0, 0.0)
	else:
		cam.position = Vector3(2.4, 1.3, -3.2)
	cam.look_at(Vector3(0, 0.9, 0))
	cam.make_current()


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _save(frames: Array[Image], name: String) -> void:
	var w := frames[0].get_width()
	var h := frames[0].get_height()
	var strip := Image.create(w * frames.size(), h, false, frames[0].get_format())
	for i in frames.size():
		strip.blit_rect(frames[i], Rect2i(0, 0, w, h), Vector2i(w * i, 0))
	var path := out.path_join("strip_%s.png" % name)
	strip.save_png(path)
	print("wrote ", path)


func _step(f: HumanFigure, n: int, speed: float, grounded: bool = true) -> void:
	for i in n:
		f.advance(DT, speed, grounded)


func _gait(f: HumanFigure, name: String, speed: float) -> void:
	_view(true)
	_step(f, 120, speed)
	var stride := 120.0 / maxf(1.0, f.steps_per_minute)
	print("%s: %.1f m/s, %.0f steps a minute, weights %s" % [name, speed, f.steps_per_minute, f.weights])
	var frames: Array[Image] = []
	for i in 6:
		await process_frame
		frames.append(await _grab())
		_step(f, maxi(1, roundi(stride / 6.0 / DT)), speed)
	_save(frames, name)
	_step(f, 60, 0.0)


## The postures (G-960…G-964): idle variants at their height, a crouch standing and walking, a
## limp, a tired stance, a strafe step and a backwards step (three-quarter view), one strip.
func _postures() -> void:
	_view(false)
	var f := figure
	f.idle_variants_enabled = true
	var frames: Array[Image] = []
	var labels: PackedStringArray = []
	for v: StringName in [IdleVariants.LOOK, IdleVariants.SHIFT, IdleVariants.STRETCH, IdleVariants.PHONE]:
		_step(f, 60, 0.0)
		f.idle_variants.force(v)
		# Into the variant to where it shows most (a quarter of the look: the head furthest round).
		_step(f, maxi(1, roundi(f.idle_variants.length * (0.25 if v == IdleVariants.LOOK else 0.5) / DT)), 0.0)
		await process_frame
		frames.append(await _grab())
		labels.append(String(v))
		_step(f, roundi(f.idle_variants.length / DT), 0.0)
	f.idle_variants_enabled = false
	f.crouch_target = 1.0
	_step(f, 60, 0.0)
	await process_frame
	frames.append(await _grab())
	labels.append("crouch")
	_step(f, 50, 1.1)
	await process_frame
	frames.append(await _grab())
	labels.append("crouch walk")
	f.crouch_target = 0.0
	_step(f, 60, 0.0)
	f.injury = 1.0
	_step(f, 77, 1.3)
	await process_frame
	frames.append(await _grab())
	labels.append("limp")
	_step(f, 120, 0.0)
	await process_frame
	frames.append(await _grab())
	labels.append("tired")
	f.injury = 0.0
	f.strafe_target = 1.0
	f.travel_angle = -PI / 2.0
	_step(f, 50, 1.8)
	await process_frame
	frames.append(await _grab())
	labels.append("strafe right")
	f.travel_angle = PI
	_step(f, 50, 1.4)
	await process_frame
	frames.append(await _grab())
	labels.append("backwards")
	f.strafe_target = 0.0
	f.travel_angle = 0.0
	_step(f, 60, 0.0)
	print("postures: %s" % ", ".join(labels))
	_save(frames, "postures")


func _strike(kind: StringName, side: int) -> void:
	_view(false)
	_step(figure, 30, 0.0)
	var frames: Array[Image] = []
	figure.play_strike(kind, side)
	# Start, half the wind-up, the contact (damage) frame, recovery, after.
	for t: float in [0.0, 0.06, 0.12, 0.24, 0.36]:
		while figure.strike_time() < t - 0.001 and figure.is_striking():
			_step(figure, 1, 0.0)
		await process_frame
		frames.append(await _grab())
	print("%s: frames at 0, 0.06, 0.12 (contact), 0.24, 0.36 s" % kind)
	_save(frames, String(kind))


func _hits() -> void:
	_view(false)
	for strength: float in [1.0, 1.0, 1.4]:
		_step(figure, 40, 0.0)
		var frames: Array[Image] = []
		figure.play_flinch(figure.global_position + Vector3(0, 1.2, -1.0), strength)
		var name := String(figure.action)
		for i in 5:
			await process_frame
			frames.append(await _grab())
			_step(figure, 8, 0.0)
		_save(frames, "hit_" + name)


## A jab and a cross thrown while walking at 1.4 m/s (G-632: the legs keep walking under the
## blow layer), seen side-on: a frame every 0.1 s.
func _walk_jab() -> void:
	_view(true)
	_step(figure, 90, 1.4)
	var frames: Array[Image] = []
	figure.play_strike(&"jab", 0)
	for i in 8:
		if i == 4:
			figure.play_strike(&"cross", 1)
		await process_frame
		frames.append(await _grab())
		_step(figure, 6, 1.4)
	_step(figure, 60, 0.0)
	print("walk_jab: jab at 0, cross at 0.4 s, a frame every 0.1 s, walking 1.4 m/s")
	_save(frames, "walk_jab")


## Knocked back by a shove from the front, lying, then up: a frame lying and five over the
## get-up (every 0.24 s), seen from the side.
func _getup(f: HumanFigure, name: String) -> void:
	cam.position = Vector3(4.6, 1.0, 0.4)
	cam.look_at(Vector3(0, 0.7, 0.4))
	cam.make_current()
	_step(f, 30, 0.0)
	f.play_fall(f.global_basis * Vector3(0, 0, 2.0))
	_step(f, 90, 0.0)
	var frames: Array[Image] = []
	await process_frame
	frames.append(await _grab())
	f.play_getup()
	for i in 5:
		_step(f, 14 if i == 0 else 15, 0.0)
		await process_frame
		frames.append(await _grab())
	print("%s: lying, then 0.23, 0.48, 0.73, 0.98, 1.23 s into the get-up (on the clip: %s)" % [name, f.gets_up_on_clip()])
	_save(frames, name)
	_step(f, 60, 0.0)


func _jump() -> void:
	_view(true)
	# Pulled back so the top of the jump (about 1.1 m up) stays in frame.
	cam.position = Vector3(6.0, 1.5, 0.0)
	cam.look_at(Vector3(0, 1.4, 0))
	_step(figure, 30, 0.0)
	var frames: Array[Image] = []
	figure.play_jump()
	# The controller's jump: 7.2 m/s up, 24 m/s² down (0.6 s in the air).
	var vy := 7.2
	var y := 0.0
	var t := 0.0
	var shot := 0
	while t < 1.2:
		var grounded := y <= 0.0 and t > 0.05
		if not grounded:
			vy -= 24.0 * DT
			y = maxf(0.0, y + vy * DT)
		figure.position.y = y
		figure.advance(DT, 0.0, grounded)
		t += DT
		if t >= shot * 0.15:
			await process_frame
			frames.append(await _grab())
			shot += 1
	figure.position.y = 0.0
	print("jump: a frame every 0.15 s from the take-off; lands at ~0.6 s")
	_save(frames, "jump")


func _phone() -> void:
	_view(false)
	figure.hold_upper(&"phone")
	var frames: Array[Image] = []
	for speed: float in [0.0, 0.0, 1.4, 1.4]:
		_step(figure, 50, speed)
		await process_frame
		frames.append(await _grab())
	figure.hold_upper(&"")
	_step(figure, 30, 0.0)
	print("phone: standing twice, walking twice")
	_save(frames, "phone")


func _clip_strip(clip: StringName, n: int, name: String) -> void:
	_view(false)
	_step(figure, 30, 0.0)
	figure.play_action(clip)
	var length: float = figure.actions.clips[String(clip)].length
	var frames: Array[Image] = []
	for i in n:
		await process_frame
		frames.append(await _grab())
		_step(figure, maxi(1, roundi(length / n / DT)), 0.0)
	_save(frames, name)


## Walking with a box (the carry clip under the hands on the box, G-630): six frames of a stride.
func _carry() -> void:
	_view(false)
	figure.carry(true, &"box")
	_step(figure, 90, 1.4)
	var stride := 120.0 / maxf(1.0, figure.steps_per_minute)
	var frames: Array[Image] = []
	for i in 6:
		await process_frame
		frames.append(await _grab())
		_step(figure, maxi(1, roundi(stride / 6.0 / DT)), 1.4)
	figure.carry(false)
	_step(figure, 30, 0.0)
	print("carry: walking 1.4 m/s with a box, upper layer %s" % figure.upper)
	_save(frames, "carry")


## A street person's fight clips (G-629): a right-handed jab (the cross clip) at 0, 0.06, 0.12
## (contact), 0.24 and 0.36 s, then a hit reaction.
func _street() -> void:
	_view(false)
	figure.visible = false
	var pool := PeoplePool.new()
	root.add_child(pool)
	var id := "shopkeeper-m"
	if await pool.prepare(PackedStringArray([id])) != "":
		return
	var v := pool.make_view(id)
	root.add_child(v)
	v.play(&"idle")
	v.load_actions()
	while v.actions == null:
		await process_frame
	for i in 30:
		v.advance(DT, 3.0)
	var frames: Array[Image] = []
	v.play_strike(&"jab", 1)
	for t: float in [0.0, 0.06, 0.12, 0.24, 0.36]:
		while v.strike_time() < t - 0.001 and v.is_striking():
			v.advance(DT, 3.0)
		await process_frame
		frames.append(await _grab())
	for i in 40:
		v.advance(DT, 3.0)
	v.play_flinch(v.global_position + Vector3(0, 1.2, -1.0), 1.0)
	for i in 3:
		await process_frame
		frames.append(await _grab())
		for k in 10:
			v.advance(DT, 3.0)
	print("street: %s jab (cross clip) at 0, 0.06, 0.12 (contact), 0.24, 0.36 s, then a hit" % id)
	_save(frames, "street")
	v.queue_free()
	pool.queue_free()
	figure.visible = true


## A street person in a saree knocked down and getting up on the get-up clip (G-628): lying, then
## every 0.24 s.
func _getup_street() -> void:
	figure.visible = false
	cam.position = Vector3(4.6, 1.0, 0.4)
	cam.look_at(Vector3(0, 0.7, 0.4))
	cam.make_current()
	var pool := PeoplePool.new()
	root.add_child(pool)
	if await pool.prepare(PackedStringArray([SAREE])) != "":
		return
	var v := pool.make_view(SAREE)
	root.add_child(v)
	v.play(&"idle")
	v.advance(DT, 3.0)
	v.play_fall(Vector3(0, 0, 2.0))
	while v.actions == null:
		await process_frame
	for i in 90:
		v.advance(DT, 3.0)
	var frames: Array[Image] = []
	await process_frame
	frames.append(await _grab())
	v.play_getup()
	for i in 5:
		for k in (14 if i == 0 else 15):
			v.advance(DT, 3.0)
		await process_frame
		frames.append(await _grab())
	print("getup_street: %s lying, then 0.23-1.23 s into the get-up (on the clip: %s)" % [SAREE, v.gets_up_on_clip()])
	_save(frames, "getup_street")
	v.queue_free()
	pool.queue_free()
	figure.visible = true
