extends SceneTree
## Review screenshots of any "real Chennai" prototype model in `assets/buildings/proto_real`
## (textured by its atlas PNG, alpha cut-outs honoured), framed automatically from its bounds, in
## the Compatibility renderer. Not a test; output is not committed.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 1830x824 --script res://tests/tools/proto_place_shot.gd -- \
##     --model=proto_tea_kadai --out=res://tests/out/shots/tea.png [--view=street] [--hour=16.5] \
##     [--ground=earth|road|sand|grass|concrete] [--fov=45] [--eye=x,y,z --at=x,y,z]
##     [--turn=30 --turn_axis=x|y --bob=0.1]   (rides: pose the SPIN_/HANG_/BOB_ parts)
##
## view: street (three-quarter from the street side), front, low (eye level from the pavement),
## rear, top, walk (eye level inside the front edge, wide lens). `--eye`/`--at` override it
## (model metres: x across, y up, +z towards the street).

const DIR := "res://assets/buildings/proto_real/"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _vec(text: String) -> Vector3:
	var p := text.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else Vector3.INF


func _run() -> void:
	await process_frame
	var model := _arg("model", "proto_tea_kadai")
	var out := _arg("out", "user://%s.png" % model)
	var view := _arg("view", "street")
	var hour := float(_arg("hour", "16.5"))
	var scene := Node3D.new()
	root.add_child(scene)
	_environment(scene, hour)
	var aabb := AABB()
	var first := true
	for m in model.split("+"):
		var node := _load(DIR + m + ".glb", DIR + m + "_atlas.png")
		if node == null:
			quit(1)
			return
		scene.add_child(node)
		_pose_parts(node, float(_arg("turn", "0")), _arg("turn_axis", "x"), float(_arg("bob", "0")))
		for n in node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not mi.visible:
				continue
			var box := mi.global_transform * mi.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
	_ground(scene, _arg("ground", "earth"), aabb)
	var cam := Camera3D.new()
	cam.fov = float(_arg("fov", "45"))
	cam.far = 1000.0
	cam.near = 0.1
	scene.add_child(cam)
	var c := aabb.get_center()
	var size := aabb.size
	var radius := size.length() * 0.5
	var dist := radius / tan(deg_to_rad(cam.fov * 0.5)) * 0.78
	var target := c
	var eye := c
	match view:
		"front":
			eye = c + Vector3(0.12, 0.3, 1.0).normalized() * dist
		"low":
			cam.fov = float(_arg("fov", "55"))
			eye = Vector3(c.x + size.x * 0.45, 1.6, aabb.end.z + maxf(5.0, size.x * 0.55))
			target = Vector3(c.x, minf(c.y, 3.5), c.z)
		"rear":
			eye = c + Vector3(-0.6, 0.45, -1.0).normalized() * dist
		"top":
			eye = c + Vector3(0.05, 1.0, 0.35).normalized() * dist
		"walk":
			cam.fov = float(_arg("fov", "70"))
			eye = Vector3(c.x, 1.65, aabb.end.z - minf(size.z * 0.25, 4.0))
			target = Vector3(c.x + size.x * 0.1, 1.5, aabb.position.z)
		_:
			eye = c + Vector3(0.6, 0.4, 1.0).normalized() * dist
	var eye_over := _vec(_arg("eye", ""))
	var at_over := _vec(_arg("at", ""))
	if eye_over != Vector3.INF:
		eye = eye_over
	if at_over != Vector3.INF:
		target = at_over
	cam.look_at_from_position(eye, target, Vector3.UP if view != "top" or eye_over != Vector3.INF else Vector3.FORWARD)
	cam.current = true
	for f in 12:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(out)
	print("SHOT ", out, " ", error_string(err), " bounds ", aabb.position, " size ", size)
	quit(0)


## Moving parts of a ride (every mesh is drawn, parts included): `SPIN_*` turned `degrees` about
## its local `axis` (x or y), `HANG_*` turned back by as much so they stay level, `BOB_*` raised
## `bob` metres. Only to check the pivots in a still.
func _pose_parts(node: Node3D, degrees: float, axis: String, bob: float) -> void:
	var dir := Vector3.UP if axis == "y" else Vector3.RIGHT
	for n in node.find_children("*", "Node3D", true, false):
		var part := n as Node3D
		var nm := String(part.name)
		if nm.begins_with("SPIN_"):
			part.rotate_object_local(dir, deg_to_rad(degrees))
		elif nm.begins_with("HANG_"):
			part.rotate_object_local(dir, deg_to_rad(-degrees))
		elif nm.begins_with("BOB_"):
			part.position.y += bob
	print("posed: turn ", degrees, " about ", axis, ", bob ", bob)


func _ground(scene: Node3D, kind: String, aabb: AABB) -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	match kind:
		"road":
			gm.albedo_color = Color(0.3, 0.3, 0.31)
		"sand":
			gm.albedo_color = Color(0.78, 0.68, 0.5)
		"grass":
			gm.albedo_color = Color(0.36, 0.46, 0.22)
		"concrete":
			gm.albedo_color = Color(0.6, 0.58, 0.54)
		_:
			gm.albedo_color = Color(0.55, 0.47, 0.36)
	gm.roughness = 1.0
	ground.material_override = gm
	ground.position.y = -0.03
	scene.add_child(ground)
	if kind != "road" and kind != "sand":
		# a strip of road in front of the model (the street side is +z)
		var road := MeshInstance3D.new()
		var rm := PlaneMesh.new()
		rm.size = Vector2(600, 9)
		road.mesh = rm
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.27, 0.27, 0.28)
		road.material_override = rmat
		road.position = Vector3(0, -0.02, aabb.end.z + 6.5)
		scene.add_child(road)


func _load(path: String, atlas: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = GLTFState.HANDLE_BINARY_DISCARD_TEXTURES
	if doc.append_from_file(path, state) != OK:
		push_error("cannot load " + path)
		return null
	var scene := doc.generate_scene(state) as Node3D
	var image := Image.load_from_file(ProjectSettings.globalize_path(atlas))
	if image == null:
		push_error("cannot load " + atlas)
		return null
	image.generate_mipmaps()
	var tex := ImageTexture.create_from_image(image)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.92
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	var drawn := 0
	for n in scene.find_children("*", "ImporterMeshInstance3D", true, false):
		var imi := n as ImporterMeshInstance3D
		var mi := MeshInstance3D.new()
		mi.name = imi.name
		mi.transform = imi.transform
		mi.mesh = imi.mesh.get_mesh()
		var parent := imi.get_parent()
		parent.remove_child(imi)
		parent.add_child(mi)
		# a ride's parts hang under one another (HANG_ under SPIN_): keep the children
		for child in imi.get_children():
			imi.remove_child(child)
			mi.add_child(child)
		imi.free()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).begins_with("COL_"):
			mi.visible = false
			continue
		mi.material_override = mat
		drawn += 1
	print("loaded ", path, " meshes drawn ", drawn, " atlas ", image.get_width(), "x", image.get_height())
	return scene


func _environment(scene: Node3D, hour: float) -> void:
	var sun := DirectionalLight3D.new()
	var elevation := clampf(70.0 - absf(hour - 12.5) * 11.0, 8.0, 70.0)
	sun.rotation_degrees = Vector3(-elevation, -140, 0)
	sun.light_color = Color(1.0, 0.86, 0.68) if elevation < 30.0 else Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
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
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.9, 0.82, 0.7)
	env.fog_density = 0.0015
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
