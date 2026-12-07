class_name PauseMenu
extends CanvasLayer
## The pause menu (TD-25 of the Three.js game, chennai-game-design §3; decision G-115): RESUME,
## the settings the game really has (each a button showing its current value; pressing it moves
## to the next value), QUIT TO TITLE. A PAUSE button shows during play, top-right beside the
## driving EXIT. Only real options: the composition root adds each setting with
## `add_setting(id, label, press)` (time of day, weather, sound), so this screen knows no game
## system (AGENTS.md: `ui` gets its data from `app`).
##
## G-608 (the owner's Marina controls prototype): the menu is four equal plates, RESUME (amber
## rim), CITY MAP, SETTINGS and TITLE, with PHONE and HERITAGE JOURNAL as two smaller plates under
## them. SETTINGS opens the Kerb Stripe settings screen (G-1202, `SettingsPanel`, shared with the
## title): tabs Game, Audio, Graphics, Camera, Touch, Controller and Access, chips for named values,
## real sliders for ranges, plates for actions; a long tab scrolls in its `TouchScroll`. It runs
## while the tree is paused (process mode ALWAYS). Keyboard and D-pad focus work; Back closes the
## settings page first, then the menu goes up a level through the composition root (`go_back`).

signal resume_requested
signal title_requested
signal pause_requested
signal map_requested
signal journal_requested
## G-596: the phone (messages, missions, checklist).
signal phone_requested
## SAVES (G-1163, UI-3): the saves screen, to save or load from the pause menu.
signal saves_requested
## G-1083: CHARACTER, who the player is.
signal character_requested
## The menu opened or closed (the map credit on the HUD steps aside while it is open, G-455).
signal opened
signal closed

## The PAUSE button (G-290): a round glass icon, 40 to the eye, a 48 hit area.
const PAUSE_VISUAL := 40.0
const PAUSE_SIZE := Vector2(48, 48)
## Right of the PAUSE button: nothing. G-1270 (owner, 6 Dec 2026: "PAUSE in the middle, move it to
## the END"): PAUSE is the very top-right corner of the safe area; it used to keep 112 free for the
## driving GET OUT, on foot too. The rest of the corner cluster is `ControlsLayout.corner`.
const PAUSE_RIGHT := 0.0
const GUTTER := 16

## The settings tabs (G-1202: the Kerb Stripe settings, `SettingsPanel`). TAB_CONTROLS is the
## Touch tab, where the touch controls' rows went when the old Controls tab split into Camera and
## Touch.
const TAB_GAME := SettingsPanel.TAB_GAME
const TAB_AUDIO := SettingsPanel.TAB_AUDIO
const TAB_GRAPHICS := SettingsPanel.TAB_GRAPHICS
const TAB_CAMERA := SettingsPanel.TAB_CAMERA
const TAB_CONTROLS := SettingsPanel.TAB_TOUCH
const TAB_CONTROLLER := SettingsPanel.TAB_CONTROLLER
const TAB_ACCESS := SettingsPanel.TAB_ACCESS
const TABS: Array[StringName] = SettingsPanel.TABS
const TAB_KEYS := SettingsPanel.TAB_KEYS
const TAB_OF := SettingsPanel.TAB_OF
const ROW_GAP := SettingsPanel.ROW_GAP
const PLATE_GAP := 12
## The dim over the frozen city: light behind the plates, the ink ground behind SETTINGS (the
## prototype's settings page is on the ink ground; one flat layer either way).
const DIM_PLATES := Color(0, 0, 0, 0.35)
const DIM_SETTINGS := Color(0.043, 0.059, 0.102, 0.86)

## G-1202: the controller tuning screen's hook (OPEN CONTROLLER TUNING on the Controller tab, shown
## once `settings_panel.controller_available` is true).
signal controller_requested

var pause_button: Button
var _panel: Control
var _scroll: TouchScroll
var _resume: Button
## The plates page and the settings page (one shows at a time).
var _plates: VBoxContainer
var _settings_page: VBoxContainer
var settings_panel: SettingsPanel
var _guide_dialog: AcceptDialog
var tab: StringName:
	get:
		return settings_panel.tab
var _margin: SafeAreaMargin
var _credit: Label


func _init() -> void:
	name = "PauseMenu"
	layer = 8  # above the performance overlay (7), G-350
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_margin = SafeAreaMargin.new()
	_margin.name = "Safe"
	_margin.gutter = GUTTER
	root.add_child(_margin)
	var area := Control.new()
	area.name = "Area"
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(area)

	pause_button = UiTheme.icon_button(UiIcons.PAUSE, PAUSE_VISUAL, PAUSE_SIZE.x)
	pause_button.name = "Pause"
	Tr.bind(pause_button, "menu.pause.tip", null, false, &"tooltip_text")
	# Anchored to the safe area's top-right corner (G-1270), so it stays at the end on any screen.
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.offset_left = -PAUSE_RIGHT - PAUSE_SIZE.x
	pause_button.offset_right = -PAUSE_RIGHT
	pause_button.offset_bottom = PAUSE_SIZE.y
	pause_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pause_button.pressed.connect(func() -> void: pause_requested.emit())
	pause_button.visible = false
	area.add_child(pause_button)

	# A dim layer over the frozen city, then the centred panel.
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	root.add_child(dim)
	root.move_child(dim, 0)
	# The whole safe area: the plates page or the settings page, the credit along the bottom.
	_panel = Control.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	area.add_child(_panel)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	_build_plates(column)
	_build_settings_page(column)
	# The map credit while the HUD's own is hidden: inside the panel, so nothing can overlap it.
	_credit = UiTheme.label("© OpenStreetMap contributors", 12, UiTheme.TEXT_DIM)
	_credit.name = "Credit"
	_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_credit)
	visible = true


## Page one: PAUSED, the four equal plates, PHONE and HERITAGE JOURNAL under them.
func _build_plates(column: VBoxContainer) -> void:
	_plates = VBoxContainer.new()
	_plates.name = "Plates"
	_plates.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_plates.alignment = BoxContainer.ALIGNMENT_CENTER
	_plates.add_theme_constant_override("separation", PLATE_GAP)
	column.add_child(_plates)
	var heading := UiTheme.heading("", UiTheme.BUTTON_SIZE + 14, UiTheme.TEXT)
	heading.name = "Heading"
	Tr.bind(heading, "menu.pause.title")
	_plates.add_child(heading)
	var stripe := UiTheme.kerb_stripe()
	stripe.name = "Stripe"
	stripe.custom_minimum_size.x = 220
	stripe.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_plates.add_child(stripe)
	var big := HBoxContainer.new()
	big.name = "BigRow"
	big.add_theme_constant_override("separation", PLATE_GAP)
	_plates.add_child(big)
	_resume = _plate(big, "menu.pause.resume", "Resume", UiIcons.PLAY, true)
	_resume.pressed.connect(func() -> void: resume_requested.emit())
	var map := _plate(big, "menu.pause.city_map", "Map", UiIcons.MAP)
	map.pressed.connect(func() -> void: map_requested.emit())
	var settings := _plate(big, "menu.pause.settings", "Settings", UiIcons.SETTINGS)
	settings.pressed.connect(show_settings)
	var quit := _plate(big, "menu.pause.title_screen", "QuitToTitle", UiIcons.HOME)
	quit.pressed.connect(func() -> void: title_requested.emit())
	# Equal to the pixel: a box shares out the odd pixels, so each plate gets the whole-pixel share.
	big.alignment = BoxContainer.ALIGNMENT_CENTER
	for c: Node in big.get_children():
		(c as Control).size_flags_horizontal = Control.SIZE_FILL
	big.resized.connect(_even_plates.bind(big))
	var small := HBoxContainer.new()
	small.name = "SmallRow"
	small.add_theme_constant_override("separation", PLATE_GAP)
	_plates.add_child(small)
	var phone := _plate(small, "menu.pause.phone", "Phone", UiIcons.PHONE)
	phone.pressed.connect(func() -> void: phone_requested.emit())
	var journal := _plate(small, "menu.pause.journal", "Journal", UiIcons.TALK)
	journal.pressed.connect(func() -> void: journal_requested.emit())
	var character := _plate(small, "menu.pause.character", "Character", UiIcons.RUN)
	character.pressed.connect(func() -> void: character_requested.emit())
	var saves := _plate(small, "saves.title", "Saves", UiIcons.PICK_UP)
	saves.pressed.connect(func() -> void: saves_requested.emit())
	# Four small plates under the four big ones (SAVES joined PHONE, JOURNAL and CHARACTER): they share
	# the row equally, so a long word (HERITAGE JOURNAL, Tamil) has the room.


## Room each side of a pill's word (longer Tamil words keep clear of the rounded ends).
static func _pad_sides(b: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := b.get_theme_stylebox(state) as StyleBoxFlat
		if box != null:
			box.content_margin_left = maxf(box.content_margin_left, 12.0)
			box.content_margin_right = maxf(box.content_margin_right, 12.0)


## The four big plates one width (the row's width less the gaps, in whole pixels).
func _even_plates(big: HBoxContainer) -> void:
	var n := big.get_child_count()
	if n == 0 or big.size.x <= 0.0:
		return
	var w := floorf((big.size.x - float(PLATE_GAP * (n - 1))) / float(n))
	for c: Node in big.get_children():
		var plate := c as Control
		if absf(plate.custom_minimum_size.x - w) >= 1.0:
			plate.custom_minimum_size.x = w


func _plate(row: HBoxContainer, key: String, node_name: String, icon: StringName, primary: bool = false) -> MenuPlate:
	var b := MenuPlate.new()
	b.name = node_name
	Tr.bind(b, key)
	b.dress(icon, primary)
	row.add_child(b)
	return b


## Page two: SETTINGS, the Kerb Stripe settings screen (`SettingsPanel`, G-1202).
func _build_settings_page(column: VBoxContainer) -> void:
	_settings_page = VBoxContainer.new()
	_settings_page.name = "SettingsPage"
	_settings_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_page.add_theme_constant_override("separation", 8)
	_settings_page.visible = false
	column.add_child(_settings_page)
	settings_panel = SettingsPanel.new()
	_settings_page.add_child(settings_panel)
	settings_panel.back_requested.connect(close_settings)
	settings_panel.controller_requested.connect(func() -> void: controller_requested.emit())
	controller_requested.connect(func() -> void: ControllerTuningScreen.open_over(self))  # UI-2's hook (G-1234)
	_scroll = settings_panel.scroll()


func _ready() -> void:
	Tr.bus.changed.connect(_on_language)
	get_viewport().size_changed.connect(_fit)


## A setting: a row labelled `label.call()` (e.g. "Weather: Rain"); pressing it calls `press` and
## relabels. Rows go in their tab (`TAB_OF`, else Game; `tab_id` overrides), in the order added.
func add_setting(id: StringName, label: Callable, press: Callable, tab_id: StringName = &"") -> Button:
	return settings_panel.add_setting(id, label, press, tab_id)


## A setting with named values (chips), `SettingsPanel.add_choice`.
func add_choice(id: StringName, tab_id: StringName, label: Callable, options: Callable, index: Callable, pick: Callable, default_index: int = -1) -> ChoiceRow:
	return settings_panel.add_choice(id, tab_id, label, options, index, pick, default_index)


## A setting with a range (a slider), `SettingsPanel.add_slider`.
func add_slider(id: StringName, tab_id: StringName, label: Callable, from: float, to: float, step_size: float, read: Callable, write: Callable, default_value: float = NAN, presets: Array[float] = []) -> SliderRow:
	return settings_panel.add_slider(id, tab_id, label, from, to, step_size, read, write, default_value, presets)


## The tab a row is in.
func tab_of(id: StringName) -> StringName:
	return settings_panel.tab_of(id)


## The language changed: relabel the settings and fit the panel to the new text.
func _on_language() -> void:
	refresh()
	_fit.call_deferred()


## Relabels every setting from its current value.
func refresh() -> void:
	settings_panel.refresh()


func setting_button(id: StringName) -> Button:
	return settings_panel.setting_button(id)


## PAUSE shows during play only.
func _set_dim(c: Color) -> void:
	(get_node(^"Root/Dim") as ColorRect).color = c


func show_pause_button(on: bool) -> void:
	pause_button.visible = on and not is_open()


## The map credit line the panel carries (the data's attribution).
func set_credit(text: String) -> void:
	if text != "":
		_credit.text = text


func open() -> void:
	refresh()
	_panel.visible = true
	_plates.visible = true
	_settings_page.visible = false
	_set_dim(DIM_PLATES)
	(get_node(^"Root/Dim") as Control).visible = true
	pause_button.visible = false
	_fit.call_deferred()
	_resume.grab_focus()
	if is_inside_tree():
		_panel.modulate.a = 0.0
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	opened.emit()


func close() -> void:
	_panel.visible = false
	(get_node(^"Root/Dim") as Control).visible = false
	closed.emit()


func is_open() -> bool:
	return _panel.visible


## SETTINGS: the settings page on the tab last shown.
func show_settings() -> void:
	refresh()
	_plates.visible = false
	_settings_page.visible = true
	_set_dim(DIM_SETTINGS)
	if not settings_panel.tab_button(tab).visible:
		settings_panel.tab = TAB_GAME
	show_tab(tab)
	_fit.call_deferred()


## Show the device-specific controls guide from pause settings.
func show_guide() -> void:
	if _guide_dialog == null:
		_guide_dialog = AcceptDialog.new()
		_guide_dialog.name = "ControlsGuideDialog"
		_guide_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		_guide_dialog.title = Tr.t("menu.settings.guide")
		add_child(_guide_dialog)
	var lines := PackedStringArray()
	for group: Dictionary in ControlsGuide.groups(DeviceTracker.shared().current):
		lines.append(str(group["title"]))
		for entry: Array in group["rows"]:
			lines.append("  %s — %s" % [str(entry[0]), str(entry[1])])
		lines.append("")
	_guide_dialog.dialog_text = "\n".join(lines)
	_guide_dialog.popup_centered_ratio(0.9)


func settings_open() -> bool:
	return _panel.visible and _settings_page.visible


## BACK on the settings page (and Back/Escape while it is open): to the plates. False when the
## settings page was not open.
func close_settings() -> bool:
	if not settings_open():
		return false
	_settings_page.visible = false
	_plates.visible = true
	_set_dim(DIM_PLATES)
	(_plates.find_child("Settings", true, false) as Control).grab_focus()
	return true


func show_tab(t: StringName) -> void:
	settings_panel.show_tab(t, _settings_page.visible)


## The big plates as tall as the screen allows.
func _fit() -> void:
	if not is_inside_tree():
		return
	var screen := get_viewport().get_visible_rect().size
	var room := screen.y - float(_margin.get_theme_constant("margin_top") + _margin.get_theme_constant("margin_bottom"))
	var plate_h := clampf(room * 0.4, 96.0, 170.0)
	for c: Node in (_plates.get_node(^"BigRow") as Node).get_children():
		(c as Control).custom_minimum_size.y = plate_h
	for c: Node in (_plates.get_node(^"SmallRow") as Node).get_children():
		if c is MenuPlate:
			(c as Control).custom_minimum_size.y = UiTheme.MIN_TARGET + 4.0
