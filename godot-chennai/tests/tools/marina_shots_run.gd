extends Node
## The work of `marina_shots.gd` (see there), run once the autoloads exist.

const ALL := ["drive", "bonnet", "top", "arrows", "wheel", "pause", "game", "graphics", "controls", "map"]
## Only when asked (`--shots=reverse,reverse_bus`): reversing in the chase view with the mirror, in
## the car and then in a bus (its two side mirrors).
const EXTRA := ["reverse", "reverse_bus"]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://marina"
	var shots: Array = ALL.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--shots="):
			shots = Array(arg.trim_prefix("--shots=").split(","))
	await get_tree().process_frame
	var s := ControlSettings.new()
	s.path = "user://marina-shots.json"
	ControlSettings.reset_shared()
	var yard := VehicleYard.new()
	get_tree().root.add_child(yard)
	await yard.load_player()
	await get_tree().physics_frame
	yard.rig.controls.settings = s
	yard.controls.settings = s
	# `--shots=reverse_bus` alone starts in a bus (its side mirrors); everything else in the car.
	var car := yard.spawn(&"bus" if shots == ["reverse_bus"] else &"hatchback", Vector3(0, 0, 4), 0.0, &"ride")
	var hud := MissionHud.new()
	get_tree().root.add_child(hud)
	var pause := PauseMenu.new()
	get_tree().root.add_child(pause)
	pause.show_pause_button(true)
	_add_rows(pause, s)
	await _frames(30)
	yard.driving.enter(car)
	await _until(func() -> bool: return yard.driving.mode() == &"driving", 600)
	hud.set_driving(true)
	hud.minimap.set_turn(&"right", "120 m", "இரண்டாவது அவென்யூ · Second Avenue", "5.9 km left · 14 min")
	yard.driving.gas = true
	yard.controls.gas.set_held(true)
	await _until(func() -> bool: return car.forward_speed() > 6.0, 900)
	yard.driving.gas = false
	yard.controls.gas.set_held(false)
	for shot: String in shots:
		match shot:
			"drive":
				yard.camera().set_view(FollowCamera.VIEW_CHASE)
			"bonnet":
				yard.camera().set_view(&"bonnet")
			"top":
				yard.camera().set_view(&"top")
			"arrows":
				yard.camera().set_view(FollowCamera.VIEW_CHASE)
				s.set_scheme(ControlSettings.SCHEME_ARROWS)
				yard.controls.steer_right.set_held(true)
			"wheel":
				yard.controls.steer_right.set_held(false)
				s.set_scheme(ControlSettings.SCHEME_STEERING_WHEEL)
			"pause":
				s.set_scheme(ControlSettings.SCHEME_RING)
				yard.controls.visible = false
				hud.visible = false
				pause.open()
			"game", "graphics", "controls":
				yard.controls.visible = false
				hud.visible = false
				if not pause.is_open():
					pause.open()
				pause.show_settings()
				pause.show_tab(StringName(shot))
			"reverse":
				await _reverse(yard, hud, car)
			"reverse_bus":
				# Only on its own (see the spawn above): the vehicle is then a bus.
				await _reverse(yard, hud, car)
			"map":
				pause.close()
				yard.controls.visible = false
				hud.visible = false
				var map := FullMap.new()
				get_tree().root.add_child(map)
				var points: Array[Dictionary] = [
					{"x": 120.0, "z": -160.0, "kind": &"contact", "label": "Work", "letter": "W", "colour": Color("#ffd166"), "primary": false},
					{"x": -200.0, "z": 90.0, "kind": &"place", "label": "Gym", "primary": false},
					{"x": 260.0, "z": 220.0, "kind": &"mission", "label": "Mission", "primary": true},
				]
				map.open(Vector2.ZERO, 0.7, MapRoads.new(), MapRoads.new(), points)
				await _frames(3)
				map._select_place({"name": "Beach Station", "name_ta": "கடற்கரை நிலையம்", "category": "Station", "locality": "George Town", "pos": Vector2(100, -100), "distance": 141.0})
		await _frames(20)
		var image := get_tree().root.get_texture().get_image()
		var path := "%s_%s.png" % [out, shot]
		var err := image.save_png(path)
		print("screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(err)])
	get_tree().quit(0)


## Into R and backing up at walking pace, the chase view and the mirror (redrawn every 2 frames).
func _reverse(yard: VehicleYard, hud: MissionHud, v: Vehicle) -> void:
	yard.camera().set_view(FollowCamera.VIEW_CHASE)
	hud.rear_mirror.follow(v, 2)
	yard.driving.select_gear("R")
	await _frames(10)
	yard.driving.gas = true
	await _until(func() -> bool: return v.forward_speed() < -2.0, 900)
	for i in 90:
		hud.rear_mirror.follow(v, 2)
		await get_tree().physics_frame
	yard.driving.gas = false


func _add_rows(menu: PauseMenu, s: ControlSettings) -> void:
	for pair: Array in [[&"Time", "Time: Evening (17:45)"], [&"Weather", "Weather: Clear"], [&"Sound", "Sound: On"], [&"Language", "Language: English"], [&"MinimapMode", "Minimap: turns with you"],
			[&"Quality", "Graphics: Auto (High)\nfull resolution, long shadows, full traffic"], [&"PerfOverlay", "Performance overlay: Off"], [&"MotionBlur", "Motion blur: Off"],
			[&"PerfSummary", "Perf: 58 fps · worst 31 ms · High (tap: copy log)"], [&"Benchmark", "Run benchmark (7 min)"]]:
		var text: String = pair[1]
		menu.add_setting(pair[0] as StringName, func() -> String: return text, func() -> void: pass)
	ControlSettingsRows.add_to(menu, s)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call() == true:
			return
		await get_tree().physics_frame
