extends SceneTree
## Review screenshots of the "real Chennai" prototype buildings (`assets/buildings/proto_real`),
## textured by their atlas PNG the way hero landmarks are (`LandmarkModels.atlas_material`), in
## the Compatibility renderer. Not a test; output is not committed.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 1830x824 --script res://tests/tools/proto_building_shot.gd -- <out.png> <view> [hour]
##
## view: street (the street faces, three-quarter), low (eye level from the pavement), rear, top.

const DIR := "res://assets/buildings/proto_real/"
const MODELS := [["proto_anna_nagar_house", Vector3(-9.0, 0.0, 0.0)], ["proto_avenue_shops", Vector3(10.0, 0.0, 2.0)]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://proto.png"
	var view := args[1] if args.size() > 1 else "street"
	var scene := Node3D.new()
	root.add_child(scene)
	_environment(scene, float(args[2]) if args.size() > 2 else 16.0)
	var top := 0.0
	for m: Array in MODELS:
		var node := _load(DIR + String(m[0]) + ".glb", DIR + String(m[0]) + "_atlas.png")
		if node == null:
			quit(1)
			return
		node.position = m[1]
		scene.add_child(node)
		for n in node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			top = maxf(top, mi.global_position.y + mi.get_aabb().end.y)
	# A ground slab and a strip of road in front (the street is +Z after export_yup).
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.47, 0.36)
	ground.material_override = gm
	ground.position.y = -0.02
	scene.add_child(ground)
	var road := MeshInstance3D.new()
	var rm := PlaneMesh.new()
	rm.size = Vector2(120, 9)
	road.mesh = rm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.27, 0.27, 0.28)
	road.material_override = rmat
	road.position = Vector3(0, 0.0, 8.5)
	scene.add_child(road)
	var cam := Camera3D.new()
	cam.fov = 45.0
	cam.far = 500.0
	scene.add_child(cam)
	var target := Vector3(0.5, clampf(top, 2.0, 14.0) * 0.4, 2.0)
	var eye: Vector3
	match view:
		"low":
			eye = Vector3(14.0, 1.6, 22.0)
		"rear":
			eye = Vector3(-16.0, 9.0, -26.0)
		"top":
			eye = Vector3(0.5, 48.0, 2.1)
		_:
			eye = Vector3(18.0, 10.0, 30.0)
	cam.look_at_from_position(eye, target, Vector3.UP if view != "top" else Vector3.FORWARD)
	cam.current = true
	for f in 10:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(out)
	print("SHOT ", out, " ", error_string(err))
	quit(0)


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
	# The runtime loader gives MeshInstance3D nodes (the editor's importer nodes only inside the
	# editor); handle both. Collision boxes are hidden; everything else takes the atlas.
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
	sun.directional_shadow_max_distance = 120.0
	scene.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.54, 0.8)
	sm.sky_horizon_color = Color(0.94, 0.8, 0.62)
	sm.ground_horizon_color = Color(0.85, 0.72, 0.56)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
