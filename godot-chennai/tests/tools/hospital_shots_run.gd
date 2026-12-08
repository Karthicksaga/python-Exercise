extends Node
## The work of `hospital_shots.gd`, loaded once the autoloads exist. Not a test.

const MAIN := "res://src/app/main.tscn"


func _shot(path: String) -> void:
	for i in 8:
		await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	print("screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func run(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	await get_tree().process_frame
	var main: Main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 300:
		if main.state == &"title":
			break
		await get_tree().physics_frame
	main.play()
	await _wait(120)
	var cw := main.combat
	var flow := cw._respawn_flow()
	flow.wake.finish()
	await _wait(30)
	print("start player at %s" % WorldOrigin.to_world(main.rig.body.global_position))
	for site in HospitalSites.all():
		# Knocked out a little way down the street from the gate.
		var near := site.to_world(Vector3(60.0, 0.0, 8.0))
		WorldOrigin.recentre(near.x, near.y)
		main.rig.place(WorldOrigin.to_scene_xz(near.x, near.y, 0.3), 0.0)
		await _wait(30)
		cw._handle(cw.combat.hurt(500.0), near)
		for i in 60 * 60:
			if flow.state == &"ko_panel":
				break
			await get_tree().physics_frame
		await _shot("%s_%s_panel.png" % [out, site.id])
		flow.ko_screen.wake_button.pressed.emit()
		for i in 60 * 90:
			if flow.state == &"":
				break
			await get_tree().physics_frame
		await _wait(90)
		var at := WorldOrigin.to_world(main.rig.body.global_position)
		var buildings := flow._footprints(at)
		var inside := WakeSpot.in_building(buildings, StreetFurniture.building_boxes(buildings), at)
		print("%s: woke at %s (wake spot %s, off %.1f m), inside a building: %s, yaw %.2f (street %.2f), buildings round %d" % [site.id, at, site.wake(), at.distance_to(site.wake()), inside, main.rig.body.yaw, site.wake_yaw(), buildings.size()])
		await _shot("%s_%s_wake.png" % [out, site.id])
		# Turned round: the entrance behind.
		var cam := main.rig.camera
		cam.yaw = site.wake_yaw() + PI
		cam.pitch = 0.12
		cam.snap()
		await _wait(20)
		await _shot("%s_%s_entrance.png" % [out, site.id])
		var game_cam := get_tree().root.get_camera_3d()
		var free := Camera3D.new()
		free.fov = 60.0
		get_tree().root.add_child(free)
		var views := {"street": [Vector3(11.0, 3.0, 17.0), Vector3(-2.0, 3.5, -14.0)], "above": [Vector3(30.0, 30.0, 24.0), Vector3(0.0, 2.0, -16.0)], "bay": [Vector3(3.0, 3.2, -4.0), Vector3(12.0, 1.2, -14.0)], "benches": [Vector3(-7.0, 2.4, -5.0), Vector3(-16.0, 0.8, -14.0)]}
		for name: String in views:
			var eye: Vector3 = views[name][0]
			var look: Vector3 = views[name][1]
			var e := site.to_world(eye)
			var l := site.to_world(look)
			free.global_position = WorldOrigin.to_scene_xz(e.x, e.y, eye.y)
			free.look_at(WorldOrigin.to_scene_xz(l.x, l.y, look.y))
			free.make_current()
			await _wait(20)
			await _shot("%s_%s_%s.png" % [out, site.id, name])
		game_cam.make_current()
		free.queue_free()
		print("%s: draw calls %d, primitives %d" % [site.id, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit(0)
