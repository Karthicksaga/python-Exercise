class_name PlaceCatalog
extends RefCounted
## The places of the street (decision G-550): tea kadais, messes, the market sheds, beach stalls,
## bus stands, parks and the shore shrine. Three data files, read once:
## - `data/places/kinds.json` (written by `tools/places/build_kinds.py`): per kind of place the
##   model, its footprint, where its goods lie, where its people stand, sit and walk, where its
##   boards hang, and the price list of everything sold;
## - `data/places/sites.json` (written by `tools/places/bake_sites.gd`): where in the world each
##   place stands (world metres, yaw), found on free plots of the map;
## - `data/places/names.json`: the words on the boards (G-551).
##
## Pure data: no nodes, safe on a worker thread. Positions of a kind are in the model's local
## space (x across the front, y up, z towards the street; the model's origin is its street-side
## west corner); `Site.to_world` turns them into world metres.

const KINDS_PATH := "res://data/places/kinds.json"
const SITES_PATH := "res://data/places/sites.json"
const NAMES_PATH := "res://data/places/names.json"
## Side of the squares the sites are indexed by, metres.
const GRID := 500.0


## Something sold: `price` rupees for one `unit`; `type` &"produce", &"flower" (into the basket),
## &"food" or &"drink" (eaten on the spot, `health` given back).
class Item:
	extends RefCounted
	var id: String = ""
	var price: int = 0
	var unit: String = ""
	var type: StringName = &"produce"
	var health: int = 0

	func name_key() -> String:
		return "item.%s" % id

	func unit_key() -> String:
		return "unit.%s" % unit

	## Used up on the spot (eaten, drunk or played), not carried in the basket.
	func consumed() -> bool:
		return type == &"food" or type == &"drink" or type == &"play"


## Where an item lies in a place (a heap, a jar, a plate): the label floats over it and the
## ACTION button sells it within `reach` metres (measured on the ground).
class Good:
	extends RefCounted
	var item: String = ""
	var at: Vector3 = Vector3.ZERO
	var reach: float = 1.9


## Someone of a place. `role` &"vendor" or &"customer"; `cast` who can play them (&"tea", &"veg",
## &"fruit", &"flower", &"tiffin", &"shop", &"temple", &"any"); `pose` &"stand", &"talk", &"bag",
## &"drink" (standing with a glass), &"eat_stand", &"sit", &"talk_sit", &"eat", &"walk".
## Seated people: `at.y` is the seat's top and `floor` where the feet rest (model space).
class Person:
	extends RefCounted
	var role: StringName = &"customer"
	var cast: StringName = &"any"
	var pose: StringName = &"stand"
	var at: Vector3 = Vector3.ZERO
	## Heading in the model's space (0 faces away from the street, -Z).
	var yaw: float = 0.0
	var floor: float = 0.0
	## On a seat (a bench, a chair): any pose can be done sitting.
	var on_seat: bool = false
	var path: String = ""
	var phase: float = 0.0
	var speed: float = 0.0


## A board of the model that carries words: `text` &"name" (the place's name), &"stall" (a stall's
## own) or a key of `names.json` texts. Centre `at`, facing `yaw`, `size` metres, leaning `tilt`.
class Board:
	extends RefCounted
	var text: StringName = &"name"
	var at: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var size: Vector2 = Vector2.ONE
	var tilt: float = 0.0
	var index: int = 0
	## Drawn only this near, metres (0: as far as the place's people).
	var near: float = 0.0
	## The model's board is a two-sided panel: words on both faces (the board's `at` is its middle).
	var both: bool = false


## A seat of a ride: on the moving part `part`, its top at `seat` (the part's frame, pivot-relative),
## the rider facing `yaw` in that frame.
class RideSeat:
	extends RefCounted
	var part: String = ""
	var seat: Vector3 = Vector3.ZERO
	var yaw: float = 0.0


## A ride (G-557): the part that turns (`spin`, about the model's `axis` x or y at `rpm`), the
## parts that hang level (HANG_*) or bob (BOB_*, `bob` metres), the price and length of a ride, where
## the player stands to buy it, and its seats.
class Ride:
	extends RefCounted
	var spin: String = ""
	var axis: StringName = &"y"
	var rpm: float = 4.0
	var bob: float = 0.0
	var price: int = 20
	var seconds: float = 45.0
	var entry: Vector3 = Vector3.ZERO
	var entry_yaw: float = 0.0
	var seats: Array[RideSeat] = []


class Kind:
	extends RefCounted
	var id: String = ""
	var model: String = ""
	## The footprint in the plan (x across, y deep from the street): what the plot must hold.
	var rect: Rect2 = Rect2()
	## The names pool of `names.json`.
	var name_pool: String = ""
	## People, goods and words are drawn within this distance, metres.
	var near: float = 60.0
	## &"" any free ground, &"sand" a beach.
	var ground: StringName = &""
	var goods: Array[Good] = []
	var people: Array[Person] = []
	var boards: Array[Board] = []
	## Plates and tumblers the game sets on bare tables: [item, local position].
	var dishes: Array[Array] = []
	## Floors and steps to stand on that the model's own `COL_` boxes leave out (local boxes).
	var solids: Array[AABB] = []
	## The ride of this place (null: none).
	var ride: Ride = null
	## Closed walking lines, local points on the ground.
	var paths: Dictionary[String, PackedVector3Array] = {}

	func glb_path() -> String:
		return "res://assets/places/%s.glb" % model

	func atlas_path() -> String:
		return "res://assets/places/%s_atlas.png" % model


## One place in the world.
class Site:
	extends RefCounted
	var id: int = 0
	var kind: Kind = null
	## The model's origin (its street-side west corner), world metres, and its turn about up.
	var origin: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	## The neighbourhood from the map ("" unknown), for public places' names.
	var area: String = ""
	## A public name from the map for this very place ("" none): shown as it is.
	var mapped_en: String = ""
	var mapped_ta: String = ""
	var name_en: String = ""
	var name_ta: String = ""

	## A point of the model's local space (x, z) in world metres.
	func to_world(local: Vector3) -> Vector2:
		var c := cos(yaw)
		var s := sin(yaw)
		return origin + Vector2(c, -s) * local.x + Vector2(s, c) * local.z

	## A world point in the model's local ground plane (x, z).
	func to_local(world: Vector2) -> Vector2:
		var d := world - origin
		var c := cos(yaw)
		var s := sin(yaw)
		return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)

	## The middle of the footprint, world metres.
	func centre() -> Vector2:
		var r := kind.rect
		return to_world(Vector3(r.get_center().x, 0.0, -r.get_center().y))

	## Half the footprint's diagonal, metres.
	func radius() -> float:
		return kind.rect.size.length() / 2.0

	## The footprint's corners in world metres (street-side west first, clockwise seen from above).
	func corners() -> PackedVector2Array:
		var r := kind.rect
		return PackedVector2Array([
			to_world(Vector3(r.position.x, 0, -r.position.y)), to_world(Vector3(r.end.x, 0, -r.position.y)),
			to_world(Vector3(r.end.x, 0, -r.end.y)), to_world(Vector3(r.position.x, 0, -r.end.y))])

	func contains(world: Vector2, margin: float = 0.0) -> bool:
		var l := to_local(world)
		var r := kind.rect
		return l.x >= r.position.x - margin and l.x <= r.end.x + margin and -l.y >= r.position.y - margin and -l.y <= r.end.y + margin


var items: Dictionary[String, Item] = {}
var kinds: Dictionary[String, Kind] = {}
var sites: Array[Site] = []
var error: String = ""
var _grid: Dictionary[Vector2i, PackedInt32Array] = {}
var _names: Dictionary = {}


## The catalog from the three files (worker thread or loading).
static func load_files(kinds_path: String = KINDS_PATH, sites_path: String = SITES_PATH, names_path: String = NAMES_PATH) -> PlaceCatalog:
	var c := PlaceCatalog.new()
	var kinds_doc: Variant = _read(kinds_path)
	if not kinds_doc is Dictionary:
		c.error = "%s could not be read." % kinds_path
		return c
	c._parse_kinds(kinds_doc as Dictionary)
	var names_doc: Variant = _read(names_path)
	if names_doc is Dictionary:
		c._names = names_doc
	var sites_doc: Variant = _read(sites_path)
	if sites_doc is Dictionary:
		c._parse_sites(sites_doc as Dictionary)
	elif sites_path != "":
		c.error = "%s could not be read." % sites_path
	return c


static func _read(path: String) -> Variant:
	if path == "" or not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	return json.data


## A plan position `[x, deep, up]` in the model's local space.
static func local(v: Variant) -> Vector3:
	var a: Array = v
	return Vector3(float(a[0]), float(a[2]) if a.size() > 2 else 0.0, -float(a[1]))


## A plan direction `[dx, ddeep]` as a heading in the model's space (0 faces -Z, away from the street).
static func heading(v: Variant) -> float:
	var a: Array = v
	return atan2(-float(a[0]), float(a[1]))


func _parse_kinds(doc: Dictionary) -> void:
	var item_doc: Dictionary = doc.get("items", {})
	for id: String in item_doc:
		var d: Dictionary = item_doc[id]
		var it := Item.new()
		it.id = id
		it.price = int(d.get("price", 0))
		it.unit = str(d.get("unit", "piece"))
		it.type = StringName(str(d.get("type", "produce")))
		it.health = int(d.get("health", 0))
		items[id] = it
	var kind_doc: Dictionary = doc.get("kinds", {})
	for id: String in kind_doc:
		var d: Dictionary = kind_doc[id]
		var k := Kind.new()
		k.id = id
		k.model = str(d.get("model", id))
		var r: Array = d.get("rect", [0, 0, 1, 1])
		k.rect = Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
		k.name_pool = str(d.get("name", ""))
		k.near = float(d.get("near", 60.0))
		k.ground = StringName(str(d.get("ground", "")))
		for g: Dictionary in d.get("goods", []):
			var good := Good.new()
			good.item = str(g.get("item", ""))
			good.at = local(g.get("at", [0, 0, 0]))
			good.reach = float(g.get("reach", 1.9))
			k.goods.append(good)
		for p: Dictionary in d.get("people", []):
			var who := Person.new()
			who.role = StringName(str(p.get("role", "customer")))
			who.cast = StringName(str(p.get("cast", "any")))
			who.pose = StringName(str(p.get("pose", "stand")))
			who.at = local(p.get("at", [0, 0, 0]))
			who.yaw = heading(p.get("face", [0, 1]))
			who.on_seat = p.has("floor")
			who.floor = float(p.get("floor", 0.0))
			who.path = str(p.get("path", ""))
			who.phase = float(p.get("phase", 0.0))
			who.speed = float(p.get("speed", 0.0))
			k.people.append(who)
		for b: Dictionary in d.get("boards", []):
			var board := Board.new()
			board.text = StringName(str(b.get("text", "name")))
			board.at = local(b.get("at", [0, 0, 0]))
			board.yaw = heading(b.get("face", [0, -1]))
			board.size = Vector2(float(b.get("w", 1.0)), float(b.get("h", 0.3)))
			board.tilt = deg_to_rad(float(b.get("tilt", 0.0)))
			board.index = int(b.get("index", 0))
			board.near = float(b.get("near", 0.0))
			board.both = bool(b.get("both", false))
			k.boards.append(board)
		for dish: Dictionary in d.get("dishes", []):
			k.dishes.append([str(dish.get("item", "")), local(dish.get("at", [0, 0, 0]))])
		for b: Array in d.get("solids", []):
			# A plan box [x0, deep0, up0, x1, deep1, up1].
			k.solids.append(AABB(Vector3(float(b[0]), float(b[2]), -float(b[4])), Vector3(float(b[3]) - float(b[0]), float(b[5]) - float(b[2]), float(b[4]) - float(b[1]))))
		var rd: Variant = d.get("ride")
		if rd is Dictionary:
			var ride := Ride.new()
			var rdd: Dictionary = rd
			ride.spin = str(rdd.get("spin", ""))
			ride.axis = StringName(str(rdd.get("axis", "y")))
			ride.rpm = float(rdd.get("rpm", 4.0))
			ride.bob = float(rdd.get("bob", 0.0))
			ride.price = int(rdd.get("price", 20))
			ride.seconds = float(rdd.get("seconds", 45.0))
			ride.entry = local(rdd.get("entry", [0, 0, 0]))
			ride.entry_yaw = heading(rdd.get("face", [0, 1]))
			for sd: Dictionary in rdd.get("seats", []):
				var seat := RideSeat.new()
				seat.part = str(sd.get("part", ""))
				seat.seat = local(sd.get("seat", [0, 0, 0]))
				seat.yaw = heading(sd.get("face", [0, 1]))
				ride.seats.append(seat)
			k.ride = ride
		var paths: Dictionary = d.get("paths", {})
		for name: String in paths:
			var line := PackedVector3Array()
			for q: Array in paths[name]:
				line.append(Vector3(float(q[0]), 0.0, -float(q[1])))
			k.paths[name] = line
		kinds[id] = k


func _parse_sites(doc: Dictionary) -> void:
	for row: Array in doc.get("sites", []):
		# [kind, x, z, yaw degrees, area, mapped English name, mapped Tamil name]
		var k: Kind = kinds.get(str(row[0]))
		if k == null:
			continue
		add_site(k, Vector2(float(row[1]), float(row[2])), deg_to_rad(float(row[3])), str(row[4]) if row.size() > 4 else "", str(row[5]) if row.size() > 5 else "", str(row[6]) if row.size() > 6 else "")


## Adds a site (the bake tool and tests); its id is its place in the list.
func add_site(kind: Kind, origin: Vector2, yaw: float, area: String = "", mapped_en: String = "", mapped_ta: String = "") -> Site:
	var s := Site.new()
	s.id = sites.size()
	s.kind = kind
	s.origin = origin
	s.yaw = yaw
	s.area = area
	s.mapped_en = mapped_en
	s.mapped_ta = mapped_ta
	_name(s)
	sites.append(s)
	var c := s.centre()
	var reach := ceili(s.radius() / GRID)
	var cell := _cell(c)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var key := cell + Vector2i(dx, dz)
			if not _grid.has(key):
				_grid[key] = PackedInt32Array()
			_grid[key].append(s.id)
	return s


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.y / GRID))


## Sites whose centre is within `radius` of a world point (nearest first).
func near(point: Vector2, radius: float) -> Array[Site]:
	var out: Array[Site] = []
	var seen: Dictionary[int, bool] = {}
	var reach := ceili(radius / GRID)
	var cell := _cell(point)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var list: PackedInt32Array = _grid.get(cell + Vector2i(dx, dz), PackedInt32Array())
			for i in list:
				if seen.has(i):
					continue
				seen[i] = true
				if sites[i].centre().distance_to(point) <= radius:
					out.append(sites[i])
	out.sort_custom(func(a: Site, b: Site) -> bool: return a.centre().distance_squared_to(point) < b.centre().distance_squared_to(point))
	return out


func item(id: String) -> Item:
	return items.get(id)


# --- names (G-551) ----------------------------------------------------------------------------

## A stable number for a site and a purpose (never the engine's `hash`, which may change).
static func pick(site_id: int, salt: int, count: int) -> int:
	if count <= 0:
		return 0
	var h := (site_id * 2654435761 + salt * 40503 + 12345) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return (h ^ (h >> 16)) % count


func _first(site_id: int, salt: int) -> Array:
	var firsts: Array = _names.get("first", [])
	if firsts.is_empty():
		return ["", ""]
	return firsts[pick(site_id, salt, firsts.size())]


static func _fill(text: String, word: String) -> String:
	return text.replace("{0}", word).strip_edges()


func _name(s: Site) -> void:
	if s.mapped_en != "" or s.mapped_ta != "":
		s.name_en = s.mapped_en
		s.name_ta = s.mapped_ta
		return
	var pair := board_name(s, 0)
	s.name_en = pair[0]
	s.name_ta = pair[1]


## [English, Tamil] of the name board `index` of a site (index 0 is the place's own name).
func board_name(s: Site, index: int) -> Array[String]:
	var pools: Dictionary = _names.get("kinds", {})
	var pool: Dictionary = pools.get(s.kind.name_pool, {})
	if pool.is_empty():
		return ["", ""]
	var from := str(pool.get("from", "first"))
	var form: Dictionary = pool
	var by_index: Dictionary = pool.get("by_index", {})
	if by_index.has(str(index)):
		form = by_index[str(index)]
	else:
		var alts: Array = pool.get("alt", [])
		var n := pick(s.id, 7, alts.size() + 1)
		if n > 0:
			form = alts[n - 1]
	match from:
		"area":
			if s.area == "":
				var plain: Dictionary = pool.get("plain", pool)
				return [str(plain.get("en", "")), str(plain.get("ta", ""))]
			return [_fill(str(form.get("en", "")), s.area), _fill(str(form.get("ta", "")), s.area)]
		"none":
			return [str(form.get("en", "")), str(form.get("ta", ""))]
	var first := _first(s.id, 3 + index * 11)
	return [_fill(str(form.get("en", "")), str(first[0])), _fill(str(form.get("ta", "")), str(first[1]))]


## [English, Tamil] of a market stall's own board.
func stall_name(s: Site, stall: int) -> Array[String]:
	var forms: Array = _names.get("stall", [])
	if forms.is_empty():
		return ["", ""]
	var form: Dictionary = forms[pick(s.id, 100 + stall, forms.size())]
	var first := _first(s.id, 200 + stall)
	return [_fill(str(form.get("en", "")), str(first[0])), _fill(str(form.get("ta", "")), str(first[1]))]


## [English, Tamil] of a fixed text of `names.json` ("enquiry").
func fixed_text(key: String) -> Array[String]:
	var texts: Dictionary = _names.get("texts", {})
	var t: Dictionary = texts.get(key, {})
	return [str(t.get("en", "")), str(t.get("ta", ""))]


## The words of a board of a site: [English, Tamil].
func board_text(s: Site, b: Board) -> Array[String]:
	match b.text:
		&"name":
			if b.index == 0 or s.mapped_en != "" or s.mapped_ta != "":
				return [s.name_en, s.name_ta]
			return board_name(s, b.index)
		&"stall":
			return stall_name(s, b.index)
	return fixed_text(String(b.text))
