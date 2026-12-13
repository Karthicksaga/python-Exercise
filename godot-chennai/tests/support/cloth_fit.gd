class_name ClothFit
extends RefCounted
## Does a person's clothing stay on them in a move? (The owner, 12 Dec 2026: "walking animation and character
## shapes always collide"; "look at all the hands, legs and others position, it should be clean, not collide".)
## Measured on the skinned mesh itself, posed as it is drawn (`MeshInstance3D.bake_mesh_from_current_skeleton_pose`):
##
## - **out**: skin, or an inner layer of cloth (a shirt's tail under the trousers, leggings under a kurta), that
##   the cloth covers standing at rest and that stands more than `OUT` outside that cloth in the pose;
## - **stretch**: cloth edges pulled longer than `STRETCH` times their length at rest, and by more than `TEAR` (the
##   cloth tears);
## - **tear**: points of one place on the mesh (a seam, split for its texture) pulled more than `TEAR` apart;
## - **holes**: share of the rays out from inside each limb, posed, that meet no surface facing out
##   (`MeshHoles`, which looks at the rest pose only).
##
## Used by `tests/tools/cloth_fit.gd` (everyone, every action) and `tests/scene/test_cloth_fit.gd`.

const OUT := 0.01
const STRETCH := 1.5
const TEAR := 0.004
## Grid cell of the nearest-cloth search, metres; and how close under the cloth an inner point is, at rest, to
## count as covered by it.
const CELL := 0.04
const NEAR := 0.1
## Cloth counts as covered by other cloth this close under it, by a piece of at least `BIG` places.
const INNER := 0.03
const BIG := 150
## Points across the cloth's surface (the offset along the cloth's normal over the distance), not beyond its edge.
const ACROSS := 0.7
## The actions every person is put through, and the steps of 1/60 s between looks.
const ACTIONS: Array[StringName] = [&"idle", &"walk", &"run", &"sprint", &"sit", &"fight", &"fall"]
const DT := 1.0 / 60.0

var skeleton: Skeleton3D
var _meshes: Array[MeshInstance3D] = []
## Per mesh, per surface: [mesh index, surface, first point, point count, is skin].
var _parts: Array[PackedInt32Array] = []
## Per point of all meshes (skeleton space): rest position, skin or not, weld id, cloth piece (-1 skin).
var _rest := PackedVector3Array()
var _skin := PackedByteArray()
var _weld := PackedInt32Array()
var _piece := PackedInt32Array()
## Per weld id: one of its points; whether cloth; the cloth triangles at it.
var _weld_point := PackedInt32Array()
var _weld_cloth := PackedByteArray()
var _weld_tris: Array[PackedInt32Array] = []
## Cloth triangles (point indices), unique cloth edges (weld ids) and their rest lengths.
var _tris := PackedInt32Array()
var _edges := PackedInt32Array()
var _edge_rest := PackedFloat32Array()
## Pairs of points at one place (seams).
var _dups := PackedInt32Array()
## Covered points and the cloth triangle over each at rest.
var _covered := PackedInt32Array()
var _bound := PackedInt32Array()
## Skinning per point: the mesh's vertex and normal, `PER` binds (all meshes' binds in one list) and weights.
const PER := 4
var _local := PackedVector3Array()
var _local_normal := PackedVector3Array()
var _binds := PackedInt32Array()
var _bind_weights := PackedFloat32Array()
## Per bind: the skeleton's bone and the bind pose.
var _bind_bone := PackedInt32Array()
var _bind_pose: Array[Transform3D] = []
## Per mesh: its triangles as point indices (for the holes).
var _mesh_index: Array[PackedInt32Array] = []
## Posed this frame.
var _at := PackedVector3Array()
var _normal := PackedVector3Array()
var _grid := {}
## Places per cloth piece.
var _piece_size := {}


## `far`: the far mesh (`*_LOD1`), else the near one(s).
static func make(person: Node3D, sk: Skeleton3D, far: bool = false) -> ClothFit:
	var f := ClothFit.new()
	f.skeleton = sk
	for n in person.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).ends_with("_LOD1") == far and mi.skin != null:
			f._meshes.append(mi)
	f._setup()
	return f


func _setup() -> void:
	var index := PackedInt32Array()
	for m in _meshes.size():
		var mi := _meshes[m]
		var skin := mi.skin
		var first_bind := _bind_bone.size()
		for b in skin.get_bind_count():
			var bone := skin.get_bind_bone(b)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(b))
			_bind_bone.append(maxi(bone, 0))
			_bind_pose.append(skin.get_bind_pose(b))
		var own := PackedInt32Array()
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.size() <= Mesh.ARRAY_INDEX or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_BONES] == null:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := vb.size() / maxi(1, verts.size())
			var material := mi.mesh.surface_get_material(s)
			var bare := material != null and material.resource_name.contains("Skin")
			var base := _local.size()
			_parts.append(PackedInt32Array([m, s, base, verts.size(), 1 if bare else 0]))
			for v in verts.size():
				_local.append(verts[v])
				_local_normal.append(norms[v])
				_skin.append(1 if bare else 0)
				# The strongest `PER` weights.
				var order: Array[int] = []
				for k in per:
					order.append(k)
				order.sort_custom(func(a: int, b: int) -> bool: return vw[v * per + a] > vw[v * per + b])
				var total := 0.0
				for k in mini(PER, per):
					total += vw[v * per + order[k]]
				for k in PER:
					if k < per and total > 0.0:
						_binds.append(first_bind + vb[v * per + order[k]])
						_bind_weights.append(vw[v * per + order[k]] / total)
					else:
						_binds.append(first_bind)
						_bind_weights.append(0.0)
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in idx:
				index.append(i + base)
				own.append(i + base)
		_mesh_index.append(own)
	# Rest: as the meshes are bound (skeleton space).
	_at.resize(_local.size())
	_normal.resize(_local.size())
	var rest: Array[Transform3D] = []
	for b in skeleton.get_bone_count():
		rest.append(skeleton.get_bone_global_rest(b))
	_skin_points(rest)
	_rest = _at.duplicate()
	var normals := _normal.duplicate()
	# Places: points at one position are one place (welded).
	var key_of := {}
	_weld.resize(_rest.size())
	for p in _rest.size():
		var key := Vector3i((_rest[p] * 10000.0).round())
		# Skin and cloth at one place are welded apart (each surface is one layer).
		var k := Vector4i(key.x, key.y, key.z, _skin[p])
		if key_of.has(k):
			var w: int = key_of[k]
			_weld[p] = w
			_dups.append(_weld_point[w])
			_dups.append(p)
		else:
			key_of[k] = _weld_point.size()
			_weld[p] = _weld_point.size()
			_weld_point.append(p)
			_weld_cloth.append(1 - _skin[p])
			_weld_tris.append(PackedInt32Array())
	# Cloth triangles, edges, and pieces (connected through the welded places).
	var parent := PackedInt32Array()
	parent.resize(_weld_point.size())
	for w in parent.size():
		parent[w] = w
	var seen := {}
	for t in range(0, index.size() - 2, 3):
		var a := index[t]
		if _skin[a] == 1:
			continue
		var tri := _tris.size() / 3
		for k in 3:
			var p := index[t + k]
			_tris.append(p)
			_weld_tris[_weld[p]].append(tri)
		for k in 3:
			var wa := _weld[index[t + k]]
			var wb := _weld[index[t + (k + 1) % 3]]
			var edge := Vector2i(mini(wa, wb), maxi(wa, wb))
			if not seen.has(edge):
				seen[edge] = true
				_edges.append(edge.x)
				_edges.append(edge.y)
				_edge_rest.append(_rest[_weld_point[edge.x]].distance_to(_rest[_weld_point[edge.y]]))
			var ra := _root(parent, wa)
			var rb := _root(parent, wb)
			if ra != rb:
				parent[rb] = ra
	_piece.resize(_rest.size())
	for p in _rest.size():
		_piece[p] = -1 if _skin[p] == 1 else _root(parent, _weld[p])
	for w in _weld_point.size():
		if _weld_cloth[w] == 1:
			var r := _root(parent, w)
			_piece_size[r] = int(_piece_size.get(r, 0)) + 1
	# What the cloth covers at rest: skin, and cloth of another piece, under it and close to it.
	_at = _rest
	_normal = normals
	_build_grid()
	for p in _rest.size():
		var hit := _nearest(p, 2)
		if hit.is_empty():
			continue
		var d: float = hit["d"]
		var dist: float = hit["dist"]
		# Cloth under cloth: close under a big piece (not hair over hair, not an eyebrow).
		if _skin[p] == 0 and (dist > INNER or int(_piece_size.get(_piece[_tris[int(hit["tri"]) * 3]], 0)) < BIG):
			continue
		if d < -0.001 and dist < NEAR and -d > ACROSS * dist:
			_covered.append(p)
			_bound.append(int(hit["tri"]))


static func _root(parent: PackedInt32Array, w: int) -> int:
	var r := w
	while parent[r] != r:
		parent[r] = parent[parent[r]]
		r = parent[r]
	return r


## Poses the points as the meshes are drawn now.
func pose() -> void:
	var poses: Array[Transform3D] = []
	for b in skeleton.get_bone_count():
		poses.append(skeleton.get_bone_global_pose(b))
	_skin_points(poses)


func _skin_points(poses: Array[Transform3D]) -> void:
	var m: Array[Transform3D] = []
	for j in _bind_bone.size():
		m.append(poses[_bind_bone[j]] * _bind_pose[j])
	for p in _local.size():
		var o := p * PER
		var at := Vector3.ZERO
		var n := Vector3.ZERO
		for k in PER:
			var w := _bind_weights[o + k]
			if w > 0.0:
				var t := m[_binds[o + k]]
				at += (t * _local[p]) * w
				n += (t.basis * _local_normal[p]) * w
		_at[p] = at
		_normal[p] = n.normalized()


## The near mesh's skinning matrices now, bind by bind (12 numbers each: basis columns, then origin), for tools that
## skin the GLB themselves; and the binds' bone names.
func bind_matrices() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var skin := _meshes[0].skin
	for j in skin.get_bind_count():
		var t := skeleton.get_bone_global_pose(_bind_bone[j]) * _bind_pose[j]
		for v: Vector3 in [t.basis.x, t.basis.y, t.basis.z, t.origin]:
			out.append_array(PackedFloat32Array([v.x, v.y, v.z]))
	return out


func bind_names() -> PackedStringArray:
	var out := PackedStringArray()
	for j in _meshes[0].skin.get_bind_count():
		out.append(skeleton.get_bone_name(_bind_bone[j]))
	return out


## The faults in the pose now (`pose()` first): {"out": points out of their cloth, "out_skin": of them skin,
## "deep": the most, metres, "stretch": edges over `STRETCH`, "most": the longest edge as a share of its rest,
## "tear": seam points apart, "gap": the widest, metres}.
## `detail`: also "spots": [rest position, kind (0 skin out, 1 cloth out, 2 stretched edge, 3 torn seam), amount].
func faults(detail: bool = false) -> Dictionary:
	var spots: Array[Array] = []
	_build_grid()
	var out := 0
	var out_skin := 0
	var deep := 0.0
	for i in _covered.size():
		var p := _covered[i]
		var hit := _nearest(p, 1)
		var limit := ACROSS
		if hit.is_empty():
			# Nothing near: far inside, or far out through it; the cloth that covered it at rest says which.
			hit = _against(p, _bound[i])
			limit = 0.5
		var d: float = hit["d"]
		if d > OUT and d > limit * float(hit["dist"]):
			out += 1
			out_skin += _skin[p]
			deep = maxf(deep, d)
			if detail:
				spots.append([_rest[p], 1 - _skin[p], d])
	var stretch := 0
	var most := 0.0
	for e in _edge_rest.size():
		var rest := _edge_rest[e]
		if rest < 0.002:
			continue
		var now := _at[_weld_point[_edges[e * 2]]].distance_to(_at[_weld_point[_edges[e * 2 + 1]]])
		most = maxf(most, now / rest)
		if now > STRETCH * rest and now - rest > TEAR:
			stretch += 1
			if detail:
				spots.append([(_rest[_weld_point[_edges[e * 2]]] + _rest[_weld_point[_edges[e * 2 + 1]]]) * 0.5, 2, now / rest])
	var tear := 0
	var gap := 0.0
	for k in range(0, _dups.size(), 2):
		var g := _at[_dups[k]].distance_to(_at[_dups[k + 1]])
		gap = maxf(gap, g)
		if g > TEAR:
			tear += 1
			if detail:
				spots.append([_rest[_dups[k]], 3, g])
	return {"out": out, "out_skin": out_skin, "deep": deep, "stretch": stretch, "most": most, "tear": tear, "gap": gap,
		"covered": _covered.size(), "spots": spots}


## Share of the rays out of the posed limbs that meet no surface facing out (`MeshHoles.LIMBS`), and where.
func holes() -> Dictionary:
	var meshes: Array[TriangleMesh] = []
	for own in _mesh_index:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _at
		arrays[Mesh.ARRAY_INDEX] = own
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes.append(mesh.generate_triangle_mesh())
	var at := {}
	for b in skeleton.get_bone_count():
		at[BoneNames.plain(skeleton.get_bone_name(b))] = skeleton.get_bone_global_pose(b).origin
	var worst := 0.0
	var where := ""
	for limb in MeshHoles.LIMBS:
		if not at.has(limb[0]) or not at.has(limb[1]):
			continue
		var a: Vector3 = at[limb[0]]
		var b: Vector3 = at[limb[1]]
		var along := (b - a).normalized()
		var side := along.cross(Vector3.BACK if absf(along.z) < 0.8 else Vector3.UP).normalized()
		var other := along.cross(side)
		var here := 0
		for s in MeshHoles.STATIONS:
			var p := a.lerp(b, lerpf(float(limb[2]), float(limb[3]), float(s) / (MeshHoles.STATIONS - 1)))
			for k in MeshHoles.AROUND:
				var d := side * cos(TAU * k / MeshHoles.AROUND) + other * sin(TAU * k / MeshHoles.AROUND)
				if not MeshHoles._faced(meshes, p, d, float(limb[4])):
					here += 1
		var share := float(here) / (MeshHoles.STATIONS * MeshHoles.AROUND)
		if share > worst:
			worst = share
			where = String(limb[0])
	return {"worst": worst, "where": where}


func _build_grid() -> void:
	_grid.clear()
	for w in _weld_point.size():
		# (points no triangle uses: what hide_under.py took away)
		if _weld_cloth[w] == 0 or _weld_tris[w].is_empty():
			continue
		var c := Vector3i((_at[_weld_point[w]] / CELL).floor())
		if _grid.has(c):
			(_grid[c] as PackedInt32Array).append(w)
		else:
			_grid[c] = PackedInt32Array([w])


## The nearest cloth (not the point's own piece) within `rings` cells: {"d": signed offset along the cloth's
## normal (out +), "dist", "tri"}, or {} when none.
func _nearest(p: int, rings: int) -> Dictionary:
	var q := _at[p]
	var c := Vector3i((q / CELL).floor())
	var own := _piece[p]
	var best := -1
	var best_d := INF
	for x in range(-rings, rings + 1):
		for y in range(-rings, rings + 1):
			for z in range(-rings, rings + 1):
				var cell := c + Vector3i(x, y, z)
				if not _grid.has(cell):
					continue
				for w: int in (_grid[cell] as PackedInt32Array):
					var wp := _weld_point[w]
					if _piece[wp] == own:
						continue
					var dd := q.distance_squared_to(_at[wp])
					if dd < best_d:
						best_d = dd
						best = w
	if best < 0:
		return {}
	var out := {}
	for tri in _weld_tris[best]:
		var hit := _against(p, tri)
		if out.is_empty() or float(hit["dist"]) < float(out["dist"]):
			out = hit
	return out


## The point against one cloth triangle: {"d", "dist", "tri"}.
func _against(p: int, tri: int) -> Dictionary:
	var a := _at[_tris[tri * 3]]
	var b := _at[_tris[tri * 3 + 1]]
	var c := _at[_tris[tri * 3 + 2]]
	var q := _at[p]
	var on := closest_on_triangle(q, a, b, c)
	var n := (_normal[_tris[tri * 3]] + _normal[_tris[tri * 3 + 1]] + _normal[_tris[tri * 3 + 2]]).normalized()
	return {"d": (q - on).dot(n), "dist": q.distance_to(on), "tri": tri}


## The point of triangle abc nearest `p` (Ericson, Real-Time Collision Detection 5.1.5).
static func closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


## Puts `figure` through `action` (one of `ACTIONS`), calling `look` (no arguments) at the moments looked at.
## `checks` brings it back to standing first.
static func play(figure: HumanFigure, checks: CharacterChecks, action: StringName, look: Callable) -> void:
	checks._rest()
	match action:
		&"idle":
			_steps(figure, 120, 0.0, 20, look)
		&"walk", &"run", &"sprint":
			# (the run at the player's running speed)
			var speed: float = PlayerController.RUN_SPEED if action == &"run" else CharacterChecks.SPEEDS[action]
			# (no faster than a long skirt runs, `HumanFigure.top_run_speed`)
			speed = minf(speed, figure.top_run_speed())
			checks._go(60, speed)
			_steps(figure, 72, speed, 6, look)
		&"sit":
			figure.set_seat(RidePoses.driver(VehicleCatalog.type(&"car"), PlayerRiderLink.HIP_HEIGHT))
			_steps(figure, 40, 0.0, 10, look)
		&"fight":
			for blow: StringName in [&"jab", &"hook"]:
				CombatFx.strike(figure, blow, CharacterChecks.BLOWS[blow])
				_steps(figure, 36, 0.0, 6, look)
				checks._rest()
			CombatFx.kick(figure, &"front_kick", 1)
			_steps(figure, 40, 0.0, 5, look)
		&"fall":
			figure.play_fall(figure.global_basis * Vector3(0, 0, 3.0))
			for k in 110:
				if k == 45:
					figure.play_landed()
				figure.advance(DT, 0.0, true)
				if k % 10 == 9:
					look.call()
	checks._rest()


static func _steps(figure: HumanFigure, ticks: int, speed: float, each: int, look: Callable) -> void:
	for k in ticks:
		figure.advance(DT, speed, true)
		if k % each == each - 1:
			look.call()
