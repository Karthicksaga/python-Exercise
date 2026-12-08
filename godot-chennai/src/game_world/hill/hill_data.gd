class_name HillData
extends RefCounted
## Kurinji Hill (G-890): an invented hill in the forest off the Medavakkam-Mambakkam road, its ghat
## road climbing the south face through 14 hairpin bends, as the data file
## `data/hill/kurinji_hill.json` describes it (written with the model by `tools/hill/build_hill.py`).
## Pure data and geometry: positions along the road, grades, bends, the plates and the view point.
## Local metres: +X east, +Y up, +Z south, origin at `origin` (world metres, TD-2). Heights are
## invented (the Chennai plain has none); the terrain's detail comes from real SRTM heights of the
## Kolli Hills' south face, which has a famous 70-hairpin ghat road.

const PATH := "res://data/hill/kurinji_hill.json"

## World (x, z) of the local origin.
var origin: Vector2 = Vector2.ZERO
## Half sizes of the area the hill covers (local x and z).
var half: Vector2 = Vector2.ZERO
## Where the foot road meets the mapped road, local (x, z).
var junction: Vector2 = Vector2.ZERO
var model_path: String = ""
var name_key: String = "hill.name"
var lane_width: float = 3.5
var straight_grade: float = 0.08
var hairpin_grade: float = 0.045
var hairpin_radius: float = 15.0
var top: float = 0.0
## The centre line, local, every `step` metres; its half widths, hairpin numbers (0 off a bend)
## and the distance along it at each point.
var points: PackedVector3Array = PackedVector3Array()
var half_widths: PackedFloat32Array = PackedFloat32Array()
var bend: PackedInt32Array = PackedInt32Array()
var along: PackedFloat32Array = PackedFloat32Array()
var step: float = 2.0
## Hairpins: dictionaries {number, s, y, centre: Vector2, turn}.
var hairpins: Array[Dictionary] = []
## Number plates before the bends: {number, position: Vector3, yaw}.
var plates: Array[Dictionary] = []
## The view point at the top: centre (local), pad radius, shelter.
var summit: Vector3 = Vector3.ZERO
var summit_radius: float = 17.0
var shelter: Vector3 = Vector3.ZERO
## Trees: local position and scale (w), and kind (0 broad, 1 tall).
var trees: PackedVector4Array = PackedVector4Array()
var tree_kinds: PackedByteArray = PackedByteArray()
## Thendral Falls (G-894), local metres: the pool's water level and its centre and radii (x, z, rx,
## rz), the lip the water leaves, the bench by the pool, the name board, the bay's paving.
var has_falls: bool = false
var falls_water_y: float = 0.0
var falls_floor_y: float = 0.0
var falls_drop: float = 0.0
var falls_pool: Vector4 = Vector4.ZERO
var falls_lip: Vector3 = Vector3.ZERO
var falls_relax: Vector3 = Vector3.ZERO
var falls_board: Vector3 = Vector3.ZERO
## Places for undergrowth round the trees: x, ground y, z (local metres), size.
var undergrowth: PackedVector4Array = PackedVector4Array()
## The herds' zones (G-895): where the city's animals wander on the hill.
var zones: Array[Zone] = []


## A herd's patch of gentle ground: the places it may walk to, its herd and the ground's height.
class Zone:
	extends RefCounted
	var name: String = ""
	var centre: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	## The ground's height where the grid has none (the flat paving of the bay and the view point).
	var y: float = 0.0
	var step: float = 1.5
	var n: int = 0
	## Rows of z, `step` apart, centred on `centre`; empty when flat at `y`.
	var heights: PackedFloat32Array = PackedFloat32Array()
	var walk: PackedVector2Array = PackedVector2Array()
	## [animal id, count] pairs.
	var herd: Array[Array] = []

	## The ground's height at local `p` (bilinear on the grid, clamped to its edge).
	func height_at(p: Vector2) -> float:
		if n < 2 or heights.size() < n * n:
			return y
		var f := (p - centre + Vector2(radius, radius)) / step
		var fx := clampf(f.x, 0.0, float(n - 1) - 0.001)
		var fz := clampf(f.y, 0.0, float(n - 1) - 0.001)
		var ix := int(fx)
		var iz := int(fz)
		var tx := fx - float(ix)
		var tz := fz - float(iz)
		var a := lerpf(heights[iz * n + ix], heights[iz * n + ix + 1], tx)
		var b := lerpf(heights[(iz + 1) * n + ix], heights[(iz + 1) * n + ix + 1], tx)
		return lerpf(a, b, tz)


static func load_file(path: String = PATH) -> HillData:
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return null
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return null
	return from_dict(parsed as Dictionary)


static func from_dict(d: Dictionary) -> HillData:
	var h := HillData.new()
	var o: Dictionary = d.get("origin", {})
	h.origin = Vector2(float(o.get("x", 0.0)), float(o.get("z", 0.0)))
	var hf: Dictionary = d.get("half", {})
	h.half = Vector2(float(hf.get("x", 0.0)), float(hf.get("z", 0.0)))
	var j: Dictionary = d.get("junction", {})
	h.junction = Vector2(float(j.get("x", 0.0)), float(j.get("z", 0.0)))
	h.model_path = String(d.get("model", ""))
	h.name_key = String(d.get("name_key", "hill.name"))
	h.lane_width = float(d.get("lane_width", 3.5))
	var g: Dictionary = d.get("grades", {})
	h.straight_grade = float(g.get("straight", 0.08))
	h.hairpin_grade = float(g.get("hairpin", 0.045))
	h.hairpin_radius = float(d.get("hairpin_radius", 15.0))
	h.top = float(d.get("top", 0.0))
	var road: Dictionary = d.get("road", {})
	h.step = float(road.get("step", 2.0))
	var run := 0.0
	for p: Variant in road.get("points", []):
		var a := p as Array
		var v := Vector3(float(a[0]), float(a[1]), float(a[2]))
		if h.points.size() > 0:
			var prev := h.points[h.points.size() - 1]
			run += Vector2(v.x - prev.x, v.z - prev.z).length()
		h.points.append(v)
		h.half_widths.append(float(a[3]))
		h.bend.append(int(a[4]))
		h.along.append(run)
	for hp: Variant in d.get("hairpins", []):
		var e := hp as Dictionary
		var c := e.get("centre", [0, 0]) as Array
		h.hairpins.append({"number": int(e.get("number", 0)), "s": float(e.get("s", 0.0)), "y": float(e.get("y", 0.0)), "centre": Vector2(float(c[0]), float(c[1])), "turn": int(e.get("turn", 0))})
	for pl: Variant in d.get("plates", []):
		var e := pl as Dictionary
		h.plates.append({"number": int(e.get("number", 0)), "position": Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0))), "yaw": float(e.get("yaw", 0.0))})
	var s: Dictionary = d.get("summit", {})
	h.summit = Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
	h.summit_radius = float(s.get("radius", 17.0))
	var sh := s.get("shelter", [0, 0, 0]) as Array
	h.shelter = Vector3(float(sh[0]), float(sh[1]), float(sh[2]))
	for t: Variant in d.get("trees", []):
		var a := t as Array
		h.trees.append(Vector4(float(a[0]), float(a[1]), float(a[2]), float(a[3])))
		h.tree_kinds.append(int(a[4]))
	if d.has("falls"):
		var f := d["falls"] as Dictionary
		h.has_falls = true
		h.falls_water_y = float(f["water_y"])
		h.falls_floor_y = float(f["floor_y"])
		h.falls_drop = float(f["drop"])
		var pool := f["pool"] as Array
		h.falls_pool = Vector4(float(pool[0]), float(pool[1]), float(pool[2]), float(pool[3]))
		h.falls_lip = _vec3(f["lip"] as Array)
		h.falls_relax = _vec3(f["relax"] as Array)
		h.falls_board = _vec3(f["board"] as Array)
	for u: Variant in d.get("undergrowth", []):
		var b := u as Array
		h.undergrowth.append(Vector4(float(b[0]), float(b[1]), float(b[2]), float(b[3])))
	for zv: Variant in d.get("animals", []):
		var e := zv as Dictionary
		var z := Zone.new()
		z.name = String(e.get("name", ""))
		var c := e.get("centre", [0, 0]) as Array
		z.centre = Vector2(float(c[0]), float(c[1]))
		z.radius = float(e.get("radius", 0.0))
		z.y = float(e.get("y", 0.0))
		z.step = float(e.get("step", 1.5))
		z.n = int(e.get("n", 0))
		for v: Variant in e.get("heights", []):
			z.heights.append(float(v))
		for w: Variant in e.get("walk", []):
			var a := w as Array
			z.walk.append(Vector2(float(a[0]), float(a[1])))
		for hv: Variant in e.get("herd", []):
			var a := hv as Array
			z.herd.append([String(a[0]), int(a[1])])
		h.zones.append(z)
	return h


## The way the view point looks (G-895): level, from the summit towards the middle of the bends below.
func view_dir() -> Vector3:
	var mid := Vector2.ZERO
	for h in hairpins:
		mid += h["centre"] as Vector2
	if hairpins.is_empty():
		return Vector3.BACK
	mid /= float(hairpins.size())
	var d := mid - Vector2(summit.x, summit.z)
	return Vector3(d.x, 0.0, d.y).normalized() if d.length() > 0.01 else Vector3.BACK


## The ghat road for the maps and the router (G-898): world metres from the junction on the mapped
## road to the view point, a point every `spacing` metres. Named `road_name` (the caller translates).
func map_road(road_name: String, spacing: float = 20.0) -> Road:
	var r := Road.new()
	r.kind = &"secondary"
	r.highway = &"secondary"
	r.name = road_name
	r.lanes = 2
	r.width = lane_width * 2.0
	var pts := PackedVector2Array()
	var s := 0.0
	var total := length()
	while s < total:
		var p := point_at(s)
		pts.append(to_world(Vector2(p.x, p.z)))
		s += spacing
	var end := point_at(total)
	pts.append(to_world(Vector2(end.x, end.z)))
	r.points = pts
	r.total_length = total
	return r


## Length of the ghat road from the junction to the view point, metres.
func length() -> float:
	return along[along.size() - 1] if along.size() > 0 else 0.0


func hairpin_count() -> int:
	return hairpins.size()


## Index of the sample at or before distance `s`.
func _index(s: float) -> int:
	var n := along.size()
	if n < 2:
		return 0
	var i := clampi(int(s / step), 0, n - 2)
	while i > 0 and along[i] > s:
		i -= 1
	while i < n - 2 and along[i + 1] <= s:
		i += 1
	return i


## The centre line at distance `s` (local).
func point_at(s: float) -> Vector3:
	s = clampf(s, 0.0, length())
	var i := _index(s)
	var seg := maxf(1e-6, along[i + 1] - along[i])
	return points[i].lerp(points[i + 1], clampf((s - along[i]) / seg, 0.0, 1.0))


## Unit direction (x, z) of travel up the road at `s`.
func heading_at(s: float) -> Vector2:
	var a := point_at(s - 1.5)
	var b := point_at(s + 1.5)
	var d := Vector2(b.x - a.x, b.z - a.z)
	return d.normalized() if d.length() > 1e-6 else Vector2(0, -1)


## Rise per metre going up the road at `s`.
func grade_at(s: float) -> float:
	var a := point_at(s - 3.0)
	var b := point_at(s + 3.0)
	var run := Vector2(b.x - a.x, b.z - a.z).length()
	return (b.y - a.y) / maxf(0.5, run)


## Curvature (1 / radius) at `s`, from the heading change over 6 m.
func curvature_at(s: float) -> float:
	var a := heading_at(s - 3.0)
	var b := heading_at(s + 3.0)
	return absf(a.angle_to(b)) / 6.0


func half_width_at(s: float) -> float:
	var i := _index(clampf(s, 0.0, length()))
	return half_widths[i]


## The hairpin number at `s` (0 off a bend).
func bend_at(s: float) -> int:
	return bend[_index(clampf(s, 0.0, length()))]


## The right-hand side (x, z) of the direction of travel `dir` (+1 up, -1 down) at `s`.
func right_at(s: float, dir: int) -> Vector2:
	var h := heading_at(s) * float(dir)
	# Godot frame: forward (hx, hz); right = (-hz, hx) (forward north (0, -1) gives east (1, 0)).
	return Vector2(-h.y, h.x)


## Where a vehicle keeping to its lane stands: India drives on the left, so the middle of the left
## lane, `lane_width / 2` left of the centre line (`offset` metres further out if given).
func lane_point(s: float, dir: int, offset: float = 0.0) -> Vector3:
	var c := point_at(s)
	var r := right_at(s, dir)
	var d := -(lane_width * 0.5 + offset)
	return Vector3(c.x + r.x * d, c.y, c.z + r.y * d)


## The distance along the road nearest a local point (x, z), and how far off the centre line it is.
func nearest(p: Vector2) -> Vector2:
	var best := INF
	var best_s := 0.0
	for i in points.size() - 1:
		var a := Vector2(points[i].x, points[i].z)
		var b := Vector2(points[i + 1].x, points[i + 1].z)
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(1e-9, ab.length_squared()), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			best_s = along[i] + (along[i + 1] - along[i]) * t
	return Vector2(best_s, best)


## Local (x, z) to world (x, z) and back.
func to_world(local: Vector2) -> Vector2:
	return origin + local


func to_local(world: Vector2) -> Vector2:
	return world - origin


## True when a world point is inside the hill's area.
func covers(world: Vector2) -> bool:
	var l := to_local(world)
	return absf(l.x) <= half.x and absf(l.y) <= half.y


static func _vec3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
