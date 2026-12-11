extends Node3D
## The work of `hands_shots.gd`. Not a test.


func run(args: PackedStringArray) -> void:
	var out := "user://hands"
	var ids := PackedStringArray(["police-constable", "it-professional-m", "homemaker", "young-man", "nurse", "auto-driver"])
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		if a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.5, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.1
	add_child(cam)
	cam.make_current()
	var pool := PeoplePool.new()
	add_child(pool)
	print(await pool.prepare(ids))
	await pool.gaits_ready(ids)
	for far: bool in [false, true]:
		var views: Array[PersonView] = []
		var i := 0
		for id in ids:
			var v := pool.make_view(id)
			add_child(v)
			v.position = Vector3((i - (ids.size() - 1) * 0.5) * 0.62, 0, 0)
			v.rotation.y = PI * 0.85
			v.visible = true
			v.load_actions()
			for n in v.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				mi.visibility_range_begin = 0.0
				mi.visibility_range_end = 0.0
				mi.visible = String(mi.name).ends_with("_LOD1") == far
			views.append(v)
			i += 1
		await get_tree().create_timer(3.0).timeout
		for clip: String in ["idle", "walk", "run", "jab", "kick", "flinch"]:
			for v in views:
				v.play(StringName(clip) if clip in ["idle", "walk", "run"] else &"idle", {"walk": 1.3, "run": 3.4}.get(clip, 0.0))
				if clip == "jab":
					CombatFx.strike(v, &"cross", 1, -1.0)
				elif clip == "kick":
					CombatFx.kick(v, &"front_kick", 1, -1.0)
				elif clip == "flinch":
					v.play_flinch(v.global_position + v.global_basis * Vector3(0, 1.2, 1.0), 1.5)
			for k in 40 if clip in ["idle", "walk", "run"] else 14:
				for v in views:
					v.advance(1.0 / 60.0, 1.0, true)
				await get_tree().process_frame
			cam.position = Vector3(0, 1.05, 6)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, "far" if far else "near", clip])
		for v in views:
			v.queue_free()
	print("done")
