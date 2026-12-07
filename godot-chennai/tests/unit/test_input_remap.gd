extends TestCase
## Input remapping and stick tuning (G-1230…G-1233): the default layout is exactly what the game
## registered before remapping existed, rebinding swaps within the modes where both rows are read,
## presets, saving, the InputMap for the keyboard and the pad (touch untouched), the stick response
## (dead zones, curves, look speeds, trigger threshold, rumble) and the hints that follow it all.

const SAVE := "user://test-input-remap.json"


func _profile() -> InputRemap:
	var r := InputRemap.new()
	r.path = SAVE
	return r


## Leaves the InputMap as the shared (default) profile writes it.
func _restore() -> void:
	InputRemap.shared().apply()


## The joypad and key events of `action` as short strings, sorted.
static func _sig(action: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			out.append("K%d" % int((e as InputEventKey).physical_keycode))
		elif e is InputEventJoypadButton:
			out.append("B%d" % int((e as InputEventJoypadButton).button_index))
		elif e is InputEventJoypadMotion:
			var m := e as InputEventJoypadMotion
			out.append("M%d%s" % [int(m.axis), "+" if m.axis_value > 0.0 else "-"])
	out.sort()
	return out


## What the old tables (ControlActions, DriveInput) give an action.
static func _table_sig(action: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for table: Dictionary in [ControlActions.KEYS, DriveInput.KEYS]:
		for k: Key in table.get(action, []):
			out.append("K%d" % int(k))
	for table: Dictionary in [ControlActions.BUTTONS, DriveInput.BUTTONS]:
		for b: JoyButton in table.get(action, []):
			out.append("B%d" % int(b))
	for table: Dictionary in [ControlActions.TRIGGERS, DriveInput.TRIGGERS]:
		if table.has(action):
			out.append("M%d+" % int(table[action]))
	var ax: Variant = ControlActions.AXES.get(action, null)
	if ax is Array:
		out.append("M%d%s" % [int((ax as Array)[0]), "+" if float((ax as Array)[1]) > 0.0 else "-"])
	out.sort()
	return out


func test_the_default_layout_is_the_old_one() -> bool:
	var r := _profile()
	assert_eq(r.conflicts(), [] as Array[String], "no clash in the defaults")
	assert_eq(r.pad_of(&"foot_action"), "pad:a", "ACTION is A")
	assert_eq(r.key_of(&"foot_action"), InputIds.key_id(KEY_E), "and E")
	assert_eq(r.pad_of(&"drive_gas"), "pad:rt", "GAS is RT")
	assert_eq(r.inputs(&"drive_gas", false), [InputIds.key_id(KEY_W), InputIds.key_id(KEY_UP)] as Array[String], "GAS keys W and Up")
	assert_eq(r.inputs(&"drive_look_back", true), ["pad:lb", "pad:r3"] as Array[String], "LOOK BACK on LB and R3")
	assert_eq(r.inputs(&"train_notch_up", true), ["pad:up", "pad:rt"] as Array[String], "notch up on D-pad up and RT")
	assert_eq(r.pad_of(&"foot_move"), "pad:ls", "walk on the left stick")
	assert_eq(r.pad_of(&"foot_kick"), "", "kick has no pad button by default")
	assert_eq(r.key_of(&"foot_jobs"), "", "the job board has no key")
	assert_eq(r.preset, InputRemap.PRESET_DEFAULT, "the Default preset")
	# What the game does at start: the defaults, then the (default) layout over them.
	ControlActions.register()
	r.apply()
	var actions: Array[StringName] = []
	for table: Dictionary in [ControlActions.KEYS, ControlActions.BUTTONS, ControlActions.TRIGGERS, ControlActions.AXES, DriveInput.KEYS, DriveInput.BUTTONS, DriveInput.TRIGGERS]:
		for a: StringName in table:
			if not actions.has(a):
				actions.append(a)
	for a in actions:
		assert_eq(_sig(a), _table_sig(a), "%s has the same events as before remapping" % a)
	assert_near(InputMap.action_get_deadzone(&"drive_gas"), 0.15, 0.001, "GAS dead zone 0.15 as before")
	assert_near(InputMap.action_get_deadzone(&"cab_notch_up"), 0.5, 0.001, "the lever's trigger presses at half travel as before")
	assert_eq(_sig(&"pad_steer_left"), PackedStringArray(["M0-"]), "steering on the left stick")
	return true


func test_rebinding_swaps_with_the_row_that_had_the_input() -> bool:
	var r := _profile()
	var seen: Array[int] = []
	r.changed.connect(func() -> void: seen.append(1))
	var res := r.assign(&"foot_jump", "pad:a")
	assert_true(bool(res["ok"]), "JUMP takes A")
	assert_eq(StringName(res["swapped"]), &"foot_action", "from ACTION")
	assert_eq(r.pad_of(&"foot_action"), "pad:x", "ACTION gets JUMP's X")
	assert_eq(r.conflicts(), [] as Array[String], "no clash after the swap")
	assert_eq(r.preset, InputRemap.PRESET_CUSTOM, "no preset any more")
	assert_eq(seen.size(), 1, "one change signal")
	# A is free while driving: nothing to swap there.
	res = r.assign(&"drive_handbrake", "pad:a")
	assert_eq(StringName(res["swapped"]), &"", "a row of another mode is no clash")
	assert_eq(r.pad_of(&"foot_jump"), "pad:a", "JUMP keeps A on foot")
	# Keys swap the same way.
	res = r.assign(&"drive_horn", InputIds.key_id(KEY_W))
	assert_eq(StringName(res["swapped"]), &"drive_gas", "HORN takes W from GAS")
	assert_eq(r.key_of(&"drive_gas"), InputIds.key_id(KEY_H), "GAS gets H")
	return true


func test_the_map_and_phone_are_read_while_driving_too() -> bool:
	var r := _profile()
	var res := r.assign(&"drive_view", "pad:up")
	assert_eq(StringName(res["swapped"]), &"foot_map", "D-pad up was the map's, also while driving")
	# The map would get D-pad left, which is the lock-on switch on foot: it is left without a button.
	assert_eq(StringName(res["cleared"]), &"foot_map", "the map loses its button rather than clash")
	assert_eq(r.pad_of(&"foot_map"), "", "map unbound")
	assert_eq(r.conflicts(), [] as Array[String], "no clash")
	return true


func test_what_cannot_be_rebound_says_why() -> bool:
	var r := _profile()
	assert_eq(String(r.assign(&"foot_jump", "pad:start")["reason"]), "reserved", "Start stays pause")
	assert_eq(String(r.assign(&"foot_jump", InputIds.key_id(KEY_ESCAPE))["reason"]), "reserved", "Esc stays pause")
	assert_eq(String(r.assign(&"foot_jump", InputIds.key_id(KEY_W))["reason"]), "reserved", "W walks on foot")
	assert_true(bool(r.assign(&"train_horn", InputIds.key_id(KEY_D))["ok"]), "D is free in the train cab")
	assert_eq(String(r.assign(&"foot_jump", "pad:ls")["reason"]), "kind", "a stick is no button")
	assert_eq(String(r.assign(&"foot_move", "pad:a")["reason"]), "kind", "a button is no stick")
	assert_eq(String(r.assign(&"foot_move", InputIds.key_id(KEY_I))["reason"]), "fixed", "walking keys are fixed")
	assert_eq(String(r.assign(&"foot_jobs", InputIds.key_id(KEY_I))["reason"]), "fixed", "the job board has no key action")
	assert_eq(String(r.assign(&"nothing", "pad:a")["reason"]), "unknown", "an unknown row")
	assert_eq(String(r.assign(&"foot_jump", "pad:zz")["reason"]), "unknown", "an unknown input")
	assert_eq(r.pad_of(&"foot_jump"), "pad:x", "nothing changed")
	return true


func test_sticks_swap_and_free_alternatives_follow() -> bool:
	var r := _profile()
	r.assign(&"foot_move", "pad:rs")
	assert_eq(r.pad_of(&"foot_look"), "pad:ls", "look moves to the left stick")
	r.assign(&"drive_doors", "pad:r3")
	assert_eq(r.inputs(&"drive_look_back", true), ["pad:lb"] as Array[String], "R3 left LOOK BACK when DOORS took it")
	r.assign(&"drive_doors", "pad:rb")
	assert_eq(r.inputs(&"drive_look_back", true), ["pad:lb", "pad:r3"] as Array[String], "and came back when DOORS let it go")
	return true


func test_presets_set_a_whole_layout() -> bool:
	var r := _profile()
	r.stick.trigger_threshold = 0.3
	r.stick.rumble = 0.4
	r.apply_preset(InputRemap.PRESET_SOUTHPAW)
	assert_eq([r.pad_of(&"foot_move"), r.pad_of(&"foot_look"), r.pad_of(&"drive_steer")], ["pad:rs", "pad:ls", "pad:rs"], "Southpaw swaps the sticks")
	r.apply_preset(InputRemap.PRESET_RACER)
	assert_eq([r.pad_of(&"drive_handbrake"), r.pad_of(&"drive_exit"), r.pad_of(&"drive_horn")], ["pad:b", "pad:y", "pad:x"], "Racer: handbrake B, exit Y, horn X")
	assert_eq(r.stick.curve, StickResponse.CurveKind.DYNAMIC, "Racer is Dynamic")
	assert_eq(r.pad_of(&"foot_move"), "pad:ls", "and the sticks are back")
	assert_eq(r.conflicts(), [] as Array[String], "no clash in Racer")
	r.apply_preset(InputRemap.PRESET_PRECISION)
	assert_near(r.stick.left_dead, 0.08, 0.001, "Precision: small dead zones")
	assert_near(r.stick.look_v, 0.55, 0.001, "slow look")
	assert_eq(r.stick.curve, StickResponse.CurveKind.PRECISE, "Precise curve")
	assert_eq(r.preset, InputRemap.PRESET_PRECISION, "named")
	r.apply_preset(InputRemap.PRESET_DEFAULT)
	assert_near(r.stick.left_dead, StickResponse.LEFT_DEAD, 0.001, "Default puts the dead zone back")
	assert_eq(r.stick.curve, StickResponse.CurveKind.LINEAR, "and the linear curve")
	assert_near(r.stick.trigger_threshold, 0.3, 0.001, "the trigger stays the player's")
	assert_near(r.stick.rumble, 0.4, 0.001, "and the rumble")
	return true


func test_the_layout_saves_and_reads_back_and_bad_saves_are_safe() -> bool:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var r := _profile()
	r.assign(&"foot_jump", "pad:y")
	r.assign(&"drive_brake", InputIds.key_id(KEY_B))
	r.stick.left_dead = 0.2
	r.stick.curve = StickResponse.CurveKind.PRECISE
	r.set_hints(&"playstation")
	r.save()
	var again := _profile()
	again.load_saved()
	assert_eq(again.pad_of(&"foot_jump"), "pad:y", "JUMP read back")
	assert_eq(again.pad_of(&"foot_weapon"), "pad:x", "WEAPON's swap read back")
	assert_eq(again.key_of(&"drive_brake"), InputIds.key_id(KEY_B), "the brake key read back")
	assert_near(again.stick.left_dead, 0.2, 0.001, "tuning read back")
	assert_eq(again.stick.curve, StickResponse.CurveKind.PRECISE, "curve read back")
	assert_eq(again.hints, &"playstation", "hints read back")
	assert_eq(again.preset, InputRemap.PRESET_CUSTOM, "custom")
	var other := SaveStore.new(SAVE).read()
	assert_true(other.section(InputRemap.SECTION) is Dictionary, "its own section in the save file")
	# Garbage: unknown rows, wrong types, inputs of the wrong side, reserved inputs, clashes.
	var bad := _profile()
	bad.from_dict({"pad": {"foot_jump": "pad:a", "foot_action": "pad:a", "foot_hit": 7, "nope": "pad:b", "foot_move": "pad:b", "foot_fire": "pad:start"}, "keys": {"foot_jump": "pad:x", "foot_move": "key:73"}, "tuning": {"leftDead": 9.0, "curve": "wobbly"}, "hints": "nintendo", "preset": "mystery"})
	assert_eq(bad.conflicts(), [] as Array[String], "a clash in a save is resolved on load")
	assert_eq(bad.pad_of(&"foot_hit"), "pad:b", "a wrong type keeps the default")
	assert_eq(bad.pad_of(&"foot_move"), "pad:ls", "a button for a stick is refused")
	assert_eq(bad.pad_of(&"foot_fire"), "pad:rb", "a reserved input is refused")
	assert_eq(bad.key_of(&"foot_jump"), InputIds.key_id(KEY_SPACE), "a pad input for a key is refused")
	assert_near(bad.stick.left_dead, StickResponse.DEAD_MAX, 0.001, "out of range is clamped")
	assert_eq(bad.stick.curve, StickResponse.CurveKind.LINEAR, "an unknown curve is linear")
	assert_eq(bad.hints, InputRemap.HINTS_AUTO, "unknown hints are Auto")
	assert_eq(bad.preset, InputRemap.PRESET_DEFAULT, "unknown preset is Default")
	return true


func test_apply_writes_keys_and_pad_and_leaves_menus_and_touch_alone() -> bool:
	var accept_before := _sig(&"ui_accept")
	var up_before := _sig(&"ui_up")
	var touch_from_mouse: bool = ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	var r := _profile()
	r.assign(&"foot_jump", "pad:a")
	r.assign(&"foot_hit", InputIds.key_id(KEY_SPACE))
	r.assign(&"foot_move", "pad:rs")
	r.apply()
	assert_true(_sig(&"player_jump").has("B%d" % JOY_BUTTON_A), "JUMP on A in the InputMap")
	assert_true(_sig(&"player_action").has("B%d" % JOY_BUTTON_X), "ACTION on X")
	assert_false(_sig(&"player_action").has("B%d" % JOY_BUTTON_A), "and no longer on A")
	assert_true(_sig(&"player_hit").has("K%d" % KEY_SPACE), "HIT on Space")
	assert_true(_sig(&"player_jump").has("K%d" % KEY_F), "JUMP on F (swapped)")
	assert_eq(_sig(&"pad_move_left"), PackedStringArray(["M%d-" % JOY_AXIS_RIGHT_X]), "walking on the right stick")
	assert_eq(_sig(&"pad_look_up"), PackedStringArray(["M%d-" % JOY_AXIS_LEFT_Y]), "looking on the left")
	assert_eq(_sig(&"ui_accept"), accept_before, "menu accept untouched")
	assert_eq(_sig(&"ui_up"), up_before, "menu focus untouched")
	assert_eq(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false), touch_from_mouse, "touch emulation untouched")
	# Through the Input singleton: a pad A press is now a jump, not an action.
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	assert_true(e.is_action(&"player_jump") and not e.is_action(&"player_action"), "an A press is JUMP")
	_restore()
	assert_true(_sig(&"player_action").has("B%d" % JOY_BUTTON_A), "restored")
	return true


func test_triggers_as_buttons_follow_the_threshold() -> bool:
	var r := _profile()
	r.assign(&"foot_jump", "pad:lt")
	r.apply()
	assert_true(_sig(&"player_jump").has("M%d+" % JOY_AXIS_TRIGGER_LEFT), "JUMP on LT")
	assert_near(InputMap.action_get_deadzone(&"player_jump"), 0.5, 0.001, "presses at half travel")
	r.stick.trigger_threshold = 0.3
	r.apply()
	assert_near(InputMap.action_get_deadzone(&"drive_gas"), 0.3, 0.001, "GAS starts at the threshold")
	assert_near(InputMap.action_get_deadzone(&"player_jump"), 0.5, 0.001, "a button-trigger still at half")
	r.stick.trigger_threshold = 0.55
	r.apply()
	assert_near(InputMap.action_get_deadzone(&"player_jump"), 0.55, 0.001, "or at the threshold when higher")
	var m := InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_TRIGGER_LEFT
	m.axis_value = 0.4
	assert_false(m.is_action_pressed(&"player_jump"), "40 % is not a press")
	m.axis_value = 0.8
	assert_true(m.is_action_pressed(&"player_jump"), "80 % is")
	_restore()
	assert_near(InputMap.action_get_deadzone(&"drive_gas"), 0.15, 0.001, "restored")
	return true


func test_stick_response_defaults_keep_the_old_feel() -> bool:
	var s := StickResponse.new()
	for raw: Vector2 in [Vector2(0.0, 0.5), Vector2(0.6, -0.6), Vector2(0.0, 0.9), Vector2(0.15, 0.1)]:
		assert_vec_near(s.move_for_walk(raw), raw if raw.length() > 0.12 else Vector2.ZERO, 0.0001, "walking %s unchanged" % raw)
	assert_true(s.takes_over(Vector2(0.0, 0.21)) and not s.takes_over(Vector2(0.15, -0.12)), "the pad wins past 0.2, not at drift")
	assert_near(s.steer(0.8), (0.8 - 0.12) / 0.88, 0.0001, "steering as DriveInput did")
	assert_near(s.steer(-0.1), 0.0, 0.0001, "inside the dead zone")
	assert_vec_near(s.look(Vector2(1.0, 0.0)), Vector2(1.0, 0.0), 0.0001, "full look unchanged")
	assert_vec_near(s.look(Vector2(0.1, 0.0)), Vector2.ZERO, 0.0001, "look dead zone 0.15")
	assert_near(s.trigger_press(), 0.5, 0.0001, "trigger as a button at half")
	assert_eq(s.scale_rumble({"weak": 0.6, "strong": 1.0, "seconds": 0.5}), {"weak": 0.6, "strong": 1.0, "seconds": 0.5}, "full rumble")
	return true


func test_curves_dead_zones_and_speeds() -> bool:
	var s := StickResponse.new()
	assert_near(StickResponse.shape(0.25, StickResponse.CurveKind.LINEAR), 0.25, 0.0001, "linear")
	assert_near(StickResponse.shape(0.25, StickResponse.CurveKind.DYNAMIC), 0.15, 0.0001, "dynamic: gentle start")
	assert_near(StickResponse.shape(0.75, StickResponse.CurveKind.DYNAMIC), 0.65, 0.0001, "dynamic: quick end")
	assert_near(StickResponse.shape(0.5, StickResponse.CurveKind.PRECISE), 0.25, 0.0001, "precise: squared")
	for c: StickResponse.CurveKind in [StickResponse.CurveKind.LINEAR, StickResponse.CurveKind.DYNAMIC, StickResponse.CurveKind.PRECISE]:
		assert_near(StickResponse.shape(1.0, c), 1.0, 0.0001, "every curve reaches full")
		var last := -1.0
		for i in 21:
			var y := StickResponse.shape(i / 20.0, c)
			check(y >= last, "curve %d rises" % c)
			last = y
	s.left_dead = 0.3
	assert_near(s.move(Vector2(0.29, 0.0)).length(), 0.0, 0.0001, "radial dead zone")
	assert_near(s.move(Vector2(0.0, 0.65)).length(), 0.5, 0.0001, "rescaled from the dead zone")
	assert_near(s.move(Vector2(0.4, 0.4)).length(), s.move(Vector2(0.0, Vector2(0.4, 0.4).length())).length(), 0.0001, "radial: the same in every direction")
	assert_near(s.left_gate(), 0.38, 0.0001, "the gate follows the dead zone")
	s.curve = StickResponse.CurveKind.PRECISE
	var walk := MoveState.new()
	walk.update(s.move_for_walk(Vector2(0.0, 0.65)))
	assert_near(walk.move.length(), minf(0.25, MoveState.WALK_CAP), 0.0001, "MoveState gives back the tuned response")
	s.look_h = 2.0
	s.look_v = 0.5
	s.curve = StickResponse.CurveKind.LINEAR
	assert_vec_near(s.look(Vector2(1.0, 0.0)), Vector2(2.0, 0.0), 0.0001, "look across at 200 %")
	assert_vec_near(s.look(Vector2(0.0, 1.0)), Vector2(0.0, 0.5), 0.0001, "look up/down at 50 %")
	s.rumble = 0.5
	assert_near(float(s.scale_rumble({"weak": 0.6, "strong": 1.0})["strong"]), 0.5, 0.0001, "half rumble")
	s.rumble = 0.0
	assert_true(s.scale_rumble({"weak": 0.6, "strong": 1.0}).is_empty(), "no rumble at 0")
	var round_trip := StickResponse.new()
	round_trip.from_dict(s.to_dict())
	assert_eq(round_trip.to_dict(), s.to_dict(), "tuning round trip")
	return true


func test_input_ids_events_and_families() -> bool:
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_Y
	b.pressed = true
	assert_eq(InputIds.from_event(b), "pad:y", "a Y press")
	b.pressed = false
	assert_eq(InputIds.from_event(b), "", "a release is nothing")
	var m := InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_TRIGGER_RIGHT
	m.axis_value = 0.9
	assert_eq(InputIds.from_event(m), "pad:rt", "RT pulled")
	m.axis = JOY_AXIS_RIGHT_Y
	m.axis_value = -0.8
	assert_eq(InputIds.from_event(m), "pad:rs", "right stick pushed")
	m.axis_value = -0.2
	assert_eq(InputIds.from_event(m), "", "a stick at rest is nothing")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_G
	k.pressed = true
	assert_eq(InputIds.from_event(k), InputIds.key_id(KEY_G), "a key")
	assert_eq(InputIds.family_from_joy_name("PS4 Controller"), InputIds.Family.PLAYSTATION, "a PS4 pad")
	assert_eq(InputIds.family_from_joy_name("DualSense Wireless Controller"), InputIds.Family.PLAYSTATION, "a DualSense")
	assert_eq(InputIds.family_from_joy_name("Xbox Wireless Controller"), InputIds.Family.XBOX, "an Xbox pad")
	assert_eq(InputIds.family_from_joy_name("Generic USB Joystick"), InputIds.Family.XBOX, "anything else: letters")
	assert_eq(InputIds.text("pad:a", InputIds.Family.PLAYSTATION), "CROSS", "PlayStation names")
	assert_eq(InputIds.text("pad:lb", InputIds.Family.PLAYSTATION), "L1", "L1")
	assert_eq(InputIds.text(InputIds.key_id(KEY_SPACE), InputIds.Family.KEYBOARD), "SPACE", "keycap")
	assert_eq(InputIds.text(InputIds.key_id(KEY_ESCAPE), InputIds.Family.KEYBOARD), "ESC", "short keycap")
	for id: String in ["pad:a", "pad:rt", InputIds.key_id(KEY_E)]:
		assert_eq(InputIds.events(id).size(), 1, "%s is one event" % id)
	assert_true(InputIds.events("pad:ls").is_empty(), "a stick is no single event")
	return true


func test_hints_follow_the_layout_and_the_family() -> bool:
	var shared := InputRemap.shared()
	var saved := shared.to_dict()
	assert_eq(DeviceTracker.glyph(&"jump", DeviceTracker.Device.PAD), "X", "JUMP is X")
	shared.assign(&"foot_jump", "pad:y")
	assert_eq(DeviceTracker.glyph(&"jump", DeviceTracker.Device.PAD), "Y", "rebound: the hint says Y")
	assert_eq(DeviceTracker.glyph(&"weapon", DeviceTracker.Device.PAD), "X", "and WEAPON says X")
	assert_eq(DeviceTracker.glyph_id(&"jump", DeviceTracker.Device.PAD), "pad:y", "its input id")
	shared.assign(&"foot_jump", InputIds.key_id(KEY_J))
	assert_eq(DeviceTracker.glyph(&"jump", DeviceTracker.Device.KEYBOARD), "J", "the key too")
	shared.set_hints(&"playstation")
	assert_eq(DeviceTracker.glyph(&"jump", DeviceTracker.Device.PAD), "TRIANGLE", "PlayStation hints")
	var rows := ControlsGuide.rows(ControlsGuide.ON_FOOT, DeviceTracker.Device.PAD)
	assert_true(rows.any(func(r: PackedStringArray) -> bool: return r[0] == "Triangle" and r[1] == Tr.t("guide.jump")), "the guide reads Triangle: Jump")
	assert_eq(DeviceTracker.family_for(DeviceTracker.Device.PAD, &"auto", "PS5 Controller"), InputIds.Family.PLAYSTATION, "Auto: the pad's name")
	assert_eq(DeviceTracker.family_for(DeviceTracker.Device.KEYBOARD, &"auto", "PS5 Controller"), InputIds.Family.KEYBOARD, "Auto: keyboard used last")
	assert_eq(DeviceTracker.family_for(DeviceTracker.Device.PAD, &"xbox", "PS5 Controller"), InputIds.Family.XBOX, "the override wins")
	shared.from_dict(saved)
	shared.apply()
	assert_eq(DeviceTracker.glyph(&"jump", DeviceTracker.Device.PAD), "X", "restored")
	var keys := ControlsGuide.rows(ControlsGuide.DRIVING, DeviceTracker.Device.KEYBOARD)
	assert_true(keys.any(func(r: PackedStringArray) -> bool: return r[0] == "S or Space"), "the brake keys as before")
	assert_true(ControlsGuide.rows(ControlsGuide.TRAIN, DeviceTracker.Device.PAD).size() == 6, "the train cab's six controls")
	return true


func test_rumble_strength_scales_the_pad() -> bool:
	var shared := InputRemap.shared()
	var before := shared.stick.rumble
	var s := ControlSettings.new()
	s.path = "user://test-input-remap-controls.json"
	s.haptics = true
	shared.stick.rumble = 0.5
	HapticsPlan.last_pad_rumble = {}
	HapticsPlan.play(HapticsPlan.crash(&"thrown", 30.0), s, DeviceTracker.Device.PAD)
	assert_near(float(HapticsPlan.last_pad_rumble.get("strong", 0.0)), 0.5, 0.001, "half strength")
	shared.stick.rumble = 0.0
	HapticsPlan.last_pad_rumble = {}
	HapticsPlan.play(HapticsPlan.crash(&"thrown", 30.0), s, DeviceTracker.Device.PAD)
	assert_true(HapticsPlan.last_pad_rumble.is_empty(), "rumble 0: none")
	shared.stick.rumble = before
	return true
