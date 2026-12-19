class_name DrivingControls
extends Control
## Touch driving controls, scheme A "wheel" (chennai-game-design §3, input-systems; decisions
## G-78, G-174, restyled in G-575 from the owner-approved Marina controls prototype): slide-to-steer
## anywhere on the left (a ring with a knob shows where the thumb landed), a tall GAS pedal under
## the right thumb, a wider BRAKE beside it ("hold to reverse" under it), the D/R gear pill above
## BRAKE, HORN straight above GAS (SIREN on the ambulance and police car), a small handbrake left
## of BRAKE, GET OUT top-right (a labelled pill), speed and gear bottom-centre as a readout. Dark
## dashboard plates (`PlateStyle`): amber rim for go (GAS), coral for stop (BRAKE, the handbrake),
## white for the rest. No steering slider and no P / N chips; the gear pill is D and R only. Each
## control appears only while driving; GET IN is the ACTION button on foot (`ActionContext`).
## Sizes and the left-handed mirror come from `ControlsLayout` (UI units at the 915x412 base).
##
## It knows nothing of vehicles: the composition root (`DrivingWiring`) reads `gas_held()`,
## `brake_held()`, `handbrake_held()`, `steer_value()`, listens to the signals and pushes the mode,
## readout, gear and reverse state in (AGENTS.md: `ui` gets its data from `app`).
signal exit_pressed
signal horn_pressed
## The gear pill was tapped: "D" or "R" is wanted.
signal gear_requested(gear: String)
## CAMERA was tapped (G-605): the wiring cycles the view and says which with `show_toast`.
signal camera_pressed
## A driving control was pressed and ticked the vibration (G-607, "vibrate on press").
signal pressed_tick

## The gear toast over the read-out: its size and the gap under it.
const TOAST_SIZE := Vector2(300.0, 32.0)
const TOAST_GAP := 8.0
const GUTTER := 16.0
## The GET OUT pill is drawn this far inside its hit area (96 x 40 to the eye in 104 x 48).
const EXIT_INSET := 4.0

## The preferences it follows; may be swapped at any time (tests, a new profile).
var settings: ControlSettings = ControlSettings.shared():
	set(value):
		if settings != null and settings.changed.is_connected(_place):
			settings.changed.disconnect(_place)
		settings = value
		if is_node_ready():
			settings.changed.connect(_place)
			_place()
var steer_pad: SteerZone
var gas: HoldButton
var brake: HoldButton
var horn: HoldButton
var exit_button: HoldButton
## The small handbrake left of BRAKE and the D/R pill above it.
var handbrake: HoldButton
var gear_pill: GearPill
## G-605: CAMERA under GET OUT. G-607: the arrow steering scheme's two buttons.
var camera_button: HoldButton
## Held to glance back (the owner's bug report, 1 Dec 2026: no touch LOOK BACK), under CAMERA.
var look_button: HoldButton
var steer_left: HoldButton
var steer_right: HoldButton
var readout: Label
## The driven vehicle's body health along the bottom of the read-out (G-990).
var health_bar: VehicleHealthBar
var toast_label: Label
var brake_hint: Label

var _area: Control
var _mode: StringName = &"foot"
var _toast_time := 0.0
var _horn_key := "ctl.horn"
var _reversing := false


func _init() -> void:
	name = "DrivingControls"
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
	steer_pad = SteerZone.new()
	steer_pad.name = "Steer"
	_area.add_child(steer_pad)
	gas = _button("ctl.gas", "Gas", 14)
	gas.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.GO)
	_area.add_child(gas)
	brake = _button("ctl.brake", "Brake", 14)
	brake.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.STOP)
	_area.add_child(brake)
	handbrake = _button("ctl.handbrake", "Handbrake", 14)
	handbrake.dress(HoldButton.Look.ROUND, PlateStyle.Tone.STOP, &"", false, 2.0)
	Tr.bind(handbrake, "ctl.handbrake_tip", null, false, &"tooltip_text")
	_area.add_child(handbrake)
	gear_pill = GearPill.new()
	gear_pill.gear_requested.connect(func(g: String) -> void: gear_requested.emit(g))
	_area.add_child(gear_pill)
	brake_hint = UiTheme.label("", 11, UiTheme.TEXT)
	Tr.bind(brake_hint, "ctl.hold_reverse", null, true)
	brake_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	brake_hint.add_theme_constant_override("outline_size", 3)
	brake_hint.name = "ReverseHint"
	brake_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brake_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Under the circle, in the strip below the pedals (DRIVE_BOTTOM), not inside it.
	# Centred on the pedal and growing both ways, so a longer Tamil line stays under it.
	brake_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	brake_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	brake_hint.offset_left = 0.0
	brake_hint.offset_right = 0.0
	brake_hint.offset_top = 1.0
	brake_hint.offset_bottom = 17.0
	brake.add_child(brake_hint)
	horn = _button("ctl.horn", "Horn", 12)
	horn.dress(HoldButton.Look.ROUND, PlateStyle.Tone.NEUTRAL, UiIcons.HORN, true, 3.0)
	_area.add_child(horn)
	# GET OUT (G-494): the words, not a bare icon (the owner did not find the round X), on a pill,
	# top-right beside PAUSE; G-575 adds the prototype's door icon before the words.
	exit_button = _button("ctl.get_out", "Exit", 15)
	Tr.bind(exit_button, "ctl.exit_tip", null, false, &"tooltip_text")
	exit_button.dress(HoldButton.Look.PILL, PlateStyle.Tone.NEUTRAL, UiIcons.DOOR, false, EXIT_INSET)
	_area.add_child(exit_button)
	readout = UiTheme.label("", 18)
	readout.name = "Readout"
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := UiTheme.glass_plate(0.5, UiTheme.ROUND)
	panel.bg_color = PlateStyle.PLATE
	panel.border_color = PlateStyle.RIM
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 6
	panel.shadow_offset = Vector2(0, 3)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 4
	panel.content_margin_bottom = 4
	readout.add_theme_stylebox_override("normal", panel)
	_area.add_child(readout)
	health_bar = VehicleHealthBar.new()
	readout.add_child(health_bar)
	toast_label = UiTheme.label("", 16)
	toast_label.name = "Toast"
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.add_theme_stylebox_override("normal", panel)
	toast_label.visible = false
	_area.add_child(toast_label)
	camera_button = _button("ctl.camera", "Camera", 12)
	camera_button.dress(HoldButton.Look.ROUND, PlateStyle.Tone.NEUTRAL, UiIcons.CAMERA, true, 2.0)
	Tr.bind(camera_button, "ctl.camera_tip", null, false, &"tooltip_text")
	camera_button.pressed_down.connect(func() -> void: camera_pressed.emit())
	_area.add_child(camera_button)
	look_button = _button("ctl.look", "Look", 12)
	look_button.dress(HoldButton.Look.ROUND, PlateStyle.Tone.NEUTRAL, UiIcons.LOOK, true, 2.0)
	Tr.bind(look_button, "ctl.look_tip", null, false, &"tooltip_text")
	_area.add_child(look_button)
	steer_left = _button("ctl.steer_left", "SteerLeft", 12)
	steer_left.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.NEUTRAL, UiIcons.LEFT, true)
	_area.add_child(steer_left)
	steer_right = _button("ctl.steer_right", "SteerRight", 12)
	steer_right.dress(HoldButton.Look.PEDAL, PlateStyle.Tone.NEUTRAL, UiIcons.RIGHT, true)
	_area.add_child(steer_right)
	for b: HoldButton in [gas, brake, handbrake, horn, exit_button, camera_button, look_button, steer_left, steer_right]:
		b.pressed_down.connect(_tick)
	gear_pill.gear_requested.connect(func(_g: String) -> void: _tick())
	exit_button.pressed_down.connect(func() -> void: exit_pressed.emit())
	horn.pressed_down.connect(func() -> void: horn_pressed.emit())
	_area.resized.connect(_place)
	set_mode(&"foot")


## `settings` may be replaced (tests) until the controls enter the tree.
func _ready() -> void:
	settings.changed.connect(_place)
	DeviceTracker.shared().changed.connect(_on_device)
	_place()
	_on_device(DeviceTracker.shared().current)


func _exit_tree() -> void:
	if settings != null and settings.changed.is_connected(_place):
		settings.changed.disconnect(_place)
	var tracker := DeviceTracker.shared()
	if tracker.changed.is_connected(_on_device):
		tracker.changed.disconnect(_on_device)


## Lays every control out from `ControlsLayout.driving` (also when the settings change).
func _place() -> void:
	var r := ControlsLayout.driving(_area.size, settings)
	for pair: Array in [[gas, &"gas"], [brake, &"brake"], [handbrake, &"handbrake"], [horn, &"horn"], [exit_button, &"exit"], [readout, &"readout"]]:
		var c := pair[0] as Control
		var rect: Rect2 = r[pair[1]]
		c.position = rect.position
		c.size = rect.size
	# The gear toast sits just over the speed read-out: the top row is the minimap's while driving
	# (G-608), and a toast there covered it.
	var read: Rect2 = r[&"readout"]
	toast_label.position = Vector2(read.get_center().x - TOAST_SIZE.x * 0.5, read.position.y - TOAST_GAP - TOAST_SIZE.y)
	toast_label.size = TOAST_SIZE
	var zone: Rect2 = r[&"steer_zone"]
	steer_pad.position = zone.position
	steer_pad.size = zone.size
	steer_pad.rest = Rect2((r[&"steer_rest"] as Rect2).position - zone.position, (r[&"steer_rest"] as Rect2).size)
	steer_pad.queue_redraw()
	var gear_rect: Rect2 = r[&"gear"]
	gear_pill.position = gear_rect.position
	gear_pill.size = gear_rect.size
	var cam := ControlsLayout.camera(_area.size, settings)
	camera_button.position = cam.position
	camera_button.size = cam.size
	# Its least size can be a pixel wider than the rect: keep its right edge on the rect's.
	camera_button.position.x = cam.end.x - camera_button.size.x
	var lk := ControlsLayout.look(_area.size, settings)
	look_button.position = lk.position
	look_button.size = lk.size
	look_button.position.x = lk.end.x - look_button.size.x
	# G-607: the steering scheme, its sensitivity, and the optional handbrake and D/R pill.
	steer_pad.scheme = settings.scheme
	steer_pad.state.sensitivity = settings.steer_sensitivity
	var arrows := r.has(&"steer_a")
	if arrows:
		var a: Rect2 = r[&"steer_a"]
		var b: Rect2 = r[&"steer_b"]
		var left_r := a if a.position.x < b.position.x else b
		var right_r := b if a.position.x < b.position.x else a
		steer_left.position = left_r.position
		steer_left.size = left_r.size
		steer_right.position = right_r.position
		steer_right.size = right_r.size
	_apply_visibility()
	for b: HoldButton in [gas, brake, handbrake, horn, exit_button, camera_button, look_button, steer_left, steer_right]:
		b.fit_text()
	_apply_opacity()


## Which driving pieces show: all only while driving; the handbrake, the D/R pill and the arrows
## also follow the Controls tab (G-607).
func _apply_visibility() -> void:
	var drive := _mode == &"driving"
	# The flood boat (`BoatWiring.MODE`) steers with the same pad, gas, brake and GET OUT.
	var boat := _mode == &"boating"
	for c: Control in [steer_pad, gas, brake, horn, exit_button, readout, camera_button, look_button]:
		c.visible = drive or (boat and (c == steer_pad or c == gas or c == brake or c == exit_button or c == readout))
	handbrake.visible = drive and settings.handbrake_button
	gear_pill.visible = drive and settings.reverse_mode != ControlSettings.REVERSE_HOLD
	_show_brake_hint()
	var arrows := settings.scheme == ControlSettings.SCHEME_ARROWS
	steer_left.visible = (drive or boat) and arrows
	steer_right.visible = (drive or boat) and arrows


func _apply_opacity() -> void:
	for c: Control in [gas, brake, handbrake, horn, exit_button, gear_pill, camera_button, look_button, steer_left, steer_right]:
		c.modulate.a = settings.opacity


func _on_device(device: DeviceTracker.Device) -> void:
	if gas == null:
		return
	handbrake.hint = DeviceTracker.glyph(&"handbrake", device)
	gear_pill.hint = DeviceTracker.glyph(&"gear", device)
	gear_pill.queue_redraw()
	gas.hint = DeviceTracker.glyph(&"gas", device)
	brake.hint = DeviceTracker.glyph(&"brake", device)
	horn.hint = DeviceTracker.glyph(&"horn", device)
	exit_button.hint = DeviceTracker.glyph(&"exit", device)
	camera_button.hint = DeviceTracker.glyph(&"camera", device)
	look_button.hint = DeviceTracker.glyph(&"look_back", device)
	# Drawn button badges in the pad's family or keycaps (G-1233), from the player's layout.
	var fam := DeviceTracker.shared().family(device)
	for pair: Array in [[handbrake, &"handbrake"], [gas, &"gas"], [brake, &"brake"], [horn, &"horn"], [exit_button, &"exit"], [camera_button, &"camera"], [look_button, &"look_back"]]:
		(pair[0] as HoldButton).set_hint_glyph(DeviceTracker.glyph_id(pair[1] as StringName, device), fam)


func _button(key: String, node_name: String, font: int) -> HoldButton:
	var b := HoldButton.new()
	b.name = node_name
	if key != "":
		Tr.bind(b, key, null, false, &"text", font)
	else:
		b.add_theme_font_size_override("font_size", font)
	return b


## A light buzz under the thumb, unless vibration is off.
func _tick() -> void:
	if not settings.haptics:
		return
	HapticsPlan.play(HapticsPlan.tick(), settings, DeviceTracker.shared().current)
	pressed_tick.emit()


func gas_held() -> bool:
	return gas.held()


func brake_held() -> bool:
	return brake.held()


## Held to glance back while driving (the owner's bug report, 1 Dec 2026).
func look_held() -> bool:
	return look_button.held()


func handbrake_held() -> bool:
	return handbrake.held() and settings.handbrake_button


func _physics_process(_dt: float) -> void:
	if steer_left != null and steer_left.visible:
		steer_pad.arrows = (1.0 if steer_right.held() else 0.0) - (1.0 if steer_left.held() else 0.0)
	elif steer_pad != null:
		steer_pad.arrows = 0.0


## The eased slide, -1..1 (`DriveInput` shapes it).
func steer_value() -> float:
	return steer_pad.value


## Which controls show: the driving set, or none. `horn_key` is the key of "HORN", or of "SIREN" on
## vehicles with one.
func set_mode(m: StringName, horn_key: String = "ctl.horn") -> void:
	_mode = m
	_apply_visibility()
	_horn_key = horn_key
	Tr.bind(horn, horn_key, null, false, &"text", 12)
	horn.icon_kind = UiIcons.SIREN if horn_key == "ctl.siren" else UiIcons.HORN
	horn.refresh()
	gear_pill.set_gear("D")
	set_reversing(false)


## Speed and gear, e.g. "42 km/h   D3" (a readout, not a control).
func set_readout(text: String) -> void:
	readout.text = text


## The driven vehicle's body: `share` 0..1 of its health, `stage` a `VehicleHealth.Stage` (as an int).
func set_vehicle_health(share: float, stage: int) -> void:
	health_bar.set_health(share, stage)


## The pill shows `g` ("D" or "R") as engaged: the vehicle's real gear, pushed in by the wiring.
func set_gear(g: String) -> void:
	gear_pill.set_gear(g)


## BRAKE shows REVERSE while the vehicle is reversing on hold.
func set_reversing(on: bool) -> void:
	_reversing = on
	Tr.bind(brake, "ctl.reverse" if on else "ctl.brake", null, false, &"text", 12 if on else 14)
	_show_brake_hint()


## "hold to reverse" only where holding BRAKE does reverse (not with "D/R only", G-607).
func _show_brake_hint() -> void:
	brake_hint.visible = not _reversing and settings.reverse_mode != ControlSettings.REVERSE_PILL


## The siren button lit while the siren is on.
func set_siren_lit(on: bool) -> void:
	horn.set_pressed_no_signal(on)
	horn.refresh()


func show_toast(text: String) -> void:
	toast_label.text = text
	toast_label.visible = true
	_toast_time = 1.6


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			toast_label.visible = false
