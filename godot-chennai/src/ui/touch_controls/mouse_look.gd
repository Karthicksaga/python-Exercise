class_name MouseLook
extends RefCounted
## Desktop mouse look: hold the right mouse button and move the mouse to turn the camera, as a
## drag on the screen would. While the button is held the pointer is captured (hidden, it does
## not leave the window); letting go frees it. The left button stays the emulated touch, so HUD
## buttons and the stick still work with clicks. Only on a desktop build (`OS.has_feature("pc")`):
## a phone never turns it on, so touch behaviour there is unchanged. Pure logic: the touch
## controls feed it events and apply `held` to the mouse mode.

signal held_changed(on: bool)

## Off on phones; tests set it directly.
var enabled: bool = OS.has_feature("pc")
## The right button is down and the motion turns the camera.
var held: bool = false


## Looks at one input event; returns the look it asks for, in UI units (x right, y down, like a
## drag), or zero.
func observe(event: InputEvent) -> Vector2:
	if not enabled:
		return Vector2.ZERO
	var button := event as InputEventMouseButton
	if button != null:
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_set_held(button.pressed)
		return Vector2.ZERO
	var motion := event as InputEventMouseMotion
	if motion != null and held:
		return motion.relative
	return Vector2.ZERO


## Lets go (pause, a menu, the controls hidden).
func release() -> void:
	_set_held(false)


func _set_held(on: bool) -> void:
	if on == held:
		return
	held = on
	held_changed.emit(on)
