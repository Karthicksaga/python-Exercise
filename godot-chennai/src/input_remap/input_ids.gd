class_name InputIds
extends RefCounted
## One physical input as a short saveable id (decision G-1230): a pad button, trigger or stick
## ("pad:a", "pad:rt", "pad:ls") or a keyboard key by its physical keycode ("key:69"), with the
## events it becomes in the InputMap and the label it shows for each button family. Pure logic.
##
## Families: Xbox-style letters (A B X Y, LB RB LT RT, VIEW START), PlayStation-style shapes
## (cross, circle, square, triangle, L1 R1 L2 R2, SELECT START) and keyboard keycaps. Only generic
## names and simple shapes, never a maker's logo or artwork.

enum Family { XBOX, PLAYSTATION, KEYBOARD }

const NONE := ""
## Pad buttons by id, in the order the capture palette and the tests list them.
const PAD_BUTTONS := {
	"pad:a": JOY_BUTTON_A,
	"pad:b": JOY_BUTTON_B,
	"pad:x": JOY_BUTTON_X,
	"pad:y": JOY_BUTTON_Y,
	"pad:lb": JOY_BUTTON_LEFT_SHOULDER,
	"pad:rb": JOY_BUTTON_RIGHT_SHOULDER,
	"pad:l3": JOY_BUTTON_LEFT_STICK,
	"pad:r3": JOY_BUTTON_RIGHT_STICK,
	"pad:up": JOY_BUTTON_DPAD_UP,
	"pad:down": JOY_BUTTON_DPAD_DOWN,
	"pad:left": JOY_BUTTON_DPAD_LEFT,
	"pad:right": JOY_BUTTON_DPAD_RIGHT,
	"pad:view": JOY_BUTTON_BACK,
	"pad:start": JOY_BUTTON_START,
}
## Triggers (analogue axes used as buttons or as gas and brake).
const PAD_TRIGGERS := {
	"pad:lt": JOY_AXIS_TRIGGER_LEFT,
	"pad:rt": JOY_AXIS_TRIGGER_RIGHT,
}
## Sticks, for the stick rows (move, look, steer): [x axis, y axis].
const PAD_STICKS := {
	"pad:ls": [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y],
	"pad:rs": [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y],
}
const XBOX_TEXT := {
	"pad:a": "A", "pad:b": "B", "pad:x": "X", "pad:y": "Y", "pad:lb": "LB", "pad:rb": "RB",
	"pad:lt": "LT", "pad:rt": "RT", "pad:l3": "L3", "pad:r3": "R3", "pad:up": "D-PAD UP",
	"pad:down": "D-PAD DOWN", "pad:left": "D-PAD LEFT", "pad:right": "D-PAD RIGHT", "pad:view": "VIEW",
	"pad:start": "START", "pad:ls": "L", "pad:rs": "R",
}
const PLAYSTATION_TEXT := {
	"pad:a": "CROSS", "pad:b": "CIRCLE", "pad:x": "SQUARE", "pad:y": "TRIANGLE", "pad:lb": "L1",
	"pad:rb": "R1", "pad:lt": "L2", "pad:rt": "R2", "pad:l3": "L3", "pad:r3": "R3",
	"pad:up": "D-PAD UP", "pad:down": "D-PAD DOWN", "pad:left": "D-PAD LEFT",
	"pad:right": "D-PAD RIGHT", "pad:view": "SELECT", "pad:start": "START", "pad:ls": "L", "pad:rs": "R",
}
## Short keycap names where the engine's are long.
const KEY_SHORT := {
	"Escape": "Esc", "Control": "Ctrl", "Ctrl": "Ctrl", "Enter": "Enter", "Backspace": "Bksp",
	"Up": "Up", "Down": "Down", "Left": "Left", "Right": "Right", "PageUp": "PgUp", "PageDown": "PgDn",
}
## Names in a joypad's reported name that mean a PlayStation-style pad (`Input.get_joy_name`).
const PLAYSTATION_NAMES: Array[String] = ["playstation", "dualshock", "dualsense", "sony", "ps3", "ps4", "ps5", "wireless controller"]


static func is_pad(id: String) -> bool:
	return id.begins_with("pad:")


static func is_key(id: String) -> bool:
	return id.begins_with("key:")


static func is_stick(id: String) -> bool:
	return PAD_STICKS.has(id)


static func is_trigger(id: String) -> bool:
	return PAD_TRIGGERS.has(id)


## True for an id this game knows.
static func valid(id: String) -> bool:
	if PAD_BUTTONS.has(id) or PAD_TRIGGERS.has(id) or PAD_STICKS.has(id):
		return true
	return is_key(id) and id.substr(4).is_valid_int() and int(id.substr(4)) > 0


static func key_id(keycode: Key) -> String:
	return "key:%d" % int(keycode)


static func keycode(id: String) -> Key:
	return int(id.substr(4)) as Key if is_key(id) else KEY_NONE


## The pad id of a button, or "".
static func pad_button_id(button: JoyButton) -> String:
	for id: String in PAD_BUTTONS:
		if int(PAD_BUTTONS[id]) == int(button):
			return id
	return NONE


static func trigger_id(axis: JoyAxis) -> String:
	for id: String in PAD_TRIGGERS:
		if int(PAD_TRIGGERS[id]) == int(axis):
			return id
	return NONE


## The id an input event names when it is pressed (capture for rebinding), or "". A stick or a
## trigger counts once it is pushed past `push`.
static func from_event(event: InputEvent, push: float = 0.5) -> String:
	var b := event as InputEventJoypadButton
	if b != null:
		return pad_button_id(b.button_index) if b.pressed else NONE
	var m := event as InputEventJoypadMotion
	if m != null:
		if absf(m.axis_value) < push:
			return NONE
		var t := trigger_id(m.axis)
		if t != NONE:
			return t
		if m.axis == JOY_AXIS_LEFT_X or m.axis == JOY_AXIS_LEFT_Y:
			return "pad:ls"
		if m.axis == JOY_AXIS_RIGHT_X or m.axis == JOY_AXIS_RIGHT_Y:
			return "pad:rs"
		return NONE
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return key_id(code) if code != KEY_NONE else NONE
	return NONE


## The InputMap events for a button-like id (keys, pad buttons, triggers); `[]` for sticks.
static func events(id: String) -> Array[InputEvent]:
	var out: Array[InputEvent] = []
	if PAD_BUTTONS.has(id):
		var j := InputEventJoypadButton.new()
		j.button_index = PAD_BUTTONS[id] as JoyButton
		out.append(j)
	elif PAD_TRIGGERS.has(id):
		var t := InputEventJoypadMotion.new()
		t.axis = PAD_TRIGGERS[id] as JoyAxis
		t.axis_value = 1.0
		out.append(t)
	elif is_key(id) and valid(id):
		var e := InputEventKey.new()
		e.physical_keycode = keycode(id)
		out.append(e)
	return out


## The pad family a joypad's reported name means (Xbox-style unless it names a PlayStation pad).
static func family_from_joy_name(joy_name: String) -> Family:
	var n := joy_name.to_lower()
	if n.contains("xbox") or n.contains("xinput"):
		return Family.XBOX
	for word in PLAYSTATION_NAMES:
		if n.contains(word):
			return Family.PLAYSTATION
	return Family.XBOX


## Short text for a badge or hint: "A", "RT", "D-PAD UP", "CROSS", "E", "SPACE".
static func text(id: String, family: Family) -> String:
	if id == NONE:
		return ""
	if is_key(id):
		return key_name(keycode(id)).to_upper()
	if family == Family.PLAYSTATION:
		return String(PLAYSTATION_TEXT.get(id, ""))
	return String(XBOX_TEXT.get(id, ""))


## The keycap's name ("E", "Space", "Shift", "Esc").
static func key_name(code: Key) -> String:
	var s := OS.get_keycode_string(code)
	return String(KEY_SHORT.get(s, s))
