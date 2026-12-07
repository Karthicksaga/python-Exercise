class_name ChoiceRow
extends SettingRow
## A setting with a few named values (G-1202, the Kerb Stripe settings): the setting's name on a
## plate, and beside it one chip per value (`control`, laid out by `SettingsPanel` in the same
## cell), the chosen one amber. A tap on a chip picks that value at once. The plate keeps
## `SettingRow`'s contract: `text` is the whole line ("Weather: Rain") and pressing it steps to
## the next value, so a gamepad's A on the name, the wiring and the tests all still work.
##
## The chips are not children of the plate: every button on screen is its own 48-unit target and
## none overlaps another (the layout rule the tests check). Hiding the plate hides its cell (the
## panel lays the cells out and pages them).

## Emitted after a chip picked a value (the settings panel relabels every row).
signal picked

## () -> PackedStringArray: the values' names, in the display language.
var options: Callable = Callable()
## () -> int: which value is chosen now.
var index: Callable = Callable()
## (int) -> void: choose a value.
var pick: Callable = Callable()
var chips: Array[Button] = []
## The chips, laid out beside the plate.
var control: HFlowContainer


func _init() -> void:
	super()
	control = HFlowContainer.new()
	control.name = "Chips"
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.add_theme_constant_override("h_separation", 6)
	control.add_theme_constant_override("v_separation", 6)
	custom_minimum_size.y = UiTheme.MIN_TARGET


func _shows_chip() -> bool:
	return false


func _synced_value(_parts: PackedStringArray) -> void:
	if not options.is_valid():
		return
	var names: PackedStringArray = options.call()
	while chips.size() > names.size():
		var gone: Button = chips.pop_back()
		gone.queue_free()
	while chips.size() < names.size():
		var i := chips.size()
		var b := Button.new()
		b.name = "%sOption%d" % [name, i]
		b.toggle_mode = true
		UiTheme.style_chip(b)
		b.add_theme_font_size_override("font_size", UiTheme.BODY_SIZE + 1)
		b.custom_minimum_size.x = UiTheme.MIN_TARGET
		b.pressed.connect(_on_chip.bind(i))
		control.add_child(b)
		chips.append(b)
	var chosen := int(index.call()) if index.is_valid() else -1
	for i in chips.size():
		chips[i].text = names[i]
		chips[i].set_pressed_no_signal(i == chosen)


func _on_chip(i: int) -> void:
	if pick.is_valid():
		pick.call(i)
	picked.emit()


## The next value (what a press of the plate does).
func step() -> void:
	if chips.is_empty() or not pick.is_valid():
		return
	var at := int(index.call()) if index.is_valid() else -1
	pick.call((at + 1) % chips.size())
