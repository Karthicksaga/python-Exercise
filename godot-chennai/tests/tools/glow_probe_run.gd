extends Node
## The body of `glow_probe.gd` (a Node, loaded once the autoloads exist).


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://glow.png"
	var wet := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--wet":
			wet = 1.0
	var scene := Node3D.new()
	get_tree().root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.02, 0.03, 0.06)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.36, 0.44, 0.6)
	env.environment.ambient_light_energy = 0.5
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.tonemap_exposure = 1.45
	scene.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.22, 0.24)
	plane.material = mat
	ground.mesh = plane
	scene.add_child(ground)
	var lights := StreetLights.new(true)
	scene.add_child(lights)
	var pts := PackedVector3Array()
	var tints := PackedColorArray()
	for i in 6:
		pts.append(Vector3(4.0, 8.9, -i * 35.0))
		tints.append(RoadLamps.COOL)
	lights.set_lamps(pts, tints)
	lights.set_shops(PackedVector4Array([Vector4(-7.0, -10.0, PI * 0.5, 4.0), Vector4(-7.0, -16.0, PI * 0.5, 3.0)]))
	lights.wet = wet
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.position = Vector3(0.0, 2.6, 12.0)
	cam.look_at(Vector3(0.0, 1.0, -20.0))
	cam.make_current()
	for i in 5:
		lights.step(0.1, cam.position, 1.0)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out)
	print("glow_probe: %s" % out)
	get_tree().quit(0)
