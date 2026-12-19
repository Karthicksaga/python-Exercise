class_name PhoneDialer
extends CanvasLayer
## The in-game phone's dialer (decision G-941): an original, generic phone with a 12-key keypad
## (letters under the digits, 48 tall keys) and CALL, DEL and HANG UP. It is how cheats are entered:
## dial a fictional number (1-555-0102) or the word of a cheat on the keypad letters. The phone
## lists no cheats; only Settings, "Show cheat hints", adds the list of numbers beside it. A right
## number rings, is answered (two beeps), and runs the cheat through the `CheatRunner`; a wrong one
## gives the three rising tones of "number not in service". The sounds are made in code
## (`PhoneTones`). It runs while the tree is paused (process mode ALWAYS).
##
## G-1453 (the Kaipesi phone's home screen, merged from the phone branch): HOME turns the phone to a
## grid of apps for the game's own screens (messages, missions, checklist, the map, jobs, the heritage
## journal) with two lines that only read (money, the clock and the weather); KEYPAD goes back to the
## keypad. The app listens to `app_chosen` and gives the lines with `set_info`.

signal executed(result: CheatResult)
## A home-screen app was tapped: "messages", "missions", "checklist", "map", "jobs", "journal".
signal app_chosen(id: String)
signal opened
signal closed

const GUTTER := 16
const PHONE_WIDTH := 300.0
const KEY_GAP := 4
const MAX_CHARS := 16
const KEYS: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
## The home screen's apps (G-1453): {id, key}; "cheats" goes back to the keypad.
const APPS: Array[Dictionary] = [
	{"id": "messages", "key": "phone.messages"}, {"id": "missions", "key": "phone.missions"},
	{"id": "checklist", "key": "phone.checklist"}, {"id": "map", "key": "phone.app.map"},
	{"id": "jobs", "key": "phone.app.jobs"}, {"id": "journal", "key": "phone.app.journal"},
	{"id": "cheats", "key": "phone.app.cheats"},
]

var runner: CheatRunner
var state: CheatState
## How long the ringing lasts, game seconds (tests set 0).
var ring_seconds: float = 1.1

var _root: Control
var _row: HBoxContainer
var _display: Label
var _status: Label
var _hints: VBoxContainer
## Opened from Settings' Cheat codes row: the list shows even with the hints off.
var _listed := false
var _scroll: TouchScroll
var _list: VBoxContainer
var _empty: Label
var _keys: Dictionary[String, Button] = {}
var _call: Button
var _delete: Button
var _rows: Array[CheatRow] = []
var _tone: AudioStreamPlayer
var _typed: String = ""
var _open: bool = false
var _busy: bool = false
## The home screen (G-1453): the page, its apps, its two read-only lines and the HOME key.
var home: VBoxContainer
var apps: Dictionary[String, Button] = {}
var money_label: Label
var weather_label: Label
var home_button: Button
var _pad: GridContainer
var _screen: PanelContainer


func _init() -> void:
	name = "PhoneDialer"
	layer = 9  # above the pause menu (8)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.get_theme()
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	var margin := SafeAreaMargin.new()
	margin.name = "Safe"
	margin.gutter = GUTTER
	_root.add_child(margin)
	_row = HBoxContainer.new()
	_row.name = "Row"
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 12)
	margin.add_child(_row)
	_build_hints()
	_build_phone()
	_tone = AudioStreamPlayer.new()
	_tone.name = "Tone"
	_tone.bus = &"UI"
	add_child(_tone)


func _ready() -> void:
	Tr.bus.changed.connect(_relabel)


func _build_hints() -> void:
	_hints = VBoxContainer.new()
	_hints.name = "Hints"
	_hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hints.visible = false
	_row.add_child(_hints)
	var tip := UiTheme.label("", 14, UiTheme.TEXT_DIM)
	tip.name = "Tip"
	Tr.bind(tip, "cheat.tip")
	_hints.add_child(tip)
	_scroll = UiTheme.touch_scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hints.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list)
	_empty = UiTheme.label("", 14, UiTheme.TEXT_DIM)
	_empty.name = "Empty"
	Tr.bind(_empty, "cheat.no_results")
	_empty.visible = false
	_hints.add_child(_empty)


## The phone: a dark rounded body, a speaker slot, the screen with the number, the keypad.
func _build_phone() -> void:
	var body := PanelContainer.new()
	body.name = "Phone"
	body.custom_minimum_size = Vector2(PHONE_WIDTH, 0)
	body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var shell := UiTheme.glass_box(Color(0.07, 0.08, 0.1, 0.97), Color(0.55, 0.57, 0.62, 0.9), 26)
	shell.set_border_width_all(3)
	shell.content_margin_left = 12
	shell.content_margin_right = 12
	shell.content_margin_top = 8
	shell.content_margin_bottom = 10
	body.add_theme_stylebox_override("panel", shell)
	_row.add_child(body)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	body.add_child(column)
	var slot := ColorRect.new()
	slot.name = "Speaker"
	slot.color = Color(0.25, 0.27, 0.31)
	slot.custom_minimum_size = Vector2(54, 4)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(slot)
	var screen := PanelContainer.new()
	screen.name = "Screen"
	var glass := UiTheme.glass_box(Color(0.03, 0.08, 0.08, 1.0), Color(0.2, 0.3, 0.3, 0.8), 10)
	glass.content_margin_left = 10
	glass.content_margin_right = 10
	glass.content_margin_top = 4
	glass.content_margin_bottom = 4
	screen.add_theme_stylebox_override("panel", glass)
	column.add_child(screen)
	_screen = screen
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	screen.add_child(lines)
	_display = UiTheme.label("", 26, Color(0.72, 1.0, 0.86))
	_display.name = "Display"
	_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_display.custom_minimum_size.y = 36
	_display.clip_text = true
	lines.add_child(_display)
	_status = UiTheme.label("", 12, Color(0.55, 0.75, 0.7))
	_status.name = "Status"
	_status.custom_minimum_size.y = 18
	_status.clip_text = true
	lines.add_child(_status)
	var pad := GridContainer.new()
	pad.name = "Keypad"
	pad.columns = 3
	pad.add_theme_constant_override("h_separation", KEY_GAP)
	pad.add_theme_constant_override("v_separation", KEY_GAP)
	column.add_child(pad)
	_pad = pad
	for k in KEYS:
		var b := UiTheme.button(k + ("\n" + str(CheatMatcher.LETTERS[k]) if CheatMatcher.LETTERS.has(k) else ""))
		b.name = "Key" + ("Star" if k == "*" else ("Hash" if k == "#" else k))
		b.custom_minimum_size = Vector2(28, UiTheme.MIN_TARGET)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		b.focus_mode = Control.FOCUS_NONE
		UiTheme.style_glass(b, false, 0.0, 12)
		b.pressed.connect(press.bind(k))
		pad.add_child(b)
		_keys[k] = b
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", KEY_GAP)
	column.add_child(bottom)
	_call = _action("Call", "cheat.call", true)
	_call.pressed.connect(call_number)
	bottom.add_child(_call)
	_delete = _action("Delete", "cheat.delete", false)
	_delete.pressed.connect(delete_last)
	bottom.add_child(_delete)
	home_button = _action("Home", "phone.home", false)
	home_button.pressed.connect(show_home)
	bottom.add_child(home_button)
	var hang := _action("HangUp", "cheat.hangup", false)
	# Four keys share the row (HOME joined, G-1453): the short DEL gives HANG UP some of its width.
	_delete.size_flags_stretch_ratio = 0.85
	hang.size_flags_stretch_ratio = 1.25
	hang.pressed.connect(close)
	bottom.add_child(hang)
	_build_home(column, screen.get_index() + 1)


## The home screen (G-1453): money, the clock and the weather, then the apps two to a row. Hidden
## until HOME; it takes the keypad's place in the phone.
func _build_home(column: VBoxContainer, at: int) -> void:
	home = VBoxContainer.new()
	home.name = "HomeScreen"
	home.add_theme_constant_override("separation", 4)
	home.visible = false
	column.add_child(home)
	column.move_child(home, at)
	money_label = UiTheme.label("", 14, Color(0.72, 1.0, 0.86))
	money_label.name = "Money"
	home.add_child(money_label)
	weather_label = UiTheme.label("", 12, Color(0.55, 0.75, 0.7))
	weather_label.name = "Weather"
	weather_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	home.add_child(weather_label)
	var grid := GridContainer.new()
	grid.name = "Apps"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", KEY_GAP)
	grid.add_theme_constant_override("v_separation", KEY_GAP)
	home.add_child(grid)
	for a in APPS:
		var id := str(a["id"])
		var b := _action("App_%s" % id, str(a["key"]), id == "cheats")
		b.pressed.connect(choose_app.bind(id))
		grid.add_child(b)
		apps[id] = b


func _action(node_name: String, key: String, primary: bool) -> Button:
	var b := UiTheme.button("")
	b.name = node_name
	Tr.bind(b, key)
	b.custom_minimum_size = Vector2(28, UiTheme.MIN_TARGET)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	b.focus_mode = Control.FOCUS_NONE
	UiTheme.style_glass(b, primary, 0.0, 12)
	return b


# --- Use ------------------------------------------------------------------------------------------

## Gives the phone the cheats it can reach and the settings it reads; call once.
func setup(cheat_runner: CheatRunner) -> void:
	runner = cheat_runner
	state = cheat_runner.state
	for e in runner.table.entries:
		var row := CheatRow.new()
		row.show_entry(e, runner.available(e))
		row.pressed.connect(set_dialed.bind(e.number))
		_list.add_child(row)
		_rows.append(row)
	state.changed.connect(_show_hints)
	_show_hints()


## `with_list` (Settings' Cheat codes row): the list of every cheat shows beside the keypad this
## time, whatever "Show cheat hints" says.
func open(with_list: bool = false) -> void:
	if _open:
		return
	_listed = with_list
	_open = true
	_busy = false
	_typed = ""
	_root.visible = true
	show_keypad()
	_show_hints()
	_refresh()
	_set_status("")
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_busy = false
	_root.visible = false
	closed.emit()


func is_open() -> bool:
	return _open


func is_busy() -> bool:
	return _busy


## HOME (G-1453): the apps in the keypad's place; the number screen, the hints, CALL and DEL step aside.
func show_home() -> void:
	if _busy:
		return
	home.visible = true
	_screen.visible = false
	_pad.visible = false
	_call.visible = false
	_delete.visible = false
	home_button.visible = false
	_hints.visible = false


## Back to the keypad (CHEATS on the home screen, and every time the phone opens).
func show_keypad() -> void:
	home.visible = false
	_screen.visible = true
	_pad.visible = true
	_call.visible = true
	_delete.visible = true
	home_button.visible = true
	_show_hints()


func is_home() -> bool:
	return _open and home.visible


## The home screen's read-only lines, already worded by the app.
func set_info(money: String, weather: String) -> void:
	money_label.text = money
	weather_label.text = weather


## Tap a home-screen app (tests call it too). CHEATS goes back to the keypad; the rest close the
## phone and ask the app for their screen.
func choose_app(id: String) -> void:
	if id == "cheats":
		show_keypad()
		return
	close()
	app_chosen.emit(id)


## What is on the display.
func typed() -> String:
	return _typed


func status_text() -> String:
	return _status.text


func hints_visible() -> bool:
	return _hints.visible


## A key: a digit, `*` or `#`.
func press(k: String) -> void:
	if _busy or _typed.length() >= MAX_CHARS:
		return
	_typed += k
	_play(PhoneTones.key(), 0.0)
	_refresh()


func delete_last() -> void:
	if _busy or _typed == "":
		return
	_typed = _typed.left(_typed.length() - 1)
	_refresh()


## Puts a whole number on the display (a tapped hint, tests).
func set_dialed(number: String) -> void:
	if _busy:
		return
	_typed = number.left(MAX_CHARS)
	_refresh()


## CALL: rings, then the cheat the number reaches runs, or "not in service".
func call_number() -> void:
	if _busy or runner == null or CheatMatcher.digits_of(_typed) == "":
		return
	_busy = true
	_set_status(Tr.t("cheat.calling"))
	_play(PhoneTones.ring(), 0.0)
	if ring_seconds > 0.0:
		await get_tree().create_timer(ring_seconds, true).timeout
	if not _open:
		_busy = false
		return
	var result := runner.dial(_typed)
	_busy = false
	if result.ok():
		_play(PhoneTones.answered(), 0.0)
		_typed = ""
		_refresh()
		_set_status(Tr.t("cheat.activated"))
	else:
		_play(PhoneTones.not_in_service(), 0.0)
		_set_status(Tr.t(result.message_key))
	executed.emit(result)


func _play(stream: AudioStream, from: float) -> void:
	if not Sound.enabled:
		return
	_tone.stream = stream
	_tone.play(from)


func _refresh() -> void:
	_display.text = _typed if _typed != "" else Tr.t("cheat.field_hint")
	_display.modulate.a = 1.0 if _typed != "" else 0.4
	if _hints.visible:
		_filter()


func _set_status(text: String) -> void:
	_status.text = text


func _show_hints() -> void:
	if state == null:
		return
	_hints.visible = (state.hints or _listed) and not home.visible
	_filter()


## The hints that start like what is dialled (an empty display shows all).
func _filter() -> void:
	var d := CheatMatcher.digits_of(_typed)
	var shown := 0
	for row in _rows:
		var ok := d == ""
		if not ok:
			for digits in row.entry.dial_digits():
				if digits.begins_with(d):
					ok = true
		row.visible = ok
		shown += 1 if ok else 0
	_empty.visible = shown == 0


func _relabel() -> void:
	if runner != null:
		for row in _rows:
			row.show_entry(row.entry, runner.available(row.entry))


## A hardware keyboard dials too: digits, and letters as their keypad digit (typing WANTED5 dials
## 9268335); Backspace deletes and Enter calls.
func _input(event: InputEvent) -> void:
	if not _open or home.visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_BACKSPACE:
		delete_last()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		call_number()
	elif key.unicode > 0:
		var ch := char(key.unicode).to_upper()
		var digit := ch if (ch >= "0" and ch <= "9") else str(CheatMatcher.KEYPAD.get(ch, ""))
		if digit == "":
			return
		press(digit)
	else:
		return
	get_viewport().set_input_as_handled()
