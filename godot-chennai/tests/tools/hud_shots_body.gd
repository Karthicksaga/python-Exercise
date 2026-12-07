extends Node
## The steps of `hud_shots.gd`, loaded at run time once the autoloads exist (a `--script` SceneTree
## compiles its static references before the autoloads are registered).

func run() -> void:
	var root := get_tree().root
	var shot := "foot"
	var out := "user://hud.png"
	var overlay := false
	var left := false
	var route := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg == "--overlay":
			overlay = true
		elif arg == "--left":
			left = true
		elif arg == "--route":
			route = true
		elif arg.begins_with("--notch="):
			var insets: Array[int] = []
			for v in arg.trim_prefix("--notch=").split(","):
				insets.append(int(v))
			SafeAreaMargin.test_insets = insets
	await get_tree().process_frame
	var s := ControlSettings.new()
	s.path = "user://hud-shots-controls.json"
	s.left_handed = left
	ControlSettings.reset_shared()
	ControlSettings.shared().path = s.path
	ControlSettings.shared().left_handed = left
	var yard := VehicleYard.new()
	root.add_child(yard)
	await yard.load_player()
	await get_tree().physics_frame
	yard.rig.controls.settings = s
	yard.controls.settings = s
	var car := yard.spawn(&"hatchback", Vector3(0, 0, 4), 0.0, &"ride")
	var hud_settings := DebugSettings.new()
	hud_settings.path = "user://hud-shots-debug.json"
	hud_settings.perf_overlay = overlay
	# The scene carries the Root node the script needs, as in main.tscn.
	# DebugHud reads the GameLoop autoload, so it is loaded at run time (not a static reference).
	var hud_node: Node = (load("res://src/ui/debug_hud/debug_hud.tscn") as PackedScene).instantiate()
	hud_node.set("settings", hud_settings)
	root.add_child(hud_node)
	hud_node.call("set_world_text", "111,179 roads · 41,188 chunks")
	var missions := MissionHud.new()
	root.add_child(missions)
	missions.set_stats("₹0", 0, 21, 50)
	missions.set_mission({"title": "STAGE 1 · MORNING WALK", "objective": "Walk to the marker", "distance": 51.0, "seconds_left": -1.0}, 0.4)
	var menu := PauseMenu.new()
	root.add_child(menu)
	ControlSettingsRows.add_to(menu, s)
	menu.add_setting(&"PerfOverlay", DebugSettings.label, DebugSettings.toggle)
	# The long rows of the real game (they make the panel wide) and Main's credit wiring (G-455).
	menu.add_setting(&"Quality", func() -> String: return "Graphics: Auto (High)\nfull resolution, long shadows, full traffic", func() -> void: pass)
	menu.add_setting(&"PerfSummary", func() -> String: return "Perf: 29 fps · worst 71 ms · GPU-bound · High (tap: copy log)", func() -> void: pass)
	menu.set_credit("© OpenStreetMap contributors")
	menu.opened.connect(func() -> void: hud_node.call("set_credit_shown", false))
	menu.closed.connect(func() -> void: hud_node.call("set_credit_shown", true))
	menu.show_pause_button(true)
	if route:
		missions.minimap.set_turn(&"right", "120 m", "இரண்டாவது அவென்யூ · Second Avenue", "2.4 km · 6 min")
	await _frames(30)
	match shot:
		"foot":
			yard.rider.place(Vector3(14, 0.05, 20), 0.0)
			yard.rig.place(Vector3(14, 0.05, 20), 0.0)
			await _frames(10)
		"near":
			yard.rider.place(car.ground_point(car.type.entry.point + Vector2(float(car.type.entry.side) * 0.6, 0.0)), 0.0)
			yard.rig.camera.yaw = 0.8
			await _frames(10)
		"driving":
			yard.driving.enter(car)
			missions.set_driving(true)
			for i in 600:
				if yard.driving.mode() == &"driving":
					break
				await get_tree().physics_frame
			yard.driving.gas = true
			yard.controls.gas.set_held(true)
			await _frames(60)
		"pause":
			yard.rig.controls.visible = false
			menu.open()
			await _frames(6)
	await _frames(4)
	var image := root.get_texture().get_image()
	var err := image.save_png(out)
	print("screenshot %s (%dx%d, %s): %s" % [out, image.get_width(), image.get_height(), shot, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
