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


## The glyph (short text) for a control on the device: "" for touch (the button itself is the
## hint), the pad's face button or trigger, the key.
static func glyph(control: StringName, device: Device) -> String:
	match device:
		Device.PAD:
			return String({&"action": "A", &"jump": "X", &"gas": "RT", &"brake": "LT", &"horn": "Y", &"handbrake": "X", &"exit": "B", &"pause": "START", &"move": "L", &"look": "R", &"run": "L3", &"steer": "L", &"hit": "B", &"fire": "RB", &"weapon": "Y", &"camera": "VIEW", &"look_back": "LB", &"doors": "RB", &"map": "D-PAD UP", &"jobs": "D-PAD DOWN", &"phone": "D-PAD RIGHT"}.get(control, ""))
		Device.KEYBOARD:
			return String({&"action": "E", &"jump": "SPACE", &"gas": "W", &"brake": "S", &"horn": "H", &"handbrake": "X", &"exit": "E", &"pause": "ESC", &"move": "WASD", &"look": "MOUSE", &"run": "SHIFT", &"steer": "A D", &"hit": "F", &"fire": "R", &"weapon": "Q", &"camera": "C", &"look_back": "V", &"doors": "G", &"map": "M", &"jobs": "J"}.get(control, ""))
	return ""
