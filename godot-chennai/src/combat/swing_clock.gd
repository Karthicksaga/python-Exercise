## The player's swing between pressing HIT and the blow landing (port of `SwingClock` in
## `combat/src/Strikes.ts`): `begin` starts it, `step` says when it lands (once). One at a time.
##
## Input buffering (G-950): a HIT or KICK pressed while a blow is still winding up or the weapon is
## recovering is kept for `BUFFER` seconds (`press`), so a quick thumb strings the chain together
## instead of losing presses; the newest press wins. The wiring takes it (`pending`, `consume`) as
## soon as a new swing can begin. A dodge or block clears it (`cancel`).
class_name SwingClock
extends RefCounted

## Seconds a press is kept waiting for the swing in hand to finish.
const BUFFER := 0.4

var _left := 0.0
var _swinging := ""
var _pressed := ""
var _pressed_age := 0.0


## The swing under way ("punch", "bat"), or "".
func kind() -> String:
	return _swinging


## Start a swing; false (and nothing changes) while one is already winding up.
func begin(strike: String) -> bool:
	if _swinging != "":
		return false
	_swinging = strike
	_left = Strikes.windup(strike)
	return true


## Advance; returns the kind of blow on the step it lands, else "". Ages a buffered press.
func step(dt: float) -> String:
	if _pressed != "":
		_pressed_age += dt
		if _pressed_age > BUFFER:
			_pressed = ""
	if _swinging == "":
		return ""
	_left -= dt
	if _left > 1e-9:
		return ""
	var landed := _swinging
	_swinging = ""
	return landed


## Drop a swing that has not landed (getting into a vehicle, knocked out, a dodge or block), and any
## press waiting behind it.
func cancel() -> void:
	_swinging = ""
	_pressed = ""


## Remember a press ("hit" or "kick") until a swing can begin; the newest replaces an older one.
func press(input: String) -> void:
	_pressed = input
	_pressed_age = 0.0


## The press waiting ("hit", "kick") or "".
func pending() -> String:
	return _pressed


## The waiting press has started a swing.
func consume() -> void:
	_pressed = ""
