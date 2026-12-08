class_name IntroOverlay
extends CanvasLayer
## What the opening film draws over the live city (decision G-985): the letterbox bars, the black
## the film opens from, the logo sting (the Tamil name, MADRAS and an amber 24/7 lighting up like a
## sodium signboard between two amber rules, the tagline), one stamp line (the real place and the
## time), and in the bars the honest loading (one segment per real step, lit only when the step
## finishes, and the step's name), the map credit and the skip hint. That is all the text it shows.
##
## Cheap on a weak phone GPU (chennai-game-design §4, §7): a handful of flat rectangles and labels,
## no shader, no texture, no particles; the logo's light-up only changes label colours. It knows
## nothing about the world: `IntroWiring` drives it.
##
## Any key, tap, click or pad button asks to skip (`skip_requested`) while `accept_skip` is on.

signal skip_requested

const PAPER := Color("#f4efe6")
const MUTED := Color("#b8bcc2")
const AMBER := Color("#ffb400")
const BLACK := Color("#07090c")
## Bar height as a share of the screen's height, and its limits in pixels.
const BAR_SHARE := 0.11
const BAR_MIN := 30.0
const BAR_MAX := 120.0

var reduced_motion: bool = TitleMenu.platform_reduces_motion()
## While on, any key, tap, click or pad button emits `skip_requested` (and is used up).
var accept_skip: bool = false

var _root: Control
var _black: ColorRect
var _top: ColorRect
var _bottom: ColorRect
var _logo: VBoxContainer
var _logo_tamil: Label
var _logo_tag: Label
var _rules: Array[ColorRect] = []
var _letters: Array[Dictionary] = []
var _stamp: Label
var _segments: HBoxContainer
var _step: Label
var _skip: Label
var _credit: Label
var _progress_box: VBoxContainer
var _bars: float = 1.0
var _progress_total: int = 0


func _ready() -> void:
	layer = 11  # above the loading screen (10) and the title menu (8)
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	_black = _rect("Black", BLACK)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_logo()
	_stamp = UiTheme.label("", 15, PAPER)
	_stamp.name = "Stamp"
	_stamp.uppercase = true
	_shadow(_stamp)
	_stamp.modulate.a = 0.0
	_root.add_child(_stamp)
	_top = _rect("TopBar", BLACK)
	_bottom = _rect("BottomBar", BLACK)
	_build_bars()
	get_viewport().size_changed.connect(_fit)
	_fit()
	set_logo(0.0, 0.0)


func _rect(node_name: String, colour: Color) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.color = colour
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(r)
	return r


static func _shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_offset_x", 0)


func _build_logo() -> void:
	_logo = VBoxContainer.new()
	_logo.name = "Logo"
	_logo.alignment = BoxContainer.ALIGNMENT_CENTER
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.add_theme_constant_override("separation", 6)
	_root.add_child(_logo)
	_logo_tamil = UiTheme.label(Tr.raw("brand.name", "ta") + " " + Tr.raw("brand.clock", "ta"), 24, AMBER)
	_logo_tamil.name = "LogoTamil"
	_logo_tamil.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shadow(_logo_tamil)
	_logo.add_child(_logo_tamil)
	_rules.append(_rule("RuleTop"))
	var row := HBoxContainer.new()
	row.name = "LogoName"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	_logo.add_child(row)
	row.add_child(_word(Tr.raw("brand.name", "en"), "Madras", false))
	row.add_child(_word(Tr.raw("brand.clock", "en"), "Clock", true))
	_rules.append(_rule("RuleBottom"))
	_logo_tag = UiTheme.label("", 14, PAPER)
	_logo_tag.name = "LogoTagline"
	Tr.bind(_logo_tag, "brand.tagline", null, true)
	_logo_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shadow(_logo_tag)
	_logo.add_child(_logo_tag)


func _rule(node_name: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.color = Color(AMBER, 0.85)
	r.custom_minimum_size = Vector2(360.0, 2.0)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.add_child(r)
	return r


func _word(text: String, node_name: String, is_clock: bool) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.name = node_name
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	for i in text.length():
		var l := UiTheme.label(text.substr(i, 1), 72, AMBER if is_clock else PAPER)
		_shadow(l)
		box.add_child(l)
		_letters.append({"label": l, "clock": is_clock, "idx": _letters.size()})
	return box


## The bars' contents: in the top bar the map credit (right); in the bottom bar the step segments
## over the step's name (left) and the skip hint (right).
func _build_bars() -> void:
	_credit = UiTheme.label("", 12, MUTED)
	_credit.name = "Credit"
	_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_credit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_credit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_credit.offset_right = -18.0
	_top.add_child(_credit)
	var box := VBoxContainer.new()
	box.name = "Progress"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 5)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 18.0
	box.offset_right = -18.0
	box.offset_top = 7.0
	_bottom.add_child(box)
	_progress_box = box
	_segments = HBoxContainer.new()
	_segments.name = "Segments"
	_segments.custom_minimum_size = Vector2(0, 3)
	_segments.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_segments.add_theme_constant_override("separation", 4)
	box.add_child(_segments)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 16)
	box.add_child(line)
	_step = UiTheme.label("", 12, MUTED)
	_step.name = "Step"
	_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_step)
	_skip = UiTheme.label("", 12, PAPER)
	_skip.name = "SkipHint"
	Tr.bind(_skip, "intro.skip")
	_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip.visible = false
	line.add_child(_skip)


func bar_height() -> float:
	var h := _root.get_viewport_rect().size.y
	return clampf(roundf(h * BAR_SHARE), BAR_MIN, BAR_MAX)


func _fit() -> void:
	var view := _root.get_viewport_rect().size
	var h := view.y
	var name_px := clampi(roundi(h * 0.15), 44, 132)
	var face := TitleFonts.display(true, name_px * 0.01)
	for item in _letters:
		var l: Label = item["label"]
		l.add_theme_font_override("font", face)
		l.add_theme_font_size_override("font_size", name_px)
	_logo_tamil.add_theme_font_override("font", TitleFonts.tamil())
	_logo_tamil.add_theme_font_size_override("font_size", clampi(roundi(h * 0.05), 16, 40))
	_logo_tag.add_theme_font_override("font", TitleFonts.display(false, 5.0))
	_logo_tag.add_theme_font_size_override("font_size", clampi(roundi(h * 0.032), 12, 24))
	for r in _rules:
		r.custom_minimum_size = Vector2(clampf(view.x * 0.4, 260.0, 720.0), 2.0)
	_stamp.add_theme_font_override("font", TitleFonts.display(false, 3.0))
	_stamp.add_theme_font_size_override("font_size", clampi(roundi(h * 0.036), 13, 26))
	_logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_bars(_bars)


## Letterbox: 0 gone, 1 full height (they slide in from the edges).
func set_bars(k: float) -> void:
	_bars = clampf(k, 0.0, 1.0)
	var view := _root.get_viewport_rect().size
	var full := bar_height()
	var e := _bars * _bars * (3.0 - 2.0 * _bars)
	_top.position = Vector2(0.0, -full * (1.0 - e))
	_top.size = Vector2(view.x, full)
	_bottom.position = Vector2(0.0, view.y - full * e)
	_bottom.size = Vector2(view.x, full)
	_top.visible = _bars > 0.0
	_bottom.visible = _bars > 0.0
	# Text in the bars only while they are fully in (half a bar would cut it at the screen's edge).
	_credit.visible = _bars > 0.98
	if _progress_box != null:
		_progress_box.visible = _bars > 0.98
	# The stamp sits on the picture just above the bottom bar, at the left.
	var stamp_h := _stamp.get_combined_minimum_size().y
	_stamp.position = Vector2(maxf(24.0, view.x * 0.05), view.y - full * e - stamp_h - 14.0)


func bars() -> float:
	return _bars


## The black the film opens from and dips through: 0 clear … 1 black.
func set_blackout(a: float) -> void:
	_black.modulate.a = clampf(a, 0.0, 1.0)
	_black.visible = _black.modulate.a > 0.001


func blackout() -> float:
	return _black.modulate.a if _black.visible else 0.0


## The logo `t` seconds into its sting, at `alpha` (it fades as the picture takes over). The
## amber rules sweep out, then each letter lights like a sodium tube (dull, a flicker, a glow, its
## colour), then the Tamil name and the tagline. With reduced motion it is simply lit.
func set_logo(t: float, alpha: float) -> void:
	_logo.modulate.a = clampf(alpha, 0.0, 1.0)
	_logo.visible = _logo.modulate.a > 0.001
	if not _logo.visible:
		return
	var at := 10.0 if reduced_motion else t
	var rule_u := _ease(_ramp(at, 0.15, 0.9))
	for r in _rules:
		r.pivot_offset = r.size * 0.5
		r.scale = Vector2(maxf(0.01, rule_u), 1.0)
		r.modulate.a = rule_u
	_logo_tamil.modulate.a = _ease(_ramp(at, 1.1, 1.7))
	_logo_tag.modulate.a = _ease(_ramp(at, 1.4, 2.0))
	var unlit := Color(0.36, 0.28, 0.17, 0.85)
	var glow := Color(1.0, 0.93, 0.66, 1.0)
	for item in _letters:
		var l: Label = item["label"]
		var target := AMBER if bool(item["clock"]) else PAPER
		var on := 0.35 + float(int(item["idx"])) * 0.07
		var colour := target
		if at < on:
			colour = unlit
		elif at < on + 0.1:
			var u := (at - on) / 0.1
			colour = unlit.lerp(glow, 0.45 if (u > 0.28 and u < 0.5) else 1.0)
		elif at < on + 0.34:
			colour = glow.lerp(target, _ease((at - on - 0.1) / 0.24))
		l.add_theme_color_override("font_color", colour)


## When the last letter of the logo has lit (seconds into the sting).
func logo_lit_at() -> float:
	return 0.35 + float(_letters.size()) * 0.07 + 0.34


## The stamp line (the real place and the time), shown at `alpha`.
func set_stamp(place: String, time: String) -> void:
	Tr.bind(_stamp, "intro.stamp", [place, time], true)
	set_bars(_bars)


func set_stamp_alpha(a: float) -> void:
	_stamp.modulate.a = clampf(a, 0.0, 1.0)
	_stamp.visible = _stamp.modulate.a > 0.001


func stamp_text() -> String:
	return _stamp.text


## Honest loading in the bottom bar: `done` steps lit of `total`, the current step's name and,
## when a step is slow, its slow line. Nothing here moves on its own.
func set_progress(done: int, total: int, step_text: String, slow_text: String) -> void:
	if total != _progress_total:
		_progress_total = total
		for c in _segments.get_children():
			c.queue_free()
		for i in total:
			var seg := ColorRect.new()
			seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_segments.add_child(seg)
	var i := 0
	for c in _segments.get_children():
		if c.is_queued_for_deletion():
			continue
		(c as ColorRect).color = AMBER if i < done else (Color(AMBER, 0.45) if i == done else Color(1, 1, 1, 0.16))
		i += 1
	# The slow line already names the step; the bar has one line, so it ends in "…" when long.
	var text := step_text if slow_text == "" else slow_text
	if _step.text != text:
		_step.text = text


func set_progress_shown(on: bool) -> void:
	_segments.visible = on
	_step.visible = on


func progress_text() -> String:
	return _step.text if _step.visible else ""


func lit_segments() -> int:
	var n := 0
	for c in _segments.get_children():
		if not c.is_queued_for_deletion() and (c as ColorRect).color == AMBER:
			n += 1
	return n


func set_skip_hint(on: bool) -> void:
	_skip.visible = on


func set_credit(text: String) -> void:
	_credit.text = text


func credit_text() -> String:
	return _credit.text


func _input(event: InputEvent) -> void:
	if not accept_skip or not visible:
		return
	if is_skip_press(event):
		get_viewport().set_input_as_handled()
		skip_requested.emit()


## A key, tap, click or pad button going down (not a mouse move, a key repeat or a release).
static func is_skip_press(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key != null:
		return key.pressed and not key.echo
	var mouse := event as InputEventMouseButton
	if mouse != null:
		return mouse.pressed and mouse.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	var touch := event as InputEventScreenTouch
	if touch != null:
		return touch.pressed
	var pad := event as InputEventJoypadButton
	if pad != null:
		return pad.pressed
	return false


static func _ramp(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func _ease(x: float) -> float:
	return 0.5 - 0.5 * cos(PI * clampf(x, 0.0, 1.0))
