class_name PoliceStations
extends RefCounted
## Where the police stations of the world stand and how each is laid out (decision G-915). The
## stations are the OpenStreetMap `amenity=police` points the world data carries (`WorldIndex.pois`
## of kind `police`, every tile of the regional world); nothing here names a coordinate.
##
## Each point gets a plan (`plan`), worked out from the street layout and the buildings round it:
## - **compound**: the point is on open ground. A walled compound faces the nearest road behind its
##   footpath or verge, the point two metres inside the front wall (the place's name board, drawn by
##   `PlacePlates` at the point, stands in the front yard), the gate off-centre so the board does not
##   stand in it, a station building at the back. Tried at `SIZES` in turn; it must not touch a
##   mapped building or any carriageway. The two larger sizes get a real building model
##   (`SITE_MODELS`, G-919: police_station_b, police_station_a), the smallest the scripted block;
##   a guard booth (`guard_booth`) stands inside the gate where it fits beside it.
## - **frontage**: the point lies in a mapped building (that building is the station and already
##   carries its wall plate): the checkpoint props and the rack stand along its wall facing the road.
##   A guard booth stands beside the entrance where it is clear of the road and the buildings.
## - **board**: open ground where no compound fits, or the point is far from any road: the props and
##   the rack stand round the name board, a road-side check post (`checkpoint_post`) behind it where
##   it is clear.
## Plain data: runs on a worker thread.

## Two points closer than this are one station (a station mapped as a node and as its area).
const DEDUPE := 60.0
## Compound sizes tried, frontage x depth (metres; estimated from Chennai station compounds).
const SIZES: Array[Vector2] = [Vector2(30.0, 26.0), Vector2(22.0, 18.0), Vector2(16.0, 14.0)]
## The building model of each compound size (&"": the scripted block, `StationModels`).
const SITE_MODELS: Array[StringName] = [&"police_station_b", &"police_station_a", &""]
## Footprints of the place models (width along local X, height, length along local Z, metres),
## copied from their manifests in assets/buildings/police (`test_police_stations.gd` holds them
## equal). Each model's origin is the middle of its footprint on the ground, its front to +Z.
const MODEL_SIZE: Dictionary[StringName, Vector3] = {
	&"police_station_b": Vector3(19.0, 14.34, 20.491),
	&"police_station_a": Vector3(18.0, 8.509, 7.763),
	&"guard_booth": Vector3(2.53, 2.75, 2.53),
	&"checkpoint_post": Vector3(5.16, 2.6, 5.667),
}
## Depth of the main block where a model has a porch in front of it (metres; else its length).
const MAIN_DEPTH: Dictionary[StringName, float] = {&"police_station_b": 14.5}
## Gap between the back wall's inside and a model building's back (metres).
const BACK_GAP := 0.4
## The station block's depth, the gate's width, the front wall's height.
const BLOCK_DEPTH := 8.0
const GATE_WIDTH := 5.0
const WALL_HEIGHT := 1.5
const WALL_THICK := 0.2
## A compound further back from the road than this is not drawn (the point is inside a block).
const MAX_SETBACK := 40.0
## How far inside the front wall the point (the name board) stands.
const BOARD_INSIDE := 2.0
## Nothing of the plan stands this close to a carriageway edge (metres).
const ROAD_MARGIN := 0.3
const COMPOUND := &"compound"
const FRONTAGE := &"frontage"
const BOARD := &"board"
## The prop kinds a plan places (`Site.props`): RDF1 models (cone, sawhorse) and the scripted bollard.
const PROP_KINDS: Array[StringName] = [&"cone", &"sawhorse", &"bollard"]


## One station's plan. Frame: the site stands at `centre`, turned by `yaw` (a Godot yaw: local +Z
## points from the station out to the road, +X along the road). Compound: `centre` is the middle of
## the front wall's road face, the compound runs from z = 0 to z = -depth.
class Site:
	extends RefCounted
	var id: int = 0
	var point: Vector2 = Vector2.ZERO
	var kind: StringName = BOARD
	var centre: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var front: float = 0.0
	var depth: float = 0.0
	## Middle of the gate along the front wall (local x), compounds only.
	var gate_x: float = 0.0
	## The road the station faces (-1: none within reach).
	var road_id: int = -1
	## The mapped building that is the station (frontage only; 0: none).
	var building_id: int = 0
	## Kind -> Array of Vector3 (local x, ground height y, local z); their local yaws in `prop_yaws`.
	var props: Dictionary[StringName, Array] = {}
	var prop_yaws: Dictionary[StringName, PackedFloat32Array] = {}
	## The building model of a compound (&"": the scripted block) and how deep its block is.
	var model: StringName = &""
	var block_depth: float = BLOCK_DEPTH
	## Place models standing on the site: each [StringName id, Vector3 local foot, float local yaw]
	## (the building, the guard booth, the check post).
	var models: Array[Array] = []
	## The weapon rack (local position of its foot; it faces local +Z), and whether one stands here:
	## none when every candidate spot is on a carriageway or in a building (G-917).
	var rack: Vector3 = Vector3.ZERO
	var has_rack: bool = true

	func axis_x() -> Vector2:
		return Vector2(cos(yaw), -sin(yaw))

	func axis_z() -> Vector2:
		return Vector2(sin(yaw), cos(yaw))

	## World point (metres) of a local point.
	func to_world(local: Vector3) -> Vector2:
		return centre + axis_x() * local.x + axis_z() * local.z

	func rack_world() -> Vector2:
		return to_world(rack + Vector3(0.0, 0.0, 0.9))

	## The compound's outline as world points (empty unless a compound).
	func outline() -> PackedVector2Array:
		if kind != COMPOUND:
			return PackedVector2Array()
		var h := front / 2.0
		return PackedVector2Array([to_world(Vector3(-h, 0, 0)), to_world(Vector3(h, 0, 0)), to_world(Vector3(h, 0, -depth)), to_world(Vector3(-h, 0, -depth))])

	func prop_count() -> int:
		var n := 0
		for k: StringName in props:
			n += props[k].size()
		return n

	func model_count(id: StringName) -> int:
		var n := 0
		for m: Array in models:
			if m[0] == id:
				n += 1
		return n

	func add_prop(kind_name: StringName, local: Vector3, local_yaw: float) -> void:
		if not props.has(kind_name):
			props[kind_name] = []
			prop_yaws[kind_name] = PackedFloat32Array()
		props[kind_name].append(local)
		prop_yaws[kind_name].append(local_yaw)


## Every police station point of the world data, near duplicates merged, in a fixed order.
static func points(source: WorldSource) -> PackedVector2Array:
	var raw := PackedVector2Array()
	var indexes: Array[WorldIndex] = []
	if source is RegionalWorldSource:
		for key: Vector2i in (source as RegionalWorldSource).tiles:
			indexes.append((source as RegionalWorldSource).tiles[key])
	elif source != null:
		var one := source.index_at(source.get_bounds().get_center())
		if one != null:
			indexes.append(one)
	for index in indexes:
		for p in index.pois:
			if p.kind == &"police":
				raw.append(p.position)
	return dedupe(raw)


## Points sorted (x, then z) with any closer than DEDUPE to a kept one dropped.
static func dedupe(raw: PackedVector2Array) -> PackedVector2Array:
	var list: Array[Vector2] = []
	for p in raw:
		list.append(p)
	list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var out := PackedVector2Array()
	for p in list:
		var dup := false
		for k in out:
			if k.distance_to(p) < DEDUPE:
				dup = true
				break
		if not dup:
			out.append(p)
	return out


## A stable id from the point (the rack pickup's id and the view's name).
static func id_of(point: Vector2) -> int:
	return absi(roundi(point.x * 10.0) * 73856093 ^ roundi(point.y * 10.0) * 19349663) % 1000000007


## The plan of the station at `point`. `buildings` and `boxes` (`StreetFurniture.building_boxes`)
## are the mapped buildings round it (its chunk and the neighbours that are loaded); `trees` the
## trees there (none may stand in the block).
static func plan(point: Vector2, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], trees: Array[WorldTree] = []) -> Site:
	var s := Site.new()
	s.point = point
	s.id = id_of(point)
	s.centre = point
	var hit: Dictionary = layout.nearest_road_point(point) if layout != null else {}
	var n := Vector2(0, 1)
	var on_road := point
	var kerb_back := 0.0
	if not hit.is_empty():
		var road := layout.roads[int(hit["road_index"])]
		s.road_id = road.id
		on_road = hit["point"]
		var heading := float(hit["heading"])
		var right := Vector2(cos(heading), -sin(heading))
		n = (point - on_road).normalized() if point.distance_to(on_road) > 0.5 else right
		var style := RoadStyle.of(road)
		kerb_back = road.width / 2.0 + maxf(style.footpath, style.verge) + 0.4
	# Local +Z points from the station to the road: the opposite of n.
	s.yaw = atan2(-n.x, -n.y)
	var inside := _building_at(buildings, boxes, point)
	if inside >= 0:
		_frontage(s, buildings[inside], point, n, layout, buildings, boxes)
		return s
	var d := point.distance_to(on_road)
	var setback := maxf(kerb_back, d - BOARD_INSIDE)
	if not hit.is_empty() and setback - kerb_back <= MAX_SETBACK:
		for k in SIZES.size():
			var size := SIZES[k]
			s.centre = on_road + n * setback
			s.front = size.x
			s.depth = size.y
			s.kind = COMPOUND
			s.gate_x = size.x / 4.0
			s.model = SITE_MODELS[k]
			s.block_depth = BLOCK_DEPTH if s.model == &"" else BACK_GAP + MODEL_SIZE[s.model].z
			if _compound_fits(s, layout, buildings, boxes, trees):
				_compound_props(s, layout, buildings, boxes)
				return s
	s.kind = BOARD
	s.front = 0.0
	s.depth = 0.0
	s.model = &""
	s.block_depth = BLOCK_DEPTH
	# A point on the road or its footpath (PlacePlates pushes its board off the carriageway): the
	# props stand at the back of the footpath or verge instead.
	s.centre = point if hit.is_empty() or d >= kerb_back else on_road + n * kerb_back
	_board_props(s, layout, buildings, boxes)
	return s


static func _building_at(buildings: Array[Building], boxes: Array[Rect2], p: Vector2) -> int:
	for k in buildings.size():
		var r := boxes[k]
		if not r.grow(0.01).has_point(p):
			continue
		if StreetFurniture.point_in_polygon(p, buildings[k].outline):
			return k
	return -1


## Whether a compound plan stands clear: no mapped building touches it, no carriageway comes within
## ROAD_MARGIN of it, no tree stands in its block.
static func _compound_fits(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], trees: Array[WorldTree]) -> bool:
	var outline := s.outline()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in outline:
		lo = lo.min(p)
		hi = hi.max(p)
	var box := Rect2(lo, hi - lo)
	for k in buildings.size():
		if not boxes[k].intersects(box):
			continue
		if not Geometry2D.intersect_polygons(outline, buildings[k].outline).is_empty():
			return false
	# The carriageways: points along the edges and across the inside, every 2 m.
	var h := s.front / 2.0
	var steps_x := ceili(s.front / 2.0)
	var steps_z := ceili(s.depth / 2.0)
	for i in steps_x + 1:
		for j in steps_z + 1:
			var p := s.to_world(Vector3(-h + s.front * i / steps_x, 0.0, -s.depth * j / steps_z))
			if layout.on_carriageway(p, ROAD_MARGIN):
				return false
	var block := PackedVector2Array([s.to_world(Vector3(-h, 0, -s.depth)), s.to_world(Vector3(h, 0, -s.depth)), s.to_world(Vector3(h, 0, -s.depth + s.block_depth + 1.0)), s.to_world(Vector3(-h, 0, -s.depth + s.block_depth + 1.0))])
	for t in trees:
		if box.grow(1.0).has_point(t.position) and Geometry2D.is_point_in_polygon(t.position, block):
			return false
	return true


## The checkpoint at a compound's gate: a sawhorse across half the opening just inside, a line of
## cones beside it, a bollard each side of the gate on the road side, the guard booth inside the
## wall beside the gate where it fits (door to the yard); the building model at the back; the
## rack under the scripted block's porch or before the model's front.
static func _compound_props(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2]) -> void:
	var g := s.gate_x
	s.add_prop(&"sawhorse", Vector3(g - 1.1, 0.0, -1.6), 0.0)
	for k in 3:
		s.add_prop(&"cone", Vector3(g + 0.4 + k * 0.75, 0.0, -1.6), 0.0)
	s.add_prop(&"cone", Vector3(g - 1.4, 0.0, -3.4), 0.0)
	for x: float in [g - GATE_WIDTH / 2.0 - 0.6, g + GATE_WIDTH / 2.0 + 0.6]:
		_keep_clear(s, layout, buildings, boxes, &"bollard", Vector3(x, 0.0, 0.45), 0.0)
	var booth := MODEL_SIZE[&"guard_booth"]
	var bx := s.gate_x + GATE_WIDTH / 2.0 + 0.1 + booth.x / 2.0
	if bx + booth.x / 2.0 <= s.front / 2.0 - WALL_THICK:
		s.models.append([&"guard_booth", Vector3(bx, 0.0, -0.55 - booth.z / 2.0), PI / 2.0])
	if s.model == &"":
		_place_rack(s, layout, buildings, boxes, [Vector3(-3.6, 0.0, -s.depth + BLOCK_DEPTH + 1.3)])
		return
	var size := MODEL_SIZE[s.model]
	var back := -s.depth + WALL_THICK + BACK_GAP
	s.models.append([s.model, Vector3(0.0, 0.0, back + size.z / 2.0), 0.0])
	var face := back + float(MAIN_DEPTH.get(s.model, size.z))
	_place_rack(s, layout, buildings, boxes, [Vector3(-5.0, 0.0, face + 1.3), Vector3(5.0, 0.0, face + 1.3)])


## Props along a mapped station building's wall facing the road: bollards before the entrance, a
## sawhorse to one side, cones to the other, the rack by the door.
static func _frontage(s: Site, b: Building, point: Vector2, n: Vector2, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2]) -> void:
	s.kind = FRONTAGE
	s.building_id = b.id
	# March from the point towards the road until out of the building: its wall facing the road.
	var wall := point
	for k in 400:
		if not StreetFurniture.point_in_polygon(wall, b.outline):
			break
		wall -= n * 0.25
	s.centre = wall
	for x: float in [-3.0, -1.8, 1.8, 3.0]:
		_keep_clear(s, layout, buildings, boxes, &"bollard", Vector3(x, 0.0, 0.7), 0.0)
	_keep_clear(s, layout, buildings, boxes, &"sawhorse", Vector3(-4.8, 0.0, 0.7), 0.0)
	for x: float in [4.3, 5.0]:
		_keep_clear(s, layout, buildings, boxes, &"cone", Vector3(x, 0.0, 0.8), 0.0)
	_place_rack(s, layout, buildings, boxes, [Vector3(2.4, 0.0, 0.45), Vector3(-2.4, 0.0, 0.45), Vector3(0.0, 0.0, 0.45), Vector3(3.6, 0.0, 0.45), Vector3(-3.6, 0.0, 0.45)])
	# The guard booth beside the entrance, its window to the road and its door towards the entrance.
	var booth := MODEL_SIZE[&"guard_booth"]
	var at := Vector3(-7.0, 0.0, 0.2 + booth.z / 2.0)
	if _rect_clear(s, layout, buildings, boxes, at, booth):
		s.models.append([&"guard_booth", at, 0.0])


## Round the name board (no compound): bollards either side of it, two cones, the road-side check
## post behind the board (its door to the road) where it stands clear, the rack beside it.
static func _board_props(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2]) -> void:
	for x: float in [-2.0, 2.0]:
		_keep_clear(s, layout, buildings, boxes, &"bollard", Vector3(x, 0.0, 0.6), 0.0)
	for x: float in [2.8, 3.5]:
		_keep_clear(s, layout, buildings, boxes, &"cone", Vector3(x, 0.0, 0.6), 0.0)
	var post := MODEL_SIZE[&"checkpoint_post"]
	var at := Vector3(0.0, 0.0, -0.3 - post.z / 2.0)
	var candidates: Array[Vector3] = [Vector3(-3.0, 0.0, 0.0), Vector3(3.2, 0.0, -0.8), Vector3(-3.0, 0.0, -1.2), Vector3(0.0, 0.0, -1.5)]
	if _rect_clear(s, layout, buildings, boxes, at, post):
		s.models.append([&"checkpoint_post", at, 0.0])
		var free: Array[Vector3] = []
		for c in candidates:
			# The rack (1.2 m wide) and its pickup in front must not stand in the post.
			if absf(c.x - at.x) > post.x / 2.0 + 0.7 or c.z > at.z + post.z / 2.0 + 0.1 or c.z + 0.9 < at.z - post.z / 2.0:
				free.append(c)
		candidates = free
	_board_building(s, layout, buildings, boxes, at.z - post.z / 2.0 - 0.8)
	_place_rack(s, layout, buildings, boxes, candidates)


## A police station building behind a board (no compound fits): the larger model first, then the
## smaller, at the first spot behind the check post (or beside it) where its footprint stands clear
## of carriageways and mapped buildings. The board is then a real station, not just cones.
static func _board_building(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], behind: float) -> void:
	for id: StringName in [&"police_station_b", &"police_station_a"]:
		var size: Vector3 = MODEL_SIZE[id]
		for x: float in [0.0, -12.0, 12.0, -22.0, 22.0]:
			for dz: float in [0.0, -3.0, -7.0]:
				var at := Vector3(x, 0.0, behind + dz - size.z / 2.0)
				if _rect_clear(s, layout, buildings, boxes, at, size):
					s.models.append([id, at, 0.0])
					return


## Whether a footprint (`size`: width, height, length) centred at a local spot stands clear: its
## corners, edge middles and centre are off every carriageway and out of every building.
static func _rect_clear(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], at: Vector3, size: Vector3) -> bool:
	for i in 3:
		for j in 3:
			var p := at + Vector3((i - 1) * size.x / 2.0, 0.0, (j - 1) * size.z / 2.0)
			if not _clear(s, layout, buildings, boxes, p):
				return false
	return true


## Whether a local spot is clear: off every carriageway (ROAD_MARGIN) and out of every building.
static func _clear(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], local: Vector3) -> bool:
	var w := s.to_world(local)
	if layout != null and layout.on_carriageway(w, ROAD_MARGIN):
		return false
	return not StreetFurniture.in_building(buildings, boxes, w, 0.15)


static func _keep_clear(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], kind_name: StringName, local: Vector3, local_yaw: float) -> void:
	if _clear(s, layout, buildings, boxes, local):
		s.add_prop(kind_name, local, local_yaw)


## The rack at the first candidate where it (half a metre each side) and its pickup in front stand
## clear; none when no candidate does.
static func _place_rack(s: Site, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], candidates: Array[Vector3]) -> void:
	for c in candidates:
		if _clear(s, layout, buildings, boxes, c) and _clear(s, layout, buildings, boxes, c + Vector3(0.6, 0, 0)) and _clear(s, layout, buildings, boxes, c + Vector3(-0.6, 0, 0)) and _clear(s, layout, buildings, boxes, c + Vector3(0, 0, 0.9)):
			s.rack = c
			s.has_rack = true
			return
	s.has_rack = false
