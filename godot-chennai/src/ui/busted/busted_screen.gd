class_name BustedScreen
extends CanvasLayer
## BUSTED (owner, 6 Dec 2026: "if I am arrested I start from the police station"; the approved
## prototype's screen, G-1170). `RespawnFlow` shows it over the frozen frame (the game is paused).
##
## A white flash of 150 ms that settles into the dark backdrop (one full-screen rect: the flash IS
## the backdrop, so there is never a second full-screen layer on a weak GPU), the police light bar
## flashing red and blue along the top, BUSTED slamming in (300 ms), then the panel: the wanted
## stars, the fine, the weapons taken, where the player is let go, and WALK OUT (focused).
##
## Reduced motion: no flash, the bars stay lit, the title just appears (Feedback spec). Real seconds.

signal walk_pressed

const FLASH_TIME := 0.15
const SLAM_DELAY := 0.1
const SLAM_TIME := 0.35
## The light bar: segments, and how often a segment changes (the prototype's 0.5 s pulse).
const BAR_SEGMENTS := 6
const BAR_STEP := 0.25
const POP_TIME := 0.4
const BACKDROP_ALPHA := 0.72
const TITLE_PX := 96
const TAMIL_PX := 22
const PANEL_W := 600.0

var reduced_motion: bool = false

var _root: Control
var backdrop: ColorRect
var _bars: HBoxContainer
var bar_segments: Array[ColorRect] = []
var _title_holder: Control
var _title_box: VBoxContainer
var title: Label
var subtitle: Label
var panel: PanelContainer
var _cols: HBoxContainer
var stars_label: Label
var fine_label: Label
var weapons_label: Label
var _labs: Array[Label] = []
var release_label: Label
var _buttons: HBoxContainer
var walk_button: Button
var _t: float = 0.0
var _k: float = 1.0
var _fine_is_amount: bool = true


func _ready() -> void:
	layer = 7  # over the HUD and the touch controls, under the pause menu (8)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)
	_bars = HBoxContainer.new()
	_bars.name = "LightBar"
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.add_theme_constant_override("separation", 0)
	_bars.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_root.add_child(_bars)
	for i in BAR_SEGMENTS:
		var seg := ColorRect.new()
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.color = RespawnPalette.siren_red() if i % 2 == 0 else RespawnPalette.siren_blue()
		_bars.add_child(seg)
		bar_segments.append(seg)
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
	title = _label("Title", Tr.raw("busted.title", "en"), RespawnPalette.jasmine())
	title.uppercase = true
	title.add_theme_color_override("font_shadow_color", RespawnPalette.siren_blue())
	subtitle = _label("Subtitle", Tr.raw("busted.title", "ta"), RespawnPalette.jasmine())
	subtitle.add_theme_color_override("font_shadow_color", RespawnPalette.ink())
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
	stars_label = _column("busted.wanted", RespawnPalette.chilli())
	fine_label = _column("busted.fine", RespawnPalette.chilli())
	weapons_label = _column("busted.weapons", RespawnPalette.jasmine())
	release_label = _label("Released", "", RespawnPalette.jasmine())
	release_label.add_theme_color_override("font_shadow_color", RespawnPalette.ink())
	release_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(release_label)
	column.add_child(_spacer())
	_buttons = HBoxContainer.new()
	_buttons.name = "Buttons"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_buttons)
	walk_button = Button.new()
	walk_button.name = "WalkOut"
	Tr.bind(walk_button, "busted.walk_out", null, true)
	walk_button.focus_mode = Control.FOCUS_ALL
	UiTheme.style_plate(walk_button, true)
	_buttons.add_child(walk_button)
	walk_button.pressed.connect(func() -> void: walk_pressed.emit())
	get_viewport().size_changed.connect(_fit)
	_fit()
	hide_all()


func _label(node_name: String, text: String, colour: Color) -> Label:
	var l := UiTheme.label(text, UiTheme.BODY_SIZE, colour)
	l.name = node_name
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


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
	stars_label.add_theme_font_size_override("font_size", maxi(16, roundi(20.0 * k)))
	weapons_label.add_theme_font_size_override("font_size", maxi(13, roundi(15.0 * k)))
	if _fine_is_amount:
		fine_label.add_theme_font_override("font", face)
		fine_label.add_theme_font_size_override("font_size", maxi(18, roundi(26.0 * k)))
	else:
		fine_label.add_theme_font_override("font", UiTheme.font(true))
		fine_label.add_theme_font_size_override("font_size", maxi(13, roundi(15.0 * k)))
	release_label.add_theme_font_size_override("font_size", maxi(13, roundi(15.0 * k)))
	release_label.add_theme_constant_override("shadow_offset_y", 1)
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
	walk_button.add_theme_font_size_override("font_size", maxi(UiTheme.BUTTON_SIZE, roundi(18.0 * k)))
	walk_button.custom_minimum_size = Vector2(maxf(160.0, 190.0 * k), maxf(UiTheme.MIN_TARGET, 54.0 * k))
	_bars.custom_minimum_size.y = maxf(6.0, 12.0 * k)
	_bars.size = Vector2(view.x, _bars.custom_minimum_size.y)
	var title_h := _title_box.get_combined_minimum_size().y
	_title_holder.custom_minimum_size = Vector2(0.0, title_h + 14.0 * k)
	_title_box.size = Vector2(view.x - 24.0, title_h)
	_draw_time()


func hide_all() -> void:
	visible = false


## The arrest: `stars` (1-5), `fine` already formatted ("₹500" or "No money for the fine"),
## `place` where the player is let go ("Anna Nagar police station").
func show_busted(stars: int, fine: String, place: String) -> void:
	visible = true
	_t = 0.0
	stars_label.text = "★".repeat(clampi(stars, 1, 5))
	fine_label.text = fine
	# An amount in the display face; "No money for the fine" as body text (it wrapped in the big face).
	_fine_is_amount = fine.begins_with("₹")
	Tr.bind(weapons_label, "busted.taken", null, true)
	Tr.bind(release_label, "busted.released", [place], true)
	_fit()
	walk_button.grab_focus()
	_draw_time()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta / maxf(Engine.time_scale, 0.01)
	_draw_time()


func _draw_time() -> void:
	if backdrop == null:
		return
	var k := _k
	var dark := Color(RespawnPalette.ink(), BACKDROP_ALPHA)
	if reduced_motion:
		backdrop.color = dark
	else:
		var f := clampf(_t / FLASH_TIME, 0.0, 1.0)
		backdrop.color = Color(RespawnPalette.flash(), 0.95).lerp(dark, f)
	# The light bar: red segments on one beat, blue on the other; lit solid with reduced motion.
	var beat := int(floorf(_t / BAR_STEP)) % 2
	for i in bar_segments.size():
		var lit := reduced_motion or (i % 2) == beat
		bar_segments[i].modulate.a = 1.0 if lit else 0.35
	# BUSTED slams in: from 3x to 0.92x to 1 (the prototype's `slam`).
	var s := 1.0
	var a := 1.0
	if not reduced_motion:
		var u := clampf((_t - SLAM_DELAY) / SLAM_TIME, 0.0, 1.0)
		s = lerpf(3.0, 0.92, u / 0.55) if u < 0.55 else lerpf(0.92, 1.0, (u - 0.55) / 0.45)
		a = clampf(u / 0.55, 0.0, 1.0)
	title.pivot_offset = title.size * 0.5
	title.scale = Vector2(s, s)
	title.modulate.a = a
	_title_box.position = Vector2(0.0, 14.0 * k)
	var p := clampf((_t - 0.3) / POP_TIME, 0.0, 1.0) if not reduced_motion else 1.0
	walk_button.pivot_offset = walk_button.size * 0.5
	var ps := lerpf(0.7, 1.08, p / 0.6) if p < 0.6 else lerpf(1.08, 1.0, (p - 0.6) / 0.4)
	walk_button.scale = Vector2(ps, ps)
	walk_button.modulate.a = clampf(p / 0.6, 0.0, 1.0)
