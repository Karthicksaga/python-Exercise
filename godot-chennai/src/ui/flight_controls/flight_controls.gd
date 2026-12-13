class_name FlightControls
extends Control
## Touch controls for flying the helicopter (decision G-1502; chennai-game-design §3). The same
## places as the approved driving set (`ControlsLayout.driving`), so nothing new crowds the HUD and
## the left-handed mirror and size settings carry over:
## - the stick (`FlightStick`) in the steering zone, its ring at rest where the steering ring rests;
## - UP (amber, where GAS is) and DOWN (coral, where BRAKE is) under the right thumb, held to climb
##   and sink; neither held: it holds its height;
## - FIRE (G-1920) above UP, where the driving set keeps HORN: held to fire the nose gun, with the
##   rounds left on its face;
## - GET OUT top-right in the corner cluster, shown only once it stands on the ground;
## - height and speed as a read-out at the bottom middle (messages go to the mission HUD's toast).
## It knows nothing of helicopters: `FlightWiring` reads `stick_value()`, `lift_value()`, listens
## to `exit_pressed` and pushes the read-out and `set_can_exit` in.

signal exit_pressed

const GUTTER := 16.0
const EXIT_INSET := 4.0

var settings: ControlSettings = ControlSettings.shared()
var stick: FlightStick
var up_button: HoldButton
var down_button: HoldButton
var exit_button: HoldButton
var fire_button: HoldButton
var ammo_label: Label
var readout: Label
var _area: Control
var _can_exit := false
var _ammo_shown := -1


func _init() -> void:
	name = "FlightControls"
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var safe := SafeAreaMargin.new()
	safe.name = "Safe"
	safe.gutter = int(GUTTER)
	add_child(safe)
	_area = Control.new()
	_area.name = "Area"
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(_area)
	stick = FlightStick.new()
	stick.name = "Stick"
	_area.add_child(stick)
	up_button = _button("flight.up", "Up", 14)
	up_button.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.GO)
	_area.add_child(up_button)
	down_button = _button("flight.down", "Down", 14)
	down_button.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.STOP)
	_area.add_child(down_button)
	fire_button = _button("ctl.fire", "Fire", 13)
	fire_button.dress(HoldButton.Look.ROUND, PlateStyle.Tone.STOP)
	_area.add_child(fire_button)
	ammo_label = UiTheme.label("", 12, UiTheme.TEXT)
	ammo_label.name = "Ammo"
	ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ammo_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	ammo_label.add_theme_constant_override("outline_size", 3)
	ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	ammo_label.offset_top = -17.0
	ammo_label.offset_bottom = -5.0
	fire_button.add_child(ammo_label)
	exit_button = _button("ctl.get_out", "Exit", 15)
	exit_button.dress(HoldButton.Look.PILL, PlateStyle.Tone.NEUTRAL, UiIcons.DOOR, false, EXIT_INSET)
	exit_button.pressed_down.connect(func() -> void: exit_pressed.emit())
	_area.add_child(exit_button)
	var panel := UiTheme.glass_plate(0.5, UiTheme.ROUND)
	panel.bg_color = PlateStyle.PLATE
	panel.border_color = PlateStyle.RIM
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 4
	panel.content_margin_bottom = 4
	readout = UiTheme.label("", 18)
	readout.name = "Readout"
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_stylebox_override("normal", panel)
	_area.add_child(readout)
	_area.resized.connect(_place)
	visible = false


func _ready() -> void:
	settings.changed.connect(_place)
	_place()


func _exit_tree() -> void:
	if settings != null and settings.changed.is_connected(_place):
		settings.changed.disconnect(_place)


func _button(key: String, node_name: String, font: int) -> HoldButton:
	var b := HoldButton.new()
	b.name = node_name
	Tr.bind(b, key, null, false, &"text", font)
	return b


## Every control from the driving layout's rects (also when the settings change).
func _place() -> void:
	var r := ControlsLayout.driving(_area.size, settings)
	for pair: Array in [[up_button, &"gas"], [down_button, &"brake"], [exit_button, &"exit"], [readout, &"readout"]]:
		var c := pair[0] as Control
		var rect: Rect2 = r[pair[1]]
		c.position = rect.position
		c.size = rect.size
	# FIRE sits above UP where HORN does, at FIRE's size, on UP's outer edge (the mirror when
	# left-handed: clear of GET OUT in the corner at 640 x 320); its word rides above the ammo count.
	var horn: Rect2 = r[&"horn"]
	var gas: Rect2 = r[&"gas"]
	var fire_side := maxf(horn.size.x, ControlsLayout.FIRE_SIZE * settings.button_scale())
	fire_button.size = Vector2(fire_side, fire_side)
	var fire_x := gas.position.x if settings.left_handed else gas.end.x - fire_side
	fire_button.position = Vector2(fire_x, horn.end.y - fire_side)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := fire_button.get_theme_stylebox(state)
		if box is StyleBoxEmpty:
			box.content_margin_bottom = fire_side * 0.22
	# On the smallest screens (640 x 320) the bottom-middle read-out would touch DOWN: it moves to
	# the left of the pedals, 8 px clear.
	for b: HoldButton in [down_button, up_button]:
		var near := Rect2(b.position, b.size).grow(4.0)
		if Rect2(readout.position, readout.size).grow(4.0).intersects(near):
			if settings.left_handed:
				readout.position.x = b.position.x + b.size.x + 8.0
			else:
				readout.position.x = b.position.x - 8.0 - readout.size.x
	var zone: Rect2 = r[&"steer_zone"]
	stick.position = zone.position
	stick.size = zone.size
	stick.rest = Rect2((r[&"steer_rest"] as Rect2).position - zone.position, (r[&"steer_rest"] as Rect2).size)
	stick.queue_redraw()
	# FIRE (the helicopter's gun, held) is above DOWN, in the D/R pill's place: the corner cluster keeps
	# clear of that one. Above UP it lay over the minimap's turn strip (G-1955).
	var gun: Rect2 = r[&"gear"]
	fire_button.position = gun.position
	fire_button.size = gun.size
	exit_button.visible = _can_exit
	for b: HoldButton in [up_button, down_button, exit_button, fire_button]:
		b.fit_text()
		b.modulate.a = settings.opacity


## Forward/back and turn, each -1..1 (x right, y forward).
func stick_value() -> Vector2:
	return stick.value


## Climb (1), sink (-1) or hold (0).
func lift_value() -> float:
	return (1.0 if up_button.held() else 0.0) - (1.0 if down_button.held() else 0.0)


## The gun is held.
func fire_value() -> bool:
	return fire_button.held()


## GET OUT shows only while it stands on the ground.
func set_can_exit(on: bool) -> void:
	if on == _can_exit:
		return
	_can_exit = on
	exit_button.visible = on


func set_readout(text: String) -> void:
	readout.text = text


## FIRE is held (the nose gun fires while it is).
func fire_held() -> bool:
	return fire_button.held()


## Rounds left, on FIRE's face.
func set_ammo(rounds: int) -> void:
	if rounds != _ammo_shown:
		_ammo_shown = rounds
		ammo_label.text = str(rounds)
