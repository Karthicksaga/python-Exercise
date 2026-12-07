extends TestCase
## 6 Dec 2026 bug list item 4 (flickering during play). `test_ground_layers` keeps two different
## ground textures off one plane; this keeps one texture laid twice in one plane from showing two
## different pictures: level triangles of the same layer at the same height that overlap must map
## the same texture coordinates where they overlap, or the depth test picks one or the other per
## pixel and frame (the footpath slabs' tops and the kerbs were textured from each run's own length,
## so where two runs met or crossed their tops fought). Built round the game's start in Anna Nagar.

const TOL := 0.0005
const BIN := 4.0
## Texture coordinates may differ by this much (repeats) and still look the same.
const UV_TOL := 0.02


func test_one_texture_laid_twice_maps_the_same_picture() -> bool:
	var kit := CityTestKit.regional_kit()
	var cells: Dictionary[Vector2i, bool] = {}
	for x in range(-150, 180, 60):
		for z in range(-120, 220, 60):
			cells[kit.source.cell_at(Vector2(x, z))] = true
	var total := 0.0
	var by_layer: Dictionary[int, float] = {}
	for cell in cells:
		var mesh := _ground(kit, cell)
		if mesh != null:
			total += _fighting_area(mesh, by_layer)
	print("    same texture, same plane, different picture: %.1f m2 by layer %s" % [total, by_layer])
	assert_true(total < 1.0, "%.1f m2 of one texture fighting itself %s" % [total, by_layer])
	return true


func _ground(kit: ChunkBuilder.Kit, cell: Vector2i) -> MeshBuilder:
	var chunk := kit.source.read_chunk(cell)
	if not chunk.ok():
		return null
	kit.source.apply_fusion(chunk)
	chunk.buildings = BuildingOverlap.drop_overlaps(chunk.buildings)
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
	return ground.mesh


## The texture coordinates of `p` on triangle `t` (barycentric).
static func _uv_at(mesh: MeshBuilder, t: int, p: Vector2) -> Vector2:
	var ia := mesh.indices[t]
	var ib := mesh.indices[t + 1]
	var ic := mesh.indices[t + 2]
	var a := Vector2(mesh.positions[ia].x, mesh.positions[ia].z)
	var b := Vector2(mesh.positions[ib].x, mesh.positions[ib].z)
	var c := Vector2(mesh.positions[ic].x, mesh.positions[ic].z)
	var w := _bary(p, a, b, c)
	return mesh.uvs[ia] * w.x + mesh.uvs[ib] * w.y + mesh.uvs[ic] * w.z


static func _bary(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var den := v0.x * v1.y - v1.x * v0.y
	if absf(den) < 1e-9:
		return Vector3(1, 0, 0)
	var v := (v2.x * v1.y - v1.x * v2.y) / den
	var u := (v0.x * v2.y - v2.x * v0.y) / den
	return Vector3(1.0 - v - u, v, u)


## Square metres where two level triangles of one layer at one height overlap with different
## texture coordinates at the overlap's centre.
func _fighting_area(mesh: MeshBuilder, by_layer: Dictionary[int, float]) -> float:
	var shapes: Array[PackedVector2Array] = []
	var firsts := PackedInt32Array()
	var heights := PackedFloat32Array()
	var layers := PackedInt32Array()
	var boxes: Array[Rect2] = []
	var bins: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in range(0, mesh.indices.size(), 3):
		var a := mesh.positions[mesh.indices[i]]
		var b := mesh.positions[mesh.indices[i + 1]]
		var c := mesh.positions[mesh.indices[i + 2]]
		if absf(a.y - b.y) > TOL or absf(a.y - c.y) > TOL:
			continue
		var shape := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
		if BuildingOverlap.area(shape) < 0.01:
			continue
		if Geometry2D.is_polygon_clockwise(shape):
			shape.reverse()
		var box := Rect2(shape[0], Vector2.ZERO).expand(shape[1]).expand(shape[2])
		var id := shapes.size()
		shapes.append(shape)
		firsts.append(i)
		boxes.append(box)
		heights.append(a.y)
		layers.append(floori(mesh.uvs[mesh.indices[i]].x / GroundMeshes.LAYER_U))
		for bx in range(floori(box.position.x / BIN), floori(box.end.x / BIN) + 1):
			for bz in range(floori(box.position.y / BIN), floori(box.end.y / BIN) + 1):
				var key := Vector2i(bx, bz)
				if not bins.has(key):
					bins[key] = PackedInt32Array()
				bins[key].append(id)
	var total := 0.0
	var seen: Dictionary[Vector2i, bool] = {}
	for key in bins:
		var list := bins[key]
		for i in list.size():
			for j in range(i + 1, list.size()):
				var t := mini(list[i], list[j])
				var u := maxi(list[i], list[j])
				if layers[t] != layers[u] or absf(heights[t] - heights[u]) >= TOL:
					continue
				var pair := Vector2i(t, u)
				if seen.has(pair) or not boxes[t].intersects(boxes[u]):
					continue
				seen[pair] = true
				for piece in Geometry2D.intersect_polygons(shapes[t], shapes[u]):
					var over := BuildingOverlap.area(piece)
					if over < 0.05:
						continue
					var mid := Vector2.ZERO
					for q in piece:
						mid += q
					mid /= float(piece.size())
					var d := _uv_at(mesh, firsts[t], mid) - _uv_at(mesh, firsts[u], mid)
					if absf(d.x) > UV_TOL or absf(d.y) > UV_TOL:
						total += over
						by_layer[layers[t]] = by_layer.get(layers[t], 0.0) + over
	return total
