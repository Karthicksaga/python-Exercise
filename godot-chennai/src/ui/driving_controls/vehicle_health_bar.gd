class_name VehicleHealthBar
extends Control
## The driven vehicle's body health (G-990): a thin bar along the bottom of the speed read-out
## plate, no extra control or text. Green while sound, amber from smoking, coral and pulsing while
## the bonnet burns (the toast says "get out"). It knows nothing of vehicles: `DrivingControls`
## passes the share (0..1) and the stage (`VehicleHealth.Stage` as an int) in.

const HEIGHT := 4.0
const INSET := 12.0
const BOTTOM := 3.0
const SOUND := Color(0.55, 0.8, 0.45)
const WARN := Color(1.0, 0.718, 0.012)
const FIRE := Color(0.95, 0.36, 0.26)
const BACK := Color(0, 0, 0, 0.45)

var share: float = 1.0
var stage: int = 0
var _pulse: float = 0.0


func _init() -> void:
	name = "HealthBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_health(s: float, st: int) -> void:
	var s2 := clampf(s, 0.0, 1.0)
	if is_equal_approx(s2, share) and st == stage:
		return
	share = s2
	stage = st
	set_process(stage >= 3)
	if stage < 3:
		_pulse = 0.0
	queue_redraw()


## The bar's colour for a stage (tests).
static func colour_of(st: int) -> Color:
	if st >= 3:
		return FIRE
	if st >= 2:
		return WARN
	return SOUND


func bar_rect() -> Rect2:
	return Rect2(INSET, size.y - BOTTOM - HEIGHT, maxf(0.0, size.x - 2.0 * INSET), HEIGHT)


func _process(delta: float) -> void:
	_pulse += delta
	queue_redraw()


func _draw() -> void:
	var r := bar_rect()
	if r.size.x <= 0.0:
		return
	draw_rect(r, BACK)
	var c := colour_of(stage)
	if stage >= 3:
		c.a = 0.55 + 0.45 * absf(sin(_pulse * 6.0))
	draw_rect(Rect2(r.position, Vector2(r.size.x * share, r.size.y)), c)
