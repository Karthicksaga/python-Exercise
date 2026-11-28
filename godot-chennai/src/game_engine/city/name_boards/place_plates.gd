class_name PlacePlates
extends RefCounted
## Where the name plates of public places stand (decision G-572): the `name:ta` / `name:en` that
## `detail.bin` keeps for public places only (hospitals, schools, colleges, temples, churches,
## mosques, police and post offices, libraries, bus stands; TD-18 keeps every shop and office
## category-only), drawn exactly as stored, Tamil over English.
##
## A place whose mapped point lies in a building gets a plate on that building's wall that faces the
## nearest road, above the shop-sign band; any other gets a board on two posts at the mapped point,
## pushed off the carriageway when the point lies on it, facing the nearest road. Railway stations
## are left to the railway's own station boards (`StationView`). The same name twice within
## `DEDUPE` metres (a temple mapped as a node and as its building) is one plate; at most
## `MAX_PER_CHUNK` plates a chunk, public services first.

const MAX_PER_CHUNK := 8
const DEDUPE := 80.0
const SKIP: PackedStringArray = ["railway"]
## Who keeps a plate when a chunk has more than `MAX_PER_CHUNK`.
const PRIORITY: PackedStringArray = ["bus_stand", "hospital", "police", "post", "library", "temple", "church", "mosque", "college", "school"]
## Plate size (m): the baked cell is 4:1.
const WIDTH := 2.4
const HEIGHT := 0.6
## Centre height of a wall plate on a building of two storeys or more: the first-floor band, above
## the shop signboards (2.5 to 3.05 m) and the ground-floor chajja.
const WALL_Y := 4.1


class Plate:
	extends RefCounted
	## World metres: the wall point the plate's back touches, or the foot between its two posts.
	var position: Vector2 = Vector2.ZERO
	## Unit direction the lettered face looks.
	var normal: Vector2 = Vector2.ZERO
	var on_wall: bool = false
	## Height of the plate's centre above the ground (m).
	var centre_y: float = 1.8
	var name_en: String = ""
	var name_ta: String = ""
	var category: String = ""
	var building_id: int = 0


class Result:
	extends RefCounted
	var plates: Array[Plate] = []
	## wall, posts, deduplicated, over_cap, blocked, skipped_railway, by category ("plate:temple").
	var stats: Dictionary[String, int] = {}


static func _count(stats: Dictionary[String, int], key: String, n: int = 1) -> void:
	stats[key] = stats.get(key, 0) + n


## Plates standing in `square`. `signs` are the sign spots of the chunk's cell and its eight
## neighbours (so duplicates across the border are seen); `water` the chunk's water polygons.
static func for_square(signs: Array[DetailTile.SignSpot], square: Rect2, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], water: Array[PackedVector2Array], table: SignCategories) -> Result:
	var out := Result.new()
	var named: Array[DetailTile.SignSpot] = []
	for s in signs:
		if (s.flags & DetailTile.SF_PUBLIC_NAME) == 0 or not table.is_public(s.category):
			continue
		if s.name_en.strip_edges() == "" and s.name_ta.strip_edges() == "":
			continue
		named.append(s)
	# A fixed order everywhere (areas and buildings before nodes, then by position), so two chunks
	# de-duplicate the same way.
	named.sort_custom(func(a: DetailTile.SignSpot, b: DetailTile.SignSpot) -> bool:
		var aa := (a.flags & 2) != 0
		var ba := (b.flags & 2) != 0
		if aa != ba:
			return aa
		if a.position.x != b.position.x:
			return a.position.x < b.position.x
		return a.position.y < b.position.y)
	var kept: Array[DetailTile.SignSpot] = []
	for s in named:
		var dup := false
		for k in kept:
			if k.position.distance_to(s.position) < DEDUPE and _same_name(k, s):
				dup = true
				break
		if dup:
			if square.has_point(s.position):
				_count(out.stats, "deduplicated")
			continue
		kept.append(s)
	var mine: Array[DetailTile.SignSpot] = []
	for s in kept:
		if not square.has_point(s.position):
			continue
		var key := str(table.get_item(s.category).get("key", ""))
		if SKIP.has(key):
			_count(out.stats, "skipped_" + key)
			continue
		mine.append(s)
	mine.sort_custom(func(a: DetailTile.SignSpot, b: DetailTile.SignSpot) -> bool:
		var pa := PRIORITY.find(str(table.get_item(a.category).get("key", "")))
		var pb := PRIORITY.find(str(table.get_item(b.category).get("key", "")))
		if pa != pb:
			return pa < pb
		if a.position.x != b.position.x:
			return a.position.x < b.position.x
		return a.position.y < b.position.y)
	for s in mine:
		if out.plates.size() >= MAX_PER_CHUNK:
			_count(out.stats, "over_cap")
			continue
		var p := place(s, layout, buildings, boxes, water)
		if p == null:
			_count(out.stats, "blocked")
			continue
		p.category = str(table.get_item(s.category).get("key", ""))
		_count(out.stats, "wall" if p.on_wall else "posts")
		_count(out.stats, "plate:" + p.category)
		out.plates.append(p)
	return out


static func _same_name(a: DetailTile.SignSpot, b: DetailTile.SignSpot) -> bool:
	var ea := a.name_en.strip_edges().to_lower()
	var ta := a.name_ta.strip_edges()
	return (ea != "" and ea == b.name_en.strip_edges().to_lower()) or (ta != "" and ta == b.name_ta.strip_edges())


## The plate for one stored place, or null when it can stand nowhere sensible.
static func place(s: DetailTile.SignSpot, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], water: Array[PackedVector2Array]) -> Plate:
	var host: Building = null
	for k in buildings.size():
		var b := buildings[k]
		var r := boxes[k]
		if b.min_height > 0.05 or not r.grow(0.01).has_point(s.position):
			continue
		if StreetFurniture.point_in_polygon(s.position, b.outline):
			host = b
			break
	var plate := Plate.new()
	plate.name_en = s.name_en.strip_edges()
	plate.name_ta = s.name_ta.strip_edges()
	if host != null:
		return _on_wall(plate, host, layout, buildings, boxes)
	var p := s.position
	if BridgeBoards.on_carriageway(layout, p, 0.6):
		var hit := layout.nearest_road_point(p, true)
		if hit.is_empty():
			return null
		var road: Road = layout.roads[int(hit["road_index"])]
		var q: Vector2 = hit["point"]
		var away := p - q
		if away.length() < 0.05:
			var h := float(hit["heading"])
			away = Vector2(cos(h), -sin(h))
		p = q + away.normalized() * (road.width / 2.0 + 1.6)
		if BridgeBoards.on_carriageway(layout, p, 0.6):
			return null
	if StreetFurniture.in_building(buildings, boxes, p, 0.4) or _in_water(p, water):
		return null
	var near := layout.nearest_road_point(p, true)
	if near.is_empty():
		return null
	var to: Vector2 = (near["point"] as Vector2) - p
	plate.normal = to.normalized() if to.length() > 0.05 else Vector2(0, 1)
	plate.position = p
	plate.on_wall = false
	plate.centre_y = 1.8
	return plate


static func _in_water(p: Vector2, water: Array[PackedVector2Array]) -> bool:
	for poly in water:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


## The plate on the host's wall that faces the nearest road (the longest free wall when none does).
static func _on_wall(plate: Plate, host: Building, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2]) -> Plate:
	var o := host.outline
	var n := o.size()
	var area := 0.0
	for i in n:
		area += o[i].x * o[(i + 1) % n].y - o[(i + 1) % n].x * o[i].y
	var flip := -1.0 if area < 0.0 else 1.0
	var best := -1
	var best_score := INF
	var longest := -1
	var longest_len := 0.0
	for i in n:
		var a := o[i]
		var b := o[(i + 1) % n]
		var length := a.distance_to(b)
		if length < WIDTH + 0.4:
			continue
		var normal := Vector2(b.y - a.y, -(b.x - a.x)) / length * flip
		var m := (a + b) * 0.5
		if StreetFurniture.in_building(buildings, boxes, m + normal * 0.6, 0.0):
			continue
		if length > longest_len:
			longest_len = length
			longest = i
		var hit := layout.nearest_road_point(m + normal * 1.0, true)
		if hit.is_empty() or float(hit["distance"]) > 60.0:
			continue
		var to: Vector2 = (hit["point"] as Vector2) - m
		if to.length() < 0.05 or to.normalized().dot(normal) < 0.3:
			continue
		var score := float(hit["distance"]) - length * 0.05
		if score < best_score:
			best_score = score
			best = i
	if best < 0:
		best = longest
	if best < 0:
		return null
	var a := o[best]
	var b := o[(best + 1) % n]
	plate.normal = Vector2(b.y - a.y, -(b.x - a.x)).normalized() * flip
	plate.position = (a + b) * 0.5
	plate.on_wall = true
	plate.building_id = host.id
	plate.centre_y = WALL_Y if host.floors >= 2 and host.height >= WALL_Y + 1.2 else clampf(host.height - 0.7, 2.0, 3.4)
	return plate
