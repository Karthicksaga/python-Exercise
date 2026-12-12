class_name PropDef
extends RefCounted
## One piece of furniture or decoration (from `data/homes/props.json`).

const FLOOR := &"floor"
const WALL := &"wall"
const CEILING := &"ceiling"

var id: String = ""
var category: String = ""
var en: String = ""
var ta: String = ""
## Footprint in 1 m cells (width along x, depth along z) at rotation 0.
var w: int = 1
var d: int = 1
## FLOOR, WALL (hangs on the nearest wall) or CEILING (hangs above the spot).
var kind: StringName = FLOOR
## A floor piece the player can walk over (a mat).
var walkable: bool = false
## The model: boxes, cylinders, spheres, cones and tori `{t, a, c, p, r?, g?}` (see props.json).
var parts: Array[Dictionary] = []
## Live parts (G-2502), in the prop's own frame (front towards +z). A clock: its face's centre and
## how far the minute hand reaches (`clock_reach` 0: no clock). A calendar pad showing the game's
## date: its centre and size (`calendar_size` zero: none). A TV screen that can be switched on.
var clock_centre: Vector3 = Vector3.ZERO
var clock_reach: float = 0.0
var calendar_centre: Vector3 = Vector3.ZERO
var calendar_size: Vector2 = Vector2.ZERO
var screen_centre: Vector3 = Vector3.ZERO
var screen_size: Vector2 = Vector2.ZERO


func has_clock() -> bool:
	return clock_reach > 0.0


func has_calendar() -> bool:
	return calendar_size.x > 0.0 and calendar_size.y > 0.0


func has_screen() -> bool:
	return screen_size.x > 0.0 and screen_size.y > 0.0


## Cells wide and deep at a quarter-turn count (floor pieces turn; the others never do).
func size_at(rot: int) -> Vector2i:
	if kind == FLOOR and rot % 2 != 0:
		return Vector2i(d, w)
	return Vector2i(w, d)
