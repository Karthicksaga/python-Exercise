class_name DeviceTracker
extends RefCounted
## Which device the player used last (decision G-178), so the hints show the right glyphs: a
## touch, a gamepad button or stick, or a key. Fed every input event by the touch controls; the
## controls and the controls guide read `current`. A stick resting at a tiny drift does not count
## as using the pad. Pure logic.

enum Device { TOUCH, PAD, KEYBOARD }

signal changed(device: Device)

## A pad axis must move this far to count as use (drift and noise stay under it).
const AXIS_USE := 0.5

var current: Device = Device.TOUCH
## The pad used last (its rumble goes there, G-727).
var pad_id: int = 0

static var _shared: DeviceTracker = null


static func shared() -> DeviceTracker:
	if _shared == null:
		_shared = DeviceTracker.new()
	return _shared


## Looks at one input event; returns the device it came from, or -1 when it says nothing.
func observe(event: InputEvent) -> int:
	var seen := -1
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		seen = Device.TOUCH
	elif event is InputEventJoypadButton:
		seen = Device.PAD
		pad_id = event.device
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= AXIS_USE:
			seen = Device.PAD
			pad_id = event.device
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			seen = Device.KEYBOARD
	if seen >= 0 and seen != current:
		current = seen as Device
		changed.emit(current)
	return seen


## Switch to `device` (G-727: the last pad unplugged hands the hints to the keyboard).
func use(device: Device) -> void:
	if device != current:
		current = device
		changed.emit(current)


## Controls the hints name, and the layout row each follows (G-1232: the hints show the player's
## own bindings, not a fixed table).
const CONTROL_ROWS := {
	&"action": &"foot_action", &"jump": &"foot_jump", &"run": &"foot_run", &"hit": &"foot_hit",
	&"fire": &"foot_fire", &"weapon": &"foot_weapon", &"map": &"foot_map", &"jobs": &"foot_jobs",
	&"phone": &"foot_phone", &"move": &"foot_move", &"look": &"foot_look", &"gas": &"drive_gas",
	&"brake": &"drive_brake", &"horn": &"drive_horn", &"handbrake": &"drive_handbrake",
	&"exit": &"drive_exit", &"camera": &"drive_camera", &"look_back": &"drive_look_back",
	&"doors": &"drive_doors", &"steer": &"drive_steer",
}
## What the keyboard does where no key can be bound (walking, looking, steering).
const FIXED_KEY_TEXT := {&"move": "WASD", &"look": "MOUSE", &"steer": "A D"}


## The button family the hints draw for `device` (G-1233): the player's choice, or with Auto the
## keyboard's keycaps or the pad's own family from its reported name.
static func family_for(device: Device, hints: StringName, joy_name: String) -> InputIds.Family:
	match hints:
		&"xbox":
			return InputIds.Family.XBOX
		&"playstation":
			return InputIds.Family.PLAYSTATION
		&"keyboard":
			return InputIds.Family.KEYBOARD
	if device == Device.KEYBOARD:
		return InputIds.Family.KEYBOARD
	return InputIds.family_from_joy_name(joy_name)


## The family for `device` now, from the shared layout's hint setting and the pad used last.
func family(device: Device) -> InputIds.Family:
	var joy := Input.get_joy_name(pad_id) if Input.get_connected_joypads().has(pad_id) else ""
	return family_for(device, InputRemap.shared().hints, joy)


## The input id a control is bound to on `device` ("" on touch, or where nothing is bound).
static func glyph_id(control: StringName, device: Device) -> String:
	if device == Device.TOUCH:
		return ""
	var fam := shared().family(device)
	if control == &"pause":
		return InputIds.key_id(KEY_ESCAPE) if fam == InputIds.Family.KEYBOARD else "pad:start"
	var id := StringName(CONTROL_ROWS.get(control, &""))
	if id == &"":
		return ""
	var remap := InputRemap.shared()
	return remap.key_of(id) if fam == InputIds.Family.KEYBOARD else remap.pad_of(id)


## The glyph (short text) for a control on the device: "" for touch (the button itself is the
## hint), the pad's face button or trigger, the key, as the player bound them.
static func glyph(control: StringName, device: Device) -> String:
	if device == Device.TOUCH:
		return ""
	var fam := shared().family(device)
	if fam == InputIds.Family.KEYBOARD and FIXED_KEY_TEXT.has(control):
		return String(FIXED_KEY_TEXT[control])
	return InputIds.text(glyph_id(control, device), fam)
