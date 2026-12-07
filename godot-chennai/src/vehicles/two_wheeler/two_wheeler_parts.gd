class_name TwoWheelerParts
extends RefCounted
## A two-wheeler's side stand and handlebar cut out of its body mesh (decision G-1102). The
## ported motorbike (`assets/vehicles/legacy/motorbike.glb`, a byte-for-byte copy of the Three.js
## model, G-3, so it is never edited) is one body mesh with the side stand down: ridden, it still
## stood on its stand ("the bike is still in the stand mode", owner 4 Dec 2026), and its handlebar
## could not turn, so the rider's palms slid off the grips when steering.
##
## The body is split once per mesh by connected pieces (triangles sharing welded corners), each
## piece judged by its box in the model frame (+Y up, ground at 0, front -Z):
## - **stand**: reaches within STAND_LOW of the ground, stays below STAND_TOP and lies between the
##   wheels (the leg and its foot; the wheels are their own nodes, the exhaust and engine sit higher);
## - **bar**: lies wholly in a box round the grips (the bar, grips, levers, mirrors and the clocks
##   on the top yoke), so it turns as one about the bar's centre.
## A body welded into one piece (the owner's bikes) has neither and is left as it is. Results are
## cached per source mesh, so every bike of a model shares the four meshes.

const STAND_LOW := 0.12
const STAND_TOP := 0.36
## The handlebar box round the grips: this far beyond the grip ends sideways, below and above the
## grips, and fore and aft of them (metres).
const BAR_SIDE := 0.1
const BAR_BELOW := 0.1
const BAR_ABOVE := 0.3
const BAR_DEPTH := 0.12
## Corners closer than this are welded when finding pieces (metres).
const WELD := 0.0001


## The pieces of one source mesh: the body without its stand (bar still on), the body without stand
## and bar, the stand and the bar; null where a part was not found. `body` is null when nothing was
## found (keep the source mesh).
class Split:
	extends RefCounted
	var body: ArrayMesh = null
	var body_no_bar: ArrayMesh = null
	var stand: ArrayMesh = null
	var bar: ArrayMesh = null


static var _cache: Dictionary = {}
static var _cache_mutex := Mutex.new()


## Splits `mesh` (drawn at `xf` in the model frame). `grip`: the right grip in the model frame
## (Vector3.ZERO: no bar search); `span`: the z range strictly between the wheels.
static func split(mesh: Mesh, xf: Transform3D, grip: Vector3, span: Vector2) -> Split:
	var key := "%d" % mesh.get_instance_id()
	_cache_mutex.lock()
	if _cache.has(key):
		var cached: Split = _cache[key]
		_cache_mutex.unlock()
		return cached
	_cache_mutex.unlock()
	var out := Split.new()
	var parts: Array[Array] = []  # per surface: [arrays, rest, stand, bar] index lists
	var found_stand := false
	var found_bar := false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			idx = arrays[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx.resize(pos.size())
			for i in pos.size():
				idx[i] = i
		var kinds := classify(pos, idx, xf, grip, span)
		var lists: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		for t in kinds.size():
			lists[kinds[t]].append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
		found_stand = found_stand or not lists[1].is_empty()
		found_bar = found_bar or not lists[2].is_empty()
		parts.append([arrays, lists, mesh.surface_get_material(s)])
	if found_stand or found_bar:
		out.body = ArrayMesh.new()
		out.body_no_bar = ArrayMesh.new()
		out.stand = ArrayMesh.new() if found_stand else null
		out.bar = ArrayMesh.new() if found_bar else null
		for p: Array in parts:
			var arrays: Array = p[0]
			var lists: Array[PackedInt32Array] = p[1]
			var mat: Material = p[2]
			var with_bar := lists[0].duplicate()
			with_bar.append_array(lists[2])
			_add(out.body, arrays, with_bar, mat)
			_add(out.body_no_bar, arrays, lists[0], mat)
			if out.stand != null:
				_add(out.stand, arrays, lists[1], mat)
			if out.bar != null:
				_add(out.bar, arrays, lists[2], mat)
	_cache_mutex.lock()
	_cache[key] = out
	_cache_mutex.unlock()
	return out


## Each triangle's part: 0 body, 1 stand, 2 bar (one byte per triangle of `idx`).
static func classify(pos: PackedVector3Array, idx: PackedInt32Array, xf: Transform3D, grip: Vector3, span: Vector2) -> PackedByteArray:
	# Weld corners, then join the corners of every triangle (union-find).
	var weld: Dictionary[Vector3i, int] = {}
	var ids := PackedInt32Array()
	ids.resize(pos.size())
	for i in pos.size():
		var p := pos[i] / WELD
		var k := Vector3i(roundi(p.x), roundi(p.y), roundi(p.z))
		var id: int = weld.get(k, -1)
		if id < 0:
			id = weld.size()
			weld[k] = id
		ids[i] = id
	var parent := PackedInt32Array()
	parent.resize(weld.size())
	for i in parent.size():
		parent[i] = i
	var tris := idx.size() / 3
	for t in tris:
		var a := _root(parent, ids[idx[t * 3]])
		var b := _root(parent, ids[idx[t * 3 + 1]])
		var c := _root(parent, ids[idx[t * 3 + 2]])
		parent[b] = a
		parent[_root(parent, c)] = a
	# Each piece's box in the model frame.
	var lo: Dictionary[int, Vector3] = {}
	var hi: Dictionary[int, Vector3] = {}
	for i in pos.size():
		var r := _root(parent, ids[i])
		var p := xf * pos[i]
		if lo.has(r):
			lo[r] = lo[r].min(p)
			hi[r] = hi[r].max(p)
		else:
			lo[r] = p
			hi[r] = p
	var kind_of: Dictionary[int, int] = {}
	for r: int in lo:
		kind_of[r] = piece_kind(lo[r], hi[r], grip, span)
	var out := PackedByteArray()
	out.resize(tris)
	for t in tris:
		out[t] = kind_of[_root(parent, ids[idx[t * 3]])]
	return out


## 0 body, 1 stand, 2 bar, for a piece spanning `lo`..`hi` (model frame).
static func piece_kind(lo: Vector3, hi: Vector3, grip: Vector3, span: Vector2) -> int:
	if lo.y < STAND_LOW and hi.y < STAND_TOP and lo.z > span.x and hi.z < span.y:
		return 1
	if grip != Vector3.ZERO:
		var gx := absf(grip.x) + BAR_SIDE
		if lo.x >= -gx and hi.x <= gx and lo.y >= grip.y - BAR_BELOW and hi.y <= grip.y + BAR_ABOVE and lo.z >= grip.z - BAR_DEPTH and hi.z <= grip.z + BAR_DEPTH:
			return 2
	return 0


static func _root(parent: PackedInt32Array, i: int) -> int:
	var r := i
	while parent[r] != r:
		parent[r] = parent[parent[r]]
		r = parent[r]
	return r


static func _add(target: ArrayMesh, arrays: Array, idx: PackedInt32Array, mat: Material) -> void:
	if idx.is_empty():
		return
	var a := arrays.duplicate()
	a[Mesh.ARRAY_INDEX] = idx
	target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	target.surface_set_material(target.get_surface_count() - 1, mat)
