class_name HeliPadSites
extends RefCounted
## Where the helicopter can be found (owner, 10 Dec 2026: "place the helicopter at multiple places and
## show them on the map"). The start pad (`spawn_hint`, set by `Main`) and up to MAX_SITES more,
## each at a police station point (`PoliceStations.points`) at least MIN_GAP metres from every
## other site, nearest the middle of the world first. `FlightWiring` looks for a clear patch of
## ground within PadFinder's reach of a site once the player is near it; the map marks the site.

const MAX_SITES := 10
const MIN_GAP := 3000.0
## The start point of the game (INF: not known yet).
static var spawn_hint := Vector2.INF


static func sites(source: WorldSource) -> PackedVector2Array:
	var out := PackedVector2Array()
	if spawn_hint != Vector2.INF:
		out.append(spawn_hint)
	return _spread(source, out, MAX_SITES + 1)


## Up to `count` places spread over the core of the world (no start hint), nearest the middle first.
static func core_sites(source: WorldSource, count: int) -> PackedVector2Array:
	return _spread(source, PackedVector2Array(), count)


static func _spread(source: WorldSource, out: PackedVector2Array, limit: int) -> PackedVector2Array:
	if source == null:
		return out
	var pts := PoliceStations.points(source)
	if pts.is_empty():
		return out
	var centre := source.get_bounds().get_center()
	var list: Array[Vector2] = []
	for p in pts:
		list.append(p)
	list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(centre) < b.distance_squared_to(centre))
	for p in list:
		if out.size() >= limit:
			break
		var ok := true
		for q in out:
			if q.distance_to(p) < MIN_GAP:
				ok = false
				break
		if ok:
			out.append(p)
	return out
