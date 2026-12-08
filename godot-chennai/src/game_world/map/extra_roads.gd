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
##
## Adding builds new arrays and swaps them in (never grows one in place): the hill registers its road
## once its data has loaded on a worker thread, while a route may be computed on another
## (`ChennaiRouter.compute_route_background`), which keeps reading the arrays it started with.

const LINK_REACH := 80.0

static var roads: Array[Road] = []
## Ends that join the mapped network: one bool per road.
static var linked: Array[bool] = []
## {name, name_ta, category, pos} rows for the search.
static var places: Array[Dictionary] = []


static func clear() -> void:
	var no_roads: Array[Road] = []
	var no_links: Array[bool] = []
	var no_places: Array[Dictionary] = []
	linked = no_links
	roads = no_roads
	places = no_places


## Adds a road (replacing one of the same name).
static func add_road(road: Road, link_ends: bool = true) -> void:
	var new_roads: Array[Road] = []
	new_roads.assign(roads)
	var new_linked: Array[bool] = []
	new_linked.assign(linked)
	var at := -1
	for i in new_roads.size():
		if new_roads[i].name == road.name:
			at = i
	if at >= 0:
		new_roads[at] = road
		new_linked[at] = link_ends
	else:
		new_roads.append(road)
		new_linked.append(link_ends)
	linked = new_linked
	roads = new_roads


## Adds a place for the search (replacing one of the same name).
static func add_place(place_name: String, name_ta: String, category: String, pos: Vector2) -> void:
	var row := {"name": place_name, "name_ta": name_ta, "category": category, "pos": pos}
	var new_places: Array[Dictionary] = []
	new_places.assign(places)
	var at := -1
	for i in new_places.size():
		if String(new_places[i]["name"]) == place_name:
			at = i
	if at >= 0:
		new_places[at] = row
	else:
		new_places.append(row)
	places = new_places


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
	var links := linked
	return i >= 0 and i < links.size() and links[i]
