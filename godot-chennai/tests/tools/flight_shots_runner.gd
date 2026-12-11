extends Node
## The work of `flight_shots.gd`, loaded once the autoloads exist. Not a test.

const MAIN := "res://src/app/main.tscn"

var out := "user://flight"
var main: Main = null


func _arg(name_: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name_):
			return a.trim_prefix("--%s=" % name_)
	return fallback


func _shot(name_: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	var path := "%s_%s.png" % [out, name_]
	print("[flight] screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])


## Physics frames, the player's health kept full (the police would knock them out mid-shot).
func _wait(frames: int) -> void:
	for i in frames:
		if main != null and main.combat != null:
			main.combat.combat.health = Combat.PLAYER_MAX_HEALTH
		await get_tree().physics_frame


func _stats(label: String, frames: int = 240) -> void:
	var draws := 0
	var prims := 0
	var total := 0
	var worst := 0
	for i in frames:
		if main != null and main.combat != null:
			main.combat.combat.health = Combat.PLAYER_MAX_HEALTH
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		var spent := Time.get_ticks_usec() - t
		total += spent
		worst = maxi(worst, spent)
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("[flight] %s: %d draw calls, %dk primitives, frame mean %.2f ms, worst %.2f ms, video %.0f MB" % [label, draws / frames, prims / frames / 1000, total / 1000.0 / frames, worst / 1000.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])


func run() -> void:
	out = _arg("out", out)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var preset := _arg("preset", "low")
	var level := QualitySettings.LOW if preset == "low" else (QualitySettings.MEDIUM if preset == "medium" else QualitySettings.HIGH)
	QualitySettings.shared().hold_preset(level)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 240:
		if main.state == &"title" and main.loading_done:
			break
		await get_tree().physics_frame
	main.play()
	# --hour=H: the time of day.
	if _arg("hour", "") != "":
		GameLoop.clock.hour = float(_arg("hour", ""))
	await _wait(150)
	print("[flight] preset %s" % QualitySettings.shared().preset_name())
	await _stats("on foot at the start")
	var flight := main.world.find_child("Flight", true, false) as FlightWiring
	if flight == null:
		print("[flight] no FlightWiring")
		get_tree().quit(1)
		return
	for i in 60 * 30:
		if flight.pad != Vector3.INF or flight.finder.failed:
			break
		await _wait(1)
	if flight.pad == Vector3.INF:
		print("[flight] no pad found (tried %d, failed %s)" % [flight.finder.tried, flight.finder.failed])
		get_tree().quit(1)
		return
	var spawn: Vector2 = main.world.spawn["point"]
	print("[flight] pad at world %s, %.0f m from the start, heading %.2f" % [flight.pad_world, flight.pad_world.distance_to(spawn), flight.pad_heading])
	var rig := main.rig
	if _arg("only", "") == "police":
		await _police(flight.heli.global_transform * Vector3(7.0, 0.05, -3.0), flight.pad_heading)
		get_tree().quit(0)
		return
	var side := flight.heli.global_transform * Vector3(4.2, 0.05, -1.0)
	rig.place(side, flight.pad_heading + PI * 0.5)
	await _wait(40)
	await _shot("01_pad_fly")
	await _stats("on foot by the parked helicopter")
	flight.board()
	await _wait(60)
	await _shot("02_aboard_ground")
	flight.controls.up_button.set_held(true)
	for i in 60 * 20:
		if flight.heli.agl != INF and flight.heli.agl >= 60.0:
			break
		await _wait(1)
	flight.controls.up_button.set_held(false)
	await _wait(60)
	await _shot("03_hover_60m")
	await _stats("hovering at %.0f m" % flight.heli.agl)
	flight.controls.stick.value = Vector2(0.0, 1.0)
	await _wait(240)
	await _shot("04_full_speed")
	await _stats("flying at %.0f km/h, %.0f m up" % [flight.heli.velocity.length() * 3.6, flight.heli.agl])
	flight.controls.stick.value = Vector2(0.6, 0.6)
	await _wait(90)
	await _shot("05_turning")
	flight.controls.stick.value = Vector2(0.0, 0.0)
	flight.controls.up_button.set_held(true)
	await _wait(60 * 14)
	flight.controls.up_button.set_held(false)
	await _wait(30)
	await _shot("06_ceiling")
	await _stats("at the ceiling (%.0f m, cap %.0f)" % [flight.heli.agl, flight.heli.flight.ceiling])
	# Back over the pad (put there: the flight out wandered over the streets) and down onto it.
	flight.heli.global_position = flight._pad_scene() + Vector3(0.0, 40.0, 0.0)
	flight.heli.velocity = Vector3.ZERO
	flight.heli.flight.velocity = Vector3.ZERO
	flight.heli.reset_physics_interpolation()
	await _wait(30)
	flight.controls.down_button.set_held(true)
	for i in 60 * 60:
		if flight.heli.flight.grounded:
			break
		await _wait(1)
	flight.controls.down_button.set_held(false)
	await _wait(60)
	print("[flight] landed: grounded %s, wrecked %s, last impact %s, flying step max %d us" % [flight.heli.flight.grounded, flight.heli.wrecked, flight.heli.last_impact, flight.usec_max])
	await _shot("07_landed_get_out")
	flight.get_out()
	await _wait(30)
	await _shot("08_out")
	if _arg("only", "") == "ui":
		get_tree().quit(0)
		return
	await _police(rig.body.global_position, flight.pad_heading)
	get_tree().quit(0)


## Five stars (the police helicopter, by day and at night), then three (the bikes riding in).
func _police(at: Vector3, heading: float) -> void:
	var rig := main.rig
	var police := main.combat.police
	var extras := main.combat.extras
	rig.place(at, heading)
	await _wait(30)
	police.set_stars(5)
	for i in 60 * 40:
		if extras.air.air.state == &"orbit":
			break
		await _wait(1)
	await _wait(60 * 3)
	await _shot("09_police_heli_game")
	await _stats("five stars, helicopter %s" % extras.air.air.state)
	await _wide("10_police_heli_wide")
	GameLoop.clock.hour = 21.5
	await _wait(60 * 4)
	await _shot("11_police_heli_night")
	await _wide("11b_police_heli_night_wide")
	print("[flight] helicopter: shots %d, hits %d, sees %s, units' step max %d us (bikes %d, helicopter %d)" % [extras.air.air.shots, extras.air.air.hits, extras.air.air.sees, extras.usec_max, extras.usec_bikes_max, extras.usec_air_max])
	GameLoop.clock.hour = 16.5
	police.clear()
	await _wait(10)
	police.set_stars(3)
	# Until a bike is riding in close (they are sent 70-150 m off).
	var me := rig.body.global_position
	var near: TrafficVehicleView = null
	for i in 60 * 90:
		for n in extras.bikes.get_children():
			var v := n as TrafficVehicleView
			if v != null and v.visible and v.global_position.distance_to(me) < 28.0:
				near = v
		if near != null:
			break
		await _wait(1)
	var bikes := extras.bikes.bikes()
	print("[flight] bikes step max %d us (one dispatch at most %d us), helicopter step max %d us" % [extras.usec_bikes_max, extras.bikes.usec_dispatch_max, extras.usec_air_max])
	print("[flight] three stars: %d bikes, dispatched %d, sectors %s: %s" % [bikes.size(), extras.bikes.dispatched, extras.bikes.dispatched_sectors, bikes])
	await _shot("12_bikes_game")
	await _stats("three stars with %d bikes" % bikes.size(), 60)
	if near == null:
		print("[flight] no bike came within 28 m")
		return
	var cam := Camera3D.new()
	main.world.add_child(cam)
	var to := near.global_position - me
	var back := Vector3(to.x, 0.0, to.z).normalized()
	cam.look_at_from_position(me - back * 6.0 + Vector3(0.0, 3.5, 0.0), me + to * 0.6 + Vector3(0.0, 0.8, 0.0))
	cam.current = true
	print("[flight] 12b: bike %.0f m from the player" % to.length())
	await _shot("12b_bike_arriving")
	var eye := near.global_position + Vector3(0.0, 0.9, 0.0)
	cam.look_at_from_position(eye + near.global_basis.x * 3.5 + near.global_basis.z * -2.0 + Vector3(0.0, 0.6, 0.0), eye)
	await _shot("13_bike_close")
	rig.camera.camera.current = true
	cam.queue_free()


## A wide view from behind and above the player, the police helicopter and its light in frame.
func _wide(name_: String) -> void:
	var extras := main.combat.extras
	var me := main.rig.body.global_position
	var air_at := extras.air.global_position
	var flat := Vector3(me.x - air_at.x, 0.0, me.z - air_at.z)
	var away := flat.normalized() if flat.length() > 1.0 else Vector3(0.0, 0.0, 1.0)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 800.0
	main.world.add_child(cam)
	cam.look_at_from_position(me + away * 32.0 + Vector3(0.0, 9.0, 0.0), (me + air_at) * 0.5)
	cam.current = true
	print("[flight] %s: helicopter %.0f m from the player, %.0f m up, light %.1f m from them, aiming %.2f" % [name_, air_at.distance_to(me), air_at.y - me.y, Vector2(extras.air.air.light.x, extras.air.air.light.z).distance_to(Vector2(WorldOrigin.to_world(me).x, WorldOrigin.to_world(me).y)), extras.air.air.aiming()])
	await _shot(name_)
	main.rig.camera.camera.current = true
	cam.queue_free()
