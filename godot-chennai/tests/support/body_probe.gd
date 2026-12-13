class_name BodyProbe
extends RefCounted
## A drawn person's skinned mesh, posed as it is now, measured the way the eye sees it: are the hands
## and forearms inside the legs, the hips, the belly or the skirt? Works on a `PersonView` or a
## `HumanFigure` (anything with a `PoseRig`), near or far mesh, headless.
##
## The test: looking at the person from the side, the body's outline gives how far out it reaches at
## each place (height, fore and aft). A vertex of the forearm or the hand nearer the middle than that
## is inside the body, or between the legs, by the difference.

const CELL := 0.015
## Bones a forearm's or a hand's vertex moves with.
const ARM_WORDS: PackedStringArray = ["ForeArm", "Hand"]
const BODY_BONES: PackedStringArray = ["Hips", "Spine", "Spine1", "Spine2", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"]
const PER := 4

var rig: PoseRig
var skeleton: Skeleton3D
## Per kept vertex: PER bones, weights and bind-space points.
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _points := PackedVector3Array()
## Kept vertex: 0 body, 1 left arm, 2 right arm; and whether it is a hand's.
var _kind := PackedByteArray()
var _hand := PackedByteArray()
var _tris := PackedInt32Array()
## Per kept vertex: the shin or foot it goes with (0 none, 1 left, 2 right), whether it is bare skin, whether
## it is cloth, and its height standing at rest.
var _leg := PackedByteArray()
var _skin := PackedByteArray()
var _rest_y := PackedFloat32Array()
## The hem of a skirt that hangs between the legs, at rest (INF: none).
var hem := INF
var _at := PackedVector3Array()


## `far`: the far mesh (`Body_LOD1`), else the near one(s).
static func make(person: Node3D, poser: PoseRig, far: bool = false) -> BodyProbe:
	var p := BodyProbe.new()
	p.rig = poser
	p.skeleton = poser.skeleton
	for n in person.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).ends_with("_LOD1") == far and mi.skin != null:
			p._add(mi)
	return p


func _add(mi: MeshInstance3D) -> void:
	var skin := mi.skin
	var bind := PackedInt32Array()
	var names := PackedStringArray()
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(b))
		bind.append(bone)
		names.append(BoneNames.plain(skeleton.get_bone_name(bone)) if bone >= 0 else "")
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		if arrays.size() <= Mesh.ARRAY_INDEX or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_BONES] == null:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := vb.size() / maxi(1, verts.size())
		var slot := PackedInt32Array()
		slot.resize(verts.size())
		slot.fill(-1)
		var material := mi.mesh.surface_get_material(s)
		var bare := material != null and material.resource_name.contains("Skin")
		for v in verts.size():
			var leg := [0.0, 0.0]
			var arm := [0.0, 0.0]
			var hand := 0.0
			var body := 0.0
			var best := PackedInt32Array()
			for k in per:
				var w := vw[v * per + k]
				if w <= 0.0:
					continue
				var name := names[vb[v * per + k]]
				if name.contains("ForeArm") or name.contains("Hand"):
					arm[0 if name.begins_with("Left") else 1] += w
					if name.contains("Hand"):
						hand += w
				elif BODY_BONES.has(name):
					body += w
				if name.ends_with("Foot") or name.ends_with("ToeBase") or name == "LeftLeg" or name == "RightLeg":
					leg[0 if name.begins_with("Left") else 1] += w
				best.append(k)
			var kind := -1
			if float(arm[0]) > 0.6:
				kind = 1
			elif float(arm[1]) > 0.6:
				kind = 2
			elif body > 0.6:
				kind = 0
			elif maxf(leg[0], leg[1]) > 0.6:
				kind = 3
			if kind < 0:
				continue
			if not bare and kind == 0 and absf(verts[v].x) < 0.04 and verts[v].y > 0.02:
				hem = minf(hem, verts[v].y)
			_leg.append(1 if float(leg[0]) > 0.6 else (2 if float(leg[1]) > 0.6 else 0))
			_skin.append(1 if bare else 0)
			_rest_y.append(verts[v].y)
			slot[v] = _kind.size()
			_kind.append(kind)
			_hand.append(1 if hand > 0.5 else 0)
			best = _strongest(best, vw, v * per)
			var total := 0.0
			for k in best:
				total += vw[v * per + k]
			for k in PER:
				if k < best.size():
					var j := vb[v * per + best[k]]
					_bones.append(bind[j])
					_weights.append(vw[v * per + best[k]] / total)
					_points.append(skin.get_bind_pose(j) * verts[v])
				else:
					_bones.append(0)
					_weights.append(0.0)
					_points.append(Vector3.ZERO)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, index.size() - 2, 3):
			var a := slot[index[t]]
			var b := slot[index[t + 1]]
			var c := slot[index[t + 2]]
			if a >= 0 and b >= 0 and c >= 0 and _kind[a] == 0 and _kind[b] == 0 and _kind[c] == 0:
				_tris.append(a)
				_tris.append(b)
				_tris.append(c)


static func _strongest(picks: PackedInt32Array, weights: PackedFloat32Array, base: int) -> PackedInt32Array:
	if picks.size() <= PER:
		return picks
	var order: Array[int] = []
	for k in picks:
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return weights[base + a] > weights[base + b])
	return PackedInt32Array(order.slice(0, PER))


## The posed vertices in the person's frame (feet at the origin, -Z ahead).
func pose() -> void:
	var poses: Array[Transform3D] = []
	for b in skeleton.get_bone_count():
		poses.append(rig.to_fig * skeleton.get_bone_global_pose(b))
	var n := _kind.size()
	_at.resize(n)
	for v in n:
		var p := Vector3.ZERO
		var o := v * PER
		for k in PER:
			var w := _weights[o + k]
			if w > 0.0:
				p += poses[_bones[o + k]] * _points[o + k] * w
		_at[v] = p


## How deep the arms are in the body in the pose now: {"hand": metres, "arm": metres (the forearm), "room":
## degrees each upper arm would have to be held further out for `clear` metres of air; below 0: could be
## held that much closer}. 0: clear. Also "gap 0"/"gap 1": the least air between each hand and the body's
## outline beside it, metres (below 0: inside; INF: no body beside it), and "out 0"/"out 1": each arm's
## hang out from straight down seen from the front, degrees.
func arms_inside(clear: float = 0.0) -> Dictionary:
	pose()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for v in _kind.size():
		if _kind[v] == 1 or _kind[v] == 2:
			lo = lo.min(_at[v])
			hi = hi.max(_at[v])
	var nz := int((hi.z - lo.z) / CELL) + 1
	var ny := int((hi.y - lo.y) / CELL) + 1
	var outline: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for s in 2:
		outline[s].resize(nz * ny)
		outline[s].fill(-INF)
	for t in range(0, _tris.size(), 3):
		_draw(_at[_tris[t]], _at[_tris[t + 1]], _at[_tris[t + 2]], lo, nz, ny, outline)
	var out := {"hand": 0.0, "arm": 0.0, "room": -90.0, "room 0": -90.0, "room 1": -90.0, "gap 0": INF, "gap 1": INF}
	for v in _kind.size():
		var kind := _kind[v]
		if kind == 0 or kind == 3:
			continue
		var p := _at[v]
		var side := kind - 1
		var iz := int((p.z - lo.z) / CELL)
		var iy := int((p.y - lo.y) / CELL)
		# The person's left is -X in their own frame.
		var reach := outline[side][iy * nz + iz]
		if reach == -INF:
			continue
		# Between the body's two sides there (a hand across the front of a raised leg is not in it).
		var deep := minf(reach - (-p.x if side == 0 else p.x), outline[1 - side][iy * nz + iz] - (p.x if side == 0 else -p.x))
		if _hand[v] == 1:
			out["gap %d" % side] = minf(float(out["gap %d" % side]), -deep)
		if deep > 0.0:
			var key := "hand" if _hand[v] == 1 else "arm"
			if deep > float(out[key]):
				# Where the deepest vertex is (the person's frame), for tools that look into why.
				out[key + " at"] = p
			out[key] = maxf(float(out[key]), deep)
		var shoulder := rig.at(PoseRig.ARM[side])
		if shoulder.y - p.y > 0.2:
			var degrees := rad_to_deg(atan2(deep + clear, maxf(0.2, shoulder.y - p.y)))
			out["room"] = maxf(float(out["room"]), degrees)
			out["room %d" % side] = maxf(float(out["room %d" % side]), degrees)
	# How far out each whole arm hangs, degrees from straight down, seen from the front (shoulder to
	# wrist; + out to its side): the "A" the owner sees.
	for side in 2:
		var sh := rig.at(PoseRig.ARM[side])
		var wr := rig.at(PoseRig.HAND[side])
		var outward := (sh.x - wr.x) if side == 0 else (wr.x - sh.x)
		out["out %d" % side] = rad_to_deg(atan2(outward, maxf(0.05, sh.y - wr.y)))
	return out


## Marks a body triangle on the side views: at each cell how far out it reaches, left and right.
func _draw(a: Vector3, b: Vector3, c: Vector3, lo: Vector3, nz: int, ny: int, outline: Array[PackedFloat32Array]) -> void:
	var z0 := maxi(0, int((minf(a.z, minf(b.z, c.z)) - lo.z) / CELL))
	var z1 := mini(nz - 1, int((maxf(a.z, maxf(b.z, c.z)) - lo.z) / CELL))
	var y0 := maxi(0, int((minf(a.y, minf(b.y, c.y)) - lo.y) / CELL))
	var y1 := mini(ny - 1, int((maxf(a.y, maxf(b.y, c.y)) - lo.y) / CELL))
	if z0 > z1 or y0 > y1 or maxf(a.z, maxf(b.z, c.z)) < lo.z or maxf(a.y, maxf(b.y, c.y)) < lo.y:
		return
	var middle := (a.x + b.x + c.x) / 3.0
	var small := z1 - z0 < 2 and y1 - y0 < 2
	var d := (b.y - c.y) * (a.z - c.z) + (c.z - b.z) * (a.y - c.y)
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			var l := -middle
			var r := middle
			if not small and absf(d) > 1e-9:
				var pz := lo.z + (z + 0.5) * CELL
				var py := lo.y + (y + 0.5) * CELL
				var u := ((b.y - c.y) * (pz - c.z) + (c.z - b.z) * (py - c.y)) / d
				var w := ((c.y - a.y) * (pz - c.z) + (a.z - c.z) * (py - c.y)) / d
				var q := 1.0 - u - w
				if u < -0.001 or w < -0.001 or q < -0.001:
					continue
				var x := a.x * u + b.x * w + c.x * q
				l = -x
				r = x
			var i := y * nz + z
			if l > outline[0][i]:
				outline[0][i] = l
			if r > outline[1][i]:
				outline[1][i] = r


## Legs where they cannot be, in the pose now: {"legs": how deep one shin or foot is in the other, "cloth": how
## far a shin stands out of the skirt it is in, behind or in front}, metres.
func legs_crossed() -> Dictionary:
	pose()
	const ROW := 0.03
	# Across: per cell (height, fore and aft), the left leg's reach to the right and the right's to the left.
	var left := {}
	var right := {}
	for v in _kind.size():
		if _leg[v] == 0 or (hem < 0.5 and _skin[v] == 0 and _kind[v] == 0):
			continue
		var p := _at[v]
		var cell := Vector2i(int(p.y / ROW), int(p.z / ROW + 1000.0))
		# The person's left is -X.
		if _leg[v] == 1:
			left[cell] = maxf(float(left.get(cell, -INF)), p.x)
		else:
			right[cell] = minf(float(right.get(cell, INF)), p.x)
	var out := {"legs": 0.0, "cloth": 0.0}
	for cell: Vector2i in left:
		if right.has(cell):
			out["legs"] = maxf(float(out["legs"]), float(left[cell]) - float(right[cell]))
	if hem > 0.5:
		return out
	# Through the cloth: at each height, how far back and forward the skirt reaches.
	var front := {}
	var back := {}
	for t in _tris.size():
		var v := _tris[t]
		if _skin[v] == 1:
			continue
		var a := _at[v]
		var b := _at[_tris[t + 1] if t % 3 < 2 else _tris[t - 2]]
		var steps := maxi(1, int(absf(a.y - b.y) / (ROW * 0.5)))
		for k in steps + 1:
			var q := a.lerp(b, float(k) / steps)
			var row := Vector2i(int(q.y / ROW), 0 if q.x < 0.0 else 1)
			front[row] = minf(float(front.get(row, INF)), q.z)
			back[row] = maxf(float(back.get(row, -INF)), q.z)
	for v in _kind.size():
		if _leg[v] == 0 or _skin[v] == 0 or _rest_y[v] < hem + 0.06:
			continue
		var p := _at[v]
		var row := Vector2i(int(p.y / ROW), 0 if p.x < 0.0 else 1)
		if back.has(row):
			out["cloth"] = maxf(float(out["cloth"]), maxf(p.z - float(back[row]), float(front[row]) - p.z))
	return out
