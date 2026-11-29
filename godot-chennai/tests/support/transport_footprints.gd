extends RefCounted
## For tests and probes: how much of a ground rectangle the city's buildings cover, built as the
## game builds them (fusion, detail tiles, then the clear-way rule).

var kit: ChunkBuilder.Kit
var _cache: Dictionary[Vector2i, Array] = {}


func _init(city_kit: ChunkBuilder.Kit) -> void:
	kit = city_kit


## The buildings of one chunk after `Clearway.clear_chunk`.
func buildings(cell: Vector2i) -> Array:
	if _cache.has(cell):
		return _cache[cell]
	var out: Array = []
	var chunk := kit.source.read_chunk(cell)
	if chunk.ok():
		kit.source.apply_fusion(chunk)
		ChunkBuilder.apply_detail(chunk, cell, kit.source.detail_for(cell), kit.palettes, kit.signs)
		var size := kit.source.get_chunk_size()
		var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
		out.assign(kit.clearway.clear_chunk(chunk.buildings, kit.layouts.layout_for(cell), square))
	_cache[cell] = out
	return out


## A rectangle in the world: `centre` and `size` in the frame of a model standing at `at`.
static func rect(at: Vector2, yaw: float, centre: Vector2, size: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var p := centre + size * corner
		var turned := Basis(Vector3.UP, yaw) * Vector3(p.x, 0.0, p.y)
		out.append(at + Vector2(turned.x, turned.z))
	return out


## Square metres of `poly` under buildings that reach below `top` metres, and the first such id.
func covered(poly: PackedVector2Array, top: float = 6.0) -> Array:
	var box := Clearway.box_of(poly)
	var sum := 0.0
	var id := 0
	var size := kit.source.get_chunk_size()
	var origin := kit.source.get_grid_origin()
	var lo := Vector2i(((box.position - origin) / size).floor()) - Vector2i.ONE
	var hi := Vector2i(((box.end - origin) / size).floor()) + Vector2i.ONE
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for item: Variant in buildings(Vector2i(cx, cz)):
				var b := item as Building
				if b.outline.size() < 3 or b.min_height >= top or not Clearway.box_of(b.outline).intersects(box):
					continue
				var area := Clearway.overlap_area(poly, b.outline)
				for hole in b.holes:
					area -= Clearway.overlap_area(poly, hole)
				if area > 0.01:
					sum += area
					id = b.id
	return [sum, id]
