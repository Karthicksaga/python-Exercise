class_name NextTurn
extends RefCounted
## The next turn on a route for the minimap's turn strip (G-608): from `ChennaiRouter`'s steps
## (each ends at `pos`, `cum_distance` metres along the route, where the next step's manoeuvre is
## made) and the route polyline, the turn ahead of the player and how far along the route it is.
## Pure logic.


## {maneuver, road, distance (m along the route), pos, index} for the turn ahead of `at`, or {}.
static func find(steps: Array, poly: PackedVector2Array, at: Vector2, min_along: float = 0.0) -> Dictionary:
	if steps.size() < 2 or poly.size() < 2:
		return {}
	var progress := progress_along(poly, at, min_along)
	return find_at_progress(steps, poly, at, progress)


## Like `find`, using the route progress already computed for this frame.
static func find_at_progress(steps: Array, poly: PackedVector2Array, at: Vector2, progress: float) -> Dictionary:
	if steps.size() < 2 or poly.size() < 2:
		return {}
	for j in steps.size() - 1:
		var s: Dictionary = steps[j]
		var end_at := float(s.get("cum_distance", 0.0))
		if end_at > progress + 3.0:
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


## Projects `at` onto `poly`, preferring points at or ahead of `min_along - 12 m` when within 50 m
## so loops/overlaps do not jump backwards. Returns {along, point, seg, dist}.
static func project(poly: PackedVector2Array, at: Vector2, min_along: float = 0.0) -> Dictionary:
	if poly.is_empty():
		return {"along": 0.0, "point": at, "seg": 0, "dist": 0.0}
	if poly.size() == 1:
		return {"along": 0.0, "point": poly[0], "seg": 0, "dist": at.distance_to(poly[0])}
	var best_any_d2 := INF
	var best_any_along := 0.0
	var best_any_pt := poly[0]
	var best_any_seg := 0
	var best_fwd_d2 := INF
	var best_fwd_along := 0.0
	var best_fwd_pt := poly[0]
	var best_fwd_seg := 0
	var fwd_limit := maxf(0.0, min_along - 12.0)
	var walked := 0.0
	for i in poly.size() - 1:
		var a := poly[i]
		var b := poly[i + 1]
		var seg_len := a.distance_to(b)
		var c := Geometry2D.get_closest_point_to_segment(at, a, b)
		var d2 := at.distance_squared_to(c)
		var cand_along := walked + a.distance_to(c)
		if d2 < best_any_d2:
			best_any_d2 = d2
			best_any_along = cand_along
			best_any_pt = c
			best_any_seg = i
		if min_along > 0.0 and cand_along >= fwd_limit and d2 < best_fwd_d2:
			best_fwd_d2 = d2
			best_fwd_along = cand_along
			best_fwd_pt = c
			best_fwd_seg = i
		walked += seg_len
	if min_along > 0.0 and best_fwd_d2 <= 50.0 * 50.0:
		return {"along": maxf(min_along, best_fwd_along), "point": best_fwd_pt, "seg": best_fwd_seg, "dist": sqrt(best_fwd_d2)}
	return {"along": best_any_along, "point": best_any_pt, "seg": best_any_seg, "dist": sqrt(best_any_d2)}


## Metres along `poly` to the point on it closest to `at`.
static func progress_along(poly: PackedVector2Array, at: Vector2, min_along: float = 0.0) -> float:
	return float(project(poly, at, min_along)["along"])


## Sub-polyline from the player's snapped progress ahead to the destination (Google Maps trail removal).
static func remaining_polyline(poly: PackedVector2Array, at: Vector2, min_along: float = 0.0) -> PackedVector2Array:
	if poly.size() < 2:
		return poly
	var proj := project(poly, at, min_along)
	return remaining_polyline_from(poly, proj)


## Sub-polyline from a projection already computed for this route update.
static func remaining_polyline_from(poly: PackedVector2Array, proj: Dictionary) -> PackedVector2Array:
	if poly.size() < 2:
		return poly
	var seg := int(proj["seg"])
	var pt := proj["point"] as Vector2
	var out := PackedVector2Array()
	out.append(pt)
	for i in range(seg + 1, poly.size()):
		if out[out.size() - 1].distance_squared_to(poly[i]) > 0.06:
			out.append(poly[i])
	if out.size() == 1:
		out.append(poly[poly.size() - 1])
	return out


## Route distance, calculated once when a route is selected.
static func total_length(poly: PackedVector2Array) -> float:
	var total := 0.0
	for i in poly.size() - 1:
		total += poly[i].distance_to(poly[i + 1])
	return total


## Metres left along `poly` from the point on it closest to `at` to its end.
static func remaining(poly: PackedVector2Array, at: Vector2, min_along: float = 0.0) -> float:
	var total := 0.0
	for i in poly.size() - 1:
		total += poly[i].distance_to(poly[i + 1])
	return maxf(0.0, total - progress_along(poly, at, min_along))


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
