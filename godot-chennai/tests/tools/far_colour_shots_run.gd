extends Node
## The work of `far_colour_shots.gd` (see there).


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := "hatch_b,sedan_b"
	var variation := 0.0
	var out := "user://far_colour"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--variation="):
			variation = float(a.trim_prefix("--variation="))
	DirAccess.make_dir_recursive_absolute(out)
	var yard := VehicleYard.new()
	add_child(yard)
	await yard.load_player()
	await get_tree().physics_frame
	yard.rig.controls.visible = false
	yard.controls.visible = false
	var cam := Camera3D.new()
	yard.add_child(cam)
	cam.current = true
	var at := Vector3(30, 0, -40)
	for id: String in only.split(","):
		var v := TrafficVehicleView.make(StringName(id), variation)
		yard.add_child(v)
		v.set_shown(true)
		v.global_position = at + Vector3(0, v.ride_height(), 0)
		for k in 30:
			await get_tree().process_frame
		var tag := "%s_%s" % [id, v.paint.to_html(false)]
		var aim := at + Vector3(0, 0.7, 0)
		var dir := Vector3(1.0, 0.25, -0.8).normalized()
		for shot: Array in [["near", 7.0, 40.0], ["far", 60.0, 40.0 * 7.0 / 60.0]]:
			cam.fov = float(shot[2])
			cam.look_at_from_position(aim + dir * float(shot[1]), aim)
			for k in 6:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, shot[0]]))
		v.queue_free()
		await get_tree().process_frame
	print("[far_colour_shots] done")
	get_tree().quit()
