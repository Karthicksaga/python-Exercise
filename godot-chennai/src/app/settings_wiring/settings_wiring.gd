class_name SettingsWiring
extends RefCounted
## The SETTINGS screens' real options (G-1202…G-1208; the owner's Kerb Stripe prototype): every
## row here changes a system that exists, on the pause menu and on the title alike. Choices are
## chips, ranges are sliders, each applies at once and is saved by the system it belongs to:
## - Game: time of day (`GameLoop.clock`), weather (`Weather`), language (`LanguageSettings`), the
##   minimap (`MapSettings`), the opening film (`IntroSettings`), HUD scale (`UiPrefs`).
## - Audio: sound on/off (`Sound`), master, music, effects, voices, ambience and menu volumes
##   (`AudioSettings`, the bus mix).
## - Graphics: the quality level, night brightness, motion blur (where the level draws it)
##   (`QualitySettings`); frame cap, shadows, resolution scale, draw distance, traffic and pedestrian
##   density, battery saver on a phone (`GraphicsChoices`, on top of the level); display mode and
##   VSync on a desktop (`UiPrefs`).
## - Camera: field of view, chase distance, smoothing, screen shake (`CameraSettings`), plus look
##   speed and invert Y (`ControlSettingsRows`).
## - Touch: the touch controls (`ControlSettingsRows`). Access: reduced motion (`UiPrefs`).
## Rows the composition root already added as plates (time, weather, sound, language, the
## minimap, graphics, night brightness, motion blur) are replaced in place by these.
##
## Left out until a system exists (the design rule "only real options"): speed units, difficulty,
## subtitles and their size, text size, colour-blind mode, high contrast, aim assist, invert X,
## "in the background" muting, default car view (see docs/handoff.md, Kerb Stripe settings).
##
## Attached once at start (from `IntroWiring.attach`, which runs in `Main._ready` after both menus
## and the quality wiring exist; the one-line call belongs in `Main._ready` once that file is free
## to edit).

const GAME := SettingsPanel.TAB_GAME
const AUDIO := SettingsPanel.TAB_AUDIO
const GRAPHICS := SettingsPanel.TAB_GRAPHICS
const CAMERA := SettingsPanel.TAB_CAMERA
const ACCESS := SettingsPanel.TAB_ACCESS
## The volume rows' lines, by `AudioSettings` slider id.
const VOLUME_KEYS: Dictionary[StringName, String] = {
	&"master": "set.vol.master", &"music": "set.vol.music", &"effects": "set.vol.effects",
	&"voices": "set.vol.voices", &"ambience": "set.vol.ambience", &"ui": "set.vol.ui",
}


static func attach(main: Main, quality: QualitySettings) -> void:
	var prefs := UiPrefs.shared()
	if main.is_inside_tree():
		prefs.apply(main.get_tree().root)
	AudioSettings.shared().apply()
	var panels: Array[SettingsPanel] = []
	if main.pause_menu != null:
		panels.append(main.pause_menu.settings_panel)
	if main.title != null and main.title.settings_panel != null:
		panels.append(main.title.settings_panel)
		ControlSettingsRows.add_rows(main.title.settings_panel, ControlSettings.shared())
	var root: Window = main.get_tree().root if main.is_inside_tree() else null
	for p in panels:
		add_game_rows(p, root)
		add_audio_rows(p)
		add_graphics_rows(p, quality, GraphicsChoices.shared())
		add_camera_rows(p, CameraSettings.shared())
		add_access_rows(p, main.title)
	# The title's SAVES row (G-1210) opens the saves screen the knocked-out panel already uses.
	if main.title != null:
		main.title.saves_requested.connect(main.open_saves)
		main.title.saves_available = true
	# A graphics choice applies like a new level: everything that applies the level runs again.
	# Disconnect on exit (G-456): a lambda kept on the shared instance outlives Main until shutdown.
	var on_choice := func() -> void: quality.changed.emit()
	var choices := GraphicsChoices.shared()
	choices.changed.connect(on_choice)
	main.tree_exiting.connect(func() -> void:
		if choices.changed.is_connected(on_choice):
			choices.changed.disconnect(on_choice))
	# A change on one screen shows on the other when it opens; both relabel now.
	for p in panels:
		p.changed.connect(func() -> void:
			for q in panels:
				if q != p:
					q.refresh())


# --- rows ------------------------------------------------------------------------------------

## `root`: the window the HUD scale is applied to (null: saved only).
static func add_game_rows(p: SettingsPanel, root: Window) -> void:
	var times := GameClock.TIMES_OF_DAY
	p.add_choice(&"Time", GAME, func() -> String: return Tr.t("set.time", [Tr.ref(GameLoop.clock.label_key()), GameLoop.clock.text()]),
		func() -> PackedStringArray:
			var out := PackedStringArray()
			for t: Dictionary in times:
				out.append(Tr.line(str(t["key"])))
			return out,
		func() -> int:
			var now := GameLoop.clock.label()
			for i in times.size():
				if str(times[i]["label"]) == now:
					return i
			return 0,
		func(i: int) -> void: GameLoop.clock.hour = float(times[i]["hour"]))
	p.add_choice(&"Weather", GAME, Weather.label, func() -> PackedStringArray: return names(["weather.clear", "weather.rain"]),
		func() -> int: return 1 if Weather.raining else 0, func(i: int) -> void: Weather.set_raining(i == 1))
	var language := LanguageSettings.shared()
	p.add_choice(&"Language", GAME, language.label, func() -> PackedStringArray: return PackedStringArray(LanguageSettings.NAMES),
		func() -> int: return int(language.mode), func(i: int) -> void: language.set_mode(i as Tr.Mode))
	var map := MapSettings.shared()
	p.add_choice(&"MinimapMode", GAME, map.label, func() -> PackedStringArray: return names(["set.minimap.turns", "set.minimap.north"]),
		func() -> int: return 0 if map.rotating else 1, func(i: int) -> void: map.set_rotating(i == 0), 0)
	var intro := IntroSettings.shared()
	p.add_choice(&"Opening", GAME, intro.label, func() -> PackedStringArray: return names(["set.opening.full", "set.opening.short"]),
		func() -> int: return 0 if intro.full else 1, func(i: int) -> void: intro.set_full(i == 0), 0)
	var prefs := UiPrefs.shared()
	p.add_slider(&"HudScale", GAME, func() -> String: return Tr.t("set.hud_scale", [roundi(prefs.hud_scale * 100.0)]),
		80.0, 110.0, 5.0, func() -> float: return prefs.hud_scale * 100.0,
		func(v: float) -> void:
			prefs.set_hud_scale(v / 100.0)
			if root != null:
				prefs.apply(root),
		100.0)


static func add_audio_rows(p: SettingsPanel) -> void:
	p.add_choice(&"Sound", AUDIO, Sound.label, func() -> PackedStringArray: return names(["set.off", "set.on"]),
		func() -> int: return 1 if Sound.enabled else 0, func(i: int) -> void: Sound.set_enabled(i == 1), 1)
	var audio := AudioSettings.shared()
	for id: StringName in AudioSettings.ORDER:
		var key: String = VOLUME_KEYS[id]
		p.add_slider(StringName("Volume" + String(id).capitalize()), AUDIO, func() -> String: return Tr.t(key, [roundi(audio.percent(id))]),
			0.0, 100.0, 5.0, func() -> float: return audio.percent(id), func(v: float) -> void: audio.set_percent(id, v), 100.0)


## `g`: the choices on top of the level (`GraphicsChoices`).
static func add_graphics_rows(p: SettingsPanel, q: QualitySettings, g: GraphicsChoices) -> void:
	p.add_choice(&"Quality", GRAPHICS, func() -> String: return "%s\n%s" % [q.row_label(), q.explain()],
		func() -> PackedStringArray: return names(["set.auto", "quality.low", "quality.medium", "quality.high"]),
		func() -> int: return 0 if q.auto else q.preset + 1,
		func(i: int) -> void:
			if i == 0:
				q.set_auto()
			else:
				q.set_preset(i - 1),
		0)
	p.add_choice(&"NightBrightness", GRAPHICS, q.night_brightness_label, func() -> PackedStringArray: return names(QualitySettings.NIGHT_KEYS),
		func() -> int: return q.night_brightness,
		func(i: int) -> void:
			# QualitySettings steps Dark, Normal, Bright; step to the one picked (saved once a step).
			for n in QualitySettings.NIGHT_LEVELS.size():
				if q.night_brightness == i:
					break
				q.next_night_brightness(),
		1)
	var blur := p.add_choice(&"MotionBlur", GRAPHICS, func() -> String: return Tr.t("set.motion_blur", [on_off(q.motion_blur)]),
		func() -> PackedStringArray: return names(["set.off", "set.on"]), func() -> int: return 1 if q.motion_blur else 0,
		func(i: int) -> void: q.set_motion_blur(i == 1), 0)
	blur.visible = q.motion_blur_available()
	p.add_choice(&"FrameCap", GRAPHICS, func() -> String: return Tr.t("set.fps_cap", [_fps_name(q, g.fps_cap)]),
		func() -> PackedStringArray:
			var out := PackedStringArray()
			for c in GraphicsChoices.FPS_CAPS:
				out.append(_fps_name(q, c))
			return out,
		func() -> int: return maxi(0, GraphicsChoices.FPS_CAPS.find(g.fps_cap)),
		func(i: int) -> void: g.set_fps_cap(GraphicsChoices.FPS_CAPS[i]), 0)
	var shadow_keys: Array[String] = ["set.auto", "set.off", "set.shadows.near", "set.shadows.full"]
	p.add_choice(&"Shadows", GRAPHICS, func() -> String: return Tr.t("set.shadows", [Tr.ref(shadow_keys[g.shadow_mode + 1])]),
		func() -> PackedStringArray: return names(shadow_keys), func() -> int: return g.shadow_mode + 1,
		func(i: int) -> void: g.set_shadow_mode(i - 1), 0)
	var res := p.add_slider(&"ResolutionScale", GRAPHICS, func() -> String: return Tr.t("set.res_scale", [roundi(float(q.current()["scale"]) * 100.0)]),
		50.0, 100.0, 5.0, func() -> float: return float(q.current()["scale"]) * 100.0, func(v: float) -> void: g.set_res_scale(v / 100.0))
	res.reset = func() -> void: g.set_res_scale(0.0)
	p.add_slider(&"DrawDistance", GRAPHICS, func() -> String: return Tr.t("set.draw_distance", [roundi(g.draw_k * 100.0)]),
		40.0, 100.0, 5.0, func() -> float: return g.draw_k * 100.0, func(v: float) -> void: g.set_draw_k(v / 100.0), 100.0)
	p.add_slider(&"TrafficDensity", GRAPHICS, func() -> String: return Tr.t("set.traffic", [roundi(g.traffic_k * 100.0)]),
		0.0, 100.0, 10.0, func() -> float: return g.traffic_k * 100.0, func(v: float) -> void: g.set_traffic_k(v / 100.0), 100.0)
	p.add_slider(&"PedestrianDensity", GRAPHICS, func() -> String: return Tr.t("set.walkers", [roundi(g.walkers_k * 100.0)]),
		0.0, 100.0, 10.0, func() -> float: return g.walkers_k * 100.0, func(v: float) -> void: g.set_walkers_k(v / 100.0), 100.0)
	if UiPrefs.is_desktop():
		var prefs := UiPrefs.shared()
		var tree := p.get_tree() if p.is_inside_tree() else Engine.get_main_loop() as SceneTree
		var modes: Array[String] = ["set.display.windowed", "set.display.borderless", "set.display.fullscreen"]
		p.add_choice(&"DisplayMode", GRAPHICS, func() -> String: return Tr.t("set.display", [Tr.ref(modes[prefs.current_window_mode()])]),
			func() -> PackedStringArray: return names(modes), prefs.current_window_mode,
			func(i: int) -> void:
				prefs.set_window_mode(i)
				prefs.apply(tree.root if tree != null else null))
		_on_off_row(p, &"VSync", GRAPHICS, "set.vsync", func() -> bool: return prefs.vsync,
			func(on: bool) -> void:
				prefs.set_vsync(on)
				prefs.apply(tree.root if tree != null else null), true)
	if UiPrefs.is_phone():
		_on_off_row(p, &"BatterySaver", GRAPHICS, "set.battery", func() -> bool: return g.battery_saver, g.set_battery_saver, false)


static func add_camera_rows(p: SettingsPanel, c: CameraSettings) -> void:
	p.add_slider(&"FieldOfView", CAMERA, func() -> String: return Tr.t("set.fov", [roundi(c.fov)]),
		CameraSettings.FOV_MIN, CameraSettings.FOV_MAX, 1.0, func() -> float: return c.fov, c.set_fov, CameraSettings.FOV_DEFAULT)
	p.add_slider(&"ChaseDistance", CAMERA, func() -> String: return Tr.t("set.chase_distance", [roundi(c.distance * 100.0)]),
		CameraSettings.DISTANCE_MIN * 100.0, CameraSettings.DISTANCE_MAX * 100.0, 5.0, func() -> float: return c.distance * 100.0,
		func(v: float) -> void: c.set_distance(v / 100.0), 100.0)
	p.add_slider(&"CameraSmoothing", CAMERA, func() -> String: return Tr.t("set.smoothing", [roundi(c.smoothing * 100.0)]),
		0.0, 100.0, 5.0, func() -> float: return c.smoothing * 100.0, func(v: float) -> void: c.set_smoothing(v / 100.0), CameraSettings.SMOOTHING_DEFAULT * 100.0)
	var shake_keys: Array[String] = ["set.off", "set.shake.low", "set.shake.full"]
	p.add_choice(&"ScreenShake", CAMERA, func() -> String: return Tr.t("set.shake", [Tr.ref(shake_keys[c.shake])]),
		func() -> PackedStringArray: return names(shake_keys), func() -> int: return c.shake, c.set_shake, CameraSettings.SHAKE_FULL)


## `title`: the title menu, which follows Reduced motion at once (null: none).
static func add_access_rows(p: SettingsPanel, title: TitleMenu) -> void:
	var prefs := UiPrefs.shared()
	var keys: Array[String] = ["set.auto", "set.off", "set.on"]
	p.add_choice(&"ReducedMotion", ACCESS, func() -> String: return Tr.t("set.reduced_motion", [Tr.ref(keys[prefs.motion])]),
		func() -> PackedStringArray: return names(keys), func() -> int: return prefs.motion,
		func(i: int) -> void:
			prefs.set_motion(i)
			# The title follows at once; other screens read it when they are made.
			if title != null:
				title.reduced_motion = prefs.reduces_motion(),
		UiPrefs.MOTION_AUTO)


# --- helpers ---------------------------------------------------------------------------------

static func names(keys: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in keys:
		out.append(Tr.line(str(k)))
	return out


static func on_off(on: bool) -> StringName:
	return &"set.on" if on else &"set.off"


static func _on_off_row(p: SettingsPanel, id: StringName, tab_id: StringName, key: String, get_on: Callable, set_on: Callable, default_on: bool) -> ChoiceRow:
	return p.add_choice(id, tab_id, func() -> String: return Tr.t(key, [on_off(bool(get_on.call()))]),
		func() -> PackedStringArray: return names(["set.off", "set.on"]), func() -> int: return 1 if bool(get_on.call()) else 0,
		func(i: int) -> void: set_on.call(i == 1), 1 if default_on else 0)


## "Auto (60)", "30", "Unlimited".
static func _fps_name(q: QualitySettings, cap: int) -> String:
	if cap == 0:
		var level := int(QualitySettings.values(q.preset)["max_fps"])
		return Tr.t("set.fps.auto", [str(level) if level > 0 else Tr.line("set.fps.unlimited")])
	if cap < 0:
		return Tr.line("set.fps.unlimited")
	return str(cap)
