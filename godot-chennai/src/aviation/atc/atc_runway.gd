class_name AtcRunway
extends RefCounted
## A runway's geometry for the tower (decision G-2201), built from one `AirportData` runway
## dictionary: `{ref, width, length, ends: [{ident, threshold: Vector2, heading_deg}], center_a,
## center_b}`. Pure; world metres on the ground plane (x, z).

## How far beyond the paved edges an aircraft still counts as on the runway (wingtips, a nose
## past the side stripe), metres.
const MARGIN := 8.0

var ref: String = ""
var width: float = 45.0
var a: Vector2 = Vector2.ZERO
var b: Vector2 = Vector2.ZERO
## [{ident: String, threshold: Vector2, heading_deg: float}]
var ends: Array[Dictionary] = []


static func from_dict(d: Dictionary) -> AtcRunway:
	var r := AtcRunway.new()
	r.ref = str(d.get("ref", ""))
	r.width = float(d.get("width", 45.0))
	var raw_ends: Array = d.get("ends", []) as Array
	for e: Variant in raw_ends:
		if e is Dictionary:
			var ed := e as Dictionary
			r.ends.append({"ident": str(ed.get("ident", "")), "threshold": ed.get("threshold", Vector2.ZERO) as Vector2, "heading_deg": float(ed.get("heading_deg", 0.0))})
	r.a = d.get("center_a", Vector2.ZERO) as Vector2
	r.b = d.get("center_b", Vector2.ZERO) as Vector2
	if r.a == r.b and r.ends.size() == 2:
		r.a = r.ends[0]["threshold"] as Vector2
		r.b = r.ends[1]["threshold"] as Vector2
	return r


func length() -> float:
	return a.distance_to(b)


func has_end(ident: String) -> bool:
	return not end_of(ident).is_empty()


func end_of(ident: String) -> Dictionary:
	for e in ends:
		if str(e["ident"]) == ident:
			return e
	return {}


## The end an aircraft taking off from `ident` rolls towards (the opposite threshold).
func far_end_of(ident: String) -> Dictionary:
	for e in ends:
		if str(e["ident"]) != ident:
			return e
	return {}


## Whether a ground-plane point lies on the runway, `margin` metres beyond its paved edges.
func contains(p: Vector2, margin: float = MARGIN) -> bool:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 1.0:
		return false
	var t := (p - a).dot(ab) / len2
	var len := sqrt(len2)
	if t < -margin / len or t > 1.0 + margin / len:
		return false
	var lateral := absf((p - a).cross(ab)) / len
	return lateral <= width * 0.5 + margin


## Distance from the threshold of `ident` along its landing direction (negative before it).
func along(ident: String, p: Vector2) -> float:
	var e := end_of(ident)
	if e.is_empty():
		return 0.0
	return (p - (e["threshold"] as Vector2)).dot(AtcAircraft.heading_vector(float(e["heading_deg"])))
