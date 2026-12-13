extends Node
## The work of `heli_show.gd`, loaded once the autoloads exist. Not a test.

const MAIN := "res://src/app/main.tscn"

var out := "user://heli"
var main: Main = null
var flight: FlightWiring = null
var frames := 90
var _cam: Camera3D = null


func _arg(name_: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name_):
			return a.trim_prefix("--%s=" % name_)
	return fallback


func _save(path: String) -> void:
	var image := get_tree().root.get_texture().get_image()
	image.save_png(path)


func _shot(name_: String) -> void:
	for i in 3:
		await get_tree().process_frame
	var path := "%s_%s.png" % [out, name_]
	_save(path)
	print("[heli] screenshot %s" % path)


## `count` consecutive frames as name_0000.png ... plus the rotor's angle each frame.
func _sequence(name_: String, count: int) -> void:
	DirAccess.make_dir_recursive_absolute("%s_%s" % [out, name_])
	var last := NAN
	var steps := PackedFloat32Array()
	for i in count:
		await get_tree().process_frame
		_save("%s_%s/f%04d.png" % [out, name_, i])
		var a := _rotor_angle()
		if not is_nan(last):
			steps.append(wrapf(a - last, -PI, PI))
		last = a
	var mean := 0.0
	for s in steps:
		mean += absf(s)
	mean /= maxf(1.0, steps.size())
	var period := TAU / 3.0
	print("[heli] sequence %s: %d frames, rotor turns %.3f rad a frame on average (%.2f of the 3-blade gap), power %.2f" % [name_, count, mean, mean / period, flight.heli.flight.power])


## The main rotor node's turn (first one found), radians.
func _rotor_angle() -> float:
	if flight.heli.model == null:
		return 0.0
	var r := flight.heli.model.find_child("rotor_main", true, false) as Node3D
	if r == null:
		return 0.0
	var x := r.transform.basis.x
	return atan2(-x.z, x.x)


## Physics frames; the player's health kept full.
func _wait(count: int) -> void:
	for i in count:
		if main != null and main.combat != null:
			main.combat.combat.health = Combat.PLAYER_MAX_HEALTH
		await get_tree().physics_frame


func _street_cam(at: Vector3, look: Vector3) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_cam.far = 900.0
		main.world.add_child(_cam)
	_cam.look_at_from_position(at, look)
	_cam.current = true


func _chase_cam() -> void:
	main.rig.camera.camera.current = true


func run() -> void:
	out = _arg("out", out)
	frames = int(_arg("frames", "90"))
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var preset := _arg("preset", "low")
	var level := QualitySettings.LOW if preset == "low" else (QualitySettings.MEDIUM if preset == "medium" else QualitySettings.HIGH)
	QualitySettings.shared().hold_preset(level)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 400:
		if main.state == &"title" and main.loading_done:
			break
		await get_tree().physics_frame
	main.play()
	GameLoop.clock.hour = float(_arg("hour", "16.5"))
	await _wait(150)
	main.combat.combat.invulnerable = _arg("hurt", "") == ""
	print("[heli] preset %s, physics %d Hz, max fps %d" % [QualitySettings.shared().preset_name(), Engine.physics_ticks_per_second, Engine.max_fps])
	flight = main.world.find_child("Flight", true, false) as FlightWiring
	if flight == null:
		print("[heli] no FlightWiring")
		get_tree().quit(1)
		return
	for i in 60 * 60:
		if flight.pad != Vector3.INF or flight.finder.failed:
			break
		await _wait(1)
	if flight.pad == Vector3.INF:
		print("[heli] no pad")
		get_tree().quit(1)
		return
	var rig := main.rig
	rig.place(flight.heli.global_transform * Vector3(4.2, 0.05, -1.0), flight.pad_heading + PI * 0.5)
	await _wait(40)
	flight.board()
	# Spin-up on the pad, seen from the chase camera.
	await _wait(20)
	var only := _arg("only", "")
	if only == "crash":
		print("[heli] boarded %s, flying %s" % [flight.flying(), flight.heli.flight.engine_on])
		flight.controls.up_button.set_held(true)
		for i in 60 * 20:
			if flight.heli.agl != INF and flight.heli.agl >= 12.0:
				break
			await _wait(1)
		flight.controls.up_button.set_held(false)
		await _crash_run()
		await _drop_run()
		await _police_crash()
		get_tree().quit(0)
		return
	await _sequence("01_spinup_chase", frames)
	await _wait(60)
	# Up to 14 m and hold.
	flight.controls.up_button.set_held(true)
	for i in 60 * 20:
		if flight.heli.agl != INF and flight.heli.agl >= 14.0:
			break
		await _wait(1)
	flight.controls.up_button.set_held(false)
	await _wait(60)
	await _sequence("02_hover_chase", frames)
	await _shot("02_hover_chase_still")
	# From the street: a camera on the ground 30 m off, looking up at it.
	var h := flight.heli.global_position
	var side := flight.heli.global_basis.x
	var ground := main.world.drawn_ground_y(h + side * 30.0)
	_street_cam(Vector3(h.x, ground + 1.6, h.z) + side * 30.0, h + Vector3(0.0, 2.0, 0.0))
	await _sequence("03_hover_street", frames)
	await _shot("03_hover_street_still")
	_chase_cam()
	await _crash_run()
	await _police()
	get_tree().quit(0)


## Onto the ground: back on the pad, up to 30 m, the engine cut; it drops, explodes and burns.
func _drop_run() -> void:
	flight.put_back()
	_chase_cam()
	await _wait(30)
	main.rig.place(flight.heli.global_transform * Vector3(4.2, 0.05, -1.0), flight.pad_heading + PI * 0.5)
	await _wait(40)
	if not flight.board():
		print("[heli] drop: could not board")
		return
	var heli := flight.heli
	flight.controls.up_button.set_held(true)
	for i in 60 * 30:
		if heli.agl != INF and heli.agl >= 30.0:
			break
		await _wait(1)
	flight.controls.up_button.set_held(false)
	await _wait(30)
	var under := heli.global_position
	under.y = main.world.drawn_ground_y(under)
	var eye := under + heli.global_basis.x * 24.0 + heli.global_basis.z * 12.0
	eye.y = under.y + 9.0
	_street_cam(eye, under + Vector3(0.0, 8.0, 0.0))
	print("[heli] drop from %.0f m, engine cut" % heli.agl)
	heli.flight.engine_on = false
	heli.flight.power = 0.0
	DirAccess.make_dir_recursive_absolute("%s_12_drop" % out)
	for i in 150:
		await get_tree().process_frame
		_street_cam(eye, heli.global_position + Vector3(0.0, 1.0, 0.0))
		_save("%s_12_drop/f%04d.png" % [out, i])
	print("[heli] drop: wrecked %s, at %s, last impact %s, fires %d" % [heli.wrecked, heli.global_position, heli.last_impact, main.play_wiring.wiring.effects.burning()])
	await _shot("13_drop_burning")


## The police helicopter brought down (its crash rule called as if it met a building).
func _police_crash() -> void:
	flight.put_back()
	var police := main.combat.police
	var extras := main.combat.extras
	police.set_stars(5)
	for i in 60 * 60:
		if extras.air.air.state == &"orbit":
			break
		await _wait(1)
	var at := extras.air.global_position
	var eye := at + Vector3(34.0, 0.0, 20.0)
	eye.y = main.world.drawn_ground_y(eye) + 12.0
	_street_cam(eye, at)
	await _wait(30)
	var v := Vector3(20.0, 0.0, 0.0)
	extras.air.crash(v, v.normalized())
	DirAccess.make_dir_recursive_absolute("%s_14_police_crash" % out)
	for i in 210:
		await get_tree().process_frame
		_street_cam(eye, extras.air.global_position + Vector3(0.0, 1.0, 0.0))
		_save("%s_14_police_crash/f%04d.png" % [out, i])
	print("[heli] police crash: wrecked %s at %s, fires %d" % [extras.air.wrecked(), extras.air.global_position, main.play_wiring.wiring.effects.burning()])
	await _shot("15_police_wreck")
	police.clear()


## Five stars: the police helicopter from the street, its rotor turning.
func _police() -> void:
	var police := main.combat.police
	var extras := main.combat.extras
	police.set_stars(5)
	for i in 60 * 40:
		if extras.air.air.state == &"orbit":
			break
		await _wait(1)
	await _wait(60 * 3)
	var me := main.rig.body.global_position
	var air_at := extras.air.global_position
	var flat := Vector3(me.x - air_at.x, 0.0, me.z - air_at.z)
	var away := flat.normalized() if flat.length() > 1.0 else Vector3(0.0, 0.0, 1.0)
	var eye := me + away * 6.0
	eye.y = main.world.drawn_ground_y(eye) + 1.7
	_street_cam(eye, air_at)
	DirAccess.make_dir_recursive_absolute("%s_11_police_street" % out)
	var steps := 0.0
	for i in frames:
		await get_tree().process_frame
		_street_cam(eye, extras.air.global_position)
		_save("%s_11_police_street/f%04d.png" % [out, i])
		if extras.air.model != null:
			steps = maxf(steps, extras.air.model.main_step)
	print("[heli] police helicopter %s, %.0f m off, rotor's largest step a frame %.3f rad (%.2f of a gap)" % [extras.air.air.state, eye.distance_to(extras.air.global_position), steps, steps / (TAU / 3.0)])
	await _shot("11_police_street_still")
	police.clear()


## Faces the nearest building wall 60-250 m off at fuselage height and flies at it at full stick.
func _crash_run() -> void:
	var heli := flight.heli
	# Down to about 7 m, below most roofs round here.
	flight.controls.down_button.set_held(true)
	for i in 60 * 20:
		if heli.agl != INF and heli.agl <= 8.0:
			break
		await _wait(1)
	flight.controls.down_button.set_held(false)
	await _wait(20)
	print("[heli] crash run from %.1f m above the ground, grounded %s, power %.2f" % [heli.agl, heli.flight.grounded, heli.flight.power])
	var space := heli.get_world_3d().direct_space_state
	var from := heli.global_position + Vector3(0.0, 1.35, 0.0)
	var best := INF
	var best_hit := {}
	var best_yaw := 0.0
	for k in 48:
		var yaw := TAU * k / 48.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 260.0, PhysicsLayers.WORLD)
		q.exclude = [heli.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		var col := hit["collider"] as Node
		var d := from.distance_to(hit["position"] as Vector3)
		if absf(n.y) > 0.3 or d < 50.0 or col == null:
			continue
		if d < best:
			best = d
			best_hit = hit
			best_yaw = yaw
	if best_hit.is_empty():
		print("[heli] crash: nothing solid 50-260 m off at %.0f m above the ground" % heli.agl)
		return
	var wall_at: Vector3 = best_hit["position"]
	print("[heli] crash: wall of %s %.0f m off (normal %s), flying at it %.0f m above the ground" % [(best_hit["collider"] as Node).name, best, best_hit["normal"], heli.agl])
	heli.flight.yaw = best_yaw
	heli.rotation = Vector3(0.0, best_yaw, 0.0)
	heli.reset_physics_interpolation()
	flight.controls.stick.value = Vector2(0.0, 1.0)
	var got: Array = [Vector3.INF, 0.0]
	heli.crashed.connect(func(at: Vector3, s: float) -> void:
		got[0] = at
		got[1] = s)
	var passed := false
	var top := 0.0
	var t := 0
	DirAccess.make_dir_recursive_absolute("%s_04_crash_chase" % out)
	var shot := 0
	for i in 60 * 14:
		await _wait(1)
		t += 1
		top = maxf(top, heli.velocity.length())
		var ahead := (wall_at - heli.global_position)
		ahead.y = 0.0
		var along := ahead.dot(Vector3(-sin(best_yaw), 0.0, -cos(best_yaw)))
		if along < -4.0 and not heli.wrecked:
			passed = true
		if along < 40.0 and shot < frames:
			_save("%s_04_crash_chase/f%04d.png" % [out, shot])
			shot += 1
		if heli.wrecked or passed:
			break
	var crashed_at: Vector3 = got[0]
	print("[heli] crash: after %.1f s at up to %.0f km/h: wrecked %s, crashed signal at %s (%.1f m/s), flew through the wall %s, last impact %s" % [t / float(Engine.physics_ticks_per_second), top * 3.6, heli.wrecked, crashed_at, float(got[1]), passed, heli.last_impact])
	flight.controls.stick.value = Vector2.ZERO
	var site := heli.global_position if crashed_at == Vector3.INF else crashed_at
	# The aftermath from a camera 28 m back from the wall, at 10 m.
	var back := Vector3(sin(best_yaw), 0.0, cos(best_yaw))
	var cam_at := site + back * 28.0 + heli.global_basis.x * 8.0
	cam_at.y = main.world.drawn_ground_y(cam_at) + 10.0
	_street_cam(cam_at, site)
	for i in mini(frames, 60):
		await get_tree().process_frame
		_save("%s_04_crash_chase/f%04d.png" % [out, shot])
		shot += 1
	await _shot("05_crash_1s")
	await _wait(Engine.physics_ticks_per_second * 2)
	_street_cam(cam_at, heli.global_position)
	await _shot("06_crash_3s")
	await _sequence("07_fire_street", frames)
	await _wait(Engine.physics_ticks_per_second * 8)
	_street_cam(cam_at, heli.global_position)
	await _shot("08_fire_12s")
	var near_at := heli.global_position + back * 12.0 + heli.global_basis.x * 6.0
	near_at.y = main.world.drawn_ground_y(near_at) + 3.0
	_street_cam(near_at, heli.global_position + Vector3(0.0, 1.0, 0.0))
	await _shot("09_fire_close")
	await _wait(Engine.physics_ticks_per_second * 30)
	_street_cam(near_at, heli.global_position + Vector3(0.0, 1.0, 0.0))
	await _shot("10_wreck_42s")
	print("[heli] wreck at %s, visible %s, wrecked %s" % [heli.global_position, heli.visible, heli.wrecked])
