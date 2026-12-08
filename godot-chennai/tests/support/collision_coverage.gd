class_name CollisionCoverage
extends RefCounted
## Measures whether what is drawn is also solid (owner, 7 Dec 2026: "my legs and arms are going
## inside the home ... the car is just going inside, like all the props"). Not a test file.
##
## Every drawn triangle that stands in the body band (BAND_LO..BAND_HI above the flat physics ground,
## steeper than STEEP) is sampled every STEP metres. Each sample is approached from both sides of
## its face, PROBE metres out, with a ray towards the face and DEEP past it, on `mask`:
## - covered: from every side that is open space, a collider is met no more than TOL behind the
##   drawn surface (or in front of it);
## - shrunk: from some open side the first collider is more than TOL behind the drawn surface (a
##   collider smaller than the mesh: a body sinks that far into the drawing);
## - open: from some open side nothing is met at all (no collider).
## A side whose approach point is inside a convex shape is solid already and is not approached.
## Areas (m²) are kept per label; the open and shrunk samples are kept for clusters.

const BAND_LO := 0.25
const BAND_HI := 1.8
## Faces whose normal is steeper than this (|n.y| above it) are tops and bottoms: not sampled.
const STEEP := 0.7
const STEP := 0.3
const MAX_SPLIT := 24
const PROBE := 0.5
const DEEP := 0.6
const TOL := 0.08

const COVERED := 0
const SHRUNK := 1
const OPEN := 2

var space: PhysicsDirectSpaceState3D
var mask: int = PhysicsLayers.WORLD
## Scene point and radius (metres, horizontal) the samples are kept within; INF: everywhere.
var centre: Vector3 = Vector3.ZERO
var radius: float = INF
## Label -> [total, covered, shrunk, open] areas (m²).
var areas: Dictionary[String, PackedFloat64Array] = {}
## Label -> scene points of shrunk and open samples, and their depth (open: DEEP).
var misses: Dictionary[String, PackedVector3Array] = {}
var depths: Dictionary[String, PackedFloat32Array] = {}
var samples: int = 0
var _ray := PhysicsRayQueryParameters3D.new()
var _point := PhysicsPointQueryParameters3D.new()


func _init(s: PhysicsDirectSpaceState3D, collide_mask: int = PhysicsLayers.WORLD) -> void:
	space = s
	mask = collide_mask
	_ray.collision_mask = mask
	_ray.hit_from_inside = true
	_ray.hit_back_faces = true
	_point.collision_mask = mask


## Samples the triangles `faces` (local to `xform`) under `label`, or under what `labeler`
## (scene point -> String) names for each sample.
func add_faces(label: String, faces: PackedVector3Array, xform: Transform3D, labeler: Callable = Callable()) -> void:
	for t in range(0, faces.size() - 2, 3):
		var a := xform * faces[t]
		var b := xform * faces[t + 1]
		var c := xform * faces[t + 2]
		var lo := minf(a.y, minf(b.y, c.y))
		var hi := maxf(a.y, maxf(b.y, c.y))
		if hi < BAND_LO or lo > BAND_HI:
			continue
		var cross := (b - a).cross(c - a)
		var area := cross.length() * 0.5
		if area < 1e-5:
			continue
		var n := cross / (area * 2.0)
		if absf(n.y) > STEEP:
			continue
		if radius < INF:
			var mid := (a + b + c) / 3.0
			var reach := maxf(a.distance_to(mid), maxf(b.distance_to(mid), c.distance_to(mid)))
			if Vector2(mid.x - centre.x, mid.z - centre.z).length() > radius + reach:
				continue
		var edge := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
		var k := clampi(ceili(edge / STEP), 1, MAX_SPLIT)
		var count := k * (k + 1) / 2
		var weight := area / float(count)
		for i in k:
			for j in k - i:
				var u := (float(i) + 1.0 / 3.0) / float(k)
				var v := (float(j) + 1.0 / 3.0) / float(k)
				var p := a + (b - a) * u + (c - a) * v
				if p.y < BAND_LO or p.y > BAND_HI:
					continue
				if radius < INF and Vector2(p.x - centre.x, p.z - centre.z).length() > radius:
					continue
				samples += 1
				var d := depth_at(p, n)
				_note(label if not labeler.is_valid() else String(labeler.call(p)), weight, d, p)


func _note(label: String, weight: float, d: float, p: Vector3) -> void:
	if not areas.has(label):
		areas[label] = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
		misses[label] = PackedVector3Array()
		depths[label] = PackedFloat32Array()
	var row := areas[label]
	row[0] += weight
	if d <= TOL:
		row[1] += weight
	else:
		var kind := OPEN if d >= DEEP else SHRUNK
		row[kind + 1] += weight
		var miss := misses[label]
		miss.append(p)
		misses[label] = miss
		var depth := depths[label]
		depth.append(d)
		depths[label] = depth
	areas[label] = row


## How far behind the drawn surface at `p` (face normal `n`, either way) a body gets before it meets
## a collider, from the worse side: <= TOL covered, DEEP or more: nothing there.
func depth_at(p: Vector3, n: Vector3) -> float:
	var worst := -1.0
	for side: float in [1.0, -1.0]:
		var dir := n * side
		var q := p + dir * PROBE
		_point.position = q
		if not space.intersect_point(_point, 1).is_empty():
			continue
		_ray.from = q
		_ray.to = p - dir * DEEP
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			return DEEP
		var behind := q.distance_to(hit["position"] as Vector3) - PROBE
		worst = maxf(worst, behind)
	return worst


## Samples a mesh drawn at `xform`.
func add_mesh(label: String, mesh: Mesh, xform: Transform3D, labeler: Callable = Callable()) -> void:
	if mesh == null:
		return
	add_faces(label, mesh.get_faces(), xform, labeler)


## Samples every instance of a MultiMesh node (the visible ones).
func add_multimesh(label: String, node: MultiMeshInstance3D) -> void:
	var mm := node.multimesh
	if mm == null or mm.mesh == null:
		return
	var faces := mm.mesh.get_faces()
	var shown := mm.instance_count if mm.visible_instance_count < 0 else mini(mm.visible_instance_count, mm.instance_count)
	for i in shown:
		add_faces(label, faces, node.global_transform * mm.get_instance_transform(i))


func share(label: String, kind: int) -> float:
	var row: PackedFloat64Array = areas.get(label, PackedFloat64Array([0.0, 0.0, 0.0, 0.0]))
	return row[kind + 1] / row[0] if row[0] > 0.0 else 0.0


## One line per label, worst first: total area in the band, covered, shrunk and open shares.
func report(prefix: String) -> PackedStringArray:
	var out := PackedStringArray()
	var labels: Array = areas.keys()
	labels.sort_custom(func(x: String, y: String) -> bool: return areas[x][3] + areas[x][2] > areas[y][3] + areas[y][2])
	for label: String in labels:
		var row := areas[label]
		var worst := 0.0
		for d: float in depths[label]:
			if d < DEEP:
				worst = maxf(worst, d)
		out.append("%s %-34s band %8.2f m2  covered %5.1f%%  shrunk %5.1f%% (deepest %.2f m)  open %5.1f%%  (%.2f m2 uncovered)" % [
			prefix, label, row[0], 100.0 * row[1] / maxf(row[0], 1e-9), 100.0 * row[2] / maxf(row[0], 1e-9), worst,
			100.0 * row[3] / maxf(row[0], 1e-9), row[2] + row[3]])
	return out


## Names a sample of a chunk's merged objects mesh after the nearest planned item within NAME_REACH
## of its outline: pole kinds, shelters and their stop poles, shop props, chevrons, kilometre
## stones, mapped objects, mapped lines (walls, fences, kerbs), sign boards, tree guards, median
## railings or shrubs, crash barriers; "objects:other" for the rest. Returns (scene point) -> String.
const NAME_REACH := 0.6
const NAME_GRID := 2.0
## A median railing's rails and posts are within this of the median's middle line.
const RAIL_REACH := 0.06

static func street_labeler(b: ChunkBuilder.Build, source: WorldSource) -> Callable:
	var grid: Dictionary[Vector2i, Array] = {}
	var add := func(at: Vector2, r: float, label: String) -> void:
		var lo := Vector2i(floori((at.x - r - NAME_REACH) / NAME_GRID), floori((at.y - r - NAME_REACH) / NAME_GRID))
		var hi := Vector2i(floori((at.x + r + NAME_REACH) / NAME_GRID), floori((at.y + r + NAME_REACH) / NAME_GRID))
		for gx in range(lo.x, hi.x + 1):
			for gz in range(lo.y, hi.y + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []
				grid[key].append([at, r, label])
	var segs: Array = []
	if b.furniture != null:
		for p in b.furniture.poles:
			add.call(p.position, 0.3, "pole:" + String(p.kind))
		for s in b.furniture.shelters:
			add.call(s.position, StreetFurniture.SHELTER_WIDTH / 2.0, "shelter")
			var across := Vector2(cos(s.yaw), -sin(s.yaw))
			add.call(s.position + across * (StreetFurniture.SHELTER_WIDTH / 2.0 + 0.7), 0.15, "stop_pole")
		for run in b.furniture.medians:
			var railed := RoadObjects.railed(run)
			for i in run.inner.size() - 1:
				segs.append([(run.inner[i] + run.outer[i]) / 2.0, (run.inner[i + 1] + run.outer[i + 1]) / 2.0, 0.25, "median_railed" if railed else "median_shrub"])
	for p in b.props:
		var size: Vector3 = StreetProps.SIZE.get(p.kind, Vector3.ONE)
		add.call(p.position, maxf(size.x, size.y), "prop:" + String(p.kind))
	if b.roads != null:
		for p in b.roads.poles:
			add.call(p.position, 0.3, "pole:" + String(p.kind))
		for c in b.roads.chevrons:
			add.call(c.position, 0.3, "chevron")
		for s in b.roads.stones:
			add.call(s.position, 0.4, "km_stone")
		for run in b.roads.barriers:
			for i in run.inner.size() - 1:
				segs.append([run.inner[i], run.inner[i + 1], 0.15, "crash_barrier"])
	var detail := source.detail_for(b.cell) if source != null else null
	if detail != null:
		for o in detail.objects_in(b.cell):
			var half: Vector3 = DetailModels.HALF.get(o.kind, Vector3(0.5, 0.5, 0.5))
			add.call(o.position, maxf(half.x, half.z), "object:" + String(o.kind))
		for li in detail.lines_in(b.cell):
			for i in li.points.size() - 1:
				segs.append([li.points[i], li.points[i + 1], 0.3, "line:" + String(li.kind)])
	if b.signage != null:
		for bd in b.signage.boards:
			add.call(bd.at, bd.width / 2.0, "sign:%s/%s" % [bd.kind, bd.mount])
	for sp in b.spots:
		if TreeSpecies.solid(sp.species):
			add.call(sp.position, 0.45, "tree_guard")
	return func(p: Vector3) -> String:
		var w := WorldOrigin.to_world(p)
		var key := Vector2i(floori(w.x / NAME_GRID), floori(w.y / NAME_GRID))
		var best := NAME_REACH
		var found := "objects:other"
		for e: Array in grid.get(key, []):
			var d := w.distance_to(e[0] as Vector2) - float(e[1])
			if d < best:
				best = d
				found = e[2]
		var raw := INF
		for s: Array in segs:
			var on := Geometry2D.get_closest_point_to_segment(w, s[0] as Vector2, s[1] as Vector2).distance_to(w)
			var d := on - float(s[2])
			if d < best:
				best = d
				found = s[3]
				raw = on
		if found == "median_railed":
			# The rails and posts stand on the median's middle line (`RoadObjects.railings`); the
			# shrubs round them are soft.
			found = "median_railing" if raw < RAIL_REACH else "median_shrub"
		return found


## Clusters of uncovered samples of a label on a `cell` metre grid, biggest first: [scene point, count].
func clusters(label: String, cell: float = 1.5, limit: int = 8) -> Array:
	var by: Dictionary[Vector2i, Array] = {}
	for p: Vector3 in misses.get(label, PackedVector3Array()) as PackedVector3Array:
		var key := Vector2i(floori(p.x / cell), floori(p.z / cell))
		if not by.has(key):
			by[key] = [p, 0]
		by[key][1] = int(by[key][1]) + 1
	var list: Array = by.values()
	list.sort_custom(func(x: Array, y: Array) -> bool: return int(x[1]) > int(y[1]))
	return list.slice(0, limit)
