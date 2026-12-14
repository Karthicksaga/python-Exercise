class_name PhoneScreen
extends Control
## The player's phone (G-596, mission redesign 4.7): MESSAGES (contacts text when they have work),
## MISSIONS (each strand's progress; finished missions can be replayed for the medal) and CHECKLIST
## (how much of the city is done). Dashboard plates (`PlateBack`, G-575). No rules here: the app
## gives rows per tab (`set_rows`) and listens to `tab_changed`, `row_chosen` and `closed`.

signal tab_changed(tab: String)
signal row_chosen(tab: String, id: String)
signal closed()

const TABS: Array[String] = ["messages", "missions", "checklist"]
const TAB_KEYS := {"messages": "phone.messages", "missions": "phone.missions", "checklist": "phone.checklist"}
const CARD_SIZE := Vector2(660, 0)
const ROW_HEIGHT := 52.0

var tab := "messages"
var tab_buttons: Dictionary[String, Button] = {}
var row_buttons: Dictionary[String, Button] = {}
var rows_box: VBoxContainer
var scroll: ScrollContainer
var header_label: Label
var close_button: Button
var _badges: Dictionary[String, int] = {}


func _ready() -> void:
	name = "PhoneScreen"
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.09, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var margin := SafeAreaMargin.new()
	margin.gutter = 12
	add_child(margin)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(centre)
	var built := PlateBack.card(12, 22.0)
	var card: PanelContainer = built["card"]
	card.name = "Phone"
	card.custom_minimum_size = CARD_SIZE
	centre.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	(built["body"] as MarginContainer).add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	for t in TABS:
		var b := PlateBack.button(Tr.line(str(TAB_KEYS[t])), PlateStyle.Tone.NEUTRAL, 14, Vector2(120, 48))
		b.name = "Tab_%s" % t
		b.toggle_mode = true
		var id := t
		b.pressed.connect(func() -> void: show_tab(id))
		top.add_child(b)
		tab_buttons[t] = b
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	close_button = PlateBack.button(Tr.line("dlg.close"), PlateStyle.Tone.NEUTRAL, 14, Vector2(96, 48))
	close_button.name = "Close"
	close_button.pressed.connect(close)
	top.add_child(close_button)
	header_label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	header_label.name = "Header"
	header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(header_label)
	scroll = UiTheme.touch_scroll()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(0, ROW_HEIGHT * 4.0 + 18.0)
	v.add_child(scroll)
	rows_box = VBoxContainer.new()
	rows_box.name = "Rows"
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 6)
	scroll.add_child(rows_box)
	visible = false


func open(first_tab: String = "messages") -> void:
	visible = true
	show_tab(first_tab)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func show_tab(t: String) -> void:
	tab = t if TABS.has(t) else "messages"
	for k in tab_buttons:
		tab_buttons[k].set_pressed_no_signal(k == tab)
		(tab_buttons[k].get_node("Plate") as CanvasItem).queue_redraw()
	tab_changed.emit(tab)


## A count shown on a tab ("MESSAGES 2"): unread messages.
func set_badge(t: String, count: int) -> void:
	_badges[t] = count
	if tab_buttons.has(t):
		var words := Tr.line(str(TAB_KEYS[t]))
		tab_buttons[t].text = "%s  %d" % [words, count] if count > 0 else words


## The rows of the tab shown: [{id, title, detail, meta, button ("" for none), disabled, unread,
## colour}]; `header` a line above them.
func set_rows(rows: Array[Dictionary], header: String = "") -> void:
	header_label.text = header
	header_label.visible = header != ""
	row_buttons.clear()
	for c in rows_box.get_children():
		rows_box.remove_child(c)
		c.queue_free()
	for r in rows:
		rows_box.add_child(_row(r))
	if rows.is_empty():
		var none := UiTheme.label(Tr.line("phone.empty"), 13, UiTheme.TEXT_DIM)
		none.name = "Empty"
		rows_box.add_child(none)
	scroll.scroll_vertical = 0


func _row(r: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Row_%s" % str(r["id"]).validate_node_name()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.1) if bool(r.get("unread", false)) else Color(1, 1, 1, 0.05)
	box.set_corner_radius_all(12)
	box.content_margin_left = 12
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	if r.has("colour"):
		box.border_width_left = 4
		box.border_color = r["colour"] as Color
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size.y = ROW_HEIGHT
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	panel.add_child(h)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	h.add_child(text)
	var title := UiTheme.label(str(r.get("title", "")), 15, UiTheme.AMBER if bool(r.get("unread", false)) else UiTheme.TEXT)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(title)
	var detail := UiTheme.label(str(r.get("disabled", "")) if str(r.get("disabled", "")) != "" else str(r.get("detail", "")), 12, UiTheme.TEXT_DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.max_lines_visible = 2
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.custom_minimum_size.x = 60
	text.add_child(detail)
	var meta := str(r.get("meta", ""))
	if meta != "":
		var m := UiTheme.label(meta, 12, Color("#ffd166"))
		m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(m)
	var words := str(r.get("button", ""))
	if words != "":
		var id := str(r["id"])
		var b := PlateBack.button(words, PlateStyle.Tone.GO, 14, Vector2(100, 48))
		b.name = "Take_%s" % id.validate_node_name()
		b.disabled = str(r.get("disabled", "")) != ""
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var t := tab
		b.pressed.connect(func() -> void: row_chosen.emit(t, id))
		h.add_child(b)
		row_buttons[id] = b
	return panel


## Press a row's button by id (tests).
func press_row(id: String) -> bool:
	var b: Button = row_buttons.get(id)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true
