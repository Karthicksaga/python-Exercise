class_name MeshProbe
extends RefCounted
## Ground truth for heights in tests and audits: the top of the triangles actually drawn under a
## point, read back from the meshes themselves (a `MeshBuilder` before it is committed, or the
## `MeshInstance3D`s of chunks in the scene). Independent of `GroundSurface` and `RoadHeights`,
## so it can judge them. Slow and simple; not for the game.

## Only triangles this flat count as something to stand on (|normal.y|).
const FLAT := 0.5


## Highest flat triangle of a builder containing `local` (the builder's own XZ frame) with its
## height within [below, above], or -INF.
static func top_of_builder(mb: MeshBuilder, local: Vector2, below: float, above: float) -> float:
	return top_of_triangles(mb.positions, mb.indices, Transform3D.IDENTITY, local, below, above)


static func top_of_triangles(positions: PackedVector3Array, indices: PackedInt32Array, xform: Transform3D, at: Vector2, below: float, above: float) -> float:
	var best := -INF
	var n := indices.size() if not indices.is_empty() else positions.size()
	for t in range(0, n - 2, 3):
		var a := xform * positions[indices[t] if not indices.is_empty() else t]
		var b := xform * positions[indices[t + 1] if not indices.is_empty() else t + 1]
		var c := xform * positions[indices[t + 2] if not indices.is_empty() else t + 2]
		var y := _height_in(a, b, c, at)
		if y > best and y >= below and y <= above:
			best = y
	return best


## Height of a flat-enough triangle at XZ point `at`, or -INF when it does not cover it.
static func _height_in(a: Vector3, b: Vector3, c: Vector3, at: Vector2) -> float:
	var lo_x := minf(a.x, minf(b.x, c.x))
	var hi_x := maxf(a.x, maxf(b.x, c.x))
	if at.x < lo_x or at.x > hi_x:
		return -INF
	var lo_z := minf(a.z, minf(b.z, c.z))
	var hi_z := maxf(a.z, maxf(b.z, c.z))
	if at.y < lo_z or at.y > hi_z:
		return -INF
	var v0 := Vector2(b.x - a.x, b.z - a.z)
	var v1 := Vector2(c.x - a.x, c.z - a.z)
	var v2 := Vector2(at.x - a.x, at.y - a.z)
	var den := v0.x * v1.y - v1.x * v0.y
	if absf(den) < 1e-9:
		return -INF
	var u := (v2.x * v1.y - v1.x * v2.y) / den
	var v := (v0.x * v2.y - v2.x * v0.y) / den
	if u < -1e-4 or v < -1e-4 or u + v > 1.0 + 1e-4:
		return -INF
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-12 or absf(normal.normalized().y) < FLAT:
		return -INF
	return a.y + u * (b.y - a.y) + v * (c.y - a.y)


## Every flat triangle of the meshes under `node` (not under a child named "Far"), in global
## space: [positions (3 per triangle)]. Cached by the caller.
static func flat_triangles_under(node: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	_gather(node, out)
	return out


static func _gather(node: Node, out: PackedVector3Array) -> void:
	if node.name == "Far":
		return
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null and mi.visible:
		var xf := mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var n := indices.size() if not indices.is_empty() else positions.size()
			for t in range(0, n - 2, 3):
				var a := xf * positions[indices[t] if not indices.is_empty() else t]
				var b := xf * positions[indices[t + 1] if not indices.is_empty() else t + 1]
				var c := xf * positions[indices[t + 2] if not indices.is_empty() else t + 2]
				var normal := (b - a).cross(c - a)
				if normal.length_squared() < 1e-12 or absf(normal.normalized().y) < FLAT:
					continue
				out.append(a)
				out.append(b)
				out.append(c)
	for child in node.get_children():
		_gather(child, out)


## Highest flat triangle of a gathered list covering `at` (scene XZ) within [below, above].
static func top_of_flat(tris: PackedVector3Array, at: Vector2, below: float, above: float) -> float:
	var best := -INF
	for t in range(0, tris.size() - 2, 3):
		var y := _height_in(tris[t], tris[t + 1], tris[t + 2], at)
		if y > best and y >= below and y <= above:
			best = y
	return best


## Flat triangles in a grid of square buckets, so many points can be probed quickly.
class Grid:
	extends RefCounted
	const CELL := 8.0
	var tris := PackedVector3Array()
	var buckets: Dictionary[Vector2i, PackedInt32Array] = {}

	## From a builder's triangles (local frame, `offset` added: the chunk centre in world metres).
	static func from_builder(mb: MeshBuilder, offset: Vector2) -> Grid:
		var g := Grid.new()
		var xf := Transform3D(Basis.IDENTITY, Vector3(offset.x, 0.0, offset.y))
		var n := mb.indices.size()
		for t in range(0, n - 2, 3):
			g._add(xf * mb.positions[mb.indices[t]], xf * mb.positions[mb.indices[t + 1]], xf * mb.positions[mb.indices[t + 2]])
		return g

	static func from_triangles(list: PackedVector3Array) -> Grid:
		var g := Grid.new()
		for t in range(0, list.size() - 2, 3):
			g._add(list[t], list[t + 1], list[t + 2])
		return g

	func _add(a: Vector3, b: Vector3, c: Vector3) -> void:
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 1e-12 or absf(normal.normalized().y) < FLAT:
			return
		var i := tris.size()
		tris.append(a)
		tris.append(b)
		tris.append(c)
		var lo_x := minf(a.x, minf(b.x, c.x))
		var hi_x := maxf(a.x, maxf(b.x, c.x))
		var lo_z := minf(a.z, minf(b.z, c.z))
		var hi_z := maxf(a.z, maxf(b.z, c.z))
		for bx in range(floori(lo_x / CELL), floori(hi_x / CELL) + 1):
			for bz in range(floori(lo_z / CELL), floori(hi_z / CELL) + 1):
				var key := Vector2i(bx, bz)
				if not buckets.has(key):
					buckets[key] = PackedInt32Array()
				buckets[key].append(i)

	## Highest flat triangle covering `at` with its height within [below, above], or -INF.
	func top_at(at: Vector2, below: float, above: float) -> float:
		var best := -INF
		for i: int in buckets.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), PackedInt32Array()):
			var y := MeshProbe._height_in(tris[i], tris[i + 1], tris[i + 2], at)
			if y > best and y >= below and y <= above:
				best = y
		return best
