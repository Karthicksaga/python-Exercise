class_name ShopPanel
extends Control
## The small touch panel of a shop or a petrol bunk (G-1700): the shop's name and the purse on top,
## then one row per thing sold (name, what it does, price, a BUY/EAT/DRINK/PLAY/FILL button of at
## least 48 px), and CLOSE. It stays open after a purchase so the player can buy more; the rows are
## refreshed with the new purse. Rows that cannot be bought show their button dimmed (still
## pressable, so the shop can say why). The list scrolls when it is longer than the screen (640x320
## shows three rows). Back (ui_cancel) closes it. It knows nothing of shops: `ShopsLayer` passes
## translated text in and gets the row id back.
##
## Rows: {id, title, detail, button, disabled}.

signal chosen(id: String)
signal closed

const MAX_WIDTH := 600.0
const ROW_HEIGHT := 56.0

var title_label: Label
var wallet_label: Label
var close_button: Button
var rows_box: VBoxContainer
var scroll: ScrollContainer
var _plate: PanelContainer
var _buttons: Dictionary[String, Button] = {}


func _init() -> void:
	name = "ShopPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.0, 0.0, 0.0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var card := PlateBack.card(12, 16.0)
	_plate = card["card"] as PanelContainer
	_plate.name = "Plate"
	add_child(_plate)
	var body := card["body"] as MarginContainer
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(column)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	title_label = UiTheme.label("", 20, UiTheme.AMBER)
	title_label.name = "Title"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title_label)
	wallet_label = UiTheme.label("", 16, UiTheme.TEXT)
	wallet_label.name = "Wallet"
	head.add_child(wallet_label)
	column.add_child(UiTheme.kerb_stripe(4.0))
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	rows_box = VBoxContainer.new()
	rows_box.name = "Rows"
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 4)
	scroll.add_child(rows_box)
	close_button = PlateBack.button(Tr.t("shop.close"), PlateStyle.Tone.NEUTRAL, 16, Vector2(140, UiTheme.MIN_TARGET))
	close_button.name = "Close"
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.pressed.connect(close)
	column.add_child(close_button)
	resized.connect(_place)


func _place() -> void:
	var view := size
	var w := minf(MAX_WIDTH, view.x * 0.9)
	var h := view.y * 0.9
	_plate.size = Vector2(w, h)
	_plate.position = Vector2((view.x - w) * 0.5, (view.y - h) * 0.5)


## Shows the panel with these rows.
func open(title: String, wallet: String, rows: Array[Dictionary]) -> void:
	title_label.text = title
	visible = true
	refresh(wallet, rows)
	_place()
	close_button.grab_focus.call_deferred()


## Replaces the purse and the rows (after a purchase).
func refresh(wallet: String, rows: Array[Dictionary]) -> void:
	wallet_label.text = wallet
	for c in rows_box.get_children():
		rows_box.remove_child(c)
		c.queue_free()
	_buttons.clear()
	for r in rows:
		rows_box.add_child(_row(r))


func _row(r: Dictionary) -> Control:
	var id := str(r.get("id", ""))
	var line := HBoxContainer.new()
	line.name = "Row_" + id.validate_node_name()
	line.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	line.add_theme_constant_override("separation", 10)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	line.add_child(words)
	var t := UiTheme.label(str(r.get("title", "")), 16, UiTheme.TEXT)
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(t)
	var d := UiTheme.label(str(r.get("detail", "")), 13, UiTheme.TEXT_DIM)
	d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(d)
	var disabled := bool(r.get("disabled", false))
	var b := PlateBack.button(str(r.get("button", "")), PlateStyle.Tone.NEUTRAL if disabled else PlateStyle.Tone.GO, 15, Vector2(128, UiTheme.MIN_TARGET))
	b.name = "Buy"
	b.modulate = Color(1, 1, 1, 0.55) if disabled else Color.WHITE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: chosen.emit(id))
	line.add_child(b)
	_buttons[id] = b
	return line


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


## Presses a row's button (tests).
func press(id: String) -> bool:
	if not _buttons.has(id):
		return false
	chosen.emit(id)
	return true


func button_of(id: String) -> Button:
	return _buttons.get(id)


func panel_rect() -> Rect2:
	return _plate.get_global_rect()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
