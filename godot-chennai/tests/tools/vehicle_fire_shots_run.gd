extends Node
## The body of `vehicle_fire_shots.gd` (a Node, loaded once the autoloads exist).


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var shot := "fire"
	var out := "user://fire.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await get_tree().process_frame
	var yard := VehicleYard.new()
	add_child(yard)
	await yard.load_player()
	await get_tree().physics_frame
	match shot:
		"fire", "burned":
			var v := yard.spawn(&"hatchback", Vector3(0, 0, -20), 0.0, &"ride")
			await _frames(30)
			yard.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), 0.0)
			await get_tree().physics_frame
			yard.driving.enter(v)
			await _until(func() -> bool: return yard.driving.mode() == &"driving", 600)
			for n in roundi(v.type.durability.hits):
				v.add_damage(VehicleHealth.REFERENCE_KMH)
				await _frames(2)
			if shot == "fire":
				await _until(func() -> bool: return false, 80)
			else:
				yard.wiring.get_out()
				await _until(func() -> bool: return yard.driving.mode() == &"foot", 300)
				yard.rider.place(v.global_position + Vector3(9, 0.05, 6), 0.0)
				await _until(func() -> bool: return v.body.stage() == VehicleHealth.Stage.WRECK, 60 * 15)
				await _until(func() -> bool: return false, 60 * 3)
				yard.rig.camera.camera.current = false
				var cam := Camera3D.new()
				yard.add_child(cam)
				cam.look_at_from_position(v.global_position + Vector3(5.0, 2.2, 4.5), v.global_position + Vector3(0, 0.6, -0.5))
				cam.current = true
				yard.controls.visible = false
		"pole":
			var models := CityModels.create(false)
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.roughness = 0.8
			var pole_z := -60.0
			var street := BreakableBody.new()
			street.set_meta(&"cell", Vector2i.ZERO)
			var build := ChunkBuilder.Build.new()
			var standing := MeshInstance3D.new()
			standing.mesh = models.pole.commit(mat)
			standing.position = Vector3(0.3, 0, pole_z)
			yard.add_child(standing)
			build.objects_mesh = standing
			var half := Vector3(StreetFurniture.POLE_HALF + 0.02, StreetFurniture.POLE_HEIGHT / 2.0, StreetFurniture.POLE_HALF + 0.02)
			Knockables.add(street, build.knocks, &"pole", models.pole, Vector3(0.3, 0, pole_z), half, 0.0, 0, models.pole.vertex_count(), 0, 1)
			build.street = street
			yard.add_child(street)
			var knocks := StreetKnocks.make(yard.driving, null, yard.wiring.effects)
			knocks.builds = func(_cell: Vector2i) -> ChunkBuilder.Build: return build
			knocks.material = mat
			yard.add_child(knocks)
			var v := yard.spawn(&"hatchback", Vector3(0, 0, pole_z + 10.0), 0.0, &"ride")
			await _frames(30)
			yard.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), 0.0)
			await get_tree().physics_frame
			yard.driving.enter(v)
			await _until(func() -> bool: return yard.driving.mode() == &"driving", 600)
			v.set_speed(45.0 / 3.6)
			await _until(func() -> bool: return street.is_down(0), 240)
			await _until(func() -> bool: return false, int(_arg("after", "90")))
			print("pole: down %s, car %.0f km/h, health %.0f, stats %s, mesh verts %d" % [street.is_down(0), v.linear_velocity.length() * 3.6, v.body.health, knocks.stats, (standing.mesh as ArrayMesh).surface_get_array_len(0)])
			yard.rig.camera.camera.current = false
			var cam := Camera3D.new()
			yard.add_child(cam)
			cam.look_at_from_position(Vector3(9.0, 3.0, pole_z + 4.0), Vector3(0, 2.0, pole_z - 3.0))
			cam.current = true
			yard.controls.visible = false
	await _frames(3)
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(out)
	print("screenshot %s (%dx%d, %s): %s" % [out, image.get_width(), image.get_height(), shot, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call() == true:
			return
		await get_tree().physics_frame
