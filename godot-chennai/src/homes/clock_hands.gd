class_name ClockHands
extends RefCounted
## The hands of the clocks in a home (G-2502): every clock's hour and minute hand in one small mesh,
## rebuilt when the minute changes, so a room's clocks cost one draw call and always show the
## game's own time (`GameLoop.clock`). The minute hand moves in whole minutes (it ticks); the hour
## hand moves on a little with every minute, as a real one does. Pure geometry: safe on any thread.
##
## A clock face's frame: x to the right and y up as seen from the front, the face looking at +z
## (the prop's own frame; `FurnitureMesh.transform_of` places it on its wall or table).

## Hand lengths as parts of the face's reach (`PropDef.clock_reach`).
const HOUR_LENGTH := 0.62
const MINUTE_LENGTH := 1.0
## How far each hand stands off the face (the minute hand is in front), as parts of the reach.
const HOUR_LIFT := 0.02
const MINUTE_LIFT := 0.05
const INK := Color("#1b1b1b")
const PIN := Color("#c9a24a")


## The minute of the day (0 to 1439) a clock shows at a game hour: the hands change only when this does.
static func minute_of(hour: float) -> int:
	return floori(fposmod(hour, 24.0) * 60.0 + 0.0001) % 1440


## (hour hand, minute hand): angles in radians, clockwise from 12 o'clock seen from the front.
static func angles(hour: float) -> Vector2:
	var minutes := minute_of(hour)
	var m := minutes % 60
	var h12 := float((minutes / 60) % 12) + float(m) / 60.0
	return Vector2(TAU * h12 / 12.0, TAU * float(m) / 60.0)


## Where a hand at `angle` points on the face (x right, y up).
static func direction(angle: float) -> Vector2:
	return Vector2(sin(angle), cos(angle))


## The tip of a hand in the prop's frame: the face's `centre`, the hand's `length` in metres.
static func tip(centre: Vector3, angle: float, length: float, lift: float = 0.0) -> Vector3:
	var d := direction(angle)
	return centre + Vector3(d.x * length, d.y * length, lift)


## Adds one clock's hands for `hour` to `b`: `xf` places the prop in the room, `centre` and `reach`
## are its face (`PropDef.clock_centre`, `clock_reach`).
static func add(b: MeshBuilder, xf: Transform3D, centre: Vector3, reach: float, hour: float) -> void:
	var a := angles(hour)
	var local := MeshBuilder.new()
	_hand(local, centre, a.x, reach * HOUR_LENGTH, reach * 0.1, reach * HOUR_LIFT)
	_hand(local, centre, a.y, reach * MINUTE_LENGTH, reach * 0.065, reach * MINUTE_LIFT)
	PropMesh.add_part(local, {"t": "box", "a": [reach * 0.12, reach * 0.12, reach * 0.04], "c": PIN.to_html(false), "p": [centre.x, centre.y, centre.z + reach * (MINUTE_LIFT + 0.03)]})
	b.append(local, xf)


## A hand: a thin box from a short tail behind the centre out to its tip, turned to `angle`.
static func _hand(b: MeshBuilder, centre: Vector3, angle: float, length: float, width: float, lift: float) -> void:
	var tail := length * 0.15
	var d := direction(angle)
	var mid := centre + Vector3(d.x, d.y, 0.0) * ((length - tail) * 0.5) + Vector3(0.0, 0.0, lift)
	PropMesh.add_part(b, {"t": "box", "a": [width, length + tail, maxf(0.002, width * 0.25)], "c": INK.to_html(false), "p": [mid.x, mid.y, mid.z], "r": [0.0, 0.0, -angle]})
