class_name ControlActions
extends RefCounted
## The named InputMap actions for walking and the gamepad, added at run time when missing so
## `project.godot` (shared by every system) needs no edit (decision G-178; the driving actions
## are `DriveInput`'s). Keyboard keys stay; the gamepad is added next to them.
##
## | Action | Keys | Pad |
## |---|---|---|
## | player_forward/back/left/right | W S A D, arrows | |
## | pad_move_* | | left stick (no dead zone here: `MoveState` and `SteerState` have theirs) |
## | pad_look_* | | right stick |
## | player_action | E | A |
## | player_jump | Space | X |
## | player_run | Shift | |
## | player_run_toggle | | left stick press |
## | pad_pause | | Start |
## | player_hit / player_fire / player_weapon | F / R / Q | B / RB / Y (G-414) |
## | player_crouch (toggle, G-964) | Z | |
## | weapon_wheel (held) / weapon_reload / weapon_slot_0..6 (13 Dec 2026) | Tab / L / 0-6 | hold Y |
## | player_lock_switch (the next enemy, G-951) | T | D-pad left |
## | open_map / open_phone (desktop, G-610) | M / J | |
## | phone_home (the phone's home screen, G-1453) | P | |
## | camera_view (the driving CAMERA, G-605) | C | Back (View) |
## | look_back (held, driving, G-725) | V | LB, R3 |
## | driver_view (straight into or out of the driver's view while driving, G-1100) | N | D-pad left (the lock switch is on foot only) |
## | drive_doors (bus job DOORS, G-726) | G | RB |
## | pad_map / pad_jobs / pad_phone (play, G-724) | (M / J) | D-pad up / down / right |
## | cab_* (train cab, G-726): notch up/down, horn, handle, EMG, leave | W S H Space X E | D-pad up/down or RT/LT, Y, A, X, B |
## | map_* (full map open, G-724): zoom in/out, pick centre, recentre | | RB / LB, X, Y |
## | ui_accept / ui_cancel (menus, G-722) | Enter / Esc | A / B |
##
## The stick actions have dead zone 0 so a test (or a phone) can read the raw stick with
## `Input.get_vector`; every consumer applies its own dead zone once.

const KEYS := {
	&"player_forward": [KEY_W, KEY_UP],
	&"player_back": [KEY_S, KEY_DOWN],
	&"player_left": [KEY_A, KEY_LEFT],
	&"player_right": [KEY_D, KEY_RIGHT],
	&"player_run": [KEY_SHIFT],
	&"player_jump": [KEY_SPACE],
	&"player_action": [KEY_E],
	&"player_hit": [KEY_F],
	&"player_kick": [KEY_K],
	&"player_block": [KEY_B],
	&"player_dodge": [KEY_X, KEY_CTRL],
	# The next enemy round the player from the current lock (G-951).
	&"player_lock_switch": [KEY_T],
	# Crouch toggle on foot (G-964).
	&"player_crouch": [KEY_Z],
	&"player_fire": [KEY_R],
	# FOCUS (owner, 10 Dec 2026): held, the gun is raised and shots go where the crosshair is; the pad's
	# left trigger does the same. Without it a shot is a quick, loose one.
	&"player_focus": [KEY_G],
	&"player_weapon": [KEY_Q],
	# The weapon wheel (held) and quick switches (13 Dec 2026, GTA-style): 0 hands free, 1 the bat or
	# a prop, 2 one-handed guns, 3 shotguns, 4 the SMG, 5 rifles, 6 the bolt-action rifle; L reloads.
	# The mouse wheel steps through them on foot (`WeaponSwitch`).
	&"weapon_wheel": [KEY_TAB],
	&"weapon_reload": [KEY_L],
	&"weapon_slot_0": [KEY_0],
	&"weapon_slot_1": [KEY_1],
	&"weapon_slot_2": [KEY_2],
	&"weapon_slot_3": [KEY_3],
	&"weapon_slot_4": [KEY_4],
	&"weapon_slot_5": [KEY_5],
	&"weapon_slot_6": [KEY_6],
	&"open_map": [KEY_M],
	&"open_phone": [KEY_J],
	# G-1453: P brings up the phone on its home screen.
	&"phone_home": [KEY_P],
	&"camera_view": [KEY_C],
	&"driver_view": [KEY_N],
	# G-721…G-725 (the owner's controller request): look back, bus doors and the train cab.
	&"look_back": [KEY_V],
	&"drive_doors": [KEY_G],
	&"cab_notch_up": [KEY_W, KEY_UP],
	&"cab_notch_down": [KEY_S, KEY_DOWN],
	&"cab_horn": [KEY_H],
	&"cab_handle": [KEY_SPACE],
	&"cab_emergency": [KEY_X],
	&"cab_leave": [KEY_E],
}
const BUTTONS := {
	&"player_action": [JOY_BUTTON_A],
	&"player_jump": [JOY_BUTTON_X],
	&"player_run_toggle": [JOY_BUTTON_LEFT_STICK],
	&"pad_pause": [JOY_BUTTON_START],
	&"player_hit": [JOY_BUTTON_B],
	&"player_fire": [JOY_BUTTON_RIGHT_SHOULDER],
	&"player_weapon": [JOY_BUTTON_Y],
	&"camera_view": [JOY_BUTTON_BACK],
	&"driver_view": [JOY_BUTTON_DPAD_LEFT],
	&"look_back": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_STICK],
	&"drive_doors": [JOY_BUTTON_RIGHT_SHOULDER],
	&"pad_map": [JOY_BUTTON_DPAD_UP],
	&"pad_jobs": [JOY_BUTTON_DPAD_DOWN],
	&"pad_phone": [JOY_BUTTON_DPAD_RIGHT],
	&"player_lock_switch": [JOY_BUTTON_DPAD_LEFT],
	&"cab_notch_up": [JOY_BUTTON_DPAD_UP],
	&"cab_notch_down": [JOY_BUTTON_DPAD_DOWN],
	&"cab_horn": [JOY_BUTTON_Y],
	&"cab_handle": [JOY_BUTTON_A],
	&"cab_emergency": [JOY_BUTTON_X],
	&"cab_leave": [JOY_BUTTON_B],
	&"map_zoom_in": [JOY_BUTTON_RIGHT_SHOULDER],
	&"map_zoom_out": [JOY_BUTTON_LEFT_SHOULDER],
	&"map_pick": [JOY_BUTTON_X],
	&"map_recentre": [JOY_BUTTON_Y],
}
## Triggers used as buttons (pressed past half way): the train cab's lever notches (G-726).
const TRIGGERS := {
	&"cab_notch_up": JOY_AXIS_TRIGGER_RIGHT,
	&"cab_notch_down": JOY_AXIS_TRIGGER_LEFT,
}
## The menus' accept and back on the pad (G-722): Godot 4.7's defaults have only Enter/Space and
## Escape; the D-pad and the left stick already move the focus.
const UI_BUTTONS := {
	&"ui_accept": [JOY_BUTTON_A],
	&"ui_cancel": [JOY_BUTTON_B],
}
## action → [axis, sign]
const AXES := {
	&"pad_move_left": [JOY_AXIS_LEFT_X, -1.0],
	&"pad_move_right": [JOY_AXIS_LEFT_X, 1.0],
	&"pad_move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	&"pad_move_back": [JOY_AXIS_LEFT_Y, 1.0],
	&"pad_look_left": [JOY_AXIS_RIGHT_X, -1.0],
	&"pad_look_right": [JOY_AXIS_RIGHT_X, 1.0],
	&"pad_look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	&"pad_look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	# The steering stick (G-1232): its own pair so Southpaw can steer with the other stick.
	&"pad_steer_left": [JOY_AXIS_LEFT_X, -1.0],
	&"pad_steer_right": [JOY_AXIS_LEFT_X, 1.0],
}


## Adds every action with its default events when missing, the driving ones too (`DriveInput`'s
## tables), then writes the player's layout over them (`InputRemap.apply`, G-1232). Safe to call
## again: the layout replaces only the events it owns.
static func register() -> void:
	_register_defaults()
	for action: StringName in DriveInput.KEYS:
		_ensure(action, DriveInput.DEADZONE)
		for key: Key in DriveInput.KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key
			_add_once(action, e)
	for action: StringName in DriveInput.BUTTONS:
		_ensure(action, DriveInput.DEADZONE)
		for b: JoyButton in DriveInput.BUTTONS[action]:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			_add_once(action, j)
	for action: StringName in DriveInput.TRIGGERS:
		_ensure(action, DriveInput.DEADZONE)
		var t := InputEventJoypadMotion.new()
		t.axis = DriveInput.TRIGGERS[action] as JoyAxis
		t.axis_value = 1.0
		_add_once(action, t)
	InputRemap.shared().apply()


static func _register_defaults() -> void:
	for action: StringName in KEYS:
		_ensure(action, 0.2)
		for key: Key in KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key
			_add_once(action, e)
	for action: StringName in BUTTONS:
		_ensure(action, 0.2)
		for b: JoyButton in BUTTONS[action]:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			_add_once(action, j)
	for action: StringName in UI_BUTTONS:
		_ensure(action, 0.5)
		for b: JoyButton in UI_BUTTONS[action]:
			var u := InputEventJoypadButton.new()
			u.button_index = b
			_add_once(action, u)
	for action: StringName in TRIGGERS:
		_ensure(action, 0.5)
		InputMap.action_set_deadzone(action, 0.5)
		var t := InputEventJoypadMotion.new()
		t.axis = TRIGGERS[action] as JoyAxis
		t.axis_value = 1.0
		_add_once(action, t)
	for action: StringName in AXES:
		_ensure(action, 0.0)
		var m := InputEventJoypadMotion.new()
		m.axis = AXES[action][0] as JoyAxis
		m.axis_value = float(AXES[action][1])
		_add_once(action, m)


static func _ensure(action: StringName, deadzone: float) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)


static func _add_once(action: StringName, event: InputEvent) -> void:
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


## The left stick as the pad reports it now: x right, y forward, raw (no dead zone).
static func pad_move() -> Vector2:
	return Input.get_vector(&"pad_move_left", &"pad_move_right", &"pad_move_back", &"pad_move_forward", 0.0)


## The right stick: x right, y down (like a screen drag), raw.
static func pad_look() -> Vector2:
	return Input.get_vector(&"pad_look_left", &"pad_look_right", &"pad_look_up", &"pad_look_down", 0.0)


## The steering stick's x (the left stick unless the layout moved it), raw.
static func pad_steer() -> float:
	if not InputMap.has_action(&"pad_steer_left"):
		return pad_move().x
	return Input.get_axis(&"pad_steer_left", &"pad_steer_right")
