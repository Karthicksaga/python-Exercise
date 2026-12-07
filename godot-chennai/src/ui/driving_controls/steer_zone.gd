class_name SteerZone
extends Control
## Slide-to-steer, scheme A "wheel" (decision G-174): the whole left side of the screen (the right
## when left-handed) steers. Touch down anywhere (a ring shows where the thumb landed) and slide
## sideways: `SteerState.FULL_LOCK` units from the landing point is full lock, with no need to
## find the centre; lifting the thumb lets the steering ease back. The sliding is `SteerState`'s;
## this node draws the ring and feeds it fingers (touch and mouse). Buttons placed over it take
## their own touches first.

var state := SteerState.new()
var _finger: int = -2
var _origin: Vector2 = Vector2.ZERO
## Where the idle hint is drawn (local), set by the layout.
var rest: Rect2 = Rect2()
## The ring's radius when no rest area was set.
const RING_RADIUS := 83.0
## The steering wheel scheme (G-607): turning the wheel this far round its hub is full lock.
const WHEEL_LOCK := 1.9199  # 110 degrees

## `ControlSettings.SCHEME_*`: the slide ring (default), the steering wheel, or the arrows (two
## buttons outside this zone feed `arrows`; the zone then takes no touches).
var scheme: StringName = ControlSettings.SCHEME_RING:
	set(value):
		scheme = value
		mouse_filter = Control.MOUSE_FILTER_IGNORE if value == ControlSettings.SCHEME_ARROWS else Control.MOUSE_FILTER_STOP
		_end()
## Arrows: -1 left held, 1 right held, 0 none.
var arrows: float = 0.0
## The wheel's turn from where the thumb took it, radians (accumulated, so it can pass 180°).
var _wheel_turn: float = 0.0
var _wheel_last: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## The eased steering, -1..1.
var value: float:
	get:
		return state.value


func _gui_input(event: InputEvent) -> void:
	var st := event as InputEventScreenTouch
	var sd := event as InputEventScreenDrag
	var mb := event as InputEventMouseButton
	var mm := event as InputEventMouseMotion
	if st != null:
		if st.pressed and _finger == -2:
			_begin(st.index, st.position)
		elif not st.pressed and st.index == _finger:
			_end()
	elif sd != null and sd.index == _finger:
		_drag(sd.position)
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.device != InputEvent.DEVICE_ID_EMULATION:
		if mb.pressed and _finger == -2:
			_begin(-1, mb.position)
		elif not mb.pressed and _finger == -1:
			_end()
	elif mm != null and _finger == -1 and mm.device != InputEvent.DEVICE_ID_EMULATION:
		_drag(mm.position)
	else:
		return
	accept_event()


func _begin(finger: int, at: Vector2) -> void:
	_finger = finger
	_origin = at
	state.begin(at.x)
	_wheel_turn = 0.0
	_wheel_last = (at - _hub()).angle()
	queue_redraw()


## The wheel's centre (local): its resting place.
func _hub() -> Vector2:
	return rest.get_center() if rest.size != Vector2.ZERO else size * 0.5


## A finger moved: the ring slides sideways; the wheel turns round its hub (the angle walked
## round the hub, as a slide of the same share of full lock, so both ease the same way).
func _drag(at: Vector2) -> void:
	if scheme == ControlSettings.SCHEME_STEERING_WHEEL:
		var a := (at - _hub()).angle()
		if (at - _hub()).length() > 6.0:
			_wheel_turn += wrapf(a - _wheel_last, -PI, PI)
			_wheel_last = a
		# `drag` applies the sensitivity and clamps to full lock.
		state.drag(state.origin_x + _wheel_turn / WHEEL_LOCK * SteerState.FULL_LOCK)
	else:
		state.drag(at.x)
	queue_redraw()


func _end() -> void:
	_finger = -2
	state.end()
	queue_redraw()


## Tests and scripted demos: hold the steering at `v` (-1 to 1); 0 releases.
func hold(v: float) -> void:
	state.hold(v)
	if v == 0.0:
		_finger = -2
	queue_redraw()


func _physics_process(dt: float) -> void:
	var before := state.value
	if scheme == ControlSettings.SCHEME_ARROWS and _finger == -2:
		state.active = arrows != 0.0
		state.raw = clampf(arrows, -1.0, 1.0)
	# The arrows are on or off: the sensitivity sets how fast the steering follows them.
	state.step(dt * state.sensitivity if scheme == ControlSettings.SCHEME_ARROWS else dt)
	if state.value != before:
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_end()


func _draw() -> void:
	# The ring is always there (G-575, the prototype's slide ring with a visible knob): at rest
	# where the thumb usually lands, while steering where it landed, the knob showing how far.
	var idle := _finger == -2 and not state.active
	if scheme == ControlSettings.SCHEME_ARROWS or (idle and rest.size == Vector2.ZERO):
		return
	if scheme == ControlSettings.SCHEME_STEERING_WHEEL:
		_draw_wheel(idle)
		return
	var ring_c := _origin
	if _finger == -2:
		ring_c = rest.get_center() if rest.size != Vector2.ZERO else size * 0.5
	var radius := RING_RADIUS if rest.size == Vector2.ZERO else minf(rest.size.x, rest.size.y) * 0.5
	var a := 1.0 if not idle else 0.8
	draw_circle(ring_c, radius, Color(0.04, 0.055, 0.086, 0.22 * a))
	draw_arc(ring_c, radius - 1.0, 0.0, TAU, 64, Color(1, 1, 1, 0.45 * a), 2.0, true)
	# The dashed inner ring.
	var inner := radius * 0.72
	for i in 24:
		var from := TAU * float(i) / 24.0
		draw_arc(ring_c, inner, from, from + TAU / 48.0, 4, Color(1, 1, 1, 0.25 * a), 1.5, true)
	# The knob: a small plate with an amber rim, travelling with the steering.
	var knob_c := ring_c + Vector2(state.value * radius * 0.55, 0.0)
	var kr := radius * 0.28
	PlateStyle.draw_plate(self, Rect2(knob_c - Vector2.ONE * kr, Vector2.ONE * kr * 2.0), Vector4.ONE * kr, PlateStyle.Tone.GO, false)


## The steering wheel: a rim, three spokes and an amber top mark, turned by the steering.
func _draw_wheel(idle: bool) -> void:
	var c := _hub()
	var radius := RING_RADIUS if rest.size == Vector2.ZERO else minf(rest.size.x, rest.size.y) * 0.5
	var a := 1.0 if not idle else 0.8
	var turn := state.value * WHEEL_LOCK
	draw_circle(c, radius, Color(0.04, 0.055, 0.086, 0.3 * a))
	draw_arc(c, radius - 6.0, 0.0, TAU, 64, Color(1, 1, 1, 0.75 * a), 10.0, true)
	draw_arc(c, radius - 6.0, -PI / 2.0 + turn - 0.16, -PI / 2.0 + turn + 0.16, 8, Color(UiTheme.AMBER, a), 12.0, true)
	for spoke: float in [0.0, PI * 0.5, PI]:
		var d := Vector2.from_angle(spoke + turn)
		draw_line(c + d * radius * 0.2, c + d * (radius - 10.0), Color(1, 1, 1, 0.6 * a), 6.0, true)
	draw_circle(c, radius * 0.2, Color(0.04, 0.055, 0.086, 0.85 * a))
	draw_arc(c, radius * 0.2, 0.0, TAU, 24, Color(1, 1, 1, 0.6 * a), 2.0, true)
