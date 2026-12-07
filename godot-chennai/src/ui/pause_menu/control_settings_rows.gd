class_name ControlSettingsRows
extends RefCounted
## The controls' rows in the settings (decision G-170; as chips and sliders since G-1202). They
## edit a `ControlSettings` (saved on every change), which the touch controls and the gamepad
## reader watch, so the layout changes while the menu is open. Camera rows (look speed, invert Y)
## go on the Camera tab, the touch controls' on the Touch tab, the guide on the Controller tab.
## Each row's default is `ControlSettings`' own, for RESET THIS TAB.

const TOUCH := SettingsPanel.TAB_TOUCH
const CAMERA := SettingsPanel.TAB_CAMERA


static func add_to(menu: PauseMenu, s: ControlSettings) -> void:
	# A plain action row (no value to step): opens the read-only guide (`ControlsGuide`) for
	# whatever device was used last, so a player with a controller can check its layout in-game
	# without quitting to the title screen.
	menu.add_setting(&"ViewGuide", func() -> String: return Tr.t("menu.settings.guide"), func() -> void: menu.show_guide(), PauseMenu.TAB_CONTROLLER)
	add_rows(menu.settings_panel, s)


## The rows on any settings panel (the pause menu's, the title's).
static func add_rows(p: SettingsPanel, s: ControlSettings) -> void:
	_on_off(p, &"LeftHanded", TOUCH, "set.left_handed", func() -> bool: return s.left_handed, s.set_left_handed, false)
	p.add_slider(&"LookSpeed", CAMERA, func() -> String: return Tr.t("set.look_speed", [String.num(s.look_sensitivity, 2)]),
		0.25, 3.0, 0.05, func() -> float: return s.look_sensitivity, s.set_look_sensitivity, 1.0, ControlSettings.SENSITIVITIES)
	_on_off(p, &"InvertY", CAMERA, "set.invert_y", func() -> bool: return s.invert_y, s.set_invert_y, false)
	p.add_choice(&"ButtonSize", TOUCH, func() -> String: return Tr.t("set.button_size", [SIZE_KEYS[s.button_size]]),
		func() -> PackedStringArray: return _names(SIZE_KEYS), func() -> int: return s.button_size, s.set_button_size, ControlSettings.SIZE_MEDIUM)
	p.add_slider(&"ButtonOpacity", TOUCH, func() -> String: return Tr.t("set.button_opacity", [roundi(s.opacity * 100.0)]),
		0.3, 1.0, 0.05, func() -> float: return s.opacity, s.set_opacity, 0.85, ControlSettings.OPACITIES)
	_on_off(p, &"Haptics", TOUCH, "set.vibration", func() -> bool: return s.haptics, s.set_haptics, true)
	p.add_choice(&"RunMode", TOUCH, func() -> String: return Tr.t("set.run", [&"set.run.tap" if s.run_toggle else &"set.run.edge"]),
		func() -> PackedStringArray: return _names([&"set.run.edge", &"set.run.tap"]), func() -> int: return 1 if s.run_toggle else 0,
		func(i: int) -> void: s.set_run_toggle(i == 1), 0)
	# G-607, the Controls tab of the Marina prototype: steering scheme, handbrake button, reverse,
	# steering sensitivity.
	p.add_choice(&"Steering", TOUCH, func() -> String: return Tr.t("set.steering", [SCHEME_KEYS[maxi(0, ControlSettings.SCHEMES.find(s.scheme))]]),
		func() -> PackedStringArray: return _names(SCHEME_KEYS), func() -> int: return maxi(0, ControlSettings.SCHEMES.find(s.scheme)),
		func(i: int) -> void: s.set_scheme(ControlSettings.SCHEMES[i]), 0)
	_on_off(p, &"HandbrakeButton", TOUCH, "set.handbrake_button", func() -> bool: return s.handbrake_button, s.set_handbrake_button, true)
	p.add_choice(&"ReverseMode", TOUCH, func() -> String: return Tr.t("set.reverse", [REVERSE_KEYS[maxi(0, ControlSettings.REVERSE_MODES.find(s.reverse_mode))]]),
		func() -> PackedStringArray: return _names(REVERSE_KEYS), func() -> int: return maxi(0, ControlSettings.REVERSE_MODES.find(s.reverse_mode)),
		func(i: int) -> void: s.set_reverse_mode(ControlSettings.REVERSE_MODES[i]), 0)
	p.add_choice(&"SteerSensitivity", TOUCH, func() -> String: return Tr.t("set.steer_sensitivity", [SENS_KEYS[_sens_index(s.steer_sensitivity)]]),
		func() -> PackedStringArray: return _names(SENS_KEYS), func() -> int: return _sens_index(s.steer_sensitivity),
		func(i: int) -> void: s.set_steer_sensitivity(ControlSettings.STEER_SENSITIVITIES[i]), 1)
	# The driving mirror (owner, 30 Nov 2026): its own on/off, independent of graphics quality.
	_on_off(p, &"Mirror", TOUCH, "set.mirror", func() -> bool: return s.mirror_on, s.set_mirror_on, true)


## An Off | On choice: `key` is the line ("Mirror: {0}"), `get_on` reads, `set_on` writes.
static func _on_off(p: SettingsPanel, id: StringName, tab_id: StringName, key: String, get_on: Callable, set_on: Callable, default_on: bool) -> ChoiceRow:
	return p.add_choice(id, tab_id, func() -> String: return Tr.t(key, [_onoff(bool(get_on.call()))]),
		func() -> PackedStringArray: return _names([&"set.off", &"set.on"]), func() -> int: return 1 if bool(get_on.call()) else 0,
		func(i: int) -> void: set_on.call(i == 1), 1 if default_on else 0)


## The keys' texts in the display language.
static func _names(keys: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in keys:
		out.append(Tr.line(str(k)))
	return out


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
