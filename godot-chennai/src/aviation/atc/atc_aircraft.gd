class_name AtcAircraft
extends RefCounted
## One aircraft as the tower sees it (the airport contract, Part C; decision G-2201). The wiring
## (player plane or an AI plane flown by `PlaneAutopilot`) writes these fields every frame; the
## tower only reads them. World metres: +X east, -Z north, y up (TD-2); headings in degrees
## clockwise from north (0 = -Z, 90 = +X).

## Stable id (also the key of `Tower.clearance_for`).
var id: StringName = &""
## What the radio calls it ("Kili 214", "VT-MDS"). A name, made by `AtcPhrases.callsign()` for AI.
var callsign: String = ""
## &"player" or &"ai". The tower gives AI aircraft their next step on its own; the player asks.
var kind: StringName = &"ai"
## &"light" or &"airliner" (the `PlaneFlight` types); spacing and speeds do not depend on it yet.
var type: StringName = &"light"
var pos: Vector3 = Vector3.ZERO
var heading_deg: float = 0.0
## Ground speed, m/s.
var speed: float = 0.0
var on_ground: bool = true
## What the aircraft says it is doing (&"parked", &"taxi", &"takeoff_roll", &"climb", &"approach",
## &"landing_roll", ...). Informational: the tower's own state comes from geometry and clearances.
var phase: StringName = &""


static func make(p_id: StringName, p_callsign: String, p_kind: StringName, p_pos: Vector3, p_heading_deg: float = 0.0, p_speed: float = 0.0, p_on_ground: bool = true, p_phase: StringName = &"") -> AtcAircraft:
	var a := AtcAircraft.new()
	a.id = p_id
	a.callsign = p_callsign
	a.kind = p_kind
	a.pos = p_pos
	a.heading_deg = p_heading_deg
	a.speed = p_speed
	a.on_ground = p_on_ground
	a.phase = p_phase
	return a


## Position on the ground plane (x, z).
func flat() -> Vector2:
	return Vector2(pos.x, pos.z)


## Unit vector of the heading on the ground plane (x, z): 0 deg = (0, -1), 90 deg = (1, 0).
func forward() -> Vector2:
	return AtcAircraft.heading_vector(heading_deg)


static func heading_vector(deg: float) -> Vector2:
	var r := deg_to_rad(deg)
	return Vector2(sin(r), -cos(r))


## Heading in degrees [0, 360) of a ground-plane direction (x, z).
static func heading_of(dir: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(dir.x, -dir.y)), 360.0)
