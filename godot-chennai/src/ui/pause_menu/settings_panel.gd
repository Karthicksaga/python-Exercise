class_name SettingsPanel
extends VBoxContainer
## The SETTINGS screen, one for the pause menu and the title (G-1202; the owner's Kerb Stripe
## prototype, `Play.dc.html`): the heading, "Changes apply instantly", the page arrows, RESET THIS
## TAB and BACK on one line, the kerb stripe, the tabs (Game, Audio, Graphics, Camera, Touch,
## Controller, Access) and the open tab's settings on a night-blue panel, in two columns when each
## column is at least 390 units wide (one below).
##
## Rows: `add_choice` (named values as chips), `add_slider` (a real slider with its number) and
## `add_setting` (a plate that runs an action or steps a value; the old API, still used for
## actions such as the start log). Every row is a `SettingRow`: `text` is the whole line and
## `pressed` steps to the next value. Only real options: a row is added by whoever owns the system
## it changes (AGENTS.md, `ui` gets its data from `app`), and a tab with nothing to show is hidden.
##
## Nothing scrolls (owner, 7 Dec 2026, G-1209): a tab taller than the screen is split into pages
## that each fit, measured from the real row heights at the real size; the arrows, the page dots,
## LB/RB on a gamepad and Page Up/Down change the page (past the last page, the next tab). The rows
## still sit in a `TouchScroll`, which only scrolls if one row alone is taller than the panel (very
## large or long Tamil text): the fallback, never the design. Layout happens on events (a resize,
## a tab, a page, a row shown or hidden), never per frame. Every change applies at once; RESET THIS
## TAB puts the open tab's rows back to their defaults; BACK (and Android Back, through the owner)
## goes up a level.
##
## The tabs are a strip under the heading, not the prototype's left column: seven 48 dp tabs do not
## fit 412 units of height (G-1204).
##
## Controller tab: OPEN CONTROLLER TUNING shows only once someone handles it (`controller_available`
## true); pressing it emits `controller_requested` (the hook for the controller tuning screen).

signal back_requested
signal controller_requested
## A setting changed (the title's chip shows the time and weather).
signal changed

const TAB_GAME := &"game"
const TAB_AUDIO := &"audio"
const TAB_GRAPHICS := &"graphics"
const TAB_CAMERA := &"camera"
const TAB_TOUCH := &"touch"
const TAB_CONTROLLER := &"controller"
const TAB_ACCESS := &"access"
const TABS: Array[StringName] = [&"game", &"audio", &"graphics", &"camera", &"touch", &"controller", &"access"]
const TAB_KEYS := {
	&"game": "menu.settings.tab_game", &"audio": "menu.settings.tab_audio", &"graphics": "menu.settings.tab_graphics",
	&"camera": "menu.settings.tab_camera", &"touch": "menu.settings.tab_touch", &"controller": "menu.settings.tab_controller",
	&"access": "menu.settings.tab_access",
}
## Where the rows added by id without a tab go (any other id is a Game row).
const TAB_OF := {
	&"Sound": &"audio",
	&"Quality": &"graphics", &"PerfOverlay": &"graphics", &"MotionBlur": &"graphics", &"PerfSummary": &"graphics",
	&"Benchmark": &"graphics", &"NightBrightness": &"graphics", &"Renderer": &"graphics", &"BootLog": &"graphics",
	&"LookSpeed": &"camera", &"InvertY": &"camera",
	&"LeftHanded": &"touch", &"ButtonSize": &"touch", &"ButtonOpacity": &"touch", &"Haptics": &"touch",
	&"RunMode": &"touch", &"Steering": &"touch", &"HandbrakeButton": &"touch", &"ReverseMode": &"touch",
	&"SteerSensitivity": &"touch", &"Mirror": &"touch",
	&"ViewGuide": &"controller",
}
const ROW_GAP := 8
const COLUMN_GAP := 16
const CHIP_GAP := 6
## Two columns only when each is at least this wide (a name plate and room for four chips on one
## line); a 915-wide phone gets two, the 640 worst case one.
const TWO_COLUMNS_FROM := 390.0
const NAME_MIN := 130.0
const NAME_MAX := 230.0


## One row: the name plate, then its chips or slider (a plain row alone).
class Cell:
	extends HBoxContainer

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 10)

	func row() -> SettingRow:
		return get_child(0) as SettingRow


## A chevron drawn in the middle of its button (no font has to carry the glyph).
class Chevron:
	extends Control
	var left: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var c := size * 0.5
		var k := 1.0 if left else -1.0
		draw_polyline(PackedVector2Array([c + Vector2(4.0 * k, -10.0), c + Vector2(-5.0 * k, 0.0), c + Vector2(4.0 * k, 10.0)]), UiTheme.JASMINE, 3.0, true)


## The page dots: one per page, the open one amber.
class Dots:
	extends Control
	var count: int = 1
	var at: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(14, UiTheme.MIN_TARGET)

	func set_pages(n: int, i: int) -> void:
		count = n
		at = i
		custom_minimum_size.x = 14.0 * float(maxi(1, n))
		queue_redraw()

	func _draw() -> void:
		for i in count:
			var c := Vector2(7.0 + 14.0 * float(i), size.y * 0.5)
			draw_circle(c, 4.5 if i == at else 3.5, UiTheme.AMBER if i == at else Color(UiTheme.JASMINE, 0.45), true, -1.0, true)


var tab: StringName = TAB_GAME
## The open page of the open tab.
var page: int = 0
## False: no pages, the open tab scrolls in its `TouchScroll` (tests of the scroll itself).
var paged: bool = true:
	set(value):
		paged = value
		_queue_layout()
## Set true by whoever opens the controller tuning screen: OPEN CONTROLLER TUNING then shows.
var controller_available: bool = false:
	set(value):
		controller_available = value
		_update_tabs()
		_queue_layout()

var heading: Label
var back_button: Button
var reset_button: Button
var prev_button: Button
var next_button: Button
var _dots: Dots
var _note: Label
var _tabs_box: HFlowContainer
var _tab_buttons: Dictionary[StringName, Button] = {}
var _grids: Dictionary[StringName, GridContainer] = {}
var _scroll: TouchScroll
var _list: VBoxContainer
var _rows: Dictionary[StringName, SettingRow] = {}
## id -> [label: Callable, press: Callable] for the plain rows.
var _plain: Dictionary[StringName, Array] = {}
var _rich_labels: Dictionary[StringName, Callable] = {}
var _controller_button: Button
## The open tab's pages: each a list of cells.
var _pages: Array[Array] = []
var _layout_queued: bool = false


func _init() -> void:
	name = "SettingsPanel"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_build_head()
	add_child(UiTheme.kerb_stripe())
	_tabs_box = HFlowContainer.new()
	_tabs_box.name = "Tabs"
	_tabs_box.add_theme_constant_override("h_separation", 6)
	_tabs_box.add_theme_constant_override("v_separation", 6)
	add_child(_tabs_box)
	for t: StringName in TABS:
		var b := Button.new()
		b.name = "Tab" + String(t).capitalize()
		Tr.bind(b, str(TAB_KEYS[t]))
		b.toggle_mode = true
		UiTheme.style_chip(b)
		b.add_theme_font_override("font", UiTheme.display_font())
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size.x = 56
		b.pressed.connect(show_tab.bind(t))
		_tabs_box.add_child(b)
		_tab_buttons[t] = b
	var body := PanelContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pad := StyleBoxFlat.new()
	pad.bg_color = UiTheme.PANEL
	pad.border_color = Color(UiTheme.JASMINE, 0.16)
	pad.set_border_width_all(1)
	pad.set_corner_radius_all(8)
	pad.content_margin_left = 12
	pad.content_margin_right = 12
	pad.content_margin_top = 8
	pad.content_margin_bottom = 8
	body.add_theme_stylebox_override("panel", pad)
	add_child(body)
	_scroll = UiTheme.touch_scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", ROW_GAP)
	_scroll.add_child(_list)
	for t: StringName in TABS:
		var g := GridContainer.new()
		g.name = String(t).capitalize() + "Tab"
		g.columns = 2
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", COLUMN_GAP)
		g.add_theme_constant_override("v_separation", ROW_GAP)
		_list.add_child(g)
		_grids[t] = g
	_controller_button = Button.new()
	_controller_button.name = "OpenController"
	Tr.bind(_controller_button, "menu.settings.open_controller")
	_controller_button.custom_minimum_size = Vector2(240, UiTheme.MIN_TARGET)
	_controller_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UiTheme.style_plate(_controller_button)
	_controller_button.add_theme_font_size_override("font_size", 18)
	_controller_button.pressed.connect(func() -> void: controller_requested.emit())
	_controller_button.visible = false
	_list.add_child(_controller_button)
	resized.connect(_queue_layout)
	# The pages are cut to the list's window: lay out again whenever it changes size.
	_scroll.resized.connect(_queue_layout)
	_show_grids()


func _build_head() -> void:
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", 8)
	add_child(head)
	heading = UiTheme.heading("", 30, UiTheme.TEXT)
	heading.name = "Heading"
	Tr.bind(heading, "menu.settings.title")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.clip_text = true
	head.add_child(heading)
	_note = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	_note.name = "Note"
	Tr.bind(_note, "menu.settings.instant")
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_note)
	prev_button = _arrow("PrevPage", "‹", -1)
	head.add_child(prev_button)
	_dots = Dots.new()
	_dots.name = "Dots"
	head.add_child(_dots)
	next_button = _arrow("NextPage", "›", 1)
	head.add_child(next_button)
	reset_button = Button.new()
	reset_button.name = "Reset"
	Tr.bind(reset_button, "menu.settings.reset_tab")
	UiTheme.style_chip(reset_button)
	reset_button.add_theme_font_size_override("font_size", 15)
	reset_button.pressed.connect(reset_tab)
	head.add_child(reset_button)
	back_button = Button.new()
	back_button.name = "Back"
	Tr.bind(back_button, "menu.settings.back")
	UiTheme.style_chip(back_button)
	UiTheme.wire_button_sounds(back_button, true)
	back_button.add_theme_font_size_override("font_size", 15)
	back_button.custom_minimum_size.x = 80
	# BACK is the prototype's switched-on chip: amber, ink letters.
	var p := UiTheme.palette()
	for state: String in ["normal", "hover"]:
		var box := (back_button.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.bg_color = p.amber if state == "normal" else p.amber.lightened(0.1)
		box.border_color = p.amber
		back_button.add_theme_stylebox_override(state, box)
	back_button.add_theme_color_override("font_color", p.ink)
	back_button.add_theme_color_override("font_hover_color", p.ink)
	back_button.add_theme_color_override("font_focus_color", p.ink)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	head.add_child(back_button)


## A page arrow: a 48-unit chip with a drawn chevron, `step` -1 or +1.
func _arrow(node_name: String, _glyph: String, step: int) -> Button:
	var b := Button.new()
	b.name = node_name
	UiTheme.style_chip(b)
	b.custom_minimum_size = Vector2(UiTheme.MIN_TARGET, UiTheme.MIN_TARGET)
	var chevron := Chevron.new()
	chevron.left = step < 0
	b.add_child(chevron)
	b.pressed.connect(turn_page.bind(step))
	b.visible = false
	return b


func _ready() -> void:
	Tr.bus.changed.connect(func() -> void:
		refresh()
		_queue_layout())


## LB/RB on a gamepad, Page Up/Down on keys: the next or previous page (then tab).
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var step := 0
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb := (event as InputEventJoypadButton).button_index
		step = -1 if jb == JOY_BUTTON_LEFT_SHOULDER else (1 if jb == JOY_BUTTON_RIGHT_SHOULDER else 0)
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k := (event as InputEventKey).keycode
		step = -1 if k == KEY_PAGEUP else (1 if k == KEY_PAGEDOWN else 0)
	if step != 0:
		turn_page(step, true)
		get_viewport().set_input_as_handled()


# --- rows ------------------------------------------------------------------------------------

## The tab a row added without one goes in.
static func default_tab(id: StringName) -> StringName:
	return StringName(TAB_OF.get(id, TAB_GAME))


## A plate row: `label.call()` is its line ("Weather: Rain"); pressing it calls `press` and every
## row is relabelled. An id that already has a choice or a slider keeps it: the call returns a
## button that is never shown (the richer row wins, G-1202).
func add_setting(id: StringName, label: Callable, press: Callable, tab_id: StringName = &"") -> Button:
	if _rows.has(id) and not _plain.has(id):
		var spare := Button.new()
		spare.name = String(id)
		spare.text = String(label.call())
		spare.visible = false
		spare.pressed.connect(func() -> void:
			press.call()
			refresh())
		return spare
	var b := SettingRow.new()
	b.id = id
	b.name = String(id)
	b.set_line(String(label.call()))
	_place(b, tab_id)
	_plain[id] = [label, press]
	b.pressed.connect(func() -> void:
		press.call()
		_after_change())
	return b


## Named values as chips. `label` gives the whole line ("Weather: Rain"), `options` the values'
## names, `index` the chosen one, `pick` chooses one; `default_index` is what RESET THIS TAB picks
## (-1: none). A plate row of the same id is replaced.
func add_choice(id: StringName, tab_id: StringName, label: Callable, options: Callable, index: Callable, pick: Callable, default_index: int = -1) -> ChoiceRow:
	var b := ChoiceRow.new()
	b.id = id
	b.name = String(id)
	b.options = options
	b.index = index
	b.pick = pick
	if default_index >= 0:
		b.reset = func() -> void: pick.call(default_index)
	b.set_line(String(label.call()))
	_place(b, tab_id)
	_plain.erase(id)
	_rich_labels[id] = label
	b.picked.connect(_after_change)
	b.pressed.connect(func() -> void:
		b.step()
		_after_change())
	return b


## A slider from `from` to `to` in `step_size` steps. `label` gives the whole line ("Music: 60%"),
## `read` the value, `write` sets it; `default_value` is what RESET THIS TAB sets (NAN: none);
## `presets` are what a press of the row steps through.
func add_slider(id: StringName, tab_id: StringName, label: Callable, from: float, to: float, step_size: float, read: Callable, write: Callable, default_value: float = NAN, presets: Array[float] = []) -> SliderRow:
	var b := SliderRow.new()
	b.id = id
	b.name = String(id)
	b.set_range(from, to, step_size)
	b.read = read
	b.write = write
	b.presets = presets
	if not is_nan(default_value):
		b.reset = func() -> void: write.call(default_value)
	b.set_line(String(label.call()))
	_place(b, tab_id)
	_plain.erase(id)
	_rich_labels[id] = label
	b.picked.connect(_after_change)
	b.pressed.connect(func() -> void:
		b.step()
		_after_change())
	return b


## Puts `b` in its tab inside a `Cell` (with its chips or slider), in place of an older row of the
## same id.
func _place(b: SettingRow, tab_id: StringName) -> void:
	var t: StringName = tab_id if TABS.has(tab_id) else default_tab(b.id)
	var g := _grids[t]
	var cell := Cell.new()
	cell.name = String(b.id) + "Cell"
	cell.add_child(b)
	var control: Control = null
	if b is ChoiceRow:
		control = (b as ChoiceRow).control
	elif b is SliderRow:
		control = (b as SliderRow).control
	if control != null:
		b.size_flags_horizontal = Control.SIZE_FILL
		b.custom_minimum_size.x = NAME_MIN
		cell.add_child(control)
	else:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var at := -1
	if _rows.has(b.id):
		var old: Control = _rows[b.id].get_parent() as Control
		at = old.get_index() if old.get_parent() == g else -1
		old.get_parent().remove_child(old)
		old.queue_free()
	g.add_child(cell)
	if at >= 0:
		g.move_child(cell, at)
	_rows[b.id] = b
	b.visibility_changed.connect(_on_row_shown.bind(b))
	b.focus_entered.connect(_reveal.bind(b))
	_update_tabs()
	_queue_layout()


## A wiring showed or hid a row (motion blur only where the level draws it): lay out again.
func _on_row_shown(b: SettingRow) -> void:
	# `visibility_changed` also fires when the cell or the tab hides; only the row's own flag counts.
	if b.has_meta(&"shown") and bool(b.get_meta(&"shown")) == b.visible:
		return
	b.set_meta(&"shown", b.visible)
	_update_tabs()
	_queue_layout()


## Every row relabelled from its value now.
func refresh() -> void:
	for id: StringName in _rows:
		var row := _rows[id]
		var label := Callable()
		if _plain.has(id):
			label = _plain[id][0] as Callable
		elif _rich_labels.has(id):
			label = _rich_labels[id]
		if label.is_valid():
			row.set_line(String(label.call()))
	_update_tabs()


func _after_change() -> void:
	refresh()
	changed.emit()


func setting_button(id: StringName) -> Button:
	return _rows.get(id, null) as Button


func tab_of(id: StringName) -> StringName:
	var b := _rows.get(id, null) as SettingRow
	if b == null or b.get_parent() == null:
		return &""
	var holder := b.get_parent().get_parent()
	for t: StringName in TABS:
		if holder == _grids[t]:
			return t
	return &""


## The rows of tab `t`, in order (shown or not).
func rows_of(t: StringName) -> Array[SettingRow]:
	var out: Array[SettingRow] = []
	for c: Node in _grids[t].get_children():
		if c is Cell:
			out.append((c as Cell).row())
	return out


## The rows of the open page.
func rows_on_page() -> Array[SettingRow]:
	var out: Array[SettingRow] = []
	if page < _pages.size():
		for c: Variant in _pages[page]:
			out.append((c as Cell).row())
	return out


## RESET THIS TAB: every row of the open tab that has a default goes back to it.
func reset_tab() -> void:
	for row in rows_of(tab):
		if row.reset.is_valid():
			row.reset.call()
	_after_change()


# --- tabs, pages, focus ----------------------------------------------------------------------

func show_tab(t: StringName, focus_row: bool = true) -> void:
	tab = t if TABS.has(t) else TAB_GAME
	page = 0
	_show_grids()
	_layout()
	if focus_row and is_visible_in_tree():
		var first := first_focus()
		if first != null:
			first.grab_focus()
	_scroll.scroll_vertical = 0


## The number of pages of the open tab.
func page_count() -> int:
	return maxi(1, _pages.size())


## Shows page `i` of the open tab.
func show_page(i: int, focus_row: bool = false) -> void:
	page = clampi(i, 0, page_count() - 1)
	_apply_page()
	if focus_row and is_visible_in_tree():
		var first := first_focus()
		if first != null:
			first.grab_focus()


## The next (+1) or previous (-1) page; past either end, the next or previous tab that shows.
func turn_page(step: int, focus_row: bool = false) -> void:
	var to := page + step
	if to >= 0 and to < page_count():
		show_page(to, focus_row or not _arrow_has_focus())
		return
	var shown: Array[StringName] = []
	for t: StringName in TABS:
		if _tab_buttons[t].visible:
			shown.append(t)
	if shown.size() <= 1:
		return
	var i := (shown.find(tab) + (1 if step > 0 else -1) + shown.size()) % shown.size()
	show_tab(shown[i], true)
	if step < 0:
		show_page(page_count() - 1, true)


func _arrow_has_focus() -> bool:
	return prev_button.has_focus() or next_button.has_focus()


## Opens the tab and the page `row` is on (for a search, a test, a deep link).
func show_row(row: SettingRow) -> void:
	var t := tab_of(row.id)
	if t == &"":
		return
	if t != tab:
		show_tab(t, false)
	for i in _pages.size():
		if _pages[i].has(row.get_parent()):
			show_page(i)
			return


func _show_grids() -> void:
	for k: StringName in TABS:
		_grids[k].visible = k == tab
		_tab_buttons[k].set_pressed_no_signal(k == tab)


## The control the focus starts on in the open page: its first row.
func first_focus() -> Control:
	var rows := rows_on_page()
	if not rows.is_empty():
		return rows[0].focus_target()
	if tab == TAB_CONTROLLER and _controller_button.visible:
		return _controller_button
	return back_button


func first_row(t: StringName) -> SettingRow:
	for row in rows_of(t):
		if row.visible:
			return row
	return null


## A tab shows when it has something to show.
func _update_tabs() -> void:
	for t: StringName in TABS:
		var any := first_row(t) != null or (t == TAB_CONTROLLER and controller_available)
		_tab_buttons[t].visible = any


## A row that took the focus is in view (only the fallback scroll ever needs this).
func _reveal(row: Control) -> void:
	if is_inside_tree() and row.is_visible_in_tree():
		_scroll.ensure_control_visible.call_deferred(row)


func scroll() -> TouchScroll:
	return _scroll


## OPEN CONTROLLER TUNING (shown on the Controller tab once `controller_available`).
func controller_button() -> Button:
	return _controller_button


func tab_button(t: StringName) -> Button:
	return _tab_buttons.get(t, null) as Button


# --- layout ----------------------------------------------------------------------------------

func _queue_layout() -> void:
	if _layout_queued or not is_inside_tree():
		return
	_layout_queued = true
	_deferred_layout.call_deferred()


func _deferred_layout() -> void:
	_layout_queued = false
	_layout()


## Columns, name widths and the pages of the open tab, from the panel's real size. Measured, not
## guessed: a choice's chips wrap at the width its column leaves them.
func _layout() -> void:
	if not is_inside_tree():
		return
	var w := size.x
	_fit_head(w)
	var list_w := maxf(1.0, _scroll.size.x)
	# Two columns where they are wide enough and cut the tab into fewer pages (the sliders of Audio
	# all on one page); one column where it is as good (no chips wrapping, no names cut short).
	var cols := 1
	_paginate(1, list_w, clampf(list_w * 0.3, NAME_MIN, NAME_MAX))
	var one_page_count := _pages.size()
	if (list_w - float(COLUMN_GAP)) * 0.5 >= TWO_COLUMNS_FROM:
		var w2 := (list_w - float(COLUMN_GAP)) * 0.5
		_paginate(2, w2, clampf(w2 * 0.36, NAME_MIN, NAME_MAX))
		if _pages.size() < one_page_count:
			cols = 2
	var col_w := (list_w - float(COLUMN_GAP * (cols - 1))) / float(cols)
	var name_w := clampf(col_w * (0.36 if cols == 2 else 0.3), NAME_MIN, NAME_MAX)
	for t: StringName in TABS:
		_grids[t].columns = cols
		for row in rows_of(t):
			if row.get_parent().get_child_count() > 1:
				row.custom_minimum_size.x = name_w
	_paginate(cols, col_w, name_w)
	_apply_page()


## The heading always shows whole: "Changes apply instantly" only where the line has room for it
## too (a Tamil heading, the page arrows and RESET are long), and a smaller heading if even that is
## not enough.
func _fit_head(w: float) -> void:
	var font := heading.get_theme_font("font")
	var others := 0.0
	for c: Control in [prev_button, _dots, next_button, reset_button, back_button]:
		if c.visible or c == prev_button or c == next_button or c == _dots:
			others += c.get_combined_minimum_size().x + 8.0
	var px := 30
	var text_w := font.get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	while px > 20 and text_w + others > w:
		px -= 2
		text_w = font.get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	heading.add_theme_font_size_override("font_size", px)
	heading.custom_minimum_size.x = ceilf(text_w) + 2.0
	var note_w := _note.get_theme_font("font").get_string_size(_note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _note.get_theme_font_size("font_size")).x
	_note.visible = text_w + note_w + 8.0 + others <= w


func _paginate(cols: int, col_w: float, name_w: float) -> void:
	var cells: Array[Cell] = []
	for row in rows_of(tab):
		if row.visible:
			cells.append(row.get_parent() as Cell)
	_pages = []
	var room := _scroll.size.y
	if not paged or room <= 1.0:
		_pages.append(cells)
		return
	if tab == TAB_CONTROLLER and controller_available:
		room -= UiTheme.MIN_TARGET + ROW_GAP
	var current: Array = []
	var used := 0.0
	var i := 0
	while i < cells.size():
		var line_h := 0.0
		for j in range(i, mini(i + cols, cells.size())):
			line_h = maxf(line_h, _cell_height(cells[j], col_w, name_w))
		var need := line_h + (float(ROW_GAP) if not current.is_empty() else 0.0)
		if not current.is_empty() and used + need > room + 0.5:
			_pages.append(current)
			current = []
			used = 0.0
			need = line_h
		for j in range(i, mini(i + cols, cells.size())):
			current.append(cells[j])
		used += need
		i += cols
	_pages.append(current)


## How tall a cell will be at a column `col_w` wide: its name plate, or its chips wrapped into the
## width beside the plate (48 per line), or its slider.
func _cell_height(cell: Cell, col_w: float, name_w: float) -> float:
	var row := cell.row()
	var h := maxf(UiTheme.MIN_TARGET, row.get_combined_minimum_size().y)
	if row is ChoiceRow:
		var room := col_w - name_w - float(cell.get_theme_constant("separation"))
		var lines := 1
		var x := 0.0
		for chip in (row as ChoiceRow).chips:
			var cw := chip.get_combined_minimum_size().x
			if x > 0.0 and x + CHIP_GAP + cw > room:
				lines += 1
				x = cw
			else:
				x += (CHIP_GAP if x > 0.0 else 0.0) + cw
		h = maxf(h, float(lines) * UiTheme.MIN_TARGET + float((lines - 1) * CHIP_GAP))
	return h


func _apply_page() -> void:
	page = clampi(page, 0, maxi(0, _pages.size() - 1))
	var on: Array = _pages[page] if page < _pages.size() else []
	for row in rows_of(tab):
		var cell := row.get_parent() as Control
		cell.visible = row.visible and on.has(cell)
	var last := page >= page_count() - 1
	_controller_button.visible = controller_available and tab == TAB_CONTROLLER and last
	var many := page_count() > 1
	prev_button.visible = many
	next_button.visible = many
	_dots.visible = many
	_dots.set_pages(page_count(), page)
	prev_button.disabled = false
	next_button.disabled = false
	_scroll.scroll_vertical = 0
