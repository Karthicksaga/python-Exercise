extends Node
## The body of `blast_shots.gd` (a Node, loaded once the autoloads exist).

var yard: VehicleYard
var out := "user://blast"
var preset := "high"
var _tag := "high"


func _ready() -> void:
	_run.call_deferred()


func _arg(arg_name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % arg_name):
			return a.trim_prefix("--%s=" % arg_name)
		if a == "--%s" % arg_name:
			return "1"
	return fallback


func _run() -> void:
	out = _arg("out", out)
	preset = _arg("preset", "high")
	_tag = preset + ("_night" if _arg("night", "") != "" else "")
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().process_frame
	yard = VehicleYard.new()
	add_child(yard)
	await yard.load_player()
	await get_tree().physics_frame
	var level := QualitySettings.LOW if preset == "low" else (QualitySettings.MEDIUM if preset == "medium" else QualitySettings.HIGH)
	yard.wiring.apply_fire_budget(FireBudget.from_values(QualitySettings.values(level)))
	yard.wiring.reduced_motion = _arg("reduced", "") != ""
	if _arg("night", "") != "":
		for n in yard.get_children():
			var sun := n as DirectionalLight3D
			if sun != null:
				sun.light_energy = 0.05
			var env := n as WorldEnvironment
			if env != null:
				env.environment.ambient_light_energy = 0.08
				env.environment.background_energy_multiplier = 0.08
	var car := yard.spawn(&"hatchback", Vector3(0, 0, -30), 0.4, &"ride")
	await _steps(40)
	# The player on foot 13 m off, watching (in the picture for scale).
	yard.rider.place(car.global_position + Vector3(-6.0, 0.05, 7.5), -0.75)
	yard.rig.camera.camera.current = false
	var cam := Camera3D.new()
	cam.fov = 60.0
	yard.add_child(cam)
	cam.look_at_from_position(car.global_position + Vector3(-8.0, 2.6, 10.5), car.global_position + Vector3(0.4, 2.0, 0.0))
	cam.current = true
	yard.controls.visible = false
	yard.rig.controls.visible = false
	var t0 := Time.get_ticks_usec()
	var frames := 0
	# Dented and smoking.
	for i in 4:
		car.add_damage(VehicleHealth.REFERENCE_KMH)
	await _steps(150)
	await _shot("01_smoking")
	# Alight: the first flames.
	while car.body.stage() < VehicleHealth.Stage.BURNING:
		car.add_damage(VehicleHealth.REFERENCE_KMH)
	await _steps(45)
	await _shot("02_alight")
	# The fire grown, a second before the blast.
	await _steps(roundi((car.body.burn_left() - 1.0) * 60.0))
	await _shot("03_grown")
	var blew := [false]
	yard.wiring.exploded.connect(func(_n: Node3D, _at: Vector3) -> void: blew[0] = true)
	for i in 60 * 3:
		if blew[0]:
			break
		await get_tree().physics_frame
	await _frames(2)
	await _shot("04_flash")
	await _steps(18)
	await _shot("05_fireball")
	await _steps(40)
	await _shot("06_debris")
	await _steps(60)
	await _shot("07_smoke")
	await _steps(60 * 5)
	await _shot("08_aftermath")
	await _steps(60 * 22)
	await _shot("09_late")
	var fx := yard.wiring.explosions
	print("[blast_shots] %s: drawn glow %d smoke %d debris %d, active %d, car visible %s, %d frames in %.1f s" % [preset, fx.drawn(0), fx.drawn(1), fx.drawn(2), fx.active(), car.visible, frames, (Time.get_ticks_usec() - t0) / 1e6])
	get_tree().quit(0)


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/blast_%s_%s.png" % [out, _tag, shot_name]
	var err := image.save_png(path)
	var fx := yard.wiring.explosions
	var e := yard.wiring.effects
	print("screenshot %s (%dx%d): %s; glow %d smoke %d debris %d; fire %d puffs %d; draw calls %d" % [path, image.get_width(), image.get_height(), error_string(err), fx.drawn(0), fx.drawn(1), fx.drawn(2), e.alive(CrashEffects.Pool.FIRE), e.alive(CrashEffects.Pool.PUFF), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _steps(n: int) -> void:
	for i in maxi(0, n):
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
