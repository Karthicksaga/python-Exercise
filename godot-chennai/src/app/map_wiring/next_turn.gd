class_name NextTurn
extends RefCounted
## The next turn on a route for the minimap's turn strip (G-608): from `ChennaiRouter`'s steps
## (each ends at `pos`, `cum_distance` metres along the route, where the next step's manoeuvre is
## made) and the route polyline, the turn ahead of the player and how far along the route it is.
## Pure logic.


## {maneuver, road, distance (m along the route), pos, index} for the turn ahead of `at`, or {}.
static func find(steps: Array, poly: PackedVector2Array, at: Vector2) -> Dictionary:
	if steps.size() < 2 or poly.size() < 2:
		return {}
	var progress := progress_along(poly, at)
	for j in steps.size() - 1:
		var s: Dictionary = steps[j]
		var end_at := float(s.get("cum_distance", 0.0))
		if end_at > progress + 1.0:
			var next: Dictionary = steps[j + 1]
			return {
				"maneuver": str(next.get("maneuver", "CONTINUE")),
				"road": str(next.get("road", "")),
				"distance": end_at - progress,
				"pos": s.get("pos", at),
				"index": j + 1,
			}
	var last: Dictionary = steps[steps.size() - 1]
	return {"maneuver": "ARRIVE", "road": str(last.get("road", "")), "distance": at.distance_to(poly[poly.size() - 1]), "pos": poly[poly.size() - 1], "index": steps.size() - 1}


## Metres along `poly` to the point on it closest to `at`.
static func progress_along(poly: PackedVector2Array, at: Vector2) -> float:
	var best := INF
	var best_along := 0.0
	var walked := 0.0
	for i in poly.size() - 1:
		var a := poly[i]
		var b := poly[i + 1]
		var c := Geometry2D.get_closest_point_to_segment(at, a, b)
		var d := at.distance_squared_to(c)
		if d < best:
			best = d
			best_along = walked + a.distance_to(c)
		walked += a.distance_to(b)
	return best_along


## Metres left along `poly` from the point on it closest to `at` to its end.
static func remaining(poly: PackedVector2Array, at: Vector2) -> float:
	var total := 0.0
	for i in poly.size() - 1:
		total += poly[i].distance_to(poly[i + 1])
	return maxf(0.0, total - progress_along(poly, at))


## The point `metres` along `poly` (clamped to its ends).
static func point_along(poly: PackedVector2Array, metres: float) -> Vector2:
	var left := maxf(0.0, metres)
	for i in poly.size() - 1:
		var seg := poly[i].distance_to(poly[i + 1])
		if left <= seg:
			return poly[i].lerp(poly[i + 1], left / maxf(seg, 0.001))
		left -= seg
	return poly[poly.size() - 1]


## "தமிழ் · English" when the Tamil name is known and differs, else the name as it is.
static func tamil_first(english: String, tamil: String) -> String:
	if tamil == "" or tamil == english:
		return english
	return "%s · %s" % [tamil, english]
