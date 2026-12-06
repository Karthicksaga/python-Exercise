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
## them. SETTINGS opens a page with three tabs, Game, Graphics and Controls (`TAB_OF` sorts the
## rows by id); every row is the same plate with its value as an amber chip (`SettingRow`). The
## rows of a tab are laid out in as many columns (2 or 3) as keep them on screen, so nothing
## scrolls at 915x412; the rows still sit in a `TouchScroll`, which only scrolls when text or
## button size makes a tab taller than the screen. It runs while the tree is paused (process
## mode ALWAYS). Keyboard and D-pad focus work; Back closes the settings page first, then the
## menu goes up a level through the composition root (`go_back`).

signal resume_requested
signal title_requested
signal pause_requested
signal map_requested
signal journal_requested
## G-596: the phone (messages, missions, checklist).
signal phone_requested
## G-1083: CHARACTER, who the player is.
signal character_requested
## The menu opened or closed (the map credit on the HUD steps aside while it is open, G-455).
signal opened
signal closed

## The PAUSE button (G-290): a round glass icon, 40 to the eye, a 48 hit area.
const PAUSE_VISUAL := 40.0
const PAUSE_SIZE := Vector2(48, 48)
## Right of the PAUSE button: the driving GET OUT and the gap beside it.
const PAUSE_RIGHT := ControlsLayout.EXIT_SIZE.x + 8.0
const GUTTER := 16

## The settings tabs and which rows go in each (by the id given to `add_setting`; any other id is
## a Game row).
const TAB_GAME := &"game"
const TAB_GRAPHICS := &"graphics"
const TAB_CONTROLS := &"controls"
const TABS: Array[StringName] = [&"game", &"graphics", &"controls"]
const TAB_KEYS := {&"game": "menu.settings.tab_game", &"graphics": "menu.settings.tab_graphics", &"controls": "menu.settings.tab_controls"}
const TAB_OF := {
	&"Quality": &"graphics", &"PerfOverlay": &"graphics", &"MotionBlur": &"graphics",
	&"PerfSummary": &"graphics", &"Benchmark": &"graphics", &"NightBrightness": &"graphics",
	&"LeftHanded": &"controls", &"LookSpeed": &"controls", &"InvertY": &"controls",
	&"ButtonSize": &"controls", &"ButtonOpacity": &"controls", &"Haptics": &"controls",
	&"RunMode": &"controls", &"Steering": &"controls", &"HandbrakeButton": &"controls",
	&"ReverseMode": &"controls", &"SteerSensitivity": &"controls",
}
const ROW_GAP := 8
const PLATE_GAP := 12

var pause_button: Button
var _panel: Control
var _scroll: TouchScroll
var _list: VBoxContainer
var _resume: Button
## The plates page and the settings page (one shows at a time).
var _plates: VBoxContainer
var _settings_page: VBoxContainer
var _guide_dialog: AcceptDialog
var _tab_buttons: Dictionary[StringName, Button] = {}
var _tab_grids: Dictionary[StringName, GridContainer] = {}
var tab: StringName = TAB_GAME
var _settings: Dictionary[StringName, Array] = {}  # id → [button, label: Callable, press: Callable]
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
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.offset_left = -PAUSE_RIGHT - PAUSE_SIZE.x
	pause_button.offset_right = -PAUSE_RIGHT
	pause_button.offset_bottom = PAUSE_SIZE.y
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
	var heading := UiTheme.label("", UiTheme.BUTTON_SIZE + 10, UiTheme.AMBER)
	heading.name = "Heading"
	Tr.bind(heading, "menu.pause.title")
	_plates.add_child(heading)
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
	# Three plates under four (G-1083: CHARACTER joined PHONE and JOURNAL): each as wide as one big
	# plate plus a third of a gap, from the left.
	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = 1.0
	small.add_child(spacer)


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


## Page two: SETTINGS, the three tabs and BACK on one line, then the active tab's rows.
func _build_settings_page(column: VBoxContainer) -> void:
	_settings_page = VBoxContainer.new()
	_settings_page.name = "SettingsPage"
	_settings_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_page.add_theme_constant_override("separation", 8)
	_settings_page.visible = false
	column.add_child(_settings_page)
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", 8)
	_settings_page.add_child(head)
	var heading := UiTheme.label("", UiTheme.BUTTON_SIZE + 10, UiTheme.AMBER)
	heading.name = "Heading"
	Tr.bind(heading, "menu.settings.title")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	for t: StringName in TABS:
		var b := UiTheme.button("")
		b.name = "Tab" + String(t).capitalize()
		Tr.bind(b, str(TAB_KEYS[t]))
		b.custom_minimum_size = Vector2(96, UiTheme.MIN_TARGET)
		b.toggle_mode = true
		UiTheme.style_glass(b, false, 0.0, 22)
		_pad_sides(b)
		b.pressed.connect(show_tab.bind(t))
		head.add_child(b)
		_tab_buttons[t] = b
	var back := UiTheme.button("")
	back.name = "Back"
	Tr.bind(back, "menu.settings.back")
	back.custom_minimum_size = Vector2(88, UiTheme.MIN_TARGET)
	UiTheme.wire_button_sounds(back, true)
	UiTheme.style_glass(back, true, 0.0, 22)
	_pad_sides(back)
	back.pressed.connect(close_settings)
	head.add_child(back)
	_scroll = UiTheme.touch_scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_page.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	for t: StringName in TABS:
		var g := GridContainer.new()
		g.name = String(t).capitalize() + "Tab"
		g.columns = 2
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", ROW_GAP + 4)
		g.add_theme_constant_override("v_separation", ROW_GAP)
		_list.add_child(g)
		_tab_grids[t] = g
	show_tab(TAB_GAME)


func _ready() -> void:
	Tr.bus.changed.connect(_on_language)
	get_viewport().size_changed.connect(_fit)
	_scroll.resized.connect(_fit)


## A setting: a row labelled `label.call()` (e.g. "Weather: Rain"); pressing it calls `press` and
## relabels. Rows go in their tab (`TAB_OF`, else Game; `tab_id` overrides), in the order added.
func add_setting(id: StringName, label: Callable, press: Callable, tab_id: StringName = &"") -> Button:
	var b := SettingRow.new()
	b.name = String(id)
	b.set_line(String(label.call()))
	var t: StringName = tab_id if TABS.has(tab_id) else StringName(TAB_OF.get(id, TAB_GAME))
	_tab_grids[t].add_child(b)
	_settings[id] = [b, label, press]
	b.pressed.connect(func() -> void:
		press.call()
		refresh())
	_fit.call_deferred()
	return b


## The tab a row is in.
func tab_of(id: StringName) -> StringName:
	var b := setting_button(id)
	for t: StringName in TABS:
		if b != null and b.get_parent() == _tab_grids[t]:
			return t
	return &""


## The language changed: relabel the settings and fit the panel to the new text.
func _on_language() -> void:
	refresh()
	_fit.call_deferred()


## Relabels every setting from its current value.
func refresh() -> void:
	for id: StringName in _settings:
		var entry: Array = _settings[id]
		(entry[0] as SettingRow).set_line(String((entry[1] as Callable).call()))


func setting_button(id: StringName) -> Button:
	return _settings[id][0] if _settings.has(id) else null


## PAUSE shows during play only.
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
	(_plates.find_child("Settings", true, false) as Control).grab_focus()
	return true


func show_tab(t: StringName) -> void:
	tab = t if TABS.has(t) else TAB_GAME
	for k: StringName in TABS:
		_tab_grids[k].visible = k == tab
		_tab_buttons[k].set_pressed_no_signal(k == tab)
	var first := _first_row(tab)
	if first != null and _settings_page.visible:
		first.grab_focus()
	_fit.call_deferred()
	_scroll.scroll_vertical = 0
	_to_top_after_layout()


## A tab opens at its top: following the focus while the grid is still being laid out (columns
## change in `_fit`) scrolled a long tab down a row.
func _to_top_after_layout() -> void:
	if not is_inside_tree():
		return
	var shown := tab
	var tree := get_tree()
	if tree == null:
		return
	for i in 2:
		await tree.process_frame
		if not is_inside_tree():
			return
	if tab == shown and _settings_page.visible:
		_scroll.scroll_vertical = 0


func _first_row(t: StringName) -> Control:
	for c: Node in _tab_grids[t].get_children():
		if (c as Control).visible:
			return c as Control
	return null


## Rows of the open tab in as many columns (2 or 3) as keep them on screen; the big plates as tall
## as the screen allows.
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
	var height := _scroll.size.y
	if height <= 0.0:
		return
	for t: StringName in TABS:
		var g := _tab_grids[t]
		var shown := 0
		var row_h := SettingRow.HEIGHT
		for c: Node in g.get_children():
			if (c as Control).visible:
				shown += 1
				row_h = maxf(row_h, (c as Control).get_combined_minimum_size().y)
		var rows_fit := maxi(1, int((height + ROW_GAP) / (row_h + ROW_GAP)))
		g.columns = clampi(ceili(float(shown) / float(rows_fit)), 2, 3)
