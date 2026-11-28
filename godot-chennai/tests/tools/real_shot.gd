extends SceneTree
## Review sheet of any GLB (the Sketchfab picks built with tools/blender/real/common.py) in the
## game's Compatibility renderer, beside the artist's Sketchfab thumbnail. Not a test; the output
## goes to a scratch folder, never into the repository.
##
##   APPDATA=$(mktemp -d -p D:/tmp-build) timeout 180 godot --path . --rendering-method gl_compatibility \
##     --rendering-driver opengl3 --audio-driver Dummy --resolution 640x480 \
##     --script res://tests/tools/real_shot.gd -- \
##     --glb=D:/tmp-build/real/L1/goods_mini.glb --id=L1 --facing=vehicle --out=D:/tmp-build/shots/L1.png
##
## --glb      absolute path or res:// path of the GLB (loaded at run time with GLTFDocument, so no
##            import step and no import lock are needed).
## --id       pick id: the preview is D:/chennai-asset-src/<id>/preview.jpg (or give --preview=<file>).
## --facing   vehicle (front towards -Z, docs/vehicles.md) or prop (front towards +Z, like the cast
##            and animals; the default). The angles are taken relative to that front.
## --out      the PNG to write. --hour (default 16 = 4 pm sun), --ground (road, concrete, grass, sand),
##            --post=0 hides the 1.7 m grey post that stands beside the model (on its +X side) for scale.
##            Skinned models are framed from their posed bones (their mesh bounds are in bind space).
##
## The sheet: four renders in a 2 x 2 grid (front three-quarter, left side, rear three-quarter,
## high three-quarter from the front right), the preview to their right scaled to the grid's
## height. A line "REAL_SHOT {json}" reports triangles, size and the output path.

const SRC_ROOT := "D:/chennai-asset-src/"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path) if path.begins_with("res://") else path


func _run() -> void:
	await process_frame
	var glb := _abs(_arg("glb", "res://assets/animals/real/street_dog.glb"))
	var out := _abs(_arg("out", "D:/tmp-build/shots/real_shot.png"))
	var pick := _arg("id", "")
	var preview_path := _arg("preview", (SRC_ROOT + pick + "/preview.jpg") if pick != "" else "")
	var facing := _arg("facing", "prop")
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var scene := Node3D.new()
	root.add_child(scene)
	_environment(scene, float(_arg("hour", "16.0")))
	_ground(scene, _arg("ground", "road"))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(glb, state) != OK:
		push_error("cannot load " + glb)
		quit(1)
		return
	var model := doc.generate_scene(state) as Node3D
	scene.add_child(model)
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null and not player.get_animation_list().is_empty():
		var clips := player.get_animation_list()
		player.play("idle" if clips.has("idle") else clips[0])
		player.seek(0.0, true)
		player.pause()
	var stats := {"triangles": 0, "meshes": 0}
	var aabb := _bounds(model, stats)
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
		var gap := maxf(0.3, aabb.size.x * 0.15)
		post.position = Vector3(aabb.end.x + gap, 0.85, aabb.get_center().z)
		scene.add_child(post)
		aabb = aabb.merge(AABB(Vector3(aabb.end.x + gap - 0.04, 0.0, aabb.get_center().z - 0.04), Vector3(0.08, 1.7, 0.08)))
	var cam := Camera3D.new()
	cam.fov = 32.0
	cam.near = 0.02
	cam.far = 4000.0
	scene.add_child(cam)
	cam.current = true
	var front := Vector3(0.0, 0.0, -1.0) if facing == "vehicle" else Vector3(0.0, 0.0, 1.0)
	var left := front.cross(Vector3.UP) * -1.0
	var dirs: Array[Vector3] = [
		(front + left * 0.8 + Vector3.UP * 0.35).normalized(),
		(left + Vector3.UP * 0.12).normalized(),
		(-front + left * 0.7 + Vector3.UP * 0.35).normalized(),
		(front - left * 0.8 + Vector3.UP * 1.1).normalized(),
	]
	var c := aabb.get_center()
	var radius := maxf(aabb.size.length() * 0.5, 0.15)
	var dist := radius / tan(deg_to_rad(cam.fov * 0.5)) * 1.02
	var shots: Array[Image] = []
	for d in dirs:
		cam.look_at_from_position(c + d * dist, c, Vector3.UP)
		for f in 8:
			await process_frame
		shots.append(root.get_viewport().get_texture().get_image())
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var grid_h := h * 2
	var preview: Image = null
	if preview_path != "" and FileAccess.file_exists(preview_path):
		preview = Image.load_from_file(preview_path)
	var pw := 0
	if preview != null:
		pw = int(float(preview.get_width()) * float(grid_h) / float(preview.get_height()))
		preview.resize(pw, grid_h, Image.INTERPOLATE_BILINEAR)
		preview.convert(Image.FORMAT_RGBA8)
	var sheet := Image.create(w * 2 + pw + (8 if pw > 0 else 0), grid_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.12, 0.12))
	for i in shots.size():
		var s := shots[i]
		s.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(s, Rect2i(0, 0, w, h), Vector2i((i % 2) * w, floori(i / 2.0) * h))
	if preview != null:
		sheet.blit_rect(preview, Rect2i(0, 0, pw, grid_h), Vector2i(w * 2 + 8, 0))
	sheet.save_png(out)
	var size := aabb.size
	print("REAL_SHOT ", JSON.stringify({"out": out, "glb": glb, "triangles": stats["triangles"], "meshes": stats["meshes"],
		"size_xyz_m_with_post": [snappedf(size.x, 0.01), snappedf(size.y, 0.01), snappedf(size.z, 0.01)],
		"preview": preview != null}))
	quit(0)


func _bounds(node: Node, stats: Dictionary) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		stats["meshes"] = int(stats["meshes"]) + 1
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			stats["triangles"] = int(stats["triangles"]) + (floori(idx.size() / 3.0) if idx.size() > 0 else floori(verts.size() / 3.0))
		var b := mi.global_transform * mi.get_aabb()
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if mi.skin != null and skel != null and skel.get_bone_count() > 1:
			# A skinned mesh reports its bounds in bind space: frame it from the posed bones instead,
			# padded by a fifth of their spread for the flesh around them.
			var bb := AABB(skel.global_transform * skel.get_bone_global_pose(0).origin, Vector3.ZERO)
			for i in skel.get_bone_count():
				bb = bb.expand(skel.global_transform * skel.get_bone_global_pose(i).origin)
			var pad := bb.size.length() * 0.2
			b = bb.grow(pad)
			b.position.y = maxf(b.position.y, 0.0)
			b.size.y = maxf(b.size.y, pad)
		box = b if first else box.merge(b)
		first = false
	return box


func _ground(scene: Node3D, kind: String) -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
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
	sun.directional_shadow_max_distance = 60.0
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
