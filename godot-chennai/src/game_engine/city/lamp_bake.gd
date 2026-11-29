class_name LampBake
extends RefCounted
## Baked lamp light (decision G-760, the "sodium monsoon" night): when a chunk is built, every
## vertex of its ground and walls within REACH metres of a lamp head gets that lamp's light written
## into its UV2 (x: sodium, the main roads; y: white, residential and LED lamps). The ground and
## wall shaders add `albedo × light × night` as emission, so hundreds of lamps light the roads and
## the walls for no cost a frame: no real light touches the merged chunk meshes (G-259 holds). Plain
## packed arrays: runs on the chunk's worker thread.
##
## The light is a lamp's at its head: Lambert on the vertex normal, an inverse square normalised to
## 1 at REF_HEIGHT (the ground under a 9 m arm), capped at MAX_GAIN, and a window that reaches 0 at
## REACH (no hard edge). The road ribbons are cut into STEP-metre pieces near lamps
## (`GroundMeshes.lamps`) so the pool has vertices to live on.

## Metres from a lamp head beyond which it adds nothing (the approved spec: 14 m).
const REACH := 14.0
## The ground straight under a head this high gets 1 before the window.
const REF_HEIGHT := 9.0
const MAX_GAIN := 1.6
## Most light one vertex holds in a channel (several lamps add up).
const CAP := 2.0
## Longest road piece near a lamp (GroundMeshes.ribbon).
const STEP := 3.0
## The grid the lamps are sorted into for the bake, metres a cell.
const CELL := 14.0


## The lamps that can light one chunk: heads in world metres (x, height above the ground, z) and the
## channel each lights (0 sodium, 1 white). `grid` holds, per CELL square round the chunk, the lamps
## within REACH of it.
class Lamps:
	extends RefCounted
	var heads := PackedVector3Array()
	var white := PackedByteArray()
	## The first `own` heads are the chunk's own (the rest its neighbours'): the ribbons are cut by
	## these only, so a chunk's mesh does not depend on which neighbours were built first.
	var own: int = 0
	var _cols: int = 0
	var _min := Vector2i.ZERO
	var _grid: Array[PackedInt32Array] = []
	var _box := Rect2()

	func size() -> int:
		return heads.size()

	func add(head: Vector3, is_white: bool) -> void:
		heads.append(head)
		white.append(1 if is_white else 0)

	## Sorts the lamps into cells over `square` (world metres) grown by REACH. Call once, after adding.
	func index(square: Rect2) -> void:
		var grown := square.grow(REACH + CELL)
		_min = Vector2i(floori(grown.position.x / CELL), floori(grown.position.y / CELL))
		var max_c := Vector2i(floori(grown.end.x / CELL), floori(grown.end.y / CELL))
		_cols = max_c.x - _min.x + 1
		var rows := max_c.y - _min.y + 1
		_grid.clear()
		_grid.resize(_cols * rows)
		for i in _grid.size():
			_grid[i] = PackedInt32Array()
		_box = Rect2()
		for li in heads.size():
			var h := heads[li]
			var flat := Vector2(h.x, h.z)
			_box = Rect2(flat, Vector2.ZERO) if li == 0 else _box.expand(flat)
			var c0 := Vector2i(floori((h.x - REACH) / CELL), floori((h.z - REACH) / CELL)) - _min
			var c1 := Vector2i(floori((h.x + REACH) / CELL), floori((h.z + REACH) / CELL)) - _min
			for cx in range(maxi(c0.x, 0), mini(c1.x, _cols - 1) + 1):
				for cz in range(maxi(c0.y, 0), mini(c1.y, rows - 1) + 1):
					var k := cz * _cols + cx
					var list := _grid[k]
					list.append(li)
					_grid[k] = list
		_box = _box.grow(REACH)

	## Lamps whose reach may cover world point (x, z).
	func near(x: float, z: float) -> PackedInt32Array:
		if _cols == 0:
			return PackedInt32Array()
		var c := Vector2i(floori(x / CELL), floori(z / CELL)) - _min
		if c.x < 0 or c.y < 0 or c.x >= _cols:
			return PackedInt32Array()
		var k := c.y * _cols + c.x
		return _grid[k] if k < _grid.size() else PackedInt32Array()

	## True when one of the chunk's own lamp heads is within `reach` metres (flat) of the world
	## segment a-b.
	func near_segment(a: Vector2, b: Vector2, reach: float) -> bool:
		if own == 0:
			return false
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(reach)
		if not box.intersects(_box):
			return false
		var ab := b - a
		var len2 := ab.length_squared()
		var r2 := reach * reach
		for i in own:
			var h := heads[i]
			var p := Vector2(h.x, h.z)
			if not box.has_point(p):
				continue
			var u := 0.0 if len2 < 1e-9 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			if (a + ab * u).distance_squared_to(p) <= r2:
				return true
		return false


## Sodium (orange, `RoadLamps.COOL`) lights channel 0; every whiter tint channel 1.
static func is_white(tint: Color) -> bool:
	return tint.b > 0.5


## The lamps of `points` (world x, head height, z) with their tints.
static func lamps_of(points: PackedVector3Array, tints: PackedColorArray) -> Lamps:
	var l := Lamps.new()
	for i in points.size():
		l.add(points[i], is_white(tints[i]) if i < tints.size() else false)
	l.own = l.heads.size()
	return l


## One lamp's light at a vertex (scene height y above the lamp's ground) with normal `n`.
static func light(head: Vector3, at: Vector3, n: Vector3) -> float:
	var to := head - at
	var d2 := to.length_squared()
	if d2 >= REACH * REACH:
		return 0.0
	var d := sqrt(maxf(d2, 0.01))
	var lambert := n.dot(to / d)
	if lambert <= 0.0:
		return 0.0
	var q := d2 / (REACH * REACH)
	var window := (1.0 - q * q)
	window *= window
	return lambert * minf(MAX_GAIN, REF_HEIGHT * REF_HEIGHT / maxf(d2, 0.01)) * window


## Writes the lamps' light into `mesh.uv2s` (chunk-local vertices, chunk centre `origin` in world
## metres). Returns how many vertices got any light.
static func bake(mesh: MeshBuilder, origin: Vector2, lamps: Lamps) -> int:
	var lit := 0
	if lamps == null or lamps.heads.is_empty():
		return 0
	var n := mesh.positions.size()
	for i in n:
		var p := mesh.positions[i]
		var wx := p.x + origin.x
		var wz := p.z + origin.y
		var list := lamps.near(wx, wz)
		if list.is_empty():
			continue
		var sodium := 0.0
		var white := 0.0
		var nrm := mesh.normals[i]
		var at := Vector3(wx, p.y, wz)
		for li in list:
			var v := light(lamps.heads[li], at, nrm)
			if v <= 0.0:
				continue
			if lamps.white[li] != 0:
				white += v
			else:
				sodium += v
		if sodium > 0.0 or white > 0.0:
			mesh.uv2s[i] = Vector2(minf(sodium, CAP), minf(white, CAP))
			lit += 1
	return lit


## The lamp heads of the chunks built so far, shared by the workers (a chunk's vertices near its
## edge are lit by its neighbours' lamps too; a neighbour built later is missed, see G-760). One
## per `ChunkBuilder.Kit` (one world).
class Cache:
	extends RefCounted
	const MAX_CELLS := 4096
	var _mutex := Mutex.new()
	var _points: Dictionary[Vector2i, PackedVector3Array] = {}
	var _white: Dictionary[Vector2i, PackedByteArray] = {}

	func put(cell: Vector2i, lamps: Lamps) -> void:
		_mutex.lock()
		if _points.size() >= MAX_CELLS:
			_points.clear()
			_white.clear()
		_points[cell] = lamps.heads
		_white[cell] = lamps.white
		_mutex.unlock()

	## Adds to `into` the cached lamps of the eight cells round `cell` that stand within REACH of
	## `square` (world metres).
	func add_neighbours(cell: Vector2i, square: Rect2, into: Lamps) -> int:
		var grown := square.grow(REACH)
		var added := 0
		_mutex.lock()
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var c := cell + Vector2i(dx, dz)
				if c == cell or not _points.has(c):
					continue
				var pts: PackedVector3Array = _points[c]
				var white: PackedByteArray = _white[c]
				for i in pts.size():
					if grown.has_point(Vector2(pts[i].x, pts[i].z)):
						into.heads.append(pts[i])
						into.white.append(white[i])
						added += 1
		_mutex.unlock()
		return added
