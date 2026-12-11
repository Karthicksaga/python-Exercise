class_name LandmarkSolids
extends RefCounted
## Where nobody can walk inside a landmark (G-1914, the owner's report of 10 Dec 2026: walkers went
## through the halls and shrines of the Kapaleeshwarar temple). The city leaves out the mapped
## buildings a landmark replaces (`ChunkBuilder.without_landmark_buildings`), so the walkers' and
## crowd's `solid` (buildings of the shown chunks) knew nothing there. This adds, per landmark:
## - **the spec's building parts** (`building` or `building:part` tags): closed halls, shrines,
##   station buildings. Not an open roof (`building=roof`: a platform shed, a porch) and not a
##   gateway people walk through (a part whose name has one of GATEWAY_WORDS, as `east_gopuram`):
##   for those only the model's piers count, below. The compound itself (no building tag) and its
##   courtyards stay walkable;
## - **the model's `COL_` boxes that stand on the ground** (walls, gopuram piers, pillars): bottom
##   under WALK_UNDER (a lintel or a canopy higher than that is walked under), top over STEP_TOP (a
##   plinth step or a floor is walked on), widened by BODY so a sample a step apart cannot miss a
##   thin wall.
## Built once, on the main thread, before the AI thread reads it; never changed afterwards (the AI
## thread only calls `has_point`). Pure geometry apart from `add_built` / `add_model`, which read the
## nodes `LandmarkModels` makes or the GLB's scene.

const WALK_UNDER := 2.0
const STEP_TOP := 0.75
const BODY := 0.25
const GATEWAY_WORDS: PackedStringArray = ["gopuram", "gate", "arch"]
## Lookup grid, metres.
const CELL := 25.0

var _rings: Array[PackedVector2Array] = []
var _boxes: Array[Rect2] = []
var _grid: Dictionary[Vector2i, PackedInt32Array] = {}


func size() -> int:
	return _rings.size()


func is_empty() -> bool:
	return _rings.is_empty()


## True when `p` (world metres) is inside a solid part of a landmark. O(1) grid lookup plus the few
## footprints of that cell; safe on the AI thread once built.
func has_point(p: Vector2) -> bool:
	if _rings.is_empty():
		return false
	var list: PackedInt32Array = _grid.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), PackedInt32Array())
	for i in list:
		if _boxes[i].has_point(p) and Geometry2D.is_point_in_polygon(p, _rings[i]):
			return true
	return false


## A solid footprint, world metres.
func add_ring(ring: PackedVector2Array) -> void:
	if ring.size() < 3:
		return
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	var i := _rings.size()
	_rings.append(ring)
	_boxes.append(box)
	for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			var list: PackedInt32Array = _grid.get(key, PackedInt32Array())
			list.append(i)
			_grid[key] = list


## The solid building parts of a landmark's spec (see the class notes), world metres.
static func spec_rings(spec: LandmarkSpec) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var parts: Dictionary = (spec.data.get("osm", {}) as Dictionary).get("parts", {})
	for name: String in parts:
		var part: Dictionary = parts[name]
		var tags: Dictionary = part.get("tags", {})
		var kind := str(tags.get("building", tags.get("building:part", "")))
		if kind == "" or kind == "roof" or spec.roles.get(name, &"") == &"info":
			continue
		if is_gateway(name):
			continue
		var ring := spec.outline(name)
		if ring.size() >= 3:
			out.append(ring)
	return out


static func is_gateway(part_name: String) -> bool:
	var lower := part_name.to_lower()
	for w in GATEWAY_WORDS:
		if lower.contains(w):
			return true
	return false


## A `COL_` box of a landmark model: `xform` places the unit box of `box_size` in the model's frame
## (x east, z = game z, y up from the model's ground), the model standing at `origin` (world
## metres). Added when it stands on the ground (WALK_UNDER, STEP_TOP); returns whether it was.
func add_box(origin: Vector2, xform: Transform3D, box_size: Vector3) -> bool:
	var h := box_size * 0.5
	var low := INF
	var high := -INF
	var flat := PackedVector2Array()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var c := xform * Vector3(h.x * sx, h.y * sy, h.z * sz)
				low = minf(low, c.y)
				high = maxf(high, c.y)
				flat.append(origin + Vector2(c.x, c.z))
	if low >= WALK_UNDER or high <= STEP_TOP:
		return false
	var hull := Geometry2D.convex_hull(flat)
	if hull.size() < 4:
		return false
	var grown := Geometry2D.offset_polygon(hull, BODY)
	add_ring(grown[0] if not grown.is_empty() else hull)
	return true


## Every landmark's spec parts and, where its model is built (the `LandmarkModels.Placed` children
## of `holder`: the city's "Landmarks" node), the model's `COL_` boxes. Main thread.
static func from_city(specs: Array[LandmarkSpec], holder: Node) -> LandmarkSolids:
	var out := LandmarkSolids.new()
	for spec in specs:
		for ring in spec_rings(spec):
			out.add_ring(ring)
	if holder != null:
		for child in holder.get_children():
			if child is Node3D:
				out.add_built(child as Node3D)
	return out


## The `COL_` boxes of a placed landmark (the shapes `LandmarkModels.build` made, under its
## "Collision" body; the holder's `world` is its world point). The class is not named here so that
## tools run without the autoloads `LandmarkModels` needs can load this one.
func add_built(placed: Node3D) -> void:
	var at: Variant = placed.get("world")
	var body := placed.get_node_or_null("Collision")
	if body == null or not at is Vector2:
		return
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs != null and cs.shape is BoxShape3D and String(cs.name).begins_with("COL_") and not String(cs.name).begins_with("COL_MESH_"):
			add_box(at as Vector2, cs.transform, (cs.shape as BoxShape3D).size)


## The `COL_` boxes of a landmark GLB's scene, instanced outside the tree (tools and tests, which
## have no `LandmarkModels` nodes): the same boxes `LandmarkModels.build` makes.
func add_model(spec: LandmarkSpec, scene: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect(scene, meshes)
	for mi in meshes:
		var nm := String(mi.name)
		if not nm.begins_with("COL_") or nm.begins_with("COL_MESH_") or mi.mesh == null:
			continue
		var aabb := mi.mesh.get_aabb()
		add_box(spec.origin, _in_scene(scene, mi) * Transform3D(Basis.IDENTITY, aabb.get_center()), aabb.size)


static func _collect(n: Node, into: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		into.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect(c, into)


static func _in_scene(root: Node3D, n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
