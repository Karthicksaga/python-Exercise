extends SceneTree
## Review pictures of the realistic animals in `assets/animals/real` (G-576) in the game's
## Compatibility renderer, with their own glTF materials and clips. Not a test; output is not committed.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 900x600 --script res://tests/tools/animal_shot.gd -- \
##     --animal=street_dog --clip=walk --times=0,0.2,0.4,0.6 --view=side --ground=sand --out=res://tests/out/animals/dog
##
## One PNG per time: <out>_<clip>_<i>.png. view: side (from the animal's left), three (three-quarter
## front), front, low (eye level of a person standing 3 m away). A 1.7 m grey post stands 1 m behind
## for scale unless --post=0. Loads the GLB at run time (GLTFDocument), so no import step is needed.

const DIR := "res://assets/animals/real/"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	await process_frame
	var id := _arg("animal", "street_dog")
	var clip := _arg("clip", "")
	var view := _arg("view", "three")
	var out := _arg("out", "res://tests/out/animals/%s" % id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out).get_base_dir())
	var scene := Node3D.new()
	root.add_child(scene)
	_environment(scene, float(_arg("hour", "16.0")))
	_ground(scene, _arg("ground", "sand"))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(DIR + id + ".glb"), state) != OK:
		push_error("cannot load " + id)
		quit(1)
		return
	var animal := doc.generate_scene(state) as Node3D
	# The models face glTF +Z; turn to face -Z like the game's heading 0.
	animal.rotation.y = PI
	scene.add_child(animal)
	var player := animal.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clips := player.get_animation_list() if player != null else PackedStringArray()
	if clip == "" and not clips.is_empty():
		clip = "idle" if clips.has("idle") else clips[0]
	print("ANIMAL ", id, " clips ", clips)
	# Skinned meshes report their bounds in bind space, so frame from the measured sizes in the
	# manifest: the build centres each animal on the origin with its feet on y = 0.
	var info: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(DIR + "animals.json")) as Dictionary)["animals"][id]
	var w := float(info["width"])
	var h := float(info["height"])
	var l := float(info["length"])
	var aabb := AABB(Vector3(-w * 0.5, 0.0, -l * 0.5), Vector3(w, h, l))
	if _arg("post", "1") != "0":
		var post := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04
		cm.bottom_radius = 0.04
		cm.height = 1.7
		post.mesh = cm
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.45, 0.45, 0.47)
		post.material_override = pm
		post.position = Vector3(aabb.position.x - 0.6, 0.85, aabb.position.z - 0.6)
		scene.add_child(post)
	var cam := Camera3D.new()
	cam.fov = float(_arg("fov", "32"))
	cam.near = 0.02
	cam.far = 400.0
	scene.add_child(cam)
	var c := aabb.get_center()
	var radius := maxf(aabb.size.length() * 0.5, 0.15)
	var dist := radius / tan(deg_to_rad(cam.fov * 0.5)) * 1.05
	var eye: Vector3
	match view:
		"side":
			eye = c + Vector3(-1.0, 0.12, 0.0).normalized() * dist
		"front":
			eye = c + Vector3(0.0, 0.2, -1.0).normalized() * dist
		"low":
			eye = c + Vector3(-0.7, 0.0, -0.7).normalized() * maxf(3.0, dist)
			eye.y = 1.55
		_:
			eye = c + Vector3(-0.75, 0.32, -0.6).normalized() * dist
	cam.look_at_from_position(eye, c, Vector3.UP)
	cam.current = true
	var times := _arg("times", "0").split(",")
	for i in times.size():
		if player != null and clip != "":
			player.play(clip)
			player.seek(float(times[i]) * player.get_animation(clip).length, true)
			player.pause()
		for f in 6:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var path := "%s_%s_%d.png" % [out, clip if clip != "" else "static", i]
		img.save_png(path)
		print("SHOT ", path)
	quit(0)


func _ground(scene: Node3D, kind: String) -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = {"road": Color(0.3, 0.3, 0.31), "concrete": Color(0.6, 0.58, 0.54), "grass": Color(0.36, 0.46, 0.22)}.get(kind, Color(0.64, 0.56, 0.42))
	gm.roughness = 1.0
	ground.material_override = gm
	scene.add_child(ground)


func _environment(scene: Node3D, hour: float) -> void:
	var sun := DirectionalLight3D.new()
	var elevation := clampf(70.0 - absf(hour - 12.5) * 11.0, 8.0, 70.0)
	sun.rotation_degrees = Vector3(-elevation, -140, 0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	scene.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.54, 0.8)
	sm.sky_horizon_color = Color(0.94, 0.8, 0.62)
	sm.ground_horizon_color = Color(0.85, 0.72, 0.56)
	sm.ground_bottom_color = Color(0.55, 0.47, 0.38)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
