class_name OpenFronts
extends RefCounted
## Open shop fronts (G-1700): which shop bays of the city stand open with a room behind the
## opening, and that room's walls, floor and ceiling, baked into the chunk's meshes on the worker
## thread with the rest of the facade. What stands inside (counter, goods, the keeper) is drawn
## near the player only by `ShopsLayer` (src/app/shops_layer/) from the `Spot`s recorded here.
##
## A bay opens when its shop is not shuttered (`BuildingMeshes.shops_on_wall` state lit or dark),
## its signboard's category has a goods set (`KINDS_BY_CATEGORY`), the bay is wide enough and the
## room fits inside the building's footprint. The start streets' shops can be given a kind by
## `start_shops` (data/shops/start_shops.json, written by tools/shops/pick_start_shops.gd), so the
## player meets every first kind of shop near the start (the sign then shows that kind's word).
## Sizes are estimated from typical Chennai street shops, not mapped. Pure data: worker-thread safe
## once `shared()` has been read on the main thread.

const START_PATH := "res://data/shops/start_shops.json"
## Height of the opening (the rolled shutter sits at its top; the signboard starts at 2.5 m).
const OPENING_TOP := 2.45
## How deep the room behind the opening is, metres: the wanted depth and the least that still holds
## a counter, a keeper and a back shelf.
const DEPTH := 2.7
const MIN_DEPTH := 2.4
## Side margin of the opening inside its bay, and the bay widths that can open.
const MARGIN := 0.1
const MIN_WIDTH := 2.6
const MAX_WIDTH := 4.4
## The goods sets are made for this opening width (the layer scales them across).
const DESIGN_WIDTH := 3.2

## The goods set (shop kind) each signboard category can hold; several kinds share a board (a
## fruit stall and a vegetable stall both say VEGETABLES). Picked by a stable hash per bay.
const KINDS_BY_CATEGORY: Dictionary[String, Array] = {
	"vegetables": [&"fruit", &"vegetables"],
	"snacks": [&"snacks", &"juice"],
	"sweets": [&"snacks"],
	"tea": [&"tea"],
	"coffee": [&"tea"],
	"grocery": [&"grocery"],
	"supermarket": [&"grocery"],
	"pharmacy": [&"medical"],
	"mobile": [&"mobile"],
	"electronics": [&"mobile"],
	"fish": [&"fish"],
	"carrom": [&"carrom"],
	"bakery": [&"bakery"],
	"textiles": [&"textiles"],
	"hardware": [&"hardware"],
	"salon": [&"salon"],
	"tailor": [&"tailor"],
	"flowers": [&"flowers"],
	"books": [&"books"],
	"stationery": [&"books"],
	"footwear": [&"footwear"],
	"repair": [&"repair"],
}
## The board each kind shows when the start streets give a bay that kind.
const CATEGORY_OF_KIND: Dictionary[StringName, String] = {
	&"fruit": "vegetables", &"vegetables": "vegetables", &"snacks": "snacks", &"juice": "snacks",
	&"tea": "tea", &"grocery": "grocery", &"medical": "pharmacy", &"mobile": "mobile", &"fish": "fish",
	&"carrom": "carrom", &"bakery": "bakery", &"textiles": "textiles", &"hardware": "hardware",
	&"salon": "salon", &"tailor": "tailor", &"flowers": "flowers", &"books": "books",
	&"footwear": "footwear", &"repair": "repair",
}

## Interior colours (linear, multiplied into the plaster of the facade atlas).
const WALL_IN := Color(0.62, 0.58, 0.5)
const CEILING := Color(0.42, 0.4, 0.37)
const FLOOR := Color(0.36, 0.14, 0.09)


## One open shop: where its opening is (world metres, the middle of the opening on the facade
## line), which way the wall faces (`yaw`: the room's +Z points out, `atan2(n.x, n.y)` as G-763),
## the opening's width and the room's depth, the signboard category and the goods kind, and which
## building, wall and bay it is (stable ids for the save and tests). `lit` when the shop's tube
## light is on after dark.
class Spot:
	extends RefCounted
	var at: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var width: float = DESIGN_WIDTH
	var depth: float = DEPTH
	var category: int = 0
	var kind: StringName = &""
	var building: int = 0
	var wall: int = 0
	var bay: int = 0
	var lit: bool = false

	## The outward normal of the wall (world XZ).
	func normal() -> Vector2:
		return Vector2(sin(yaw), cos(yaw))

	## A point in the room's frame (x along the opening, right as seen from the street; z out of the
	## room towards the street) in world metres.
	func to_world(x: float, z: float) -> Vector2:
		var n := normal()
		var right := Vector2(n.y, -n.x)
		return at + right * x + n * z

	## Stable key of the shop (building, wall, bay).
	func key() -> String:
		return "%d:%d:%d" % [building, wall, bay]


## Start-street kinds: "building:wall:bay" → kind.
var start_shops: Dictionary[String, StringName] = {}
var error: String = ""

## Tools only (tools/shops/pick_start_shops.gd): also record bays that could open but hold no goods
## set (kind &""), so the start streets can be given their kinds. Never set in the game.
static var collect_candidates: bool = false
static var _shared: OpenFronts = null
static var _lock := Mutex.new()


## The table of start-street shops (read once; call on the main thread before chunks build).
static func shared() -> OpenFronts:
	_lock.lock()
	if _shared == null:
		_shared = load_file()
	var out := _shared
	_lock.unlock()
	return out


## Replaces the shared table (tools and tests: an empty `OpenFronts.new()` gives no start kinds; null
## reads the file again on the next `shared()`).
static func use_table(t: OpenFronts) -> void:
	_lock.lock()
	_shared = t
	_lock.unlock()


static func load_file(path: String = START_PATH) -> OpenFronts:
	var out := OpenFronts.new()
	if not FileAccess.file_exists(path):
		return out
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		out.error = "%s could not be read." % path
		return out
	for s: Variant in (json.data as Dictionary).get("shops", []):
		if s is Dictionary:
			var d: Dictionary = s
			out.start_shops["%d:%d:%d" % [int(d.get("building", 0)), int(d.get("wall", 0)), int(d.get("bay", 0))]] = StringName(str(d.get("kind", "")))
	return out


## The kind a start-street bay is given, or &"".
func start_kind(building: int, wall: int, bay: int) -> StringName:
	return start_shops.get("%d:%d:%d" % [building, wall, bay], &"")


## The goods kind of a bay whose board shows `category_key`, or &"" when that board has none.
static func kind_for(category_key: String, building: int, wall: int, bay: int) -> StringName:
	var kinds: Array = KINDS_BY_CATEGORY.get(category_key, [])
	if kinds.is_empty():
		return &""
	return kinds[floori(CityHash.unit(building, 1701 + wall * 53 + bay * 7) * kinds.size()) % kinds.size()]


## How deep a room fits behind the opening s0..s1 of wall frame `f` (local metres, outline local
## too): DEPTH, MIN_DEPTH or 0 when even that leaves the footprint.
static func room_depth(outline: PackedVector2Array, f: BuildingMeshes.WallFrame, s0: float, s1: float) -> float:
	for depth: float in [DEPTH, MIN_DEPTH]:
		var ok := true
		for s: float in [s0 + 0.05, (s0 + s1) * 0.5, s1 - 0.05]:
			var q := f.p + f.u * s - f.n * (depth + 0.15)
			if not Geometry2D.is_point_in_polygon(q, outline):
				ok = false
				break
		if ok:
			return depth
	return 0.0


## The room behind an opening s0..s1 (wall frame `f`, local metres): side walls, ceiling and floor
## in plaster into `walls`; the back wall shows the shop-interior picture of the kit atlas (`back`
## UVs) into `kit`, so from afar the open shop reads as a lit or dim room.
static func add_room(walls: MeshBuilder, kit: MeshBuilder, f: BuildingMeshes.WallFrame, s0: float, s1: float, depth: float, plaster: Vector4, back: Vector4) -> void:
	var a0 := f.at(s0, 0.0, 0.0)
	var b0 := f.at(s1, 0.0, 0.0)
	var a1 := f.at(s0, -depth, 0.0)
	var b1 := f.at(s1, -depth, 0.0)
	var up := Vector3(0.0, OPENING_TOP, 0.0)
	var n3 := Vector3(f.n.x, 0.0, f.n.y)
	var u3 := Vector3(f.u.x, 0.0, f.u.y)
	# Back wall facing the street.
	_quad(kit, [a1, b1, b1 + up, a1 + up], n3, back, Color.WHITE)
	# Side walls facing into the room.
	_quad(walls, [a0, a1, a1 + up, a0 + up], u3, plaster, WALL_IN)
	_quad(walls, [b1, b0, b0 + up, b1 + up], -u3, plaster, WALL_IN)
	# Ceiling facing down, floor facing up (a hair above the street so it never fights the ground).
	_quad(walls, [a0 + up, a1 + up, b1 + up, b0 + up], Vector3.DOWN, plaster, CEILING)
	var lift := Vector3(0.0, 0.02, 0.0)
	_quad(walls, [a0 + lift, b0 + lift, b1 + lift, a1 + lift], Vector3.UP, plaster, FLOOR)


## The ground-floor band of one bay with its opening s0..s1 (wall-space metres from the bay's
## start `x0`) cut out: the plaster left and right of the opening and above it.
static func add_band_around(walls: MeshBuilder, x0: Vector2, along: Vector2, n3: Vector3, bay_width: float, s0: float, s1: float, y0: float, y1: float, plaster: Vector4, c: Color) -> void:
	var pieces: Array[Vector4] = []
	if s0 > 0.01:
		pieces.append(Vector4(0.0, s0, y0, y1))
	if s1 < bay_width - 0.01:
		pieces.append(Vector4(s1, bay_width, y0, y1))
	if y1 > y0 + OPENING_TOP + 0.01:
		pieces.append(Vector4(s0, s1, y0 + OPENING_TOP, y1))
	for r in pieces:
		var p := x0 + along * r.x
		var q := x0 + along * r.y
		_quad(walls, [Vector3(p.x, r.z, p.y), Vector3(q.x, r.z, q.y), Vector3(q.x, r.w, q.y), Vector3(p.x, r.w, p.y)], n3, plaster, c)


static func _quad(mesh: MeshBuilder, c: Array[Vector3], normal: Vector3, uv: Vector4, colour: Color) -> void:
	var uvs: Array[Vector2] = [Vector2(uv.y, uv.w), Vector2(uv.x, uv.w), Vector2(uv.x, uv.z), Vector2(uv.y, uv.z)]
	var ids: Array[int] = []
	for k in 4:
		ids.append(mesh.vertex(c[k], normal, uvs[k], colour))
	if (c[1] - c[0]).cross(c[2] - c[0]).dot(normal) >= 0.0:
		mesh.quad(ids[0], ids[1], ids[2], ids[3])
	else:
		mesh.quad(ids[0], ids[3], ids[2], ids[1])
