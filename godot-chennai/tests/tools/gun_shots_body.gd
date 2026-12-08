extends Node
## The work of `gun_shots.gd` (see there).

var out := "user://gun_shots"
var g: CombatGround
var plane: MeshInstance3D


func _ready() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _drawn() -> void:
	await RenderingServer.frame_post_draw


func _save(file: String) -> void:
	await _drawn()
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join(file))
	print("saved ", out.path_join(file))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	g = CombatGround.make_fight("user://shots-save.json", "user://shots-weapons.json", true)
	add_child(g)
	_dress()
	await _wait(2)
	print("fight: ", await g.ready_fight())
	print("figure: ", await g.rig.load_figure())
	g.to_stage("bike-thieves", 3400)
	await _wait(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	plane.position = Vector3(o.x, 0.0, o.z)
	var cw := g.combat
	for i in 300:
		await _wait(1)
		if cw.combat.enemies.size() >= 3:
			break
	var e: Combat.Enemy = cw.combat.enemies[0]
	g.put(e.x + 1.2, e.z + 8.0, 0.2)
	cw.combat.health = 100.0
	await _wait(40)
	# G-1340: the issued pistol stays away (hands free) until DRAW.
	await _save("00_hands_free.png")
	cw.arms.take_out("pistol")
	await _wait(40)
	await _save("01_pistol_held.png")
	g.rig.controls.fire_held = true
	await _wait(14)
	await _save("02_pistol_aim_crosshair.png")
	cw.gunplay.last_shot = {}
	for i in 40:
		await _wait(1)
		if not cw.gunplay.last_shot.is_empty():
			break
	await _save("03_pistol_shot_flash_tracer.png")
	g.rig.controls.fire_held = false
	print("shot: ", cw.gunplay.last_shot)
	cw.combat.health = 100.0
	cw.combat.arsenal.give("shotgun", 10)
	cw.combat.arsenal.select("shotgun")
	cw.arms.take_out("shotgun")
	await _wait(20)
	g.rig.controls.fire_held = true
	await _wait(16)
	await _save("04_shotgun_aim.png")
	cw.gunplay.last_shot = {}
	for i in 60:
		await _wait(1)
		if not cw.gunplay.last_shot.is_empty():
			break
	await _save("05_shotgun_blast.png")
	g.rig.controls.fire_held = false
	await _wait(80)
	await _save("06_shotgun_lowered.png")
	# A side view of the held pistol: the camera turned to the player's right.
	cw.combat.arsenal.select("pistol")
	cw.arms.take_out("pistol")
	g.rig.camera.yaw = g.rig.body.yaw - 1.3
	g.rig.controls.fire_held = true
	await _wait(20)
	g.rig.controls.fire_held = false
	await _save("07_pistol_aim_back.png")
	# Close-ups from the player's right with a camera of its own: each gun lowered, then raised.
	var close := Camera3D.new()
	close.fov = 35.0
	add_child(close)
	var fig := g.rig.body.figure
	var n := 8
	for id: String in ["pistol", "shotgun", "smg"]:
		cw.combat.arsenal.give(id, 20)
		cw.combat.arsenal.select(id)
		cw.arms.take_out(id)
		for aimed: bool in [false, true]:
			# Held: long enough for the last aim to come down (AimPose hold) and the draw to end.
			for i in (40 if aimed else 110):
				cw.combat.health = 100.0
				if aimed:
					fig.aim_gun(g.rig.body.facing(), 0.2)
				await _wait(1)
			var feet := g.rig.body.global_position
			var fwd := g.rig.body.facing()
			var right := fwd.cross(Vector3.UP).normalized()
			close.global_position = feet + right * 2.4 + fwd * 0.6 + Vector3(0.0, 1.45, 0.0)
			close.look_at(feet + fwd * 0.25 + Vector3(0.0, 1.2, 0.0), Vector3.UP)
			close.make_current()
			close.reset_physics_interpolation()
			await _wait(1)
			await _save("%02d_close_%s_%s.png" % [n, id, "aimed" if aimed else "held"])
			n += 1
	# Hands free, then a bag by its handle (the same close camera).
	cw.arms.holster()
	for carried: StringName in [&"", &"bag"]:
		if carried != &"":
			fig.carry(true, carried)
		for i in 50:
			cw.combat.health = 100.0
			await _wait(1)
		var feet := g.rig.body.global_position
		var fwd := g.rig.body.facing()
		var right := fwd.cross(Vector3.UP).normalized()
		close.global_position = feet + right * 2.4 + fwd * 0.6 + Vector3(0.0, 1.45, 0.0)
		close.look_at(feet + fwd * 0.25 + Vector3(0.0, 1.0, 0.0), Vector3.UP)
		close.reset_physics_interpolation()
		await _wait(1)
		await _save("%02d_close_%s.png" % [n, "bag" if carried != &"" else "hands_free"])
		n += 1
	get_tree().quit()


## A visible ground, sky and sun for the pictures.
func _dress() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.74, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.light_energy = 1.2
	add_child(sun)
	plane = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.46, 0.44, 0.4)
	pm.material = mat
	plane.mesh = pm
	g.add_child(plane)
