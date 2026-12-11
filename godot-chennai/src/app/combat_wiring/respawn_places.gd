class_name RespawnPlaces
extends RefCounted
## Where a knocked-out player wakes and an arrested one is let go (owner, 6 Dec 2026; G-1170).
##
## Hospitals: the OpenStreetMap `amenity=hospital` points of the world data (`WorldIndex.pois` of
## kind `hospital`, the tile round the player) and the game's own hospital place in the content
## (`places`, kind `hospital`: Sugam Hospital, where treatment is sold). The nearest inside the
## world's bounds wins; with none, the content's spawn. A built hospital (`HospitalSites`, G-1350)
## within `BUILT_REACH` comes first: the player wakes in its forecourt, outside the entrance. Names shown are generic (TD-18: no real
## hospital or police names on screen): "Nearest hospital · <neighbourhood>", the neighbourhood
## being the nearest named district of the world data; the game's own hospital keeps its name.
## Plain data: no nodes, safe in fast unit tests.

## A district name is used for a place only within this distance of it, metres.
const DISTRICT_REACH := 2000.0
## A built hospital this near is where the player is taken, whatever else is mapped nearer.
const BUILT_REACH := 3000.0


## The nearest of `points` ({x, z, ...}) to `at` inside `bounds` (an empty Rect2: anywhere), or {}.
static func nearest(points: Array[Dictionary], at: Vector2, bounds: Rect2 = Rect2()) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for p in points:
		var pos := Vector2(float(p["x"]), float(p["z"]))
		if bounds.has_area() and not bounds.has_point(pos):
			continue
		var d := pos.distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = p
	return best


## Every hospital the player could wake at: world points of kind `hospital` in `index` and the
## content's hospital places. Each {x, z, name, source} (source "osm" or "content").
static func hospitals(index: WorldIndex, content_places: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if index != null:
		for poi in index.pois:
			if poi.kind == &"hospital":
				out.append({"x": poi.position.x, "z": poi.position.y, "name": "", "source": "osm"})
	for p in content_places:
		if str(p.get("kind", "")) == "hospital":
			out.append({"x": float(p.get("x", 0.0)), "z": float(p.get("z", 0.0)), "name": str(p.get("name", "")), "source": "content"})
	return out


## The name of the nearest named district within DISTRICT_REACH of `at`, or "".
static func district(index: WorldIndex, at: Vector2) -> String:
	if index == null:
		return ""
	var best := ""
	var best_d := DISTRICT_REACH * DISTRICT_REACH
	for d in index.districts:
		if d.name == "":
			continue
		var dd := d.position.distance_squared_to(at)
		if dd < best_d:
			best_d = dd
			best = d.name
	return best


## Where to wake after a knock-out at `at`: {x, z, name, source} (source "built", "osm",
## "content" or "spawn"); `name` is the neighbourhood (or the content hospital's own name, or "").
## `built`: `HospitalSites.respawn_entries()`; a built pick also carries `yaw` (facing the street)
## and `own` (the name is the hospital's own, not a neighbourhood).
static func hospital_for(index: WorldIndex, content_places: Array[Dictionary], spawn: Dictionary, at: Vector2, bounds: Rect2 = Rect2(), built: Array[Dictionary] = [], extra_osm: Array[Dictionary] = []) -> Dictionary:
	var ready := nearest(built, at, bounds)
	if not ready.is_empty() and Vector2(float(ready["x"]), float(ready["z"])).distance_to(at) <= BUILT_REACH:
		var site := ready.duplicate()
		var own := ""
		for p in content_places:
			if str(p.get("id", "")) == str(site.get("place", "")) and str(site.get("place", "")) != "":
				own = str(p.get("name", ""))
		site["source"] = "built"
		site["own"] = own != ""
		site["name"] = own if own != "" else district(index, Vector2(float(site["x"]), float(site["z"])))
		return site
	var candidates := hospitals(index, content_places)
	if not extra_osm.is_empty():
		candidates.append_array(extra_osm)
	var pick := nearest(candidates, at, bounds)
	if pick.is_empty():
		return {"x": float(spawn.get("x", 0.0)), "z": float(spawn.get("z", 0.0)), "name": "", "source": "spawn"}
	var out := pick.duplicate()
	if str(out["source"]) == "osm":
		out["name"] = district(index, Vector2(float(out["x"]), float(out["z"])))
	return out
