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
		state.drag(sd.position.x)
		queue_redraw()
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed and _finger == -2:
			_begin(-1, mb.position)
		elif not mb.pressed and _finger == -1:
			_end()
	elif mm != null and _finger == -1:
		state.drag(mm.position.x)
		queue_redraw()
	else:
		return
	accept_event()


func _begin(finger: int, at: Vector2) -> void:
	_finger = finger
	_origin = at
	state.begin(at.x)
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
	state.step(dt)
	if state.value != before:
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_end()


func _draw() -> void:
	# The ring is always there (G-575, the prototype's slide ring with a visible knob): at rest
	# where the thumb usually lands, while steering where it landed, the knob showing how far.
	var idle := _finger == -2 and not state.active
	if idle and rest.size == Vector2.ZERO:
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
