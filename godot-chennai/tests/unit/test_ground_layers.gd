extends TestCase
## Flat ground layers must not share a plane (z-fighting). Builds the real ground of the streets
## round AE Block, where an Android recording showed the strip beside the footpath flickering
## between laterite and paving: separately mapped footways lay in the dust verge's own plane, and
## roads of different surfaces crossed in one plane.

## Closer than this a phone's depth buffer cannot tell two surfaces apart reliably, metres.
const TOL := 0.0005
const BIN := 4.0
## Paint over paint (a yellow line meeting a white one) is a few square metres and left as it is.
const PAINTS: Array[int] = [CityAtlas.GROUND_PAINT, CityAtlas.GROUND_PAINT_YELLOW, CityAtlas.GROUND_PAINT_FADED]


func test_no_two_ground_textures_share_a_plane() -> bool:
	var kit := CityTestKit.regional_kit()
	var cells: Dictionary[Vector2i, bool] = {}
	for x in range(-450, 80, 60):
		for z in range(-120, 260, 60):
			cells[kit.source.cell_at(Vector2(x, z))] = true
	var total := 0.0
	var worst: Dictionary[String, float] = {}
	var triangles := 0
	for cell in cells:
		var mesh := _ground(kit, cell)
		if mesh == null:
			continue
		triangles += mesh.indices.size() / 3
		total += _shared_area(mesh, worst)
	assert_true(triangles > 10000, "the streets round the route were built (%d triangles)" % triangles)
	assert_true(total < 1.0, "ground textures sharing a plane: %.1f m2 %s" % [total, worst])
	return true


## One chunk's ground as `ChunkBuilder.build` makes it (without mapped zones).
func _ground(kit: ChunkBuilder.Kit, cell: Vector2i) -> MeshBuilder:
	var chunk := kit.source.read_chunk(cell)
	if not chunk.ok():
		return null
	kit.source.apply_fusion(chunk)
	var layout := kit.layouts.layout_for(cell)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var furniture := StreetFurniture.for_chunk(layout, chunk, cell)
	var plan := RoadDetail.for_chunk(layout, chunk, cell, square, furniture, 2)
	if plan.rural:
		furniture.kerbs.clear()
	var ground := GroundMeshes.new()
	ground.origin = ChunkBuilder.centre_of(kit.source, cell)
	ground.build(layout.spans_in(cell), chunk.areas, square, furniture.kerbs, WaterMeshes.gather(chunk.areas, layout.water_in(cell), square), furniture.medians, plan)
	for spot: WorldSpot in layout.spots_in(cell):
		if spot.is_zebra():
			ground.zebra(spot, 0.0)
	return ground.mesh


## Square metres where level triangles of two different layers overlap on one plane.
func _shared_area(mesh: MeshBuilder, by_pair: Dictionary[String, float]) -> float:
	var shapes: Array[PackedVector2Array] = []
	var heights: PackedFloat32Array = PackedFloat32Array()
	var layers: PackedInt32Array = PackedInt32Array()
	var boxes: Array[Rect2] = []
	var bins: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in range(0, mesh.indices.size(), 3):
		var a := mesh.positions[mesh.indices[i]]
		var b := mesh.positions[mesh.indices[i + 1]]
		var c := mesh.positions[mesh.indices[i + 2]]
		if absf(a.y - b.y) > TOL or absf(a.y - c.y) > TOL:
			continue
		var shape := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
		if absf(_area(shape)) < 0.01:
			continue
		if Geometry2D.is_polygon_clockwise(shape):
			shape.reverse()
		var box := Rect2(shape[0], Vector2.ZERO).expand(shape[1]).expand(shape[2])
		var id := shapes.size()
		shapes.append(shape)
		boxes.append(box)
		heights.append(a.y)
		layers.append(floori(mesh.uvs[mesh.indices[i]].x / GroundMeshes.LAYER_U))
		for bx in range(floori(box.position.x / BIN), floori(box.end.x / BIN) + 1):
			for bz in range(floori(box.position.y / BIN), floori(box.end.y / BIN) + 1):
				var key := Vector2i(bx, bz)
				var list: PackedInt32Array = bins.get(key, PackedInt32Array())
				list.append(id)
				bins[key] = list
	var total := 0.0
	var seen: Dictionary[int, bool] = {}
	for key in bins:
		var list := bins[key]
		for i in list.size():
			for j in range(i + 1, list.size()):
				var t := list[i]
				var u := list[j]
				if layers[t] == layers[u] or absf(heights[t] - heights[u]) >= TOL:
					continue
				if layers[t] in PAINTS and layers[u] in PAINTS:
					continue
				var pair := t * 1000000 + u
				if seen.has(pair) or not boxes[t].intersects(boxes[u]):
					continue
				seen[pair] = true
				var over := 0.0
				for piece in Geometry2D.intersect_polygons(shapes[t], shapes[u]):
					over += absf(_area(piece))
				if over < 0.05:
					continue
				total += over
				var name := "y=%.3f %d+%d" % [heights[t], mini(layers[t], layers[u]), maxi(layers[t], layers[u])]
				by_pair[name] = by_pair.get(name, 0.0) + over
	return total


func _area(p: PackedVector2Array) -> float:
	var sum := 0.0
	for i in p.size():
		sum += p[i].cross(p[(i + 1) % p.size()])
	return sum / 2.0
