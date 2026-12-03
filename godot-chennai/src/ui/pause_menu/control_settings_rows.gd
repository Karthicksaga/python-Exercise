class_name ControlSettingsRows
extends RefCounted
## The controls' rows in the pause menu's settings (decision G-170): each a button showing its
## current value that moves to the next on a press, like the menu's other settings. They edit a
## `ControlSettings` (saved on every change), which the touch controls and the gamepad reader
## watch, so the layout changes while the menu is open. The title's CONTROLS page reads
## `ControlsGuide` instead.

static func add_to(menu: PauseMenu, s: ControlSettings) -> void:
	# A plain action row (no value to cycle): opens the read-only guide (`ControlsGuide`) for
	# whatever device was used last, so a player with a controller can check its layout in-game
	# without quitting to the title screen.
	menu.add_setting(&"ViewGuide", func() -> String: return Tr.t("menu.settings.guide"), func() -> void: menu.show_guide(), PauseMenu.TAB_CONTROLS)
	menu.add_setting(&"LeftHanded", func() -> String: return Tr.t("set.left_handed", [_onoff(s.left_handed)]), func() -> void: s.set_left_handed(not s.left_handed))
	menu.add_setting(&"LookSpeed", func() -> String: return Tr.t("set.look_speed", [String.num(s.look_sensitivity, 2)]), func() -> void: s.set_look_sensitivity(ControlSettings.next_in(ControlSettings.SENSITIVITIES, s.look_sensitivity)))
	menu.add_setting(&"InvertY", func() -> String: return Tr.t("set.invert_y", [_onoff(s.invert_y)]), func() -> void: s.set_invert_y(not s.invert_y))
	menu.add_setting(&"ButtonSize", func() -> String: return Tr.t("set.button_size", [SIZE_KEYS[s.button_size]]), func() -> void: s.set_button_size((s.button_size + 1) % ControlSettings.SIZE_NAMES.size()))
	menu.add_setting(&"ButtonOpacity", func() -> String: return Tr.t("set.button_opacity", [roundi(s.opacity * 100.0)]), func() -> void: s.set_opacity(ControlSettings.next_in(ControlSettings.OPACITIES, s.opacity)))
	menu.add_setting(&"Haptics", func() -> String: return Tr.t("set.vibration", [_onoff(s.haptics)]), func() -> void: s.set_haptics(not s.haptics))
	menu.add_setting(&"RunMode", func() -> String: return Tr.t("set.run", [&"set.run.tap" if s.run_toggle else &"set.run.edge"]), func() -> void: s.set_run_toggle(not s.run_toggle))
	# G-607, the Controls tab of the Marina prototype: steering scheme, handbrake button, reverse,
	# steering sensitivity.
	menu.add_setting(&"Steering", func() -> String: return Tr.t("set.steering", [SCHEME_KEYS[maxi(0, ControlSettings.SCHEMES.find(s.scheme))]]), func() -> void: s.set_scheme(ControlSettings.next_name(ControlSettings.SCHEMES, s.scheme)))
	menu.add_setting(&"HandbrakeButton", func() -> String: return Tr.t("set.handbrake_button", [_onoff(s.handbrake_button)]), func() -> void: s.set_handbrake_button(not s.handbrake_button))
	menu.add_setting(&"ReverseMode", func() -> String: return Tr.t("set.reverse", [REVERSE_KEYS[maxi(0, ControlSettings.REVERSE_MODES.find(s.reverse_mode))]]), func() -> void: s.set_reverse_mode(ControlSettings.next_name(ControlSettings.REVERSE_MODES, s.reverse_mode)))
	menu.add_setting(&"SteerSensitivity", func() -> String: return Tr.t("set.steer_sensitivity", [SENS_KEYS[_sens_index(s.steer_sensitivity)]]), func() -> void: s.set_steer_sensitivity(ControlSettings.STEER_SENSITIVITIES[(_sens_index(s.steer_sensitivity) + 1) % ControlSettings.STEER_SENSITIVITIES.size()]))
	# The driving mirror (owner, 30 Nov 2026): its own on/off, independent of graphics quality.
	menu.add_setting(&"Mirror", func() -> String: return Tr.t("set.mirror", [_onoff(s.mirror_on)]), func() -> void: s.set_mirror_on(not s.mirror_on))


## The names of `ControlSettings.SCHEMES`, `REVERSE_MODES` and `STEER_SENSITIVITIES`, in order.
const SCHEME_KEYS: Array[StringName] = [&"set.steering.ring", &"set.steering.wheel", &"set.steering.arrows"]
const REVERSE_KEYS: Array[StringName] = [&"set.reverse.both", &"set.reverse.pill", &"set.reverse.hold"]
const SENS_KEYS: Array[StringName] = [&"set.sens.low", &"set.sens.medium", &"set.sens.high"]


static func _sens_index(v: float) -> int:
	var best := 0
	for i in ControlSettings.STEER_SENSITIVITIES.size():
		if absf(ControlSettings.STEER_SENSITIVITIES[i] - v) < absf(ControlSettings.STEER_SENSITIVITIES[best] - v):
			best = i
	return best


## The keys of `ControlSettings.SIZE_NAMES`, in order.
const SIZE_KEYS: Array[StringName] = [&"set.size.small", &"set.size.medium", &"set.size.large"]


static func _onoff(on: bool) -> StringName:
	return &"set.on" if on else &"set.off"
