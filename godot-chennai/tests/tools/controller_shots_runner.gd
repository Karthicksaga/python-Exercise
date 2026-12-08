extends Node
## The work of `controller_shots.gd` (the Controller screen's screenshots), loaded once the
## autoloads exist. Not a test.


func run() -> void:
	var shot := "foot"
	var out := "user://controller.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await get_tree().process_frame
	var profile := InputRemap.new()
	profile.path = "user://controller-shots.json"
	if shot == "touch":
		await _touch_shot(out)
		return
	if shot == "driving":
		await _driving_shot(out)
		return
	var s := ControllerTuningScreen.open_over(get_tree().root, profile)
	await _frames(4)
	match shot:
		"foot":
			s.tester.set_raw(Vector2(0.45, -0.3), false)
			s.row_buttons[&"foot_jump"].grab_focus()
		"drive":
			profile.set_hints(&"playstation")
			s.mode_buttons[InputRemap.DRIVE].pressed.emit()
			await _frames(2)
			s.row_buttons[&"drive_gas"].grab_focus()
			s.tester.set_raw(Vector2(0.1, 0.0), false)
		"train":
			profile.set_hints(&"keyboard")
			s.mode_buttons[InputRemap.TRAIN].pressed.emit()
			await _frames(2)
			s.row_buttons[&"train_horn"].grab_focus()
		"capture":
			s.row_buttons[&"foot_hit"].pressed.emit()
		"foot2":
			s.next_button.pressed.emit()
			await _frames(2)
			(s.row_buttons.values()[0] as Button).grab_focus()
		"sticks":
			s.page_buttons[&"sticks"].pressed.emit()
			await _frames(2)
			s.tester.set_raw(Vector2(0.45, -0.3), false)
			s.sliders[&"left_dead"].grab_focus()
		"setup":
			profile.set_hints(&"playstation")
			s.page_buttons[&"setup"].pressed.emit()
			await _frames(2)
			s.preset_buttons[InputRemap.PRESET_SOUTHPAW].grab_focus()
		"precision":
			s.preset_buttons[InputRemap.PRESET_PRECISION].pressed.emit()
			s.page_buttons[&"sticks"].pressed.emit()
			await _frames(2)
			s.tester.set_raw(Vector2(0.0, 0.7), true)
			s.sliders[&"look_v"].grab_focus()
	await _frames(6)
	_save(out)


## The walking controls with the pad used last: each button's drawn badge.
func _touch_shot(out: String) -> void:
	var controls := TouchControls.new()
	get_tree().root.add_child(controls)
	await _frames(3)
	DeviceTracker.shared().current = DeviceTracker.Device.PAD
	DeviceTracker.shared().changed.emit(DeviceTracker.Device.PAD)
	controls.set_weapons(Tr.t("ctl.hit"), true, Tr.t("ctl.draw"), true)
	await _frames(6)
	_save(out)


## The driving controls with the pad used last: the hold buttons' drawn badges.
func _driving_shot(out: String) -> void:
	var c := DrivingControls.new()
	get_tree().root.add_child(c)
	await _frames(3)
	c.set_mode(&"driving")
	DeviceTracker.shared().current = DeviceTracker.Device.PAD
	DeviceTracker.shared().changed.emit(DeviceTracker.Device.PAD)
	await _frames(6)
	_save(out)


func _save(out: String) -> void:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	img.save_png(out)
	print("saved %s %s" % [out, img.get_size()])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
