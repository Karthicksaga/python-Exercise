class_name Crosshair
extends Control
## The gun's crosshair (decision G-1031): shown while the player aims a gun, where the shot will go:
## the screen's centre (the camera's aim), or on the chest of the enemy the aim locked on to, then
## red and closed round them. Four short ticks round a dot, each with a dark outline so it reads on
## a bright sky and a dark wall alike; the ticks stand as far apart as the gun spreads (a shotgun
## wide, a pistol tight). Touch and desktop alike (no mouse cursor in play).
##
## Never takes input (`MOUSE_FILTER_IGNORE`), sits under the touch buttons, and draws only when its
## place, gap or colour change (no per-frame work while the aim holds still).

## The square it draws in, UI units (the gap is clamped inside it).
const SIZE := 96.0
const TICK := 9.0
const WIDTH := 2.0
const OUTLINE := 4.0
const GAP_MIN := 5.0
const GAP_MAX := 34.0
## The ticks ease onto a new place at this rate (1/s): a lock does not jump.
const FOLLOW := 22.0

var hostile: bool = false
var gap: float = 8.0
## Where the crosshair points, UI units (its centre).
var point: Vector2 = Vector2.ZERO
var _want: Vector2 = Vector2.ZERO
var _placed := false


func _init() -> void:
	name = "Crosshair"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(SIZE, SIZE)
	visible = false
	set_process(false)


## Show the crosshair at `screen` (UI units), the ticks `gap_px` from the centre, red when
## `on_enemy`.
func show_at(screen: Vector2, gap_px: float, on_enemy: bool) -> void:
	var g := clampf(gap_px, GAP_MIN, GAP_MAX)
	_want = screen
	if not visible or not _placed:
		point = screen
		_placed = true
		visible = true
		position = point - size * 0.5
	if absf(g - gap) > 0.25 or on_enemy != hostile:
		gap = g
		hostile = on_enemy
		queue_redraw()
	set_process(point.distance_squared_to(_want) > 0.25)


func hide_now() -> void:
	if visible:
		visible = false
		_placed = false
		set_process(false)


func _process(dt: float) -> void:
	point = point.lerp(_want, 1.0 - exp(-FOLLOW * dt))
	if point.distance_squared_to(_want) <= 0.25:
		point = _want
		set_process(false)
	position = point - size * 0.5


func colour() -> Color:
	return UiTheme.DANGER if hostile else Color(1, 1, 1, 0.92)


func _draw() -> void:
	var c := size * 0.5
	var shade := Color(0, 0, 0, 0.55)
	var g := gap * (0.7 if hostile else 1.0)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var a := c + d * g
		var b := c + d * (g + TICK)
		draw_line(a - d, b + d, shade, OUTLINE, true)
		draw_line(a, b, colour(), WIDTH, true)
	draw_circle(c, 2.6, shade)
	draw_circle(c, 1.5, colour())
	if hostile:
		draw_arc(c, g + TICK + 4.0, 0.0, TAU, 28, shade, 3.0, true)
		draw_arc(c, g + TICK + 4.0, 0.0, TAU, 28, colour(), 1.5, true)
