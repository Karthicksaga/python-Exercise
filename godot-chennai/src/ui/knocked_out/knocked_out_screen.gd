class_name KnockedOutScreen
extends CanvasLayer
## KNOCKED OUT (owner, 6 Dec 2026: "when I die I need some motion like you are died"; the approved
## prototype's screen, G-1170). `RespawnFlow` drives it; it knows nothing about the world.
##
## 1. `fall()`: a chilli vignette closes in while the game runs in slow motion and the title drops in
##    (the English title in the display face, the Tamil word under it: மயக்கம்).
## 2. `fade_out()`: the same ring turns ink-black and closes in 0.6 s (one flat item, no second
##    full-screen layer: the Adreno 613 failed layered fades, chennai-game-design §4).
## 3. `show_panel()`: over the black, where the player wakes up, the hospital bill and what they
##    keep; WAKE UP (focused: A / Enter / tap) and LOAD SAVE (pad X) when a saves screen exists.
##
## Reduced motion: no drop, no pop, the ring does not creep; the fade is plain (Feedback spec).
## Everything animates in real seconds (the slow motion does not slow the screen down).

signal wake_pressed
signal load_pressed

## Seconds: the vignette closes over the slow motion; the title drops in after TITLE_DELAY.
const FALL_TIME := 1.2
const TITLE_DELAY := 0.2
const TITLE_DROP := 0.7
const FADE_TIME := 0.6
const POP_TIME := 0.4
## Base layout at the 915x412 reference size (the prototype's numbers).
const TITLE_PX := 84
const TAMIL_PX := 22
const PANEL_W := 600.0

var reduced_motion: bool = false

var _root: Control
var ring: VignetteRing
var _title_holder: Control
var _title_box: VBoxContainer
var title: Label
var subtitle: Label
var panel: PanelContainer
var _cols: HBoxContainer
var place_label: Label
var bill_label: Label
var keep_label: Label
var _labs: Array[Label] = []
var _buttons: HBoxContainer
var wake_button: Button
var load_button: Button
var _phase: StringName = &""
var _t: float = 0.0
var _fade_t: float = -1.0
var _panel_t: float = -1.0
var _k: float = 1.0
var _open_from: float = 1.0


func _ready() -> void:
	layer = 7  # over the HUD (3) and the touch controls (1), under the pause menu (8)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	ring = VignetteRing.new()
	ring.name = "Vignette"
	ring.lid = 0.62
	_root.add_child(ring)
	var safe := SafeAreaMargin.new()
	safe.name = "Safe"
	safe.gutter = 12
	_root.add_child(safe)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(column)
	_title_holder = Control.new()
	_title_holder.name = "TitleHolder"
	_title_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_title_holder)
	_title_box = VBoxContainer.new()
	_title_box.name = "TitleBox"
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_theme_constant_override("separation", 0)
	_title_holder.add_child(_title_box)
	title = _label("Title", Tr.raw("ko.title", "en"), RespawnPalette.jasmine())
	title.uppercase = true
	subtitle = _label("Subtitle", Tr.raw("ko.title", "ta"), RespawnPalette.jasmine())
	_title_box.add_child(title)
	_title_box.add_child(subtitle)
	column.add_child(_spacer())
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(panel)
	_cols = HBoxContainer.new()
	_cols.name = "Columns"
	panel.add_child(_cols)
	place_label = _column("ko.wake_at", RespawnPalette.jasmine())
	bill_label = _column("ko.bill", RespawnPalette.chilli())
	keep_label = _column("ko.keep", RespawnPalette.jasmine())
	column.add_child(_spacer())
	_buttons = HBoxContainer.new()
	_buttons.name = "Buttons"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_buttons)
	wake_button = _button("WakeUp", "ko.wake_up", true)
	load_button = _button("LoadSave", "ko.load_save", false)
	wake_button.pressed.connect(func() -> void: wake_pressed.emit())
	load_button.pressed.connect(func() -> void: load_pressed.emit())
	get_viewport().size_changed.connect(_fit)
	_fit()
	hide_all()


func _label(node_name: String, text: String, colour: Color) -> Label:
	var l := UiTheme.label(text, UiTheme.BODY_SIZE, colour)
	l.name = node_name
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_shadow_color", RespawnPalette.ink())
	return l


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## One of the panel's three columns: a small upper-case caption (`key`) over the value. Returns the
## value.
func _column(key: String, colour: Color) -> Label:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	_cols.add_child(box)
	var lab := UiTheme.label("", 12, RespawnPalette.dim())
	Tr.bind(lab, key, null, true)
	lab.uppercase = true
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(lab)
	_labs.append(lab)
	var value := UiTheme.label("", 15, colour)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(value)
	return value


func _button(node_name: String, key: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	Tr.bind(b, key, null, true)
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(160, UiTheme.MIN_TARGET)
	UiTheme.style_plate(b, primary)
	_buttons.add_child(b)
	return b


## Sizes follow the screen (the prototype at 915x412), never below the theme's minimums.
func _fit() -> void:
	var view := _root.get_viewport_rect().size
	_k = clampf(minf(view.x / 915.0, view.y / 412.0), 0.62, 3.0)
	var k := _k
	var face := UiTheme.display_font()
	title.add_theme_font_override("font", face)
	# Short screens: the title gives way first (at most 17 % of the height).
	title.add_theme_font_size_override("font_size", roundi(minf(TITLE_PX * k, view.y * 0.17)))
	title.add_theme_constant_override("shadow_offset_x", roundi(4.0 * k))
	title.add_theme_constant_override("shadow_offset_y", roundi(4.0 * k))
	subtitle.add_theme_font_override("font", UiTheme.font(true))
	subtitle.add_theme_font_size_override("font_size", maxi(14, roundi(TAMIL_PX * k)))
	subtitle.add_theme_constant_override("shadow_offset_x", roundi(2.0 * k))
	subtitle.add_theme_constant_override("shadow_offset_y", roundi(2.0 * k))
	for lab in _labs:
		lab.add_theme_font_size_override("font_size", maxi(12, roundi(12.0 * k)))
	for v: Label in [place_label, keep_label]:
		v.add_theme_font_size_override("font_size", maxi(13, roundi(15.0 * k)))
	bill_label.add_theme_font_override("font", face)
	bill_label.add_theme_font_size_override("font_size", maxi(18, roundi(26.0 * k)))
	var box := StyleBoxFlat.new()
	box.bg_color = RespawnPalette.panel()
	box.border_color = Color(RespawnPalette.jasmine(), 0.16)
	box.set_border_width_all(1)
	box.set_corner_radius_all(roundi(10.0 * k))
	box.content_margin_left = 16.0 * k
	box.content_margin_right = 16.0 * k
	box.content_margin_top = 10.0 * k
	box.content_margin_bottom = 10.0 * k
	panel.add_theme_stylebox_override("panel", box)
	# Narrow screens: the panel takes the width (three columns of Tamil wrap less).
	panel.custom_minimum_size.x = minf(maxf(PANEL_W * k, 560.0), view.x - 48.0)
	_cols.add_theme_constant_override("separation", roundi(12.0 * k))
	_buttons.add_theme_constant_override("separation", roundi(12.0 * k))
	for b: Button in [wake_button, load_button]:
		b.add_theme_font_size_override("font_size", maxi(UiTheme.BUTTON_SIZE, roundi(18.0 * k)))
		b.custom_minimum_size = Vector2(maxf(150.0, 170.0 * k), maxf(UiTheme.MIN_TARGET, 54.0 * k))
	var title_h := _title_box.get_combined_minimum_size().y
	_title_holder.custom_minimum_size = Vector2(0.0, title_h + 8.0 * k)
	_title_box.size = Vector2(view.x - 24.0, title_h)
	_title_box.position.x = 0.0
	_place_title()


## Gone: nothing drawn, nothing taking touches.
func hide_all() -> void:
	visible = false
	_phase = &""
	_fade_t = -1.0
	_panel_t = -1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE


## The title for this knock-out: the English words over the Tamil (`ko.title`, or a cause's own,
## `ko.title_drowned`, G-2453).
func set_title(key: String) -> void:
	title.text = Tr.raw(key, "en")
	subtitle.text = Tr.raw(key, "ta")
	_fit()


## The fall: the chilli vignette starts to close and the title drops in.
func fall() -> void:
	visible = true
	_phase = &"fall"
	_t = 0.0
	_fade_t = -1.0
	_panel_t = -1.0
	ring.colour = Color(RespawnPalette.chilli(), 0.8)
	ring.open = 1.0 if not reduced_motion else 0.62
	ring.softness = 0.55
	panel.visible = false
	_buttons.visible = false
	_title_holder.visible = true
	_place_title()


## To black in FADE_TIME (the ring closes and turns ink).
func fade_out() -> void:
	if _fade_t < 0.0:
		_fade_t = 0.0
		_open_from = ring.open
		_phase = &"fade"


func fade_done() -> bool:
	return _fade_t >= FADE_TIME


## The panel over the black: where the player wakes, the bill, what they keep.
func show_panel(place: String, bill: String, keep: String, can_load: bool) -> void:
	visible = true
	_fade_t = FADE_TIME
	_phase = &"panel"
	_panel_t = 0.0
	ring.colour = Color(RespawnPalette.ink(), 1.0)
	ring.open = 0.0
	place_label.text = place
	bill_label.text = bill
	keep_label.text = keep
	panel.visible = true
	_buttons.visible = true
	load_button.visible = can_load
	set_waiting(false)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_fit()
	wake_button.grab_focus()
	_pop(0.0)


## WAKE UP pressed while the hospital's streets are still loading: the button says so and waits.
func set_waiting(on: bool) -> void:
	wake_button.disabled = on
	Tr.bind(wake_button, "ko.waking" if on else "ko.wake_up", null, true)
	load_button.disabled = on


func phase() -> StringName:
	return _phase


func _process(delta: float) -> void:
	if not visible:
		return
	var dt := delta / maxf(Engine.time_scale, 0.01)
	_t += dt
	match _phase:
		&"fall":
			if not reduced_motion:
				var e := clampf(_t / FALL_TIME, 0.0, 1.0)
				ring.open = lerpf(1.0, 0.42, e * e * (3.0 - 2.0 * e))
			_place_title()
		&"fade":
			_fade_t += dt
			var f := clampf(_fade_t / FADE_TIME, 0.0, 1.0)
			ring.colour = Color(RespawnPalette.chilli().lerp(RespawnPalette.ink(), f), lerpf(0.8, 1.0, f))
			ring.open = lerpf(_open_from, 0.0, f * f * (3.0 - 2.0 * f))
			_place_title()
		&"panel":
			_panel_t += dt
			_pop(_panel_t)


## The title's drop (the prototype's `drop`: from 80 above, overshoot 8 below, settle).
func _place_title() -> void:
	if _title_box == null:
		return
	var k := _k
	var t := _t - TITLE_DELAY
	var y := 0.0
	var a := 1.0
	if not reduced_motion and _phase == &"fall":
		var u := clampf(t / TITLE_DROP, 0.0, 1.0)
		if u < 0.6:
			var v := u / 0.6
			y = lerpf(-80.0, 8.0, 1.0 - (1.0 - v) * (1.0 - v)) * k
			a = v
		else:
			y = lerpf(8.0, 0.0, (u - 0.6) / 0.4) * k
		if t < 0.0:
			a = 0.0
	_title_box.position.y = 8.0 * k + y
	_title_box.modulate.a = a


## The buttons pop in (the prototype's `pop`: 0.7 to 1.08 to 1, the second 0.1 s later).
func _pop(t: float) -> void:
	var list: Array[Button] = [wake_button, load_button]
	for i in list.size():
		var b := list[i]
		b.pivot_offset = b.size * 0.5
		if reduced_motion:
			b.scale = Vector2.ONE
			b.modulate.a = 1.0
			continue
		var u := clampf((t - 0.1 * i) / POP_TIME, 0.0, 1.0)
		var s := lerpf(0.7, 1.08, u / 0.6) if u < 0.6 else lerpf(1.08, 1.0, (u - 0.6) / 0.4)
		b.scale = Vector2(s, s)
		b.modulate.a = clampf(u / 0.6, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if _phase != &"panel" or not visible:
		return
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_X and load_button.visible and not load_button.disabled:
		get_viewport().set_input_as_handled()
		load_pressed.emit()
