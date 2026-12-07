class_name BusStrip
extends Control
## The in-bus strip (decision G-1326), shown while the player rides a bus as a passenger or drives
## a bus job: the route number, where the bus is going, its "via" places in order, a window of
## 3 or 4 stops of the route with the stop the bus is at highlighted (passed stops dim above it,
## the next one marked), and a bar with the metres and minutes to the next stop. No lists that
## scroll: the window moves along the route as the bus passes stops. Names follow the language
## setting (Tamil first when Tamil is on). It sits under the transit hint at the top centre, clear
## of the mission column (left), JOBS and the minimap (right) and the thumbs (`chennai-game-design` §3).
## It only draws what a `RouteBoard.StripState` says and changes nodes only when the text changes.

const TOP := 12.0
const GAP := 4.0
const ROW_HEIGHT := 16.0
## Below this screen height the window is 3 stops, else 4.
const TALL := 360.0
const LEFT_WIDTH := 112.0

var panel: PanelContainer
var ref_label: Label
var dest_label: Label
var via_label: Label
var next_label: Label
var eta_label: Label
var rows: Array[Label] = []
var dots: Array[ColorRect] = []
var bar_fill: ColorRect
var _bar: Control
var _signature := ""
var _top_y := TOP


func _init() -> void:
	name = "BusStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var font := TransitFonts.with_tamil()
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.custom_minimum_size = Vector2(LEFT_WIDTH, 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(left)
	ref_label = UiTheme.label("", 24, UiTheme.AMBER)
	dest_label = UiTheme.label("", 12, UiTheme.TEXT)
	via_label = UiTheme.label("", 11, UiTheme.TEXT_DIM)
	for l: Label in [ref_label, dest_label, via_label]:
		_style(l, font)
		left.add_child(l)
	via_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	via_label.max_lines_visible = 3
	via_label.custom_minimum_size = Vector2(LEFT_WIDTH, 0)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_child(right)
	for i in RouteBoard.WINDOW:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		right.add_child(row)
		var dot_box := Control.new()
		dot_box.custom_minimum_size = Vector2(8, ROW_HEIGHT)
		dot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot_box)
		var dot := ColorRect.new()
		dot.color = UiTheme.TEXT_DIM
		dot.size = Vector2(8, 8)
		dot.position = Vector2(0, (ROW_HEIGHT - 8.0) / 2.0)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot_box.add_child(dot)
		dots.append(dot)
		var l := UiTheme.label("", 13, UiTheme.TEXT_DIM)
		_style(l, font)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		rows.append(l)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 6)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_bar)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.18)
	track.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(track)
	bar_fill = ColorRect.new()
	bar_fill.color = UiTheme.AMBER
	bar_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar_fill.anchor_right = 0.0
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(bar_fill)
	next_label = UiTheme.label("", 12, UiTheme.TEXT)
	eta_label = UiTheme.label("", 11, UiTheme.TEXT_DIM)
	for l: Label in [next_label, eta_label]:
		_style(l, font)
		right.add_child(l)
	visible = false
	panel.visible = false


func _style(l: Label, font: Font) -> void:
	l.add_theme_font_override("font", font)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	get_viewport().size_changed.connect(_place)
	_place()


## Rows to ask `RouteBoard` for on this screen.
func window_size() -> int:
	var h := get_viewport_rect().size.y if is_inside_tree() else 412.0
	return RouteBoard.WINDOW if h >= TALL else RouteBoard.WINDOW_NARROW


## Where the strip starts, from the screen top (below the transit hint's panel).
func place_below(y: float) -> void:
	if is_equal_approx(y, _top_y):
		return
	_top_y = y
	_place()


func hide_strip() -> void:
	visible = false
	panel.visible = false
	_signature = ""


func showing() -> bool:
	return panel.visible


## Draws the state. Texts change only when something visible changed (stop passed, a new minute).
func show_state(st: RouteBoard.StripState) -> void:
	var mode := Tr.mode
	var sig := "%s|%d|%d|%d|%d|%d|%d|%d" % [st.ref, st.current, st.next, int(st.standing), mode, st.window.size(), roundi(st.dist / 10.0), roundi(st.fraction * 40.0)]
	if panel.visible and sig == _signature:
		return
	_signature = sig
	ref_label.text = st.ref
	dest_label.text = "→ " + RouteBoard.pick_name(st.dest_en, st.dest_ta, mode)
	var names: PackedStringArray = []
	for v in st.via:
		# One short name each: with both languages on, Tamil when the stop has it, else English.
		var via_mode: Tr.Mode = mode
		if mode == Tr.Mode.BOTH:
			via_mode = Tr.Mode.TAMIL
		names.append(RouteBoard.pick_name(String(v["en"]), String(v["ta"]), via_mode))
	via_label.text = ("%s %s" % [Tr.line("transit.strip.via"), ", ".join(names)]) if not names.is_empty() else ""
	via_label.visible = not names.is_empty()
	for i in rows.size():
		var row := rows[i].get_parent() as Control
		row.visible = i < st.stops.size()
		if i >= st.stops.size():
			continue
		var s := st.stops[i]
		var k := int(s["number"])
		rows[i].text = RouteBoard.pick_name(String(s["en"]), String(s["ta"]), mode)
		var colour := UiTheme.TEXT_DIM
		if k == st.current:
			colour = UiTheme.AMBER
		elif k == st.next:
			colour = UiTheme.TEXT
		rows[i].add_theme_color_override("font_color", colour)
		dots[i].color = colour
		dots[i].size = Vector2(8, 8) if k == st.current or k == st.next else Vector2(5, 5)
		dots[i].position = Vector2(0 if k == st.current or k == st.next else 1.5, (ROW_HEIGHT - dots[i].size.y) / 2.0)
	bar_fill.anchor_right = clampf(st.fraction, 0.0, 1.0)
	bar_fill.offset_right = 0.0
	if st.next >= 0:
		var nxt := st.stops.filter(func(s: Dictionary) -> bool: return int(s["number"]) == st.next)
		var title := Tr.line("transit.strip.last" if st.next == st.window[st.window.size() - 1] and _is_last(st) else "transit.strip.next")
		var nm := RouteBoard.pick_name(String(nxt[0]["en"]), String(nxt[0]["ta"]), mode) if not nxt.is_empty() else ""
		next_label.text = "%s: %s" % [title, nm]
		eta_label.text = Tr.line("transit.strip.at") if st.standing else (Tr.line("transit.strip.now") if st.dist < 40.0 else Tr.line("transit.strip.eta", [roundi(st.dist / 10.0) * 10, maxi(1, ceili(st.eta_minutes))]))
	else:
		next_label.text = Tr.line("transit.strip.last")
		eta_label.text = Tr.line("transit.strip.at")
	visible = true
	panel.visible = true
	_place()


func _is_last(st: RouteBoard.StripState) -> bool:
	return st.total_stops > 0 and st.next == st.total_stops - 1


## Between the mission column and the right-hand buttons, as `TransitHint` does.
func _place() -> void:
	var vw := get_viewport_rect().size.x if is_inside_tree() else 915.0
	var left := TransitHint.LEFT_CLEAR
	var right := vw - TransitHint.RIGHT_CLEAR
	var width := minf(TransitHint.MAX_WIDTH, right - left)
	if width < TransitHint.MIN_WIDTH:
		width = minf(TransitHint.MAX_WIDTH, vw - 32.0 - TransitHint.RIGHT_CLEAR)
		left = 16.0
	else:
		left = left + (right - left - width) / 2.0
	panel.position = Vector2(left, _top_y)
	panel.custom_minimum_size = Vector2(width, 0)
	panel.size = Vector2(width, 0)
	panel.reset_size()
	panel.size.x = width


func panel_rect() -> Rect2:
	return panel.get_global_rect()
