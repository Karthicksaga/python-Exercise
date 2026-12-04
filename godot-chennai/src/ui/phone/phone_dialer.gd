class_name PhoneDialer
extends Control
## The Kaipesi dial pad for cheat codes (G-952, part 3): P (or CHEATS on the pause menu) slides the
## phone in from the right on a 3 x 4 pad: the digits, C to clear, # to dial, and CLOSE. The code
## shows as dots; a good code turns green and the phone slides away, a wrong one says so. It never
## holds the game. Digits, Enter, Backspace and Esc work on a keyboard too. No rules here: the app
## listens to `code_entered` and answers with `show_result`.
##
## G-953 (part 4): HOME turns the phone to its home screen, a grid of apps for the game's own
## screens (messages, missions, progress, the map, jobs, the heritage journal) and two that only
## read (money, weather); CHEATS goes back to the pad. The app listens to `app_chosen`.

signal code_entered(code: String)
## A home-screen app was tapped: "messages", "missions", "checklist", "map", "jobs", "journal".
signal app_chosen(id: String)
signal closed()

const CARD_SIZE := Vector2(300, 0)
const KEY_SIZE := Vector2(76, 52)
const EDGE := 18.0
const MAX_DIGITS := 6
## Seconds a good code stays on screen before the phone slides away.
const HIDE_AFTER := 1.2
## The home screen's apps: {id, key}; "cheats" goes back to the pad.
const APPS: Array[Dictionary] = [
	{"id": "messages", "key": "phone.messages"}, {"id": "missions", "key": "phone.missions"},
	{"id": "checklist", "key": "phone.checklist"}, {"id": "map", "key": "phone.app.map"},
	{"id": "jobs", "key": "phone.app.jobs"}, {"id": "journal", "key": "phone.app.journal"},
	{"id": "cheats", "key": "phone.app.cheats"},
]

var card: PanelContainer
var code_label: Label
var hint_label: Label
var keys: Dictionary[String, Button] = {}
var close_button: Button
var home_button: Button
var app_label: Label
var pad: VBoxContainer
var home: VBoxContainer
var apps: Dictionary[String, Button] = {}
var money_label: Label
var weather_label: Label
var code := ""
var _margin: SafeAreaMargin
var _hide_in := -1.0


func _ready() -> void:
	name = "PhoneDialer"
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_margin = SafeAreaMargin.new()
	_margin.gutter = 12
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(holder)
	var built := PlateBack.card(12, 26.0)
	card = built["card"]
	card.name = "Phone"
	card.custom_minimum_size = CARD_SIZE
	holder.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	(built["body"] as MarginContainer).add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	app_label = UiTheme.label(Tr.line("phone.cheats"), 12, UiTheme.AMBER)
	app_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	app_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(app_label)
	home_button = PlateBack.button(Tr.line("phone.home"), PlateStyle.Tone.NEUTRAL, 13, Vector2(76, 44))
	home_button.name = "Home"
	home_button.pressed.connect(show_home)
	top.add_child(home_button)
	close_button = PlateBack.button(Tr.line("dlg.close"), PlateStyle.Tone.NEUTRAL, 13, Vector2(84, 44))
	close_button.name = "Close"
	close_button.pressed.connect(close)
	top.add_child(close_button)
	pad = VBoxContainer.new()
	pad.name = "Pad"
	pad.add_theme_constant_override("separation", 6)
	v.add_child(pad)
	code_label = UiTheme.label("", 26)
	code_label.name = "Code"
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad.add_child(code_label)
	hint_label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	hint_label.name = "Hint"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pad.add_child(hint_label)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	pad.add_child(grid)
	for k: String in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "#"]:
		var tone := PlateStyle.Tone.GO if k == "#" else (PlateStyle.Tone.STOP if k == "C" else PlateStyle.Tone.NEUTRAL)
		var b := PlateBack.button(k, tone, 20, KEY_SIZE)
		b.name = "Key_%s" % ("hash" if k == "#" else k)
		var key := k
		b.pressed.connect(func() -> void: press_key(key))
		grid.add_child(b)
		keys[k] = b
	_build_home(v)
	resized.connect(_place)
	visible = false


func _build_home(v: VBoxContainer) -> void:
	home = VBoxContainer.new()
	home.name = "HomeScreen"
	home.add_theme_constant_override("separation", 6)
	home.visible = false
	v.add_child(home)
	money_label = UiTheme.label("", 14)
	money_label.name = "Money"
	home.add_child(money_label)
	weather_label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	weather_label.name = "Weather"
	weather_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	home.add_child(weather_label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	home.add_child(grid)
	for a in APPS:
		var id := str(a["id"])
		var b := PlateBack.button(Tr.line(str(a["key"])), PlateStyle.Tone.GO if id == "cheats" else PlateStyle.Tone.NEUTRAL, 13, Vector2(132, 48))
		b.name = "App_%s" % id
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: choose_app(id))
		grid.add_child(b)
		apps[id] = b


## Open on the dial pad (P).
func open() -> void:
	code = ""
	_hide_in = -1.0
	_show_code()
	hint_label.text = Tr.line("phone.cheat_hint")
	_show_pad()
	visible = true
	_place()


## The home screen: `money` and `weather` are the read-only lines (set before with `set_info`).
func show_home() -> void:
	pad.visible = false
	home.visible = true
	home_button.visible = false
	app_label.text = Tr.line("phone.app_name")
	_place()


func is_home() -> bool:
	return visible and home.visible


## The read-only lines of the home screen: money and the weather, already worded by the app.
func set_info(money: String, weather: String) -> void:
	money_label.text = money
	weather_label.text = weather


## Tap a home-screen app (tests call it too). CHEATS goes back to the pad; the rest close the phone
## and ask the app for their screen.
func choose_app(id: String) -> void:
	if id == "cheats":
		_show_pad()
		return
	close()
	app_chosen.emit(id)


func _show_pad() -> void:
	pad.visible = true
	home.visible = false
	home_button.visible = true
	app_label.text = Tr.line("phone.cheats")
	_place()


func close() -> void:
	if not visible:
		return
	visible = false
	_hide_in = -1.0
	closed.emit()


func is_open() -> bool:
	return visible


## A pad key: a digit, "C" (clear) or "#" (dial). Tests press keys with it.
func press_key(k: String) -> void:
	if not visible or _hide_in >= 0.0 or not pad.visible:
		return
	if k == "C":
		code = ""
		hint_label.text = Tr.line("phone.cheat_hint")
	elif k == "#":
		if code != "":
			code_entered.emit(code)
		return
	elif code.length() < MAX_DIGITS:
		code += k
	_show_code()


## The app's answer to a dialled code: a good one (with what it does) slides the phone away.
func show_result(ok: bool, text: String) -> void:
	hint_label.text = text
	code_label.add_theme_color_override("font_color", Color("#8ee3a4") if ok else UiTheme.DANGER)
	if ok:
		_hide_in = HIDE_AFTER
	else:
		code = ""


func _process(dt: float) -> void:
	if _hide_in < 0.0:
		return
	_hide_in -= dt
	if _hide_in < 0.0:
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	if key >= KEY_0 and key <= KEY_9:
		press_key(str(key - KEY_0))
	elif key == KEY_KP_0 or (key >= KEY_KP_1 and key <= KEY_KP_9):
		press_key(str(key - KEY_KP_0))
	elif key == KEY_ENTER or key == KEY_KP_ENTER:
		press_key("#")
	elif key == KEY_BACKSPACE:
		press_key("C")
	elif key == KEY_ESCAPE:
		close()
	else:
		return
	get_viewport().set_input_as_handled()


func _show_code() -> void:
	code_label.remove_theme_color_override("font_color")
	code_label.text = "•".repeat(code.length()) if code != "" else "- - - -"


func _place() -> void:
	if card == null:
		return
	card.reset_size()
	card.position = Vector2(_margin.size.x - card.size.x - EDGE, maxf(8.0, (_margin.size.y - card.size.y) * 0.5))
