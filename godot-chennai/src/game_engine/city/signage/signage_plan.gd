class_name SignagePlan
extends RefCounted
## Where a chunk's street signage stands (decisions G-932, G-933): plain data, worked out on the
## chunk's worker from the roads, buildings and shelters the chunk already has, the same every time
## it loads. Nothing is stored in the world files.
##
## What and where (sizes estimated, after Chennai's streets; every brand invented, `SignageCatalog`):
## - **Hoardings**: flex boards on steel legs behind the footpath of primary and secondary roads
##   (and motorways), one slot every HOARDING_PITCH metres, about two in three used, turned a little
##   towards the oncoming traffic of their side; brands and public service messages.
## - **Rooftop boards** on the flat roofs of buildings of three storeys or more facing a main road.
## - **Flyover banners** hung on the fascia of raised main roads, both sides.
## - **Wall paintings** of brands and messages on side walls near roads (painted, no frame).
## - **Shop name boards** above the shutters of shop fronts (invented common names, G-551).
## - **Junction gantries**: a cantilever over the left lanes before big junctions of main roads,
##   naming the crossing road (Tamil from OSM `name:ta` where mapped, English) with arrows.
## - **Street name signs** at the mouths of named roads meeting a main road (both faces).
## - **Bus stops**: every shelter's stop name board (Tamil and English as OSM maps them, or the
##   "Bus Stop" header for stops with no name), an advertising panel inside the shelter, a lit panel
##   beside it, and on the stop pole the header plate and the route numbers of the mapped routes
##   (G-930).
## Denser by G-934, after the owner's playtest (hoardings were 1 to 2 a km on Anna Salai):
## - **Flex banners** on bamboo frames at the corners of main-road junctions.
## - **Pole kiosks**: small double-sided boards on the lamp posts of main roads (medians first).
## - **Pillar boards** on the piers of flyovers, facing the traffic under them.
## - **Road-name gantries** along named main roads every ROAD_NAME_PITCH metres (the road's own
##   name, Tamil over English, an arrow straight on), where no junction gantry is near.
## - Hoardings every 70 m with fallbacks (the other side, 15 m either way, further back) when a
##   slot is blocked; more rooftop boards, shop boards and wall paintings.

const HOARDING_KINDS: Array[StringName] = [&"primary", &"secondary", &"motorway", &"tertiary", &"residential", &"unclassified"]
## Streets below the main roads took no hoarding at all (owner, 11 Dec 2026: "near St. Thomas Mount
## nothing is populated ... populate billboards wherever the slot is empty", G-2401): tertiary roads
## and the residential lanes get them too, smaller (width, share of the slots used), and the main
## roads use every slot (was 4 in 5), with two more fall-back positions and a higher cap.
const HOARDING_MINOR: Dictionary[StringName, Vector2] = {
	&"tertiary": Vector2(7.2, 0.8),
	&"residential": Vector2(5.4, 0.35),
	&"unclassified": Vector2(5.4, 0.35),
}
const HOARDING_PITCH := 70.0
const HOARDING_SHARE := 1.0
const HOARDING_W := 9.6
const HOARDING_BOTTOM := 4.2
## Beyond the carriageway edge to the board's legs (behind the footpath), metres.
const HOARDING_SETBACK := 4.0
## Turned towards the oncoming traffic of its side, radians.
const HOARDING_TURN := 0.42
const HOARDING_GAP := 35.0
const ROOF_SHARE := 0.5
const ROOF_MIN_FLOORS := 2
const ROOF_REACH := 30.0
const ROOF_LIFT := 1.0
const FLYOVER_PITCH := 70.0
const FLYOVER_SHARE := 0.6
const FLYOVER_W := 4.8
const FLYOVER_MIN_HEIGHT := 4.5
const PAINT_SHARE := 0.15
const PAINT_BOTTOM := 3.5
const PAINT_REACH := 35.0
const SHOP_SHARE := 0.6
const SHOP_BOTTOM := 3.35
const SHOP_OFFSET := 0.2
const GANTRY_MIN_WIDTH := 9.0
const GANTRY_BEFORE := 55.0
const GANTRY_BOTTOM := 5.6
const STREET_W := 1.2
const STREET_BOTTOM := 2.2
const STREET_DEDUPE := 150.0
## Most of each kind a chunk keeps (the lettering image and the draw budget).
const MAX: Dictionary[StringName, int] = {&"hoarding": 14, &"rooftop": 6, &"flyover": 6, &"paint": 6, &"shop": 10, &"gantry": 4, &"road_name": 2, &"street": 8, &"flex": 4, &"kiosk": 8, &"pillar": 6, &"direction": 3, &"area": 2}
## Night glow of each kind (0 unlit, 1 a lit hoarding), carried to the shader in the vertex alpha.
const LIT: Dictionary[StringName, float] = {&"hoarding": 1.0, &"rooftop": 1.0, &"flyover": 0.6, &"paint": 0.0, &"shop": 0.7, &"gantry": 0.35, &"street": 0.25, &"stop": 0.9, &"stop_ad": 1.0, &"route": 0.35, &"stop_header": 0.35, &"stop_side": 1.0, &"flex": 0.3, &"kiosk": 0.9, &"pillar": 0.5, &"road_name": 0.35, &"direction": 0.35, &"area": 0.25}

## Arrow flags of a gantry.
const ARROW_LEFT := 1
const ARROW_RIGHT := 2
const ARROW_AHEAD := 4
## Hoarding slots tried when the first is blocked: [side, metres along, extra setback].
const HOARDING_TRIES: Array[Vector3] = [Vector3(1, 0, 0), Vector3(1, 15, 0), Vector3(1, -15, 0), Vector3(1, 0, 2.5), Vector3(-1, 0, 0), Vector3(-1, 15, 0), Vector3(-1, -15, 0), Vector3(1, 30, 1.5), Vector3(1, -30, 1.5), Vector3(-1, 30, 1.5), Vector3(-1, -30, 1.5), Vector3(1, 0, 6)]
const FLEX_BOTTOM := 2.2
const FLEX_TURN := 0.6
## Flex banner spots tried at a junction corner: [metres from the junction, beyond the carriageway
## edge, width].
const FLEX_TRIES: Array[Vector3] = [Vector3(20, 2.0, 4.8), Vector3(20, 1.4, 3.6), Vector3(30, 2.0, 4.8), Vector3(30, 1.4, 3.6), Vector3(14, 1.4, 3.6), Vector3(42, 1.4, 3.6)]
const KIOSK_W := 1.2
const KIOSK_BOTTOM := 3.6
const KIOSK_GAP := 25.0
const KIOSK_SHARE := {&"twin": 0.7, &"arm": 0.4}
const PILLAR_BOTTOM := 2.6
const ROAD_NAME_PITCH := 300.0
const ROAD_NAME_GAP := 150.0
const ROAD_NAME_MIN_WIDTH := 7.0
## The chunk's lettering image holds 1,024 rows: a stop board or gantry takes 2 units of 64 rows,
## a street sign or route plate half of one (two a row).
const TEXT_UNITS := 15.5
## Direction boards before a flyover's ramp or a fork of main roads (G-1905): the turn (radians) up to
## which a way counts as "ahead", and the widest turn a fork's branches may make.
const AHEAD_TURN := 0.3
const FORK_TURN := 0.8
## Area name boards (G-1905): at the main junction nearest a district's point, within this many metres.
const AREA_REACH := 450.0
const AREA_W := 2.6
const AREA_H := 0.9
const AREA_BOTTOM := 2.4


class Board:
	extends RefCounted
	var kind: StringName = &""
	## World metres: the point under the board's centre where its back meets its mount.
	var at: Vector2 = Vector2.ZERO
	## Unit direction the face looks (world XZ).
	var normal: Vector2 = Vector2.ZERO
	var width: float = 0.0
	var height: float = 0.0
	## Height of the board's lower edge above the ground (or the roof or deck it stands on: `base`).
	var bottom: float = 0.0
	var base: float = 0.0
	## Atlas cell (`SignageCatalog.arts` index), or -1 for baked lettering.
	var art: int = -1
	var text_ta: String = ""
	var text_en: String = ""
	## Lettering style for text boards: &"street", &"gantry", &"stop", &"route".
	var style: StringName = &""
	var arrows: int = 0
	## &"posts" (legs from the ground), &"roof" (legs from a roof), &"deck" (on a flyover's side),
	## &"wall" (a board on a wall), &"paint" (painted, no frame), &"cantilever" (gantry), &"blade"
	## (street sign on one post, both faces), &"none" (part of another model).
	var mount: StringName = &"posts"
	## A cantilever's post (world metres).
	var post: Vector2 = Vector2.ZERO
	var both_faces: bool = false
	var lit: float = 0.0
	## Drawn from the art's compact 2:1 cell (`SignageAtlas.compact_uv`).
	var compact: bool = false


## What a chunk's plan needs (filled by the chunk builder).
class Context:
	extends RefCounted
	var layout: CityLayout
	var square: Rect2
	var buildings: Array[Building] = []
	var boxes: Array[Rect2] = []
	var water: Array[PackedVector2Array] = []
	var spans: Array = []
	var shelters: Array[StreetFurniture.Shelter] = []
	var catalog: SignageCatalog
	var tamil: RoadNamesTa
	## Buildings drawn by another model (the building pack): no rooftop board, painting or shop board.
	var skip_buildings: Dictionary[int, bool] = {}
	## Name plates already on walls (world metres): no shop board within PLATE_CLEAR.
	var plates: PackedVector2Array = PackedVector2Array()
	## Extra test a board's feet must pass (the railway's corridor); empty: none.
	var blocked: Callable = Callable()
	## The stop header in both languages (from the i18n catalogs, `signage.stop.header`).
	var header_ta: String = ""
	var header_en: String = ""
	## The chunk's street lamp poles (pole kiosks) and flyover pier columns (`DeckMeshes.pier_spots`).
	var poles: Array[StreetFurniture.Pole] = []
	var pier_spots: PackedVector4Array = PackedVector4Array()
	var pier_sizes: PackedVector3Array = PackedVector3Array()
	## The named areas of the tile (`WorldIndex.districts`) for the area boards; the word for a
	## flyover in both languages (`signage.flyover`, read with the atlas).
	var districts: Array[Place] = []
	var flyover_ta: String = ""
	var flyover_en: String = ""


const PLATE_CLEAR := 6.0

var boards: Array[Board] = []
var stats: Dictionary[String, int] = {}
var text_units: float = 0.0


func _count(key: String, n: int = 1) -> void:
	stats[key] = stats.get(key, 0) + n


func count_of(kind: StringName) -> int:
	return int(stats.get("sign_" + String(kind), 0))


func _add(b: Board) -> void:
	b.lit = float(LIT.get(b.kind, 0.0))
	boards.append(b)
	if b.art < 0:
		text_units += _units(b.style)
	_count("sign_" + String(b.kind))
	if b.art < 0 and b.text_ta != "":
		_count("sign_tamil")


func _full(kind: StringName) -> bool:
	return count_of(kind) >= int(MAX.get(kind, 1000))


static func _units(style: StringName) -> float:
	return 2.0 if style == &"gantry" or style == &"stop" else 0.5


## Whether the chunk's lettering image has room for one more board of `style`.
func _text_room(style: StringName) -> bool:
	if text_units + _units(style) <= TEXT_UNITS:
		return true
	_count("sign_text_full")
	return false


static func for_chunk(ctx: Context) -> SignagePlan:
	var plan := SignagePlan.new()
	plan._stops(ctx)
	plan._directions(ctx)
	plan._junctions(ctx)
	plan._areas(ctx)
	plan._road_names(ctx)
	plan._hoardings(ctx)
	plan._flex(ctx)
	plan._flyovers(ctx)
	plan._pillars(ctx)
	plan._kiosks(ctx)
	plan._buildings(ctx)
	return plan


# --- Bus stops -------------------------------------------------------------------------------------

func _stops(ctx: Context) -> void:
	var w := StreetFurniture.SHELTER_WIDTH / 2.0
	var d := StreetFurniture.SHELTER_DEPTH / 2.0
	for s in ctx.shelters:
		var front := Vector2(-sin(s.yaw), -cos(s.yaw))
		var across := Vector2(cos(s.yaw), -sin(s.yaw))
		var board := Board.new()
		board.kind = &"stop"
		board.mount = &"none"
		board.at = s.position + front * (d + 0.17)
		board.normal = front
		board.width = 3.2
		board.height = 0.8
		board.bottom = StreetFurniture.SHELTER_HEIGHT - 0.05
		board.style = &"stop"
		if not _text_room(&"stop"):
			# No room left in the lettering image: the painted header board.
			board.art = ctx.catalog.stop_header
		elif s.estimated or (s.name == "" and s.name_ta == ""):
			board.text_ta = ctx.header_ta
			board.text_en = ctx.header_en
			_count("sign_stop_unnamed")
		else:
			board.text_ta = s.name_ta if s.name_ta != "" else ctx.header_ta
			board.text_en = s.name
			if s.name_ta != "":
				_count("sign_stop_tamil_name")
		_add(board)
		# The advertising panel inside, on the back wall above the bench.
		var ad := Board.new()
		ad.kind = &"stop_ad"
		ad.mount = &"none"
		ad.at = s.position - front * (d - 0.135)
		ad.normal = front
		ad.width = 3.0
		ad.height = 0.75
		ad.bottom = 1.3
		ad.art = _art_for(ctx, CityHash.unit(_hash_of(s.position), 911), 0.25)
		_add(ad)
		# A lit panel on two posts beyond the bin, away from the pole, facing the road.
		var side_at := s.position - across * (w + 1.3) + front * 0.1
		if not ctx.layout.on_carriageway(side_at, 0.4) and not StreetFurniture.in_building(ctx.buildings, ctx.boxes, side_at, 0.5):
			var panel := Board.new()
			panel.kind = &"stop_side"
			panel.mount = &"panel"
			panel.at = side_at
			panel.normal = front
			panel.width = 1.4
			panel.height = 0.7
			panel.bottom = 1.05
			panel.both_faces = true
			panel.compact = true
			panel.art = _compact_for(ctx, CityHash.unit(_hash_of(s.position), 912))
			_add(panel)
		# The stop pole beside it: the header plate and the route numbers.
		var pole := s.position + across * (w + 0.7)
		var head := Board.new()
		head.kind = &"stop_header"
		head.mount = &"none"
		head.at = pole + front * 0.105
		head.normal = front
		head.width = 0.96
		head.height = 0.24
		head.bottom = 2.64
		head.art = ctx.catalog.stop_header
		_add(head)
		if not s.routes.is_empty() and _text_room(&"route"):
			var plate := Board.new()
			plate.kind = &"route"
			plate.mount = &"none"
			plate.at = pole + front * 0.105
			plate.normal = front
			plate.width = 0.96
			plate.height = 0.24
			plate.bottom = 2.36
			plate.style = &"route"
			plate.text_en = "  ".join(s.routes)
			_add(plate)
			_count("sign_route_numbers", s.routes.size())


static func _hash_of(p: Vector2) -> int:
	return CityHash.js_round(p.x * 3.0) * 73856093 ^ CityHash.js_round(p.y * 3.0) * 19349663


## A brand, or a public service message with probability `psa`.
## Art with a compact cell (kiosks, pillar boards, shelter panels).
static func _compact_for(ctx: Context, unit: float) -> int:
	return SignageCatalog.pick(ctx.catalog.compacts, unit)


static func _art_for(ctx: Context, unit: float, psa: float) -> int:
	if unit < psa and not ctx.catalog.psas.is_empty():
		return SignageCatalog.pick(ctx.catalog.psas, unit / psa)
	return SignageCatalog.pick(ctx.catalog.brands, (unit - psa) / maxf(0.001, 1.0 - psa) if unit >= psa else unit)


# --- Checks ------------------------------------------------------------------------------------------

## Whether a foot point stands clear: off every carriageway by `margin`, out of buildings and water,
## away from shelters and other boards, and past the extra test.
func _clear(ctx: Context, p: Vector2, margin: float, building_margin: float = 0.4) -> bool:
	if ctx.layout.on_carriageway(p, margin):
		return false
	if StreetFurniture.in_building(ctx.buildings, ctx.boxes, p, building_margin):
		return false
	for poly in ctx.water:
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	for s in ctx.shelters:
		if s.position.distance_to(p) < 6.0:
			return false
	if ctx.blocked.is_valid() and bool(ctx.blocked.call(p)):
		return false
	return true


## Whether the board's footprint (its width, 1.2 m deep, a little proud of the face) overlaps any
## building outline: catches a corner that falls between the sample points (G-2402).
func _board_hits_building(ctx: Context, foot: Vector2, across: Vector2, normal: Vector2, board_w: float) -> bool:
	var hw := board_w / 2.0 + 0.3
	var rect := PackedVector2Array([foot - across * hw - normal * 0.9, foot + across * hw - normal * 0.9, foot + across * hw + normal * 0.9, foot - across * hw + normal * 0.9])
	var lo := rect[0].min(rect[1]).min(rect[2]).min(rect[3])
	var hi := rect[0].max(rect[1]).max(rect[2]).max(rect[3])
	var box := Rect2(lo, hi - lo)
	for k in ctx.buildings.size():
		if box.intersects(ctx.boxes[k]) and not Geometry2D.intersect_polygons(rect, ctx.buildings[k].outline).is_empty():
			return true
	return false


func _far_from(kinds: Array[StringName], p: Vector2, gap: float) -> bool:
	for b in boards:
		if kinds.has(b.kind) and b.at.distance_to(p) < gap:
			return false
	return true


# --- Hoardings ---------------------------------------------------------------------------------------

func _hoardings(ctx: Context) -> void:
	for span: CityLayout.RoadSpan in ctx.spans:
		var road := span.road
		if not HOARDING_KINDS.has(road.kind) or road.tunnel:
			continue
		var dist: PackedFloat64Array = ctx.layout.along[span.index]
		var blocked := ctx.layout.blocked_stretches(span.index, true)
		var from := dist[span.start]
		var to := dist[span.end]
		var phase := CityHash.unit(road.id, 921) * HOARDING_PITCH
		var k := maxi(0, ceili((from - phase) / HOARDING_PITCH))
		while phase + k * HOARDING_PITCH < to:
			var s := phase + k * HOARDING_PITCH
			k += 1
			if _full(&"hoarding"):
				return
			var minor: Vector2 = HOARDING_MINOR.get(road.kind, Vector2(HOARDING_W, HOARDING_SHARE))
			if s < from or CityHash.unit(road.id * 977 + k, 922) >= minor.y:
				continue
			var first_side := 1.0 if road.oneway or CityHash.unit(road.id * 31 + k, 923) < 0.5 else -1.0
			var placed := false
			for t in HOARDING_TRIES:
				if t.x < 0.0 and road.oneway:
					continue
				var sa := s + t.y
				if sa < from or sa > to:
					continue
				var stuck := false
				for st in blocked:
					stuck = stuck or (sa >= st.x - 8.0 and sa <= st.y + 8.0)
				if stuck:
					continue
				var at := CityLayout.point_along(road.points, dist, sa)
				var dir: Vector2 = at["dir"]
				var side := first_side * t.x
				var left := Vector2(dir.y, -dir.x)
				var foot: Vector2 = (at["p"] as Vector2) + left * side * (road.width / 2.0 + HOARDING_SETBACK + t.z)
				# Faces the road, turned towards the traffic coming along its side (India keeps left).
				var normal := (-left * side * cos(HOARDING_TURN) - dir * side * sin(HOARDING_TURN)).normalized()
				if not ctx.square.has_point(foot) or not _far_from([&"hoarding", &"gantry", &"road_name"], foot, HOARDING_GAP):
					continue
				var across := Vector2(normal.y, -normal.x)
				var board_w := minor.x
				# The whole footprint (G-2402): seven points across the board at its back, middle and
				# face, so a building corner between the old three points cannot poke through it.
				var ok := true
				for i in 7:
					var along_board := across * (board_w / 2.0 - 0.2) * (float(i) / 3.0 - 1.0)
					for depth: float in [-0.6, 0.0, 0.6]:
						ok = ok and _clear(ctx, foot + along_board + normal * depth, 0.6 if i % 3 != 0 or depth != 0.0 else 1.2)
				if ok:
					ok = not _board_hits_building(ctx, foot, across, normal, board_w)
				if not ok:
					continue
				var b := Board.new()
				b.kind = &"hoarding"
				b.at = foot
				b.normal = normal
				b.width = board_w
				b.height = board_w / 4.0
				b.bottom = HOARDING_BOTTOM
				b.mount = &"posts"
				b.art = _art_for(ctx, CityHash.unit(road.id * 131 + k, 924), 0.18)
				_add(b)
				placed = true
				break
			if not placed:
				_count("sign_hoarding_blocked")


# --- Flyover banners ---------------------------------------------------------------------------------

func _flyovers(ctx: Context) -> void:
	for span: CityLayout.RoadSpan in ctx.spans:
		var road := span.road
		if not road.is_raised() or not road.is_main() or road.tunnel:
			continue
		var pts := road.points
		var dist: PackedFloat64Array = ctx.layout.along[span.index]
		var phase := CityHash.unit(road.id, 931) * FLYOVER_PITCH
		for i in range(span.start, span.end):
			var a := dist[i]
			var b := dist[i + 1]
			var k := ceili((a - phase) / FLYOVER_PITCH)
			while phase + k * FLYOVER_PITCH < b:
				var s := phase + k * FLYOVER_PITCH
				k += 1
				if _full(&"flyover"):
					return
				if s < a or CityHash.unit(road.id * 389 + k, 932) >= FLYOVER_SHARE:
					continue
				var t := (s - a) / maxf(0.001, b - a)
				var y := road.height_at(i, t)
				if y < FLYOVER_MIN_HEIGHT:
					continue
				var dir := (pts[i + 1] - pts[i]).normalized()
				var left := Vector2(dir.y, -dir.x)
				var side := 1.0 if (k % 2) == 0 else -1.0
				var foot := pts[i].lerp(pts[i + 1], t) + left * side * (road.width / 2.0 + 0.32)
				if not ctx.square.has_point(foot):
					continue
				var board := Board.new()
				board.kind = &"flyover"
				board.at = foot
				board.normal = left * side
				board.width = FLYOVER_W
				board.height = FLYOVER_W / 4.0
				board.base = y
				board.bottom = -1.35
				board.mount = &"deck"
				board.art = _art_for(ctx, CityHash.unit(road.id * 53 + k, 933), 0.2)
				_add(board)


# --- Buildings: rooftop boards, wall paintings, shop name boards -----------------------------------

func _buildings(ctx: Context) -> void:
	for bi in ctx.buildings.size():
		var b := ctx.buildings[bi]
		if ctx.skip_buildings.has(bi) or b.min_height > 0.0 or b.outline.size() < 3:
			continue
		var c := _centre(b.outline)
		if not ctx.square.has_point(c):
			continue
		var u := CityHash.unit(b.id, 941)
		if u < ROOF_SHARE and b.floors >= ROOF_MIN_FLOORS and not _full(&"rooftop"):
			if _rooftop(ctx, b, c):
				continue
		var v := CityHash.unit(b.id, 942)
		if v < PAINT_SHARE and b.floors >= 2 and not _full(&"paint"):
			if _painting(ctx, b, c):
				continue
		var w := CityHash.unit(b.id, 943)
		if w < SHOP_SHARE and not _full(&"shop"):
			_shop_board(ctx, b)


static func _centre(outline: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in outline:
		c += p
	return c / maxf(1.0, float(outline.size()))


## The outward unit normal of edge i (away from the centroid).
static func _outward(outline: PackedVector2Array, i: int, c: Vector2) -> Vector2:
	var p := outline[i]
	var q := outline[(i + 1) % outline.size()]
	var dir := (q - p).normalized()
	var n := Vector2(dir.y, -dir.x)
	if n.dot((p + q) * 0.5 - c) < 0.0:
		n = -n
	return n


func _rooftop(ctx: Context, b: Building, c: Vector2) -> bool:
	var frame := BuildingMeshes.frame_of(b)
	if bool(frame["tiled"]):
		return false
	var hit := ctx.layout.nearest_road_point(c)
	if hit.is_empty():
		return false
	var road: Road = ctx.layout.roads[int(hit["road_index"])]
	if not road.is_main() or float(hit["distance"]) > ROOF_REACH + 20.0:
		return false
	var at: Vector2 = hit["point"]
	var best := -1
	var best_d := INF
	for i in b.outline.size():
		var p := b.outline[i]
		var q := b.outline[(i + 1) % b.outline.size()]
		if p.distance_to(q) < 8.0:
			continue
		var d := ((p + q) * 0.5).distance_to(at)
		if d < best_d:
			best_d = d
			best = i
	if best < 0 or best_d > ROOF_REACH:
		return false
	var p0 := b.outline[best]
	var q0 := b.outline[(best + 1) % b.outline.size()]
	var n := _outward(b.outline, best, c)
	var width := clampf(p0.distance_to(q0) * 0.8, 6.0, 12.0)
	var board := Board.new()
	board.kind = &"rooftop"
	board.at = (p0 + q0) * 0.5 - n * 0.9
	board.normal = n
	board.width = width
	board.height = width / 4.0
	board.base = float(frame["roof_y"])
	board.bottom = ROOF_LIFT
	board.mount = &"roof"
	board.art = _art_for(ctx, CityHash.unit(b.id, 944), 0.15)
	# Its frame stands on the roof: the board's ends must stay over this roof.
	var across := Vector2(n.y, -n.x)
	for q: Vector2 in [board.at + across * (width / 2.0 - 0.3), board.at - across * (width / 2.0 - 0.3)]:
		if not StreetFurniture.point_in_polygon(q, b.outline):
			return false
	_add(board)
	return true


func _painting(ctx: Context, b: Building, c: Vector2) -> bool:
	var frame := BuildingMeshes.frame_of(b)
	for i in b.outline.size():
		var p := b.outline[i]
		var q := b.outline[(i + 1) % b.outline.size()]
		var length := p.distance_to(q)
		if length < 7.0:
			continue
		var mid := (p + q) * 0.5
		var n := _outward(b.outline, i, c)
		var hit := ctx.layout.nearest_road_point(mid + n * 2.0)
		if hit.is_empty() or float(hit["distance"]) > PAINT_REACH:
			continue
		# A side wall: running across the road, not along it, seen from the road.
		var road_dir := Vector2(-sin(float(hit["heading"])), -cos(float(hit["heading"])))
		if absf((q - p).normalized().dot(road_dir)) > 0.45:
			continue
		var width := minf(length - 1.0, 7.2)
		var height := width / 4.0
		if float(frame["upper_top"]) < PAINT_BOTTOM + height + 0.4:
			continue
		var out := mid + n * 1.5
		if StreetFurniture.in_building(ctx.buildings, ctx.boxes, out, 0.0) or ctx.layout.on_carriageway(out, 0.0):
			continue
		var board := Board.new()
		board.kind = &"paint"
		board.at = mid + n * 0.03
		board.normal = n
		board.width = width
		board.height = height
		board.bottom = PAINT_BOTTOM
		board.mount = &"paint"
		board.art = _art_for(ctx, CityHash.unit(b.id, 945), 0.35)
		_add(board)
		return true
	return false


func _shop_board(ctx: Context, b: Building) -> void:
	var plan := BuildingMeshes.plan_facade(b, ctx.spans)
	if plan.shop_walls.is_empty() or plan.balconies or b.height < SHOP_BOTTOM + 1.4:
		return
	var walls: Array[int] = []
	walls.assign(plan.shop_walls.keys())
	walls.sort()
	var c := _centre(b.outline)
	for i in walls:
		var p := b.outline[i]
		var q := b.outline[(i + 1) % b.outline.size()]
		var length := p.distance_to(q)
		if length < 3.0:
			continue
		var mid := (p + q) * 0.5
		var near_plate := false
		for pl in ctx.plates:
			near_plate = near_plate or pl.distance_to(mid) < PLATE_CLEAR
		if near_plate:
			return
		var n := _outward(b.outline, i, c)
		var width := clampf(length * 0.6, 2.4, 4.0)
		var board := Board.new()
		board.kind = &"shop"
		board.at = mid + n * SHOP_OFFSET
		board.normal = n
		board.width = width
		board.height = width / 4.0
		board.bottom = SHOP_BOTTOM
		board.mount = &"wall"
		board.art = SignageCatalog.pick(ctx.catalog.shops, CityHash.unit(b.id, 946))
		_add(board)
		return


# --- Direction boards and area boards (G-1905) ------------------------------------------------------

## The ways out of a node: [road, point index k, step to the neighbour, unit direction away].
func _ways_out(ctx: Context, p: Vector2) -> Array[Array]:
	var out: Array[Array] = []
	for arm in _arms_at(ctx, p):
		var road := ctx.layout.roads[arm.x]
		for step: int in [-1, 1]:
			var n := arm.y + step
			if n < 0 or n >= road.points.size():
				continue
			var d := road.points[n] - road.points[arm.y]
			if d.length() > 0.01:
				out.append([road, arm.y, step, d.normalized()])
	return out


## Main-road nodes of degree 3 or more whose approaches may hold this chunk's boards.
func _nodes_near(ctx: Context, grow: float) -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	var area := ctx.square.grow(grow)
	for span: CityLayout.RoadSpan in ctx.spans:
		if not span.road.is_main():
			continue
		for i in range(maxi(0, span.start - 3), mini(span.road.points.size(), span.end + 4)):
			var p := span.road.points[i]
			var key := CityLayout.node_key(p)
			var node: CityLayout.RoadNode = ctx.layout.nodes.get(key)
			if node != null and node.degree >= 3 and area.has_point(p):
				out[key] = p
	return out


## Whether traffic may drive along `road` from its point k + step towards point k.
static func _drives_in(road: Road, step: int) -> bool:
	return not road.oneway or step == -1


## The arrow a turn from heading `to_j` onto `dir` gets.
static func _arrow_for(to_j: Vector2, dir: Vector2) -> int:
	if absf(to_j.angle_to(dir)) < AHEAD_TURN:
		return ARROW_AHEAD
	return ARROW_LEFT if dir.dot(Vector2(to_j.y, -to_j.x)) > 0.0 else ARROW_RIGHT


## A gantry GANTRY_BEFORE metres before node `j` on the approach along `road` (from point k + step).
func _direction_board(ctx: Context, road: Road, k: int, step: int, ta: String, en: String, arrows: int) -> void:
	if _full(&"direction") or not _text_room(&"gantry"):
		return
	var walk := _walk(road.points, k, step, GANTRY_BEFORE)
	if walk.is_empty():
		return
	var at: Vector2 = walk["p"]
	var to_j: Vector2 = walk["dir"]
	var left := Vector2(to_j.y, -to_j.x)
	var width := clampf((road.width if road.oneway else road.width / 2.0) - 0.6, 3.6, 7.2)
	var centre := at + (left * (road.width / 4.0) if not road.oneway else Vector2.ZERO)
	var post := at + left * (road.width / 2.0 + 1.0)
	if not ctx.square.has_point(post) or not _clear(ctx, post, 0.4) or not _far_from([&"gantry", &"direction", &"hoarding"], post, 30.0):
		return
	var b := Board.new()
	b.kind = &"direction"
	b.at = centre
	b.post = post
	b.normal = -to_j
	b.width = width
	b.height = width / 4.0
	b.bottom = GANTRY_BOTTOM
	b.mount = &"cantilever"
	b.style = &"gantry"
	b.text_en = en
	b.text_ta = ta
	b.arrows = arrows
	_add(b)


## What a flyover's board says: its name, with the word for a flyover when the name lacks it.
func _flyover_text(ctx: Context, road: Road) -> PackedStringArray:
	var en := road.name
	var ta := tamil_of(ctx, road.name)
	var says_it := en.containsn("flyover") or en.containsn("bridge")
	if en == "":
		return PackedStringArray([ctx.flyover_ta, ctx.flyover_en])
	if not says_it:
		en = "%s %s" % [en, ctx.flyover_en]
		ta = ("%s %s" % [ta, ctx.flyover_ta]) if ta != "" else ctx.flyover_ta
	return PackedStringArray([ta, en])


## Boards before the foot of a flyover's ramp and before a fork of two named main roads: drivers see
## which way goes up (or which road is which) before they must choose.
func _directions(ctx: Context) -> void:
	var points := _nodes_near(ctx, GANTRY_BEFORE + 10.0)
	var keys: Array[int] = []
	keys.assign(points.keys())
	keys.sort()
	for key in keys:
		var j := points[key]
		var ways := _ways_out(ctx, j)
		for w: Array in ways:
			var road: Road = w[0]
			var step: int = w[2]
			if not road.is_main() or road.is_raised() or road.width < 6.0 or not _drives_in(road, step):
				continue
			var to_j: Vector2 = -(w[3] as Vector2)
			var ramp: Array = []
			var branches: Array[Array] = []
			for o: Array in ways:
				var other: Road = o[0]
				if other == road or not other.is_main() or other.width < 6.0:
					continue
				var dir: Vector2 = o[3]
				if (other.oneway and int(o[2]) != 1) or absf(to_j.angle_to(dir)) > FORK_TURN:
					continue
				# The foot of a ramp: a raised road leaving the node near the ground.
				if other.is_raised() and other.height_at(int(o[1]) if int(o[2]) == 1 else int(o[1]) - 1, 0.0 if int(o[2]) == 1 else 1.0) < 1.0:
					ramp = o
				branches.append(o)
			if not ramp.is_empty():
				var text := _flyover_text(ctx, ramp[0] as Road)
				_direction_board(ctx, road, int(w[1]), step, text[0], text[1], _arrow_for(to_j, ramp[3] as Vector2))
			elif branches.size() == 2:
				var a: Road = branches[0][0]
				var b: Road = branches[1][0]
				if a.name == "" or b.name == "" or a.name == b.name:
					continue
				var da: Vector2 = branches[0][3]
				var db: Vector2 = branches[1][3]
				# Left branch first: the larger turn to the left.
				if to_j.angle_to(da) > to_j.angle_to(db):
					var tmp := a
					a = b
					b = tmp
				var ta_a := tamil_of(ctx, a.name)
				var ta_b := tamil_of(ctx, b.name)
				var ta := ("%s / %s" % [ta_a, ta_b]) if ta_a != "" and ta_b != "" else ""
				_direction_board(ctx, road, int(w[1]), step, ta, "%s / %s" % [a.name, b.name], ARROW_LEFT | ARROW_RIGHT)


## An area name board at the main junction nearest each named area's point (one place, so every
## chunk agrees which junction it is): blue, both faces, on the widest road's left corner.
func _areas(ctx: Context) -> void:
	for d in ctx.districts:
		if d.name == "" or _full(&"area") or not ctx.square.grow(AREA_REACH).has_point(d.position):
			continue
		var best: Array = [AREA_REACH, Vector2.INF]
		ctx.layout.segments_near(d.position, AREA_REACH, func(ri: int, i: int) -> bool:
			var road := ctx.layout.roads[ri]
			if not road.is_main() or road.is_raised():
				return false
			for p: Vector2 in [road.points[i], road.points[i + 1]]:
				var node: CityLayout.RoadNode = ctx.layout.nodes.get(CityLayout.node_key(p))
				var dist := p.distance_to(d.position)
				if node != null and node.degree >= 3 and dist < float(best[0]):
					best[0] = dist
					best[1] = p
			return false)
		var j: Vector2 = best[1]
		if j == Vector2.INF or not ctx.square.has_point(j) or not _text_room(&"street"):
			continue
		var widest: Array = []
		for w: Array in _ways_out(ctx, j):
			var road: Road = w[0]
			if road.is_main() and not road.is_raised() and (widest.is_empty() or road.width > (widest[0] as Road).width):
				widest = w
		if widest.is_empty():
			continue
		var road: Road = widest[0]
		var walk := _walk(road.points, int(widest[1]), int(widest[2]), 14.0)
		if walk.is_empty():
			continue
		var to_j: Vector2 = walk["dir"]
		var foot: Vector2 = (walk["p"] as Vector2) + Vector2(to_j.y, -to_j.x) * (road.width / 2.0 + 1.6)
		if not _clear(ctx, foot, 0.5) or not _far_from([&"area", &"street"], foot, 4.0):
			continue
		var b := Board.new()
		b.kind = &"area"
		b.at = foot
		b.normal = -to_j
		b.width = AREA_W
		b.height = AREA_H
		b.bottom = AREA_BOTTOM
		b.mount = &"blade"
		b.style = &"street"
		b.both_faces = true
		b.text_en = d.name
		b.text_ta = tamil_of(ctx, d.name)
		_add(b)


# --- Junctions: gantries and street name signs ------------------------------------------------------

## The main-road junctions of the chunk: node key -> world point, from the chunk's main-road spans.
func _junction_points(ctx: Context) -> Dictionary[int, Vector2]:
	var out: Dictionary[int, Vector2] = {}
	for span: CityLayout.RoadSpan in ctx.spans:
		if not span.road.is_main():
			continue
		for i in range(span.start, span.end + 1):
			var p := span.road.points[i]
			var key := CityLayout.node_key(p)
			var node: CityLayout.RoadNode = ctx.layout.nodes.get(key)
			if node != null and node.degree >= 3 and ctx.square.has_point(p):
				out[key] = p
	return out


## The roads meeting at a junction point: [road index, point index] pairs.
func _arms_at(ctx: Context, p: Vector2) -> Array[Vector2i]:
	var key := CityLayout.node_key(p)
	var out: Array[Vector2i] = []
	var seen: Dictionary[int, bool] = {}
	ctx.layout.segments_near(p, 1.0, func(ri: int, i: int) -> bool:
		var road := ctx.layout.roads[ri]
		if road.kind == &"footway" or road.tunnel:
			return false
		for j: int in [i, i + 1]:
			if CityLayout.node_key(road.points[j]) == key and not seen.has(ri * 65536 + j):
				seen[ri * 65536 + j] = true
				out.append(Vector2i(ri, j))
		return false)
	return out


func _junctions(ctx: Context) -> void:
	var points := _junction_points(ctx)
	var keys: Array[int] = []
	keys.assign(points.keys())
	keys.sort()
	for key in keys:
		var j := points[key]
		var arms := _arms_at(ctx, j)
		for arm in arms:
			var road := ctx.layout.roads[arm.x]
			_gantries(ctx, j, road, arm.y, arms)
		for arm in arms:
			_street_sign(ctx, j, ctx.layout.roads[arm.x], arm.y, arms)


## Gantries on the approaches of `road` to junction `j` (point index `k`), naming the crossing road.
func _gantries(ctx: Context, j: Vector2, road: Road, k: int, arms: Array[Vector2i]) -> void:
	if not road.is_main() or road.width < GANTRY_MIN_WIDTH or road.is_raised():
		return
	var crossing := ""
	var crossing_road: Road = null
	var crossing_k := -1
	for arm in arms:
		var other := ctx.layout.roads[arm.x]
		# A busway is mapped as a main road but is no destination for general traffic.
		if other.id != road.id and other.name != "" and other.name != road.name and other.is_main() and not other.name.containsn("busway"):
			if crossing_road == null or other.width > crossing_road.width:
				crossing = other.name
				crossing_road = other
				crossing_k = arm.y
	if crossing_road == null:
		return
	# Approaches: from the previous point (travelling forwards) and, two-way, from the next.
	var approaches: Array[int] = []
	if k > 0:
		approaches.append(-1)
	if k < road.points.size() - 1 and not road.oneway:
		approaches.append(1)
	for from_side in approaches:
		if _full(&"gantry") or not _text_room(&"gantry"):
			return
		var walk := _walk(road.points, k, from_side, GANTRY_BEFORE)
		if walk.is_empty():
			continue
		var at: Vector2 = walk["p"]
		var to_j: Vector2 = walk["dir"]
		var left := Vector2(to_j.y, -to_j.x)
		var span_w := road.width if road.oneway else road.width / 2.0
		var width := clampf(span_w - 0.6, 3.6, 7.2)
		var centre := at + (left * (road.width / 4.0) if not road.oneway else Vector2.ZERO)
		var post := at + left * (road.width / 2.0 + 1.0)
		if not ctx.square.has_point(post) or not _clear(ctx, post, 0.4) or not _far_from([&"gantry", &"hoarding"], post, 30.0):
			continue
		var b := Board.new()
		b.kind = &"gantry"
		b.at = centre
		b.post = post
		b.normal = -to_j
		b.width = width
		b.height = width / 4.0
		b.bottom = GANTRY_BOTTOM
		b.mount = &"cantilever"
		b.style = &"gantry"
		b.text_en = crossing
		b.text_ta = tamil_of(ctx, crossing)
		b.arrows = _arrows(crossing_road, crossing_k, to_j)
		_add(b)


## Which ways the crossing road goes from the junction, seen by traffic heading `to_j`.
static func _arrows(crossing: Road, k: int, to_j: Vector2) -> int:
	var left := Vector2(to_j.y, -to_j.x)
	var out := 0
	for n: int in [k - 1, k + 1]:
		if n < 0 or n >= crossing.points.size():
			continue
		var d := (crossing.points[n] - crossing.points[k]).normalized()
		if d.dot(left) > 0.35:
			out |= ARROW_LEFT
		elif d.dot(left) < -0.35:
			out |= ARROW_RIGHT
	return out


## The point `dist` metres from point k of a polyline, walking towards index k + step, and the unit
## direction from there back towards point k; {} when the line is shorter.
static func _walk(points: PackedVector2Array, k: int, step: int, dist: float) -> Dictionary:
	var left := dist
	var i := k
	while i + step >= 0 and i + step < points.size():
		var a := points[i]
		var b := points[i + step]
		var l := a.distance_to(b)
		if l >= left and l > 0.001:
			var p := a.lerp(b, left / l)
			return {"p": p, "dir": (a - b).normalized()}
		left -= l
		i += step
	return {}


## The mapped Tamil name of a road (`RoadNamesTa`), or "" for names many roads share: the table is
## keyed by the English name, so "1st Main Road" would carry one neighbourhood's Tamil name to every
## other 1st Main Road (OSM's `name:ta` there often names the area). Numbered names are left English.
## A name with a bracketed alias falls back to the name before the bracket.
static func tamil_of(ctx: Context, name: String) -> String:
	if ctx.tamil == null:
		return ""
	for i in name.length():
		if name.unicode_at(i) >= 0x30 and name.unicode_at(i) <= 0x39:
			return ""
	var ta := ctx.tamil.tamil_of(name)
	# "Anna Salai (Mount Road)": OSM maps the Tamil on "Anna Salai"; the bracket is an alias.
	if ta == "" and name.contains(" ("):
		ta = ctx.tamil.tamil_of(name.substr(0, name.find(" (")).strip_edges())
	return ta


## A street name sign at the mouth of a named road meeting the junction.
func _street_sign(ctx: Context, j: Vector2, road: Road, k: int, arms: Array[Vector2i]) -> void:
	if road.name == "" or road.kind == &"service" or _full(&"street") or not _text_room(&"street"):
		return
	for b in boards:
		if b.kind == &"street" and b.text_en == road.name and b.at.distance_to(j) < STREET_DEDUPE:
			return
	var widest := 0.0
	for arm in arms:
		var other := ctx.layout.roads[arm.x]
		if other.id != road.id:
			widest = maxf(widest, other.width)
	for step: int in [1, -1]:
		var walk := _walk(road.points, k, step, widest / 2.0 + 4.0)
		if walk.is_empty():
			continue
		var p: Vector2 = walk["p"]
		var into := -(walk["dir"] as Vector2)
		var left := Vector2(into.y, -into.x)
		var foot := p + left * (road.width / 2.0 + 1.1)
		if not ctx.square.has_point(foot) or not _clear(ctx, foot, 0.3, 0.2):
			continue
		var b := Board.new()
		b.kind = &"street"
		b.at = foot
		b.normal = left
		b.width = STREET_W
		b.height = STREET_W / 4.0
		b.bottom = STREET_BOTTOM
		b.mount = &"blade"
		b.both_faces = true
		b.style = &"street"
		b.text_en = road.name
		b.text_ta = tamil_of(ctx, road.name)
		_add(b)
		return


# --- Denser street advertising (G-934) ---------------------------------------------------------------

## Flex banners on bamboo frames at the corners of main-road junctions, on the left of the traffic
## coming in along each arm, facing the road and turned towards that traffic.
func _flex(ctx: Context) -> void:
	var points := _junction_points(ctx)
	var keys: Array[int] = []
	keys.assign(points.keys())
	keys.sort()
	for key in keys:
		var j := points[key]
		for arm in _arms_at(ctx, j):
			if _full(&"flex"):
				return
			var road := ctx.layout.roads[arm.x]
			if road.kind == &"service" or road.kind == &"footway" or road.is_raised() or road.tunnel:
				continue
			if road.oneway and arm.y == 0:
				continue
			# Traffic comes in from the far end: walk from the junction away along the arm.
			for step: int in [1, -1]:
				if road.oneway and step == 1:
					continue
				var placed := false
				for t in FLEX_TRIES:
					var walk := _walk(road.points, arm.y, step, t.x)
					if walk.is_empty():
						continue
					var to_j: Vector2 = walk["dir"]
					var left := Vector2(to_j.y, -to_j.x)
					var foot: Vector2 = (walk["p"] as Vector2) + left * (road.width / 2.0 + t.y)
					# Faces the road, turned towards the traffic coming in behind it.
					var normal := (-left * cos(FLEX_TURN) - to_j * sin(FLEX_TURN)).normalized()
					var across := Vector2(normal.y, -normal.x)
					if not ctx.square.has_point(foot) or not _far_from([&"flex", &"hoarding", &"gantry", &"road_name"], foot, 25.0):
						continue
					var ok := true
					for q: Vector2 in [foot, foot + across * (t.z / 2.0 - 0.1), foot - across * (t.z / 2.0 - 0.1)]:
						ok = ok and _clear(ctx, q, 0.3, 0.2)
					if not ok:
						continue
					var b := Board.new()
					b.kind = &"flex"
					b.at = foot
					b.normal = normal
					b.width = t.z
					b.height = t.z / 4.0
					b.bottom = FLEX_BOTTOM
					b.mount = &"flex"
					b.art = _art_for(ctx, CityHash.unit(_hash_of(foot), 951), 0.3)
					_add(b)
					placed = true
					break
				if placed:
					break


## Pole kiosks: a small board each side of a lamp post of a main road, facing along the road, high
## enough to clear a bus; only where the board's ends stay off the carriageway.
func _kiosks(ctx: Context) -> void:
	for pole in ctx.poles:
		if _full(&"kiosk"):
			return
		if not KIOSK_SHARE.has(pole.kind) or not ctx.square.has_point(pole.position):
			continue
		if CityHash.unit(_hash_of(pole.position), 961) >= float(KIOSK_SHARE[pole.kind]):
			continue
		var hit := ctx.layout.nearest_road_point(pole.position)
		if hit.is_empty():
			continue
		var road: Road = ctx.layout.roads[int(hit["road_index"])]
		if not road.is_main() or road.is_raised() or road.tunnel or float(hit["distance"]) > road.width / 2.0 + 6.0:
			continue
		if not _far_from([&"kiosk"], pole.position, KIOSK_GAP):
			continue
		var heading := float(hit["heading"])
		var dir := Vector2(-sin(heading), -cos(heading))
		var across := Vector2(dir.y, -dir.x)
		var width := 0.0
		for w: float in [KIOSK_W, 0.8]:
			if not ctx.layout.on_carriageway(pole.position + across * (w / 2.0), 0.0) and not ctx.layout.on_carriageway(pole.position - across * (w / 2.0), 0.0):
				width = w
				break
		if width == 0.0:
			continue
		var b := Board.new()
		b.kind = &"kiosk"
		b.at = pole.position
		b.normal = dir
		b.width = width
		b.height = width / 2.0
		b.bottom = KIOSK_BOTTOM
		b.mount = &"kiosk"
		b.both_faces = true
		b.compact = true
		b.art = _compact_for(ctx, CityHash.unit(_hash_of(pole.position), 962))
		_add(b)


## Boards on the faces of flyover piers that look along the road, below the cap beam.
func _pillars(ctx: Context) -> void:
	for i in ctx.pier_spots.size():
		if _full(&"pillar"):
			return
		var spot := ctx.pier_spots[i]
		var size := ctx.pier_sizes[i]
		var c := Vector2(spot.x, spot.y)
		var u := Vector2(spot.z, spot.w)
		if not ctx.square.has_point(c) or CityHash.unit(_hash_of(c), 971) >= 0.6:
			continue
		var width := clampf(size.y * 2.0 - 0.2, 0.0, 1.8)
		if width < 1.0 or size.z < PILLAR_BOTTOM + width / 2.0 + 0.4:
			continue
		for way: float in [1.0, -1.0]:
			var b := Board.new()
			b.kind = &"pillar"
			b.at = c + u * way * size.x
			b.normal = u * way
			b.width = width
			b.height = width / 2.0
			b.bottom = PILLAR_BOTTOM
			b.mount = &"pillar"
			b.compact = true
			b.art = _compact_for(ctx, CityHash.unit(_hash_of(c) + int(way), 972))
			_add(b)


## Road-name gantries along named main roads: the road's own name, an arrow straight on, every
## ROAD_NAME_PITCH metres (alternating directions on two-way roads) where no gantry is near.
func _road_names(ctx: Context) -> void:
	for span: CityLayout.RoadSpan in ctx.spans:
		var road := span.road
		if road.name == "" or not road.is_main() or road.is_raised() or road.tunnel or road.width < ROAD_NAME_MIN_WIDTH:
			continue
		if road.name.containsn("busway"):
			continue
		var dist: PackedFloat64Array = ctx.layout.along[span.index]
		var from := dist[span.start]
		var to := dist[span.end]
		var phase := CityHash.unit(road.id, 981) * ROAD_NAME_PITCH
		var k := maxi(0, ceili((from - phase) / ROAD_NAME_PITCH))
		while phase + k * ROAD_NAME_PITCH < to:
			var s := phase + k * ROAD_NAME_PITCH
			k += 1
			if _full(&"road_name") or not _text_room(&"gantry"):
				return
			if s < from:
				continue
			var at := CityLayout.point_along(road.points, dist, s)
			var dir: Vector2 = at["dir"]
			# Traffic heading `go` sees the board; two-way roads alternate.
			var go := dir if road.oneway or (k % 2) == 0 else -dir
			var left := Vector2(go.y, -go.x)
			var p: Vector2 = at["p"]
			var centre := p + (left * (road.width / 4.0) if not road.oneway else Vector2.ZERO)
			var post := p + left * (road.width / 2.0 + 1.0)
			if not ctx.square.has_point(post) or not _clear(ctx, post, 0.4) or not _far_from([&"gantry", &"road_name"], post, ROAD_NAME_GAP):
				continue
			var span_w := road.width if road.oneway else road.width / 2.0
			var width := clampf(span_w - 0.6, 3.6, 7.2)
			var b := Board.new()
			b.kind = &"road_name"
			b.at = centre
			b.post = post
			b.normal = -go
			b.width = width
			b.height = width / 4.0
			b.bottom = GANTRY_BOTTOM
			b.mount = &"cantilever"
			b.style = &"gantry"
			b.text_en = road.name
			b.text_ta = tamil_of(ctx, road.name)
			b.arrows = ARROW_AHEAD
			_add(b)
