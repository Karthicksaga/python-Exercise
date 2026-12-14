class_name NameBoards
extends RefCounted
## A chunk's name boards (decisions G-570 to G-573): bridge and flyover name boards
## (`BridgeBoards`) and public place name plates (`PlacePlates`). Built on the chunk's worker:
## posts and board frames go into the chunk's objects mesh (no extra draw call), the lettering of
## every board of the chunk is baked into one image (`NameBoardText`, one 512 x 128 cell a board)
## and drawn by one mesh with one material, so a chunk with boards costs one draw call more and a
## chunk without none. Posts are solid.

## Bridge board (m): a road-authority board on two posts, bottom edge `BRIDGE_BOTTOM` above the verge.
const BRIDGE_W := BridgeBoards.BOARD_WIDTH
const BRIDGE_H := 0.9
const BRIDGE_BOTTOM := 2.1
## Board colours (sRGB): green for roads and bridges, by kind for public places (estimated, after
## the boards seen in Chennai: blue for public services, maroon for temples, red for post offices).
const BRIDGE_GREEN := Color(0.07, 0.4, 0.22)
const PLACE_COLOURS: Dictionary[String, Color] = {
	"hospital": Color(0.1, 0.3, 0.6), "bus_stand": Color(0.08, 0.33, 0.55), "school": Color(0.12, 0.24, 0.52), "college": Color(0.12, 0.24, 0.52),
	"library": Color(0.12, 0.24, 0.52), "police": Color(0.1, 0.22, 0.48), "post": Color(0.66, 0.12, 0.13), "temple": Color(0.48, 0.12, 0.1),
	"church": Color(0.16, 0.22, 0.38), "mosque": Color(0.08, 0.36, 0.22),
}
const POST := 0x8c9093
const POST_HALF := 0.05
const DEPTH := 0.07


class Spec:
	extends RefCounted
	var at: Vector2 = Vector2.ZERO
	var normal: Vector2 = Vector2.ZERO
	var width: float = 0.0
	var height: float = 0.0
	var bottom: float = 0.0
	var posts: bool = true
	var name_ta: String = ""
	var name_en: String = ""
	var colour: Color = Color.WHITE


var origin: Vector2 = Vector2.ZERO
var specs: Array[Spec] = []
var stats: Dictionary[String, int] = {}


func _count(key: String, n: int = 1) -> void:
	stats[key] = stats.get(key, 0) + n


## Adds a bridge board, moved along its approach or out from the road when its spot is in a
## building, in the water or on a carriageway; dropped (counted) when every spot is.
func add_bridge(b: BridgeBoards.Board, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], water: Array[PackedVector2Array]) -> bool:
	var left := Vector2(b.travel.y, -b.travel.x)
	for shift in BridgeBoards.SHIFTS:
		var p := b.position - b.travel * shift.x + left * shift.y
		if _clear(p, b.normal, BRIDGE_W, layout, buildings, boxes, water):
			var s := Spec.new()
			s.at = p
			s.normal = b.normal
			s.width = BRIDGE_W
			s.height = BRIDGE_H
			s.bottom = BRIDGE_BOTTOM
			s.name_ta = b.name_ta
			s.name_en = b.name_en
			s.colour = BRIDGE_GREEN
			specs.append(s)
			_count("name_board_bridge")
			if b.name_ta != "":
				_count("name_board_bridge_tamil")
			return true
	_count("name_board_bridge_blocked")
	return false


## Whether a board on posts at `p` (width across `normal`) is off every carriageway, out of
## buildings and out of the water, at its posts and its middle.
static func _clear(p: Vector2, normal: Vector2, width: float, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], water: Array[PackedVector2Array]) -> bool:
	if not BridgeBoards.clear_of_roads(layout, p, normal, width):
		return false
	var across := Vector2(normal.y, -normal.x)
	for q: Vector2 in [p, p + across * (width / 2.0), p - across * (width / 2.0)]:
		if StreetFurniture.in_building(buildings, boxes, q, 0.3):
			return false
		for poly in water:
			if Geometry2D.is_point_in_polygon(q, poly):
				return false
	return true


func add_plate(p: PlacePlates.Plate) -> void:
	var s := Spec.new()
	s.at = p.position
	s.normal = p.normal
	s.width = PlacePlates.WIDTH
	s.height = PlacePlates.HEIGHT
	s.bottom = p.centre_y - PlacePlates.HEIGHT / 2.0
	s.posts = not p.on_wall
	s.name_ta = p.name_ta
	s.name_en = p.name_en
	s.colour = PLACE_COLOURS.get(p.category, Color(0.12, 0.24, 0.52))
	specs.append(s)
	_count("name_plate")
	if p.name_ta != "":
		_count("name_plate_tamil")


## Frames and posts into `objects`; returns the lettering mesh with its own material and baked
## image (null when the chunk has no board).
func build(objects: MeshBuilder) -> ArrayMesh:
	if specs.is_empty():
		return null
	var img := Image.create_empty(NameBoardText.CELL_W, NameBoardText.CELL_H * specs.size(), false, Image.FORMAT_RGBA8)
	var letters := MeshBuilder.new()
	for i in specs.size():
		var s := specs[i]
		var cell := Rect2i(0, i * NameBoardText.CELL_H, NameBoardText.CELL_W, NameBoardText.CELL_H)
		NameBoardText.paint(img, cell, s.name_ta, s.name_en, s.colour)
		var xf := transform_of(s)
		objects.append(_frame(s), xf)
		var v0 := (cell.position.y + 2.0) / img.get_height()
		var v1 := (cell.end.y - 2.0) / img.get_height()
		var u0 := 2.0 / NameBoardText.CELL_W
		var u1 := 1.0 - u0
		var z := DEPTH + 0.006
		var hw := s.width / 2.0
		var y0 := s.bottom
		var y1 := s.bottom + s.height
		var n := xf.basis * Vector3.BACK
		var tl := letters.vertex(xf * Vector3(-hw, y1, z), n, Vector2(u0, v0))
		var bl := letters.vertex(xf * Vector3(-hw, y0, z), n, Vector2(u0, v1))
		var br := letters.vertex(xf * Vector3(hw, y0, z), n, Vector2(u1, v1))
		var tr := letters.vertex(xf * Vector3(hw, y1, z), n, Vector2(u1, v0))
		letters.quad(tl, bl, br, tr)
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(img)
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.roughness = 0.85
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	stats["name_board_texels"] = img.get_width() * img.get_height()
	return letters.commit(material)


## The board's frame: the face looks along local +Z (the board's normal), width along local +X.
func transform_of(s: Spec) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(s.normal.x, s.normal.y)), Vector3(s.at.x - origin.x, 0.0, s.at.y - origin.y))


func _frame(s: Spec) -> MeshBuilder:
	var m := MeshBuilder.new()
	var hw := s.width / 2.0
	CityModels.box(m, Vector3(-hw - 0.03, s.bottom - 0.03, 0.0), Vector3(hw + 0.03, s.bottom + s.height + 0.03, DEPTH), _hex(s.colour.darkened(0.35)))
	if s.posts:
		for side: float in [-1.0, 1.0]:
			var x := side * (hw - 0.35)
			CityModels.box(m, Vector3(x - POST_HALF, 0.0, -2.0 * POST_HALF), Vector3(x + POST_HALF, s.bottom + s.height, 0.0), POST)
	return m


static func _hex(c: Color) -> int:
	return (int(c.r8) << 16) | (int(c.g8) << 8) | int(c.b8)


## Solid boxes for the posts (chunk-local faces) and the posts as street obstacles (world x, z, r).
func add_solids(solids: PackedVector3Array, obstacles: PackedVector3Array) -> void:
	for s in specs:
		if not s.posts:
			continue
		var xf := transform_of(s)
		var yaw := atan2(s.normal.x, s.normal.y)
		for side: float in [-1.0, 1.0]:
			var c := xf * Vector3(side * (s.width / 2.0 - 0.35), (s.bottom + s.height) / 2.0, -POST_HALF)
			ChunkBuilder.solid_box(solids, c, Vector3(POST_HALF + 0.02, (s.bottom + s.height) / 2.0, POST_HALF + 0.02), yaw)
			obstacles.append(Vector3(c.x + origin.x, c.z + origin.y, POST_HALF + 0.15))
