extends Node
## The body of `night_vehicle_shot.gd` (a Node, loaded once the autoloads exist).

const MAIN := "res://src/app/main.tscn"
## EVR Periyar Salai, the lit arterial of `night_shot.gd`: world focus and the road's yaw.
const FOCUS := Vector2(6596.8, 455.5)
const YAW := 2.05
## shot: [vehicle variant, driven, rain, brake, camera back (negative: in front), camera up,
## look height (optional, 1 m)]
const SHOTS: Dictionary = {
	"parked": [&"hatch_a", false, false, false, 7.0, 2.4],
	"car": [&"hatch_a", true, false, false, 7.5, 2.8],
	"brake": [&"hatch_a", true, false, true, 6.0, 2.0],
	"bike": [&"motorbike", true, false, false, 5.5, 2.4],
	"auto": [&"auto", true, false, false, 6.5, 2.6],
	"front": [&"hatch_a", true, false, false, -11.0, 1.7],
	"rain": [&"hatch_a", true, true, false, 7.5, 2.8],
	# A parked car with the lamp's own head and halo in the frame, from behind and from in front.
	"lamp": [&"hatch_a", false, false, false, 17.0, 2.2, 4.5],
	"lampfront": [&"hatch_a", false, false, false, -17.0, 2.2, 4.5],
}


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://nightlamps")
	var ids := _arg("shots", ",".join(SHOTS.keys())).split(",", false)
	var spot_arg := _arg("focus", "").split_floats(",", false)
	var place := Vector2(spot_arg[0], spot_arg[1]) if spot_arg.size() == 2 else FOCUS
	var yaw := float(_arg("yaw", str(YAW)))
	await get_tree().process_frame
	var main: Main = (load(MAIN) as PackedScene).instantiate() as Main
	get_tree().root.add_child(main)
	for i in 60 * 900:
		if main.state == &"title":
			break
		await get_tree().physics_frame
	main.call("play")
	for i in 60 * 900:
		if main.state == &"play" and not main.loading.visible:
			break
		await get_tree().physics_frame
	print("night_vehicle_shot: playing")
	var preset := _arg("preset", "low")
	if main.perf != null:
		var p: int = {"low": QualitySettings.LOW, "medium": QualitySettings.MEDIUM, "high": QualitySettings.HIGH}.get(preset, QualitySettings.LOW)
		main.perf.settings.hold_preset(p)
	var env: CityEnvironment = null
	for n in main.world.find_children("CityEnvironment", "", true, false):
		env = n as CityEnvironment
	var clock := GameLoop.clock
	clock.hours_per_second = 0.0
	clock.hour = float(_arg("hour", "22"))
	main.call(&"_set_controls", false)
	main.rig.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := Camera3D.new()
	main.world.add_child(camera)
	var source := main.rig.camera.camera
	camera.far = source.far
	camera.near = source.near
	camera.fov = source.fov
	camera.make_current()
	# `--before`: the old halo and road strength and no vehicle lamps, to compare (the old lamp
	# tints, real light energy and night bloom are constants and are not restored).
	var lamps_node := main.world.get_node_or_null("VehicleLights") as VehicleLights
	if OS.get_cmdline_user_args().has("--before"):
		var glow := env.street_lights.glow_material()
		glow.set_shader_parameter(&"halo_peak", 0.75)
		glow.set_shader_parameter(&"pool_peak", 0.35)
		glow.set_shader_parameter(&"streak_peak", 0.4)
		main.world.materials.ground.set_shader_parameter(&"lamp_knee", 0.0)
		lamps_node.process_mode = Node.PROCESS_MODE_DISABLED
		lamps_node.visible = false
	WorldOrigin.recentre(place.x, place.y)
	main.rig.body.respawn(WorldOrigin.to_scene(place + Vector2(30, 30), 0.05), yaw)
	await main.world.wait_ready_around(place, -1.0, 60 * 120)
	for i in 240:
		await get_tree().physics_frame
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var focus3 := WorldOrigin.to_scene(place, 0.0)
	# The lamp nearest the focus: the car stands just short of its head.
	var best := focus3
	var best_d := INF
	for i in env.street_lights.lamps.size():
		var h := env.street_lights.head_position(i)
		var d := Vector2(h.x - focus3.x, h.z - focus3.z).length()
		if d < best_d:
			best_d = d
			best = h
	print("night_vehicle_shot: lamp %.1f m from focus, head %.1f m" % [best_d, best.y])
	var spot := Vector3(best.x, 0.0, best.z) - Vector3(dir.x, 0.0, dir.y) * 2.5
	for id in ids:
		var s: Array = SHOTS[id]
		Weather.set_raining(bool(s[2]), true, false)
		var v := Vehicle.create(s[0] as StringName)
		main.world.add_child(v)
		v.place(spot, yaw)
		if bool(s[1]):
			v.take_controls()
		if bool(s[3]):
			v.set_controls(0.0, 0.0, 1.0)
		var back := float(s[4])
		var f := Vector3(dir.x, 0.0, dir.y)
		camera.global_position = spot - f * back + Vector3(0.0, float(s[5]), 0.0) + f.cross(Vector3.UP) * (1.2 if back < 0.0 else 0.0)
		camera.look_at(spot + (f * 5.0 if back > 0.0 else Vector3.ZERO) + Vector3(0.0, float(s[6]) if s.size() > 6 else 1.0, 0.0), Vector3.UP)
		for i in 120:
			await get_tree().physics_frame
		await get_tree().process_frame
		await get_tree().process_frame
		var path := "%s_%s.png" % [out, id]
		get_tree().root.get_texture().get_image().save_png(path)
		print("night_vehicle_shot: %s draws %d lit %d" % [path, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), lamps_node.lit_count()])
		v.queue_free()
		await get_tree().process_frame
	get_tree().quit(0)
