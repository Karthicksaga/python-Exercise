class_name DriveInput
extends RefCounted
## Keyboard and gamepad driving (input-systems): actions registered at run time so the vehicle
## code does not edit `project.godot` (decisions G-78, G-178). Touch comes in through
## `Driving.touch_*` (set by the composition root from the touch controls); a key or a touch
## holds GAS. Touch slides and the stick go through `SteerState.shape` (progressive, less steering
## at speed); the keys steer fully, as before.
##
## | Action | Keys | Pad |
## |---|---|---|
## | drive_gas | W, Up | RT (analogue) |
## | drive_brake | S, Down, Space | LT (analogue); hold when stopped to reverse |
## | drive_left / drive_right | A/D, Left/Right | (the left stick, `pad_move_*`) |
## | drive_exit | E, Enter | B |
## | drive_horn | H | Y |
## | drive_handbrake | X | X |
##
## The P / R / D gear keys and D-pad gears are gone (G-175): the D-pad is for menu focus.
##
## The tables below are the defaults; the player's layout (`InputRemap`, G-1232) is written over
## them, and the stick and trigger numbers come from `StickResponse` (G-1231).

## The InputMap dead zone the driving actions are created with; GAS and BRAKE then take the
## player's trigger threshold (`StickResponse.trigger_threshold`, default the same 0.15).
const DEADZONE := StickResponse.TRIGGER
const KEYS := {
	&"drive_gas": [KEY_W, KEY_UP],
	&"drive_brake": [KEY_S, KEY_DOWN, KEY_SPACE],
	&"drive_left": [KEY_A, KEY_LEFT],
	&"drive_right": [KEY_D, KEY_RIGHT],
	&"drive_exit": [KEY_E, KEY_ENTER],
	&"drive_horn": [KEY_H],
	&"drive_handbrake": [KEY_X],
}
const BUTTONS := {
	&"drive_exit": [JOY_BUTTON_B],
	&"drive_horn": [JOY_BUTTON_Y],
	&"drive_handbrake": [JOY_BUTTON_X],
}
## Analogue triggers: how far they are pulled is the gas or brake.
const TRIGGERS := {
	&"drive_gas": JOY_AXIS_TRIGGER_RIGHT,
	&"drive_brake": JOY_AXIS_TRIGGER_LEFT,
}

var _was: Dictionary = {}


func register_actions() -> void:
	ControlActions.register()


## Reads the held keys, pad and touch controls into `driving` (only what changed, so tests that
## set `gas`/`brake`/`steer` directly are not overwritten while nothing is pressed).
func read(driving: Driving) -> void:
	var gas_key := Input.is_action_pressed(&"drive_gas")
	var brake_key := Input.is_action_pressed(&"drive_brake")
	_apply(driving, &"gas", gas_key or driving.touch_gas)
	_apply(driving, &"brake", brake_key or driving.touch_brake)
	_apply(driving, &"handbrake", Input.is_action_pressed(&"drive_handbrake") or driving.touch_handbrake)
	# A trigger reports how far it is pulled; a key or a touch is all the way.
	driving.gas_amount = Input.get_action_strength(&"drive_gas") if gas_key and not driving.touch_gas else 1.0
	driving.brake_amount = Input.get_action_strength(&"drive_brake") if brake_key and not driving.touch_brake else 1.0
	var keys := Input.get_axis(&"drive_left", &"drive_right")
	var analog := clampf(driving.touch_steer + _dead(ControlActions.pad_steer()), -1.0, 1.0)
	var share := 0.0
	if driving.vehicle != null:
		share = absf(driving.vehicle.forward_speed()) / maxf(0.1, driving.vehicle.type.spec.max_speed)
	var steer := keys + SteerState.shape(analog, share)
	var steering := absf(steer) > 0.001
	if steering or _was.get(&"steer", false):
		driving.steer = clampf(steer, -1.0, 1.0)
	_was[&"steer"] = steering
	if Input.is_action_just_pressed(&"drive_exit") and driving.mode() == &"driving":
		driving.exit()
	if Input.is_action_just_pressed(&"drive_horn"):
		driving.press_horn()


## The steering stick through the player's dead zone and curve (`StickResponse`; by default the
## walking dead zone 0.12, linear, rescaled so it starts from zero).
static func _dead(x: float) -> float:
	return InputRemap.shared().stick.steer(x)


func _apply(driving: Driving, what: StringName, held: bool) -> void:
	if held or _was.get(what, false):
		driving.set(what, held)
	_was[what] = held
