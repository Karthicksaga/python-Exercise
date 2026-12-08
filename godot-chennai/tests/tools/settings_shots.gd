extends SceneTree
## Screenshots of the Kerb Stripe menus (G-1202): the title, the pause plates and every SETTINGS tab
## of both, with the real rows (`ControlSettingsRows`, `SettingsWiring`) over a still dusk backdrop.
## No city is loaded (that takes minutes and gigabytes; the menus are what is checked here), so the
## backdrop stands in for the 3D view. Settings objects use a scratch save file, never the player's.
## Needs a display (Compatibility renderer); the window size is the shot size:
##   godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 915x412 \
##     --script res://tests/tools/settings_shots.gd -- --out=C:/scratch/shots --tag=915
## Writes <out>/<tag>_title.png, <tag>_pause.png, <tag>_title_<tab>.png and <tag>_pause_<tab>.png.

const TITLE := "res://src/ui/title_menu/title_menu.tscn"
const SAVE := "user://settings-shots.json"


func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("[shots] %s %dx%d" % [path, img.get_width(), img.get_height()])


func _backdrop() -> Control:
	var layer := CanvasLayer.new()
	layer.layer = -1
	root.add_child(layer)
	var sky := TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.34, 0.58, 0.66, 0.67, 1.0])
	g.colors = PackedColorArray([Color("#232a5c"), Color("#b8467a"), Color("#ff9f4a"), Color("#ffd08a"), Color("#2a2d36"), Color("#15171d")])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 8
	tex.height = 256
	sky.texture = tex
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(sky)
	var skyline := Polygon2D.new()
	skyline.color = Color("#0e1322")
	var pts := PackedVector2Array()
	var heights: Array[float] = [0.6, 0.3, 0.52, 0.2, 0.45, 0.35, 0.58, 0.25, 0.5, 0.15, 0.48, 0.33, 0.55, 0.28]
	var w := 915.0
	var base := 412.0 - 90.0
	pts.append(Vector2(0, base))
	for i in heights.size():
		var x0 := w * float(i) / float(heights.size())
		var x1 := w * float(i + 1) / float(heights.size())
		var y := base - 150.0 * (1.0 - heights[i])
		pts.append(Vector2(x0, y))
		pts.append(Vector2(x1, y))
	pts.append(Vector2(w, base))
	pts.append(Vector2(w, 412))
	pts.append(Vector2(0, 412))
	skyline.polygon = pts
	layer.add_child(skyline)
	return sky


func _run() -> void:
	var o := {"out": "user://shots", "tag": "shot"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			o[kv[0]] = kv[1]
	var out := str(o["out"])
	DirAccess.make_dir_recursive_absolute(out)
	var tag := str(o["tag"])
	var s := ControlSettings.new()
	s.path = SAVE
	var q := QualitySettings.new()
	q.path = SAVE
	q.preset = QualitySettings.HIGH
	var cam := CameraSettings.new()
	cam.path = SAVE
	var audio := AudioSettings.new()
	audio.path = SAVE
	AudioSettings.use_shared(audio)
	var prefs := UiPrefs.new()
	prefs.path = SAVE
	UiPrefs.use_shared(prefs)
	var g := GraphicsChoices.new()
	g.path = SAVE
	GraphicsChoices.use_shared(g)
	_backdrop()
	# Loaded now, not when this script compiles: the wiring names autoloads (GameLoop, Sound),
	# which a --script main loop only has once it runs.
	await process_frame
	var wiring := load("res://src/app/settings_wiring/settings_wiring.gd") as GDScript
	var fill := func(p: SettingsPanel) -> void:
		ControlSettingsRows.add_rows(p, s)
		wiring.call(&"add_game_rows", p, null)
		wiring.call(&"add_audio_rows", p)
		wiring.call(&"add_graphics_rows", p, q, g)
		wiring.call(&"add_camera_rows", p, cam)
		wiring.call(&"add_access_rows", p, null)
		p.add_setting(&"PerfOverlay", DebugSettings.label, func() -> void: pass)
	# The title.
	var title: TitleMenu = (load(TITLE) as PackedScene).instantiate()
	title.reduced_motion = true
	root.add_child(title)
	title.set_save({"has_save": true, "continue_line": "Stage 3 · ₹2,400 · 2 of 21 stages"})
	title.set_credits("© OpenStreetMap contributors", "2026-11-15T00:16:27Z")
	title.set_place("Marina Beach", "Evening · 17:45 · Clear")
	title.settings_panel.controller_available = true
	fill.call(title.settings_panel)
	title.visible = true
	await _shot("%s/%s_title.png" % [out, tag])
	title.show_settings()
	for t: StringName in SettingsPanel.TABS:
		title.settings_panel.tab_button(t).pressed.emit()
		await _shot("%s/%s_title_%s.png" % [out, tag, t])
	title.queue_free()
	await process_frame
	# The pause menu.
	var menu := PauseMenu.new()
	root.add_child(menu)
	menu.set_credit("© OpenStreetMap contributors")
	menu.add_setting(&"ViewGuide", func() -> String: return Tr.t("menu.settings.guide"), func() -> void: pass, PauseMenu.TAB_CONTROLLER)
	fill.call(menu.settings_panel)
	menu.open()
	await _shot("%s/%s_pause.png" % [out, tag])
	menu.show_settings()
	for t: StringName in SettingsPanel.TABS:
		menu.settings_panel.tab_button(t).pressed.emit()
		await _shot("%s/%s_pause_%s.png" % [out, tag, t])
	AudioSettings.use_shared(null)
	UiPrefs.use_shared(null)
	GraphicsChoices.use_shared(null)
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)
	quit(0)
