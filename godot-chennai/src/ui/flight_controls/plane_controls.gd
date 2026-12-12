class_name PlaneControls
extends Control
## Touch controls for flying the aeroplane (G-2310; chennai-game-design §3). Same places as the approved
## driving set (`ControlsLayout.driving`), like `FlightControls`, so nothing new crowds the HUD and the
## left-handed mirror and size settings carry over:
## - the stick (`FlightStick`) in the steering zone: up pushes the nose down, down pulls it up
##   (`pitch_value()`), left/right bank; on the ground right/left steers the nose wheel (`rudder_value()`);
## - THROTTLE + (where GAS is) and - (where BRAKE is): held to raise and lower the throttle, which stays
##   where it was left (`throttle` 0..1, a bar in the read-out);
## - FLAPS above THROTTLE+ (tap: 0, 1, 2, 0), GEAR above THROTTLE- (tap), WHEEL BRAKE where the
##   handbrake is (held), GET OUT in the corner cluster once it stands still on the ground;
## - a read-out (speed, height, throttle, flaps) bottom middle.
## It knows nothing of aeroplanes: `PlaneWiring` reads the values, listens to the signals and pushes the
## read-out, `set_can_exit`, `set_flaps_label` and `set_gear_down` in.

signal exit_pressed
signal flaps_pressed
signal gear_pressed
## The tower request offered now (`set_radio`).
signal radio_pressed

const GUTTER := 16.0
const EXIT_INSET := 4.0
## Throttle change while a button is held, per second (1.0 = all of it).
const THROTTLE_RATE := 0.35

var settings: ControlSettings = ControlSettings.shared()
var stick: FlightStick
var throttle_up: HoldButton
var throttle_down: HoldButton
var flaps_button: HoldButton
var gear_button: HoldButton
var radio_button: HoldButton
var brake_button: HoldButton
var exit_button: HoldButton
var readout: Label
## 0..1, kept between presses.
var throttle := 0.0
var _area: Control
var _can_exit := false


func _init() -> void:
	name = "PlaneControls"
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
	throttle_up = _button("plane.throttle_up", "ThrottleUp", 13)
	throttle_up.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.GO)
	_area.add_child(throttle_up)
	throttle_down = _button("plane.throttle_down", "ThrottleDown", 13)
	throttle_down.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.STOP)
	_area.add_child(throttle_down)
	flaps_button = _button("plane.flaps", "Flaps", 13)
	flaps_button.dress(HoldButton.Look.PILL, PlateStyle.Tone.NEUTRAL)
	flaps_button.pressed_down.connect(func() -> void: flaps_pressed.emit())
	_area.add_child(flaps_button)
	gear_button = _button("plane.gear", "Gear", 13)
	gear_button.dress(HoldButton.Look.PILL, PlateStyle.Tone.NEUTRAL)
	gear_button.pressed_down.connect(func() -> void: gear_pressed.emit())
	_area.add_child(gear_button)
	radio_button = _button("plane.radio", "Radio", 13)
	radio_button.dress(HoldButton.Look.PILL, PlateStyle.Tone.NEUTRAL)
	radio_button.pressed_down.connect(func() -> void: radio_pressed.emit())
	radio_button.visible = false
	_area.add_child(radio_button)
	brake_button = _button("plane.wheel_brake", "WheelBrake", 12)
	brake_button.dress(HoldButton.Look.ROUND, PlateStyle.Tone.STOP)
	_area.add_child(brake_button)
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
	readout = UiTheme.label("", 16)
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
	for pair: Array in [[throttle_up, &"gas"], [throttle_down, &"brake"], [flaps_button, &"horn"], [gear_button, &"gear"], [brake_button, &"handbrake"], [exit_button, &"exit"], [readout, &"readout"]]:
		var c := pair[0] as Control
		var rect: Rect2 = r[pair[1]]
		c.position = rect.position
		c.size = rect.size
	# The read-out sits bottom middle; where the right-hand cluster (pedals, gear, flaps, wheel brake) reaches
	# it (the smallest screens), it moves left of that cluster, 8 px clear.
	var left_edge := INF
	for b: HoldButton in [throttle_down, throttle_up, brake_button, gear_button, flaps_button]:
		if Rect2(readout.position, readout.size).grow(4.0).intersects(Rect2(b.position, b.size).grow(4.0)):
			left_edge = minf(left_edge, b.position.x)
	if left_edge != INF:
		readout.position.x = left_edge - 8.0 - readout.size.x
		# Several buttons stack above one another: the left-most of the whole cluster counts.
		for b: HoldButton in [brake_button, gear_button]:
			if Rect2(readout.position, readout.size).grow(4.0).intersects(Rect2(b.position, b.size).grow(4.0)):
				readout.position.x = b.position.x - 8.0 - readout.size.x
	# The tower's request sits just above the read-out.
	radio_button.size = Vector2(maxf(readout.size.x, 132.0), maxf(readout.size.y * 0.8, 36.0))
	radio_button.position = Vector2(readout.position.x + (readout.size.x - radio_button.size.x) * 0.5, readout.position.y - radio_button.size.y - 6.0)
	var zone: Rect2 = r[&"steer_zone"]
	stick.position = zone.position
	stick.size = zone.size
	stick.rest = Rect2((r[&"steer_rest"] as Rect2).position - zone.position, (r[&"steer_rest"] as Rect2).size)
	stick.queue_redraw()
	exit_button.visible = _can_exit
	for b: HoldButton in [throttle_up, throttle_down, flaps_button, gear_button, brake_button, exit_button, radio_button]:
		b.fit_text()
		b.modulate.a = settings.opacity


## Advances the throttle by the held buttons; call once per physics step. Returns the throttle.
func update_throttle(dt: float) -> float:
	if throttle_up.held():
		throttle += THROTTLE_RATE * dt
	if throttle_down.held():
		throttle -= THROTTLE_RATE * dt
	throttle = clampf(throttle, 0.0, 1.0)
	return throttle


func pitch_value() -> float:
	## Pull back (stick down) = nose up = positive.
	return -stick.value.y


func roll_value() -> float:
	return stick.value.x


func rudder_value() -> float:
	return stick.value.x


func brake_value() -> float:
	return 1.0 if brake_button.held() else 0.0


## GET OUT shows only while it stands still on the ground.
func set_can_exit(on: bool) -> void:
	if on == _can_exit:
		return
	_can_exit = on
	exit_button.visible = on


func set_readout(text: String) -> void:
	readout.text = text


func set_flaps_label(notch: int) -> void:
	flaps_button.text = Tr.t("plane.flaps_n", [notch])


func set_gear_down(down: bool) -> void:
	gear_button.text = Tr.t("plane.gear_down" if down else "plane.gear_up")


## The request the tower offers now ("TAXI", "TAKE OFF", ...), or "" for none (the button hides).
func set_radio(label: String) -> void:
	radio_button.visible = label != ""
	if label != "":
		radio_button.text = Tr.t("plane.radio", [label])
		radio_button.fit_text()
