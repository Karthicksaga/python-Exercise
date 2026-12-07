class_name ControllerTuningScreen
extends CanvasLayer
## The Controller screen (decision G-1234; the approved prototype's "Controller" page, reworked on
## the owner's word of 7 Dec 2026: no scrolling anywhere, pages instead). Three pages:
## - BUTTONS: the mode (On foot, Driving, Train cab) and its bindings in two columns, as many rows
##   as fit (at most 6 a column), turned with PREV/NEXT or LB/RB; press a row to rebind (it listens
##   for the next pad button, trigger, stick or key; Start or Esc cancels; a taken input is swapped).
## - STICKS: the live response curve, a stick tester, the curve choice and the six sliders (dead
##   zones, look speeds, trigger threshold, rumble) in two columns.
## - PRESETS: Default, Southpaw, Racer, Precision; the button-hint family; a drawn pad.
## Every change goes into the InputMap at once (`InputRemap.apply`) and is saved. Nothing scrolls
## at 915x412, 1830x824 or 640x320 (tested in English and Tamil); pad and keyboard focus work
## everywhere; B or Esc goes back.
##
## Hook for a menu (one line):  ControllerTuningScreen.open_over(self)   # returns the screen; `closed` fires on Back

signal closed

## Below this width the title gives its room to the page tabs.
const WIDE := 760.0
const CHIP_FONT := 14
const BADGE_H := 26.0
## Rows 8 apart (chennai-game-design §3: 48 dp targets, 8 dp apart), up to 60 tall when there is room.
const ROW_SEP := 8
const ROW_MAX := 60.0
const MAX_ROWS := 6
## Heights the binding grid shares the page with: the header, the mode bar and the status line,
## with the gutters and separations (UI units).
const CHROME := 24.0 + 48.0 + 8.0 + 48.0 + 6.0 + 18.0 + 6.0
const PAGES: Array[StringName] = [&"buttons", &"sticks", &"setup"]
const PAGE_KEYS := {&"buttons": "tune.page.buttons", &"sticks": "tune.page.sticks", &"setup": "tune.page.setup"}
const MODE_KEYS := {&"foot": "tune.mode.foot", &"drive": "tune.mode.drive", &"train": "tune.mode.train"}
const PRESET_KEYS := {&"default": "tune.preset.default", &"southpaw": "tune.preset.southpaw", &"racer": "tune.preset.racer", &"precision": "tune.preset.precision"}
const HINT_KEYS := {&"auto": "tune.hints.auto", &"xbox": "tune.hints.xbox", &"playstation": "tune.hints.playstation", &"keyboard": "tune.hints.keyboard"}
const CURVE_KEYS: Array[String] = ["tune.curve.linear", "tune.curve.dynamic", "tune.curve.precise"]
## Slider id -> [label key, min %, max %]; the first three in the left column.
const SLIDERS := {
	&"left_dead": ["tune.left_dead", 0.0, 40.0],
	&"right_dead": ["tune.right_dead", 0.0, 40.0],
	&"trigger": ["tune.trigger", 5.0, 60.0],
	&"look_h": ["tune.look_h", 25.0, 200.0],
	&"look_v": ["tune.look_v", 25.0, 200.0],
	&"rumble": ["tune.rumble", 0.0, 100.0],
}

var remap: InputRemap = null
var tracker: DeviceTracker = DeviceTracker.shared()
var mode: StringName = InputRemap.FOOT
## The page shown (`PAGES`) and, on BUTTONS, which slice of the mode's rows.
var page: StringName = &"buttons"
var binding_page: int = 0
## The row listening for an input, or &"".
var capturing: StringName = &""
## Frees itself when closed (made by `open_over`).
var free_on_close: bool = false

var root: Control
var title: Label
var back_button: Button
var page_buttons: Dictionary[StringName, Button] = {}
var mode_buttons: Dictionary[StringName, Button] = {}
var preset_buttons: Dictionary[StringName, Button] = {}
var hint_buttons: Dictionary[StringName, Button] = {}
var curve_buttons: Array[Button] = []
## The rows of the binding page shown.
var row_buttons: Dictionary[StringName, Button] = {}
var sliders: Dictionary[StringName, HSlider] = {}
var prev_button: Button
var next_button: Button
var page_label: Label
var status: Label
var capture_bar: PanelContainer
var capture_label: Label
var cancel_button: Button
var curve_view: CurveView
var tester: StickTester
var test_label: Label
var pad_picture: PadPicture
var _pages: Dictionary[StringName, Control] = {}
var _mode_bar: HBoxContainer
var _columns: Array[VBoxContainer] = []
var _lb_badge: GlyphBadge
var _rb_badge: GlyphBadge
var _rows_per_column: int = 4
var _row_height: float = UiTheme.MIN_TARGET
var _dirty: bool = false
var _dirty_frames: int = 0
var _syncing: bool = false
var _rows_shown: String = ""


## Opens the screen over `host` (a menu): added as a child, focused, freed when Back is pressed.
static func open_over(host: Node, profile: InputRemap = null) -> ControllerTuningScreen:
	var s := ControllerTuningScreen.new()
	s.remap = profile
	s.free_on_close = true
	host.add_child(s)
	s.open()
	return s


func _init() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	if remap == null:
		remap = InputRemap.shared()
	_build()
	remap.changed.connect(_sync)
	_sync()


func _exit_tree() -> void:
	if remap != null and remap.changed.is_connected(_sync):
		remap.changed.disconnect(_sync)
	if _dirty and remap != null:
		remap.save()


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	capturing = &""
	_sync()
	if page_buttons.has(page):
		page_buttons[page].grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	_end_capture()
	if _dirty:
		remap.save()
		_dirty = false
	visible = false
	closed.emit()
	if free_on_close:
		queue_free()


## How many binding pages the current mode has at this size.
func binding_pages() -> int:
	var per := _rows_per_column * 2
	return maxi(1, ceili(float(InputRemap.rows_of(mode).size()) / per))


## The rows of the binding page shown.
func page_rows() -> Array[StringName]:
	var all := InputRemap.rows_of(mode)
	var per := _rows_per_column * 2
	var out: Array[StringName] = []
	for i in range(binding_page * per, mini(all.size(), (binding_page + 1) * per)):
		out.append(all[i])
	return out


## Shows page `p` (`PAGES`).
func show_page(p: StringName) -> void:
	if not _pages.has(p):
		return
	_end_capture()
	page = p
	for k: StringName in _pages:
		_pages[k].visible = k == p
	for k: StringName in page_buttons:
		page_buttons[k].set_pressed_no_signal(k == p)


## Turns the binding list by `step` pages (wrapping); the focus follows onto the new page.
func turn(step: int) -> void:
	var had_row := _focused_row() != &""
	_end_capture()
	binding_page = posmod(binding_page + step, binding_pages())
	_rows()
	var ids := page_rows()
	if had_row and not ids.is_empty():
		row_buttons[ids[0]].grab_focus()


## Turns to the binding page that has row `id` (the mode's).
func show_row(id: StringName) -> void:
	var i := InputRemap.rows_of(mode).find(id)
	if i < 0:
		return
	var want := i / (_rows_per_column * 2)
	if want != binding_page:
		binding_page = want
		_rows()


# --- Building ----------------------------------------------------------------------------------

func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = InputGlyphs.ink()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var safe := SafeAreaMargin.new()
	safe.name = "Safe"
	root.add_child(safe)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	safe.add_child(column)
	column.add_child(_header())
	var stack := MarginContainer.new()
	stack.name = "Pages"
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(stack)
	_pages[&"buttons"] = _buttons_page()
	_pages[&"sticks"] = _sticks_page()
	_pages[&"setup"] = _setup_page()
	for p: StringName in PAGES:
		stack.add_child(_pages[p])
	root.resized.connect(_relayout)
	show_page(page)
	_relayout()


func _header() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Header"
	h.add_theme_constant_override("separation", 6)
	title = UiTheme.heading("", UiTheme.TITLE_SIZE - 4)
	title.name = "Title"
	title.clip_text = true
	title.uppercase = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Tr.bind(title, "tune.title")
	h.add_child(title)
	var group := ButtonGroup.new()
	for p: StringName in PAGES:
		var b := _chip(String(PAGE_KEYS[p]), group)
		b.name = "Page_%s" % p
		b.pressed.connect(show_page.bind(p))
		page_buttons[p] = b
		h.add_child(b)
	back_button = _chip("tune.back", null)
	back_button.name = "Back"
	UiTheme.wire_button_sounds(back_button, true)
	back_button.pressed.connect(close)
	h.add_child(back_button)
	return h


func _panel(node_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	var box := StyleBoxFlat.new()
	box.bg_color = Color(InputGlyphs.panel(), 0.96)
	box.set_corner_radius_all(6)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", box)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p


## A chip: a toggle button in `group` (or a plain one), 48 tall, its text an i18n key.
func _chip(key: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(UiTheme.MIN_TARGET, UiTheme.MIN_TARGET)
	UiTheme.style_chip(b)
	b.add_theme_font_size_override("font_size", CHIP_FONT)
	if group != null:
		b.toggle_mode = true
		b.button_group = group
		group.allow_unpress = false
	Tr.bind(b, key)
	return b


func _section(key: String) -> Label:
	var l := UiTheme.label("", 12, InputGlyphs.teal())
	l.add_theme_font_override("font", UiTheme.font(true))
	l.uppercase = true
	Tr.bind(l, key)
	return l


## BUTTONS: the mode bar (or, while a row listens, the capture bar), the two columns, the status.
func _buttons_page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "ButtonsPage"
	v.add_theme_constant_override("separation", 6)
	_mode_bar = HBoxContainer.new()
	_mode_bar.name = "ModeBar"
	_mode_bar.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for m: StringName in InputRemap.MODES:
		var b := _chip(String(MODE_KEYS[m]), group)
		b.name = "Mode_%s" % m
		b.pressed.connect(_set_mode.bind(m))
		mode_buttons[m] = b
		_mode_bar.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_bar.add_child(gap)
	_lb_badge = GlyphBadge.new()
	_lb_badge.name = "LB"
	_lb_badge.badge_height = 22.0
	_lb_badge.ids = ["pad:lb"] as Array[String]
	_mode_bar.add_child(_lb_badge)
	prev_button = _chip("tune.prev", null)
	prev_button.name = "Prev"
	prev_button.pressed.connect(turn.bind(-1))
	_mode_bar.add_child(prev_button)
	page_label = UiTheme.label("", 13, InputGlyphs.sandstone())
	page_label.name = "PageNumber"
	page_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mode_bar.add_child(page_label)
	next_button = _chip("tune.next", null)
	next_button.name = "Next"
	next_button.pressed.connect(turn.bind(1))
	_mode_bar.add_child(next_button)
	_rb_badge = GlyphBadge.new()
	_rb_badge.name = "RB"
	_rb_badge.badge_height = 22.0
	_rb_badge.ids = ["pad:rb"] as Array[String]
	_mode_bar.add_child(_rb_badge)
	v.add_child(_mode_bar)
	capture_bar = PanelContainer.new()
	capture_bar.name = "CaptureBar"
	var cb := StyleBoxFlat.new()
	cb.bg_color = InputGlyphs.amber()
	cb.set_corner_radius_all(6)
	cb.content_margin_left = 8
	cb.content_margin_right = 4
	capture_bar.add_theme_stylebox_override("panel", cb)
	capture_bar.custom_minimum_size.y = UiTheme.MIN_TARGET
	var row := HBoxContainer.new()
	capture_bar.add_child(row)
	capture_label = UiTheme.label("", 13, InputGlyphs.ink())
	capture_label.name = "CaptureLabel"
	capture_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	capture_label.max_lines_visible = 2
	capture_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	capture_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(capture_label)
	cancel_button = _chip("tune.cancel", null)
	cancel_button.name = "Cancel"
	cancel_button.pressed.connect(_end_capture)
	row.add_child(cancel_button)
	capture_bar.visible = false
	v.add_child(capture_bar)
	var grid := HBoxContainer.new()
	grid.name = "BindingGrid"
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 8)
	for i in 2:
		var col := VBoxContainer.new()
		col.name = "Column%d" % i
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", ROW_SEP)
		_columns.append(col)
		grid.add_child(col)
	v.add_child(grid)
	status = UiTheme.label("", 12, InputGlyphs.sandstone())
	status.name = "Status"
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.custom_minimum_size.y = 18
	v.add_child(status)
	return v


## STICKS: the curve, the tester and the curve choice; the six sliders in two columns.
func _sticks_page() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "SticksPage"
	h.add_theme_constant_override("separation", 10)
	var live := _panel("Live")
	live.size_flags_stretch_ratio = 1.15
	h.add_child(live)
	var a := VBoxContainer.new()
	a.add_theme_constant_override("separation", 2)
	live.add_child(a)
	var pair := HBoxContainer.new()
	pair.name = "CurveAndTester"
	pair.add_theme_constant_override("separation", 8)
	curve_view = CurveView.new()
	curve_view.name = "Curve"
	pair.add_child(curve_view)
	tester = StickTester.new()
	tester.name = "Tester"
	tester.tested.connect(_on_tested)
	pair.add_child(tester)
	a.add_child(pair)
	test_label = UiTheme.label("", 12, InputGlyphs.jasmine())
	test_label.name = "TestText"
	test_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	test_label.max_lines_visible = 2
	test_label.custom_minimum_size.x = 60
	a.add_child(test_label)
	a.add_child(_section("tune.curve"))
	var curves := HFlowContainer.new()
	curves.name = "Curves"
	curves.add_theme_constant_override("h_separation", 6)
	curves.add_theme_constant_override("v_separation", 6)
	var group := ButtonGroup.new()
	for i in CURVE_KEYS.size():
		var b := _chip(CURVE_KEYS[i], group)
		b.name = "Curve_%d" % i
		b.pressed.connect(_set_curve.bind(i))
		curve_buttons.append(b)
		curves.add_child(b)
	a.add_child(curves)
	var ids := SLIDERS.keys()
	for c in 2:
		var panel := _panel("Sliders%d" % c)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		panel.add_child(col)
		for i in range(c * 3, c * 3 + 3):
			col.add_child(_slider(ids[i] as StringName))
		h.add_child(panel)
	return h


func _slider(id: StringName) -> VBoxContainer:
	var spec: Array = SLIDERS[id]
	var v := VBoxContainer.new()
	v.name = "Row_%s" % id
	v.add_theme_constant_override("separation", 0)
	var line := HBoxContainer.new()
	var name_label := UiTheme.label("", 12, InputGlyphs.jasmine())
	name_label.add_theme_font_override("font", UiTheme.font(true))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size.x = 40
	Tr.bind(name_label, String(spec[0]))
	line.add_child(name_label)
	var value := UiTheme.label("", 12, InputGlyphs.chilli())
	value.name = "Value"
	value.add_theme_font_override("font", UiTheme.font(true))
	line.add_child(value)
	v.add_child(line)
	var s := HSlider.new()
	s.name = "Slider_%s" % id
	s.min_value = float(spec[1])
	s.max_value = float(spec[2])
	s.step = 1.0
	s.focus_mode = Control.FOCUS_ALL
	s.custom_minimum_size = Vector2(80, UiTheme.MIN_TARGET - 8)
	s.value_changed.connect(_on_slider.bind(id, value))
	sliders[id] = s
	v.add_child(s)
	return v


## PRESETS: the drawn pad with the note, the four presets, the four hint families (each a column,
## so a longer language never wraps a row).
func _setup_page() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "SetupPage"
	h.add_theme_constant_override("separation", 10)
	var pic := _panel("PadPanel")
	pic.size_flags_stretch_ratio = 1.3
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	pic.add_child(pv)
	pad_picture = PadPicture.new()
	pad_picture.name = "PadPicture"
	pad_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(pad_picture)
	var note := UiTheme.label("", 12, InputGlyphs.sandstone())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Tr.bind(note, "tune.hints_note")
	pv.add_child(note)
	h.add_child(pic)
	var presets := _panel("Presets")
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 4)
	presets.add_child(pcol)
	pcol.add_child(_section("tune.presets"))
	for p: StringName in InputRemap.PRESETS:
		var b := _chip(String(PRESET_KEYS[p]), null)
		b.name = "Preset_%s" % p
		b.toggle_mode = true
		b.pressed.connect(_apply_preset.bind(p))
		preset_buttons[p] = b
		pcol.add_child(b)
	h.add_child(presets)
	var hints := _panel("Hints")
	var hcol := VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 4)
	hints.add_child(hcol)
	hcol.add_child(_section("tune.hints"))
	var group := ButtonGroup.new()
	for k: StringName in InputRemap.HINTS:
		var b := _chip(String(HINT_KEYS[k]), group)
		b.name = "Hints_%s" % k
		b.pressed.connect(_set_hints.bind(k))
		hint_buttons[k] = b
		hcol.add_child(b)
	h.add_child(hints)
	return h


## Fits the pages to the screen: the title only when wide, a smaller curve and tester when short,
## as many binding rows a column as the height allows (at most 6).
func _relayout() -> void:
	var sz := root.size
	if sz == Vector2.ZERO:
		return
	var wide := sz.x >= WIDE
	# Narrow: the title keeps no room (the tabs need it), but stays in the tree to keep the tabs right.
	title.modulate.a = 1.0 if wide else 0.0
	_lb_badge.visible = wide
	_rb_badge.visible = wide
	# The curve and the tester take what the page's height leaves (the test line, the curve choice
	# on up to two lines), 56 to 140 units square, two side by side in the left column.
	var body := sz.y - 80.0
	var column_w := (sz.x - 24.0 - 20.0) * 1.15 / 3.15 - 16.0
	var side := clampf(minf(body - 176.0, (column_w - 8.0) * 0.5), 56.0, 140.0)
	curve_view.custom_minimum_size = Vector2(side, side)
	tester.custom_minimum_size = Vector2(side, side)
	var avail := sz.y - CHROME
	var rows := clampi(int((avail + ROW_SEP) / (UiTheme.MIN_TARGET + ROW_SEP)), 1, MAX_ROWS)
	# A few units kept back: the header and the status line round up by a pixel or two.
	_row_height = clampf(floorf((avail - 4.0 - (rows - 1) * ROW_SEP) / rows), UiTheme.MIN_TARGET, ROW_MAX)
	if rows != _rows_per_column or _rows_shown == "":
		_rows_per_column = rows
		binding_page = mini(binding_page, binding_pages() - 1)
	_rows()


# --- State -------------------------------------------------------------------------------------

func _family() -> InputIds.Family:
	# The pad column always shows pad badges: this profile's hint choice, or the pad's own family.
	var device := tracker.current if tracker.current != DeviceTracker.Device.TOUCH else DeviceTracker.Device.PAD
	var joy := Input.get_joy_name(tracker.pad_id) if Input.get_connected_joypads().has(tracker.pad_id) else ""
	var fam := DeviceTracker.family_for(device, remap.hints, joy)
	return InputIds.Family.XBOX if fam == InputIds.Family.KEYBOARD else fam


## Rebuilds the rows of the current mode and sets every chip and slider from the profile.
func _sync() -> void:
	if root == null:
		return
	_syncing = true
	for m: StringName in mode_buttons:
		mode_buttons[m].set_pressed_no_signal(m == mode)
	for p: StringName in preset_buttons:
		preset_buttons[p].set_pressed_no_signal(p == remap.preset)
	for h: StringName in hint_buttons:
		hint_buttons[h].set_pressed_no_signal(h == remap.hints)
	for i in curve_buttons.size():
		curve_buttons[i].set_pressed_no_signal(i == int(remap.stick.curve))
	var st := remap.stick
	var values := {&"left_dead": st.left_dead * 100.0, &"right_dead": st.right_dead * 100.0, &"look_h": st.look_h * 100.0, &"look_v": st.look_v * 100.0, &"trigger": st.trigger_threshold * 100.0, &"rumble": st.rumble * 100.0}
	for id: StringName in sliders:
		sliders[id].set_value_no_signal(roundf(float(values[id])))
		_show_value(id)
	curve_view.stick = st
	tester.stick = st
	curve_view.queue_redraw()
	tester.queue_redraw()
	pad_picture.family = _family()
	# The rows are rebuilt only when what they show changed (not on every slider step).
	var shown := "%s|%s|%s|%s|%s|%s|%d|%d" % [mode, capturing, remap.hints, _family(), remap.pad, remap.keys, binding_page, _rows_per_column]
	if shown != _rows_shown:
		_rows()
	_on_tested(tester.raw, tester.right_stick)
	_syncing = false


func _show_value(id: StringName) -> void:
	var s := sliders[id]
	var value := s.get_parent().get_child(0).get_node("Value") as Label
	value.text = Tr.t("tune.percent", [int(s.value)])


func _focused_row() -> StringName:
	var focused := root.get_viewport().gui_get_focus_owner() if root != null and root.is_inside_tree() else null
	return StringName(focused.get_meta(&"row", &"")) if focused != null and focused.has_meta(&"row") else &""


## Rebuilds the rows of the binding page shown, split over the two columns.
func _rows() -> void:
	_rows_shown = "%s|%s|%s|%s|%s|%s|%d|%d" % [mode, capturing, remap.hints, _family(), remap.pad, remap.keys, binding_page, _rows_per_column]
	var focused_row := _focused_row()
	for id: StringName in row_buttons:
		var old := row_buttons[id]
		old.get_parent().remove_child(old)
		old.queue_free()
	row_buttons.clear()
	var fam := _family()
	var ids := page_rows()
	for i in ids.size():
		var b := _row(ids[i], fam)
		_columns[0 if i < _rows_per_column else 1].add_child(b)
		row_buttons[ids[i]] = b
	var pages := binding_pages()
	page_label.text = Tr.t("tune.page_of", [binding_page + 1, pages])
	prev_button.disabled = pages <= 1
	next_button.disabled = pages <= 1
	_mode_bar.visible = capturing == &""
	capture_bar.visible = capturing != &""
	if focused_row != &"" and row_buttons.has(focused_row):
		row_buttons[focused_row].grab_focus()


func _row(id: StringName, fam: InputIds.Family) -> Button:
	var b := Button.new()
	b.name = "Row_%s" % id
	b.set_meta(&"row", id)
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, _row_height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.wire_button_sounds(b)
	b.pressed.connect(_toggle_capture.bind(id))
	b.focus_entered.connect(func() -> void: pad_picture.lit_id = remap.pad_of(id))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -8
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 6)
	b.add_child(h)
	var label := UiTheme.label(Tr.t(String(InputRemap.row(id)["label"])), 13, InputGlyphs.jasmine())
	label.name = "Name"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = 2
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = 40
	label.add_theme_constant_override("line_spacing", -2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(label)
	if capturing == id:
		var listen := UiTheme.label(Tr.t("tune.listening"), 13, InputGlyphs.amber())
		listen.name = "Listening"
		listen.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(listen)
		return b
	var pad_badge := GlyphBadge.new()
	pad_badge.name = "Pad"
	pad_badge.badge_height = BADGE_H
	pad_badge.family = fam
	var pad_ids: Array[String] = []
	if remap.pad_of(id) != "":
		pad_ids.append(remap.pad_of(id))
	pad_badge.ids = pad_ids
	h.add_child(pad_badge)
	var key_badge := GlyphBadge.new()
	key_badge.name = "Keys"
	key_badge.badge_height = BADGE_H - 2.0
	if InputRemap.FIXED_KEYS.has(id):
		var fixed: Array[String] = []
		for k: Key in InputRemap.FIXED_KEYS[id]:
			fixed.append(InputIds.key_id(k))
		key_badge.ids = fixed
		key_badge.modulate.a = 0.6
	elif id == &"foot_look":
		key_badge.text = Tr.t("guide.mouse_drag")
		key_badge.modulate.a = 0.6
	elif not InputRemap.key_rebindable(id):
		key_badge.modulate.a = 0.6
	else:
		var key_ids: Array[String] = []
		if remap.key_of(id) != "":
			key_ids.append(remap.key_of(id))
		key_badge.ids = key_ids
	h.add_child(key_badge)
	return b


# --- Actions -----------------------------------------------------------------------------------

func _set_mode(m: StringName) -> void:
	_end_capture()
	mode = m
	binding_page = 0
	status.text = ""
	_sync()


func _apply_preset(p: StringName) -> void:
	_end_capture()
	remap.apply_preset(p)
	status.text = Tr.t("tune.preset_set", [Tr.t(String(PRESET_KEYS[p]))])
	_changed()


func _set_hints(h: StringName) -> void:
	remap.set_hints(h)
	_changed()


func _set_curve(i: int) -> void:
	remap.stick.curve = i as StickResponse.CurveKind
	remap.tuned()
	_changed()


func _on_slider(v: float, id: StringName, _value_label: Label) -> void:
	if _syncing:
		return
	var st := remap.stick
	match id:
		&"left_dead":
			st.left_dead = v / 100.0
		&"right_dead":
			st.right_dead = v / 100.0
		&"look_h":
			st.look_h = v / 100.0
		&"look_v":
			st.look_v = v / 100.0
		&"trigger":
			st.trigger_threshold = v / 100.0
		&"rumble":
			st.rumble = v / 100.0
	_show_value(id)
	curve_view.right = id == &"right_dead"
	remap.tuned()
	_changed()


## The profile changed: into the InputMap now, to the save file soon.
func _changed() -> void:
	remap.apply()
	_dirty = true
	_dirty_frames = 0


func _on_tested(raw: Vector2, right_stick: bool) -> void:
	if test_label == null:
		return
	curve_view.right = right_stick
	var m := minf(raw.length(), 1.0)
	curve_view.marker = m if m > 0.0 else -1.0
	curve_view.queue_redraw()
	if m <= 0.0:
		test_label.text = Tr.t("tune.test_idle")
	elif m <= tester.dead():
		test_label.text = Tr.t("tune.test_dead", [roundi(m * 100.0)])
	else:
		test_label.text = Tr.t("tune.test_text", [roundi(m * 100.0), roundi(tester.output().length() * 100.0)])


# --- Capture -----------------------------------------------------------------------------------

func _toggle_capture(id: StringName) -> void:
	if capturing == id:
		_end_capture()
		return
	capturing = id
	status.text = ""
	capture_label.text = Tr.t("tune.capture_stick" if InputRemap.is_stick_row(id) else "tune.capture", [Tr.t(String(InputRemap.row(id)["label"]))])
	show_row(id)
	_rows()
	if row_buttons.has(id):
		row_buttons[id].grab_focus()


func _end_capture() -> void:
	if capturing == &"":
		return
	var id := capturing
	capturing = &""
	_rows()
	if row_buttons.has(id):
		row_buttons[id].grab_focus()


## What one input event does while a row listens: Start or Esc (or Android Back) cancels; a pad
## button, trigger, stick push or key is offered to the row. True when the event was used.
func capture_event(event: InputEvent) -> bool:
	if capturing == &"":
		return false
	var key := event as InputEventKey
	if key != null and key.pressed and (key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE or key.keycode == KEY_BACK):
		_end_capture()
		return true
	var button := event as InputEventJoypadButton
	if button != null and button.pressed and button.button_index == JOY_BUTTON_START:
		_end_capture()
		return true
	var stick_row := InputRemap.is_stick_row(capturing)
	var id := InputIds.from_event(event, 0.6)
	if stick_row and (id == "pad:l3" or id == "pad:r3"):
		id = "pad:ls" if id == "pad:l3" else "pad:rs"
	if id == "":
		# Joypad motion that is no input yet (a stick at rest) must not move the focus.
		return event is InputEventJoypadMotion or event is InputEventJoypadButton or event is InputEventKey
	if not stick_row and InputIds.is_stick(id):
		return true  # a stick nudged while choosing a button: ignored
	offer(capturing, id)
	return true


## Gives `input` to row `id` and says what happened (also the tests' way in).
func offer(id: StringName, input: String) -> Dictionary:
	var result := remap.assign(id, input)
	var fam := _family()
	var shown := InputIds.text(input, fam) if InputIds.is_pad(input) else InputIds.key_name(InputIds.keycode(input))
	match String(result["reason"]):
		"reserved":
			status.text = Tr.t("tune.reserved", [shown])
		"fixed":
			status.text = Tr.t("tune.fixed")
		"kind":
			status.text = Tr.t("tune.kind_stick" if InputRemap.is_stick_row(id) else "tune.kind_button")
		_:
			if StringName(result["cleared"]) != &"":
				status.text = Tr.t("tune.cleared", [shown, Tr.t(String(InputRemap.row(result["cleared"] as StringName)["label"]))])
			elif StringName(result["swapped"]) != &"":
				status.text = Tr.t("tune.swapped", [shown, Tr.t(String(InputRemap.row(result["swapped"] as StringName)["label"]))])
			else:
				status.text = Tr.t("tune.bound", [shown])
	if bool(result["ok"]):
		capturing = &""
		_changed()
		show_row(id)
		_rows()
		if row_buttons.has(id):
			row_buttons[id].grab_focus()
	return result


func _input(event: InputEvent) -> void:
	if not visible:
		return
	tracker.observe(event)
	if capture_event(event):
		root.get_viewport().set_input_as_handled()
		return
	# LB / RB (Page Up / Page Down on keys) turn the binding pages, like the settings panel's pages.
	var pad := event as InputEventJoypadButton
	var key := event as InputEventKey
	var step := 0
	if pad != null and pad.pressed:
		step = -1 if pad.button_index == JOY_BUTTON_LEFT_SHOULDER else (1 if pad.button_index == JOY_BUTTON_RIGHT_SHOULDER else 0)
	elif key != null and key.pressed and not key.echo:
		step = -1 if key.keycode == KEY_PAGEUP else (1 if key.keycode == KEY_PAGEDOWN else 0)
	if step != 0 and page == &"buttons":
		turn(step)
		root.get_viewport().set_input_as_handled()
		return
	# Start would resume the game under the screen (it is a pause-menu child): here it goes back.
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START:
		close()
		root.get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
		root.get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	tester.poll(tracker.pad_id)
	if _dirty:
		_dirty_frames += 1
		if _dirty_frames > 30:
			remap.save()
			_dirty = false
