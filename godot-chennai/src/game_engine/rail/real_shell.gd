class_name RealShell
extends RefCounted
## The mesh work that puts an owner-approved train shell (`assets/transport/`) on a game car
## (G-687). The source models are broken below the floor (the decimated bogies, wheels and
## underframe are loose shards), so only the shell above `cut` is kept and the scripted car's
## bogies, wheelsets and underframe stand under it. The shell is cut at planes along the car and
## each stretch scaled on its own, so the painted doors land on the car's doorways; there the
## painted door is cut out and becomes the sliding leaf. Pure mesh data: safe on a worker thread.

## Per real model. `cut`: the shell is kept above this height (model frame, m). `floor`/`top`:
## the kept shell is drawn from `floor` up to `top` (the loco's sits higher than the scripted
## underframe, so it is stretched down to meet it). `under`: the scripted car is kept below this.
## `knots`: [model z, car z] pairs; the first and last car z are replaced by the car's ends
## (measured on the shell's texture: its painted doors are at z -8.17..-7.22 and 7.63..8.58).
## `drop`: materials left out (the broken underframe's). `door`: the doorway [z from, z to,
## y from, y to] of the +Z door (the car's door nodes).
const SPECS: Dictionary = {
	"coach_express": {
		"cut": 1.1, "floor": 1.05, "top": 4.1, "under": 1.1,
		"drop": ["Compartmentlambert1SG"],
		"knots": [[-10.03, 0.0], [-8.17, -11.22], [-7.22, -10.42], [7.63, 10.42], [8.58, 11.22], [10.47, 0.0]],
		"door": [10.42, 11.22, 1.14, 2.94],
	},
	"loco_wap7": {"cut": 1.56, "floor": 1.13, "top": 4.1, "under": 1.2, "drop": [],
		# The source has see-through cab doors: a dark lining stands behind them.
		"lining": [1.38, 1.2, 3.25, 8.7]},
}
## Faces further out than this from the car's middle line are its side walls, metres.
const WALL_X := 1.3
## Where the sliding leaf runs: just inside the side wall, metres from the middle line.
const LEAF_X := 1.585


## Triangles of one material. A polygon is three or more corners; a corner is
## [position, normal, Vector3(u, v, 0)].
class Part:
	extends RefCounted
	var material: Material
	var polys: Array[Array] = []

	func _init(of: Material) -> void:
		material = of


## The parts of every mesh under the root's top nodes whose name passes `keep`.
static func read_scene(root: Node3D, keep: Callable, drop: Array) -> Array[Part]:
	var out: Dictionary[Material, Part] = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c: Node in node.get_children():
			stack.append(c)
		if not node is MeshInstance3D:
			continue
		var mi := node as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		var top: Node = mi
		while cur != null and cur != root:
			xf = (cur as Node3D).transform * xf
			top = cur
			cur = cur.get_parent()
		if not bool(keep.call(String(top.name))):
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat != null and drop.has(mat.resource_name):
				continue
			_append(out, mat, mi.mesh.surface_get_arrays(s), xf)
	var parts: Array[Part] = []
	parts.assign(out.values())
	return parts


## The parts of a merged mesh, without the materials whose name contains `without`.
static func read_mesh(mesh: Mesh, without: String) -> Array[Part]:
	var out: Dictionary[Material, Part] = {}
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat != null and without != "" and mat.resource_name.contains(without):
			continue
		_append(out, mat, mesh.surface_get_arrays(s), Transform3D.IDENTITY)
	var parts: Array[Part] = []
	parts.assign(out.values())
	return parts


static func _append(out: Dictionary[Material, Part], mat: Material, arrays: Array, xf: Transform3D) -> void:
	if mat == null:
		mat = StandardMaterial3D.new()
	if not out.has(mat):
		out[mat] = Part.new(mat)
	var part := out[mat]
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := PackedVector3Array()
	if arrays[Mesh.ARRAY_NORMAL] != null:
		n = arrays[Mesh.ARRAY_NORMAL]
	var uv := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uv = arrays[Mesh.ARRAY_TEX_UV]
	var idx := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		idx = arrays[Mesh.ARRAY_INDEX]
	var turn := xf.basis.inverse().transposed()
	var count := idx.size() if not idx.is_empty() else v.size()
	for i in range(0, count - 2, 3):
		var poly: Array = []
		for k in 3:
			var j := idx[i + k] if not idx.is_empty() else i + k
			var normal := (turn * n[j]).normalized() if j < n.size() else Vector3.UP
			var at := uv[j] if j < uv.size() else Vector2.ZERO
			poly.append(PackedVector3Array([xf * v[j], normal, Vector3(at.x, at.y, 0.0)]))
		part.polys.append(poly)


## A polygon cut at the plane where its position's `axis` is `value`: [below, above], either
## empty when there is nothing on that side.
static func split(poly: Array, axis: int, value: float) -> Array[Array]:
	var below: Array = []
	var above: Array = []
	var any_below := false
	var any_above := false
	for i in poly.size():
		var a: PackedVector3Array = poly[i]
		var b: PackedVector3Array = poly[(i + 1) % poly.size()]
		var da := a[0][axis] - value
		var db := b[0][axis] - value
		if da <= 0.00001:
			below.append(a)
		if da >= -0.00001:
			above.append(a)
		any_below = any_below or da < -0.00001
		any_above = any_above or da > 0.00001
		if (da < -0.00001 and db > 0.00001) or (da > 0.00001 and db < -0.00001):
			var t := da / (da - db)
			var m := PackedVector3Array([a[0].lerp(b[0], t), a[1].lerp(b[1], t).normalized(), a[2].lerp(b[2], t)])
			below.append(m)
			above.append(m)
	var out: Array[Array] = [below if any_below and below.size() >= 3 else [], above if any_above and above.size() >= 3 else []]
	# A polygon lying in the plane stays on the upper side.
	if not any_below and not any_above:
		out[1] = poly
	return out


## Keeps what lies above (or below) the plane.
static func clip(parts: Array[Part], axis: int, value: float, keep_above: bool) -> void:
	for part in parts:
		var kept: Array[Array] = []
		for poly in part.polys:
			var half := split(poly, axis, value)[1 if keep_above else 0]
			if not half.is_empty():
				kept.append(half)
		part.polys = kept


## Where `z` goes under `knots` ([from, to] pairs, rising).
static func map_z(z: float, knots: Array) -> float:
	var i := 0
	while i + 2 < knots.size() and z > float(knots[i + 1][0]):
		i += 1
	var a: Array = knots[i]
	var b: Array = knots[i + 1]
	return lerpf(float(a[1]), float(b[1]), (z - float(a[0])) / (float(b[0]) - float(a[0])))


## Cuts the shell at the knots and moves each stretch, then draws its height from `floor` to `top`.
static func fit(parts: Array[Part], knots: Array, cut: float, floor_y: float, top: float) -> void:
	for part in parts:
		var pieces: Array[Array] = part.polys
		for k in range(1, knots.size() - 1):
			var next: Array[Array] = []
			for poly in pieces:
				for half in split(poly, 2, float(knots[k][0])):
					if not half.is_empty():
						next.append(half)
			pieces = next
		var done: Array[Array] = []
		for poly in pieces:
			var moved: Array = []
			for item: Variant in poly:
				var c := (item as PackedVector3Array).duplicate()
				var p := c[0]
				if not knots.is_empty():
					p.z = map_z(p.z, knots)
				if floor_y != cut and p.y < top:
					p.y = floor_y + (p.y - cut) * (top - floor_y) / (top - cut)
				c[0] = p
				moved.append(c)
			done.append(moved)
		part.polys = done


## Takes the rectangle [z0, z1] x [y0, y1] out of the side wall on `side` (-1 or +1) and returns
## what was in it.
static func cut_doorway(parts: Array[Part], side: int, door: Array) -> Array[Part]:
	var taken: Array[Part] = []
	for part in parts:
		var leaf := Part.new(part.material)
		var kept: Array[Array] = []
		for poly in part.polys:
			var wall := true
			for item: Variant in poly:
				var p := (item as PackedVector3Array)[0]
				wall = wall and p.x * side > WALL_X
			if not wall:
				kept.append(poly)
				continue
			var inside: Array = poly
			# Peel off what lies outside each edge of the doorway.
			for edge: Array in [[2, float(door[0]), 1], [2, float(door[1]), 0], [1, float(door[2]), 1], [1, float(door[3]), 0]]:
				var halves := split(inside, int(edge[0]), float(edge[1]))
				var outer := halves[1 - int(edge[2])]
				if not outer.is_empty():
					kept.append(outer)
				inside = halves[int(edge[2])]
				if inside.is_empty():
					break
			if not inside.is_empty():
				leaf.polys.append(inside)
		part.polys = kept
		if not leaf.polys.is_empty():
			taken.append(leaf)
	return taken


## The cut-out door as a flat leaf in the frame of a door node at `hinge`.
static func leaf_mesh(parts: Array[Part], side: int, hinge: Vector3) -> ArrayMesh:
	for part in parts:
		var moved: Array[Array] = []
		for poly in part.polys:
			var out: Array = []
			for item: Variant in poly:
				var c := (item as PackedVector3Array).duplicate()
				var p := c[0]
				# Keep the paint's order in depth (a window pane sits just off the wall).
				p.x = side * (LEAF_X + clampf((absf(p.x) - 1.6) * 0.1, -0.004, 0.004))
				c[0] = p - hinge
				out.append(c)
			moved.append(out)
		part.polys = moved
	return commit(parts)


## Two dark plates facing out, just inside the side walls: [x, y from, y to, half length].
static func lining(spec: Array) -> Part:
	var dark := StandardMaterial3D.new()
	dark.resource_name = "lining"
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	var out := Part.new(dark)
	for side: float in [-1.0, 1.0]:
		var x := side * float(spec[0])
		var z := float(spec[3])
		var corners: Array[Vector3] = [Vector3(x, float(spec[1]), z * side), Vector3(x, float(spec[2]), z * side), Vector3(x, float(spec[2]), -z * side), Vector3(x, float(spec[1]), -z * side)]
		var poly: Array = []
		for p in corners:
			poly.append(PackedVector3Array([p, Vector3(side, 0, 0), Vector3.ZERO]))
		out.polys.append(poly)
	return out


## One mesh with one surface per material from any number of part lists.
static func commit(parts: Array[Part]) -> ArrayMesh:
	var by_material: Dictionary[Material, SurfaceTool] = {}
	for part in parts:
		if part.polys.is_empty():
			continue
		if not by_material.has(part.material):
			var fresh := SurfaceTool.new()
			fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_material[part.material] = fresh
		var st := by_material[part.material]
		for poly in part.polys:
			for i in range(1, poly.size() - 1):
				for k: int in [0, i, i + 1]:
					var c: PackedVector3Array = poly[k]
					st.set_normal(c[1])
					st.set_uv(Vector2(c[2].x, c[2].y))
					st.add_vertex(c[0])
	var out := ArrayMesh.new()
	for mat: Material in by_material.keys():
		var st := by_material[mat]
		var standard := mat as BaseMaterial3D
		if standard != null and standard.normal_enabled:
			st.generate_tangents()
		st.index()
		st.set_material(mat)
		st.commit(out)
	return out


static func triangles(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		if arrays[Mesh.ARRAY_INDEX] != null and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			n += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		else:
			n += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n
