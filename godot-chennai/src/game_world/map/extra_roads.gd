class_name ExtraRoads
extends RefCounted
## Roads and places that the game builds itself, outside the OSM data (G-898): the maps, the
## minimap, the router and the search read them beside the world's own roads. Kurinji Hill's ghat
## road and its stops (the view point, Thendral Falls) are the first. The city's streaming never draws
## these (they have their own models), so only map and navigation code asks here.
##
## World metres (TD-2). A road whose ends are `linked` joins the nearest mapped road within
## LINK_REACH metres of each end in the router's graph (the ghat road's foot meets the
## Medavakkam-Mambakkam road there).

const LINK_REACH := 80.0

static var roads: Array[Road] = []
## Ends that join the mapped network: one bool per road.
static var linked: Array[bool] = []
## {name, name_ta, category, pos} rows for the search.
static var places: Array[Dictionary] = []


static func clear() -> void:
	roads.clear()
	linked.clear()
	places.clear()


## Adds a road (replacing one of the same name).
static func add_road(road: Road, link_ends: bool = true) -> void:
	for i in roads.size():
		if roads[i].name == road.name:
			roads[i] = road
			linked[i] = link_ends
			return
	roads.append(road)
	linked.append(link_ends)


## Adds a place for the search (replacing one of the same name).
static func add_place(place_name: String, name_ta: String, category: String, pos: Vector2) -> void:
	var row := {"name": place_name, "name_ta": name_ta, "category": category, "pos": pos}
	for i in places.size():
		if String(places[i]["name"]) == place_name:
			places[i] = row
			return
	places.append(row)


## The roads with a point within `radius` of `at`.
static func near(at: Vector2, radius: float) -> Array[Road]:
	var out: Array[Road] = []
	var r2 := radius * radius
	for road in roads:
		for p in road.points:
			if p.distance_squared_to(at) <= r2:
				out.append(road)
				break
	return out


## The roads with a point inside `rect`.
static func in_rect(rect: Rect2) -> Array[Road]:
	var out: Array[Road] = []
	for road in roads:
		for p in road.points:
			if rect.has_point(p):
				out.append(road)
				break
	return out


static func is_linked(road: Road) -> bool:
	var i := roads.find(road)
	return i >= 0 and linked[i]
