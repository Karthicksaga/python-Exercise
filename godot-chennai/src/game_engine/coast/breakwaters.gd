class_name Breakwaters
extends RefCounted
## Rock groynes on the north Chennai shore (G-671): where the coast runs from Kasimedu to Ennore, a
## short arm of the approved scanned rock tiles reaches from the sand into the sea every few hundred
## metres. Each arm is two rows of tiles back to back (a tile's high side faces its row's neighbour,
## so the two slopes meet in a ridge), laid end to end to fill the arm exactly. The tiles are open
## shells, so each arm also has one plain "fill" mesh: a dark wall closing each end, and boulders
## heaped against both ends and along the middle seam. One MultiMesh per tile kind and LOD an arm,
## and the fill: two draw calls an arm, three within FILL_END. The part of an arm a person can reach
## (up to the invisible coast wall) has one box collider, as wide as the rocks that stand above
## ankle height. Plain geometry; safe to build on a worker once `RealPlants.load_all` has run.

## The stretch of coast (world z, metres; -Z is north) that gets arms.
const NORTH_Z := -13200.0
const SOUTH_Z := -7600.0
## Metres of coast between arms.
const PITCH := 380.0
## An arm starts this far inland of the coastline and reaches this far out to sea, metres.
const INLAND := 4.0
const OUT := 36.0
const SINK := 0.45
## Arms are not drawn beyond this (the manifest allows 2000 m; fewer arms in view, fewer calls).
const VIEW_END := 1100.0
## The coast wall stands this far past the coastline (`CityWorld._sea`).
const REACHABLE := 7.0
## The least overlap of two tiles in a row, metres.
const OVERLAP := 0.4
## Rock standing higher than this above the ground is solid, metres.
const SOLID_ABOVE := 0.35
## The fill (end walls and boulders) is not drawn beyond this; farther off the gaps do not show.
const FILL_END := 300.0
## The heap of boulders at an end is solid this far past the tiles, metres.
const NOSE_SOLID := 1.6


## The arms' places on the coast: [point on the coastline, unit vector out to sea].
static func places(coast: PackedVector2Array) -> Array[Array]:
	var out: Array[Array] = []
	var run := PITCH * 0.5
	for i in coast.size() - 1:
		var a := coast[i]
		var b := coast[i + 1]
		var length := a.distance_to(b)
		if length < 0.01 or a.y > SOUTH_Z or a.y < NORTH_Z:
			continue
		var d := (b - a) / length
		# Only where the coast runs roughly north (not along harbour walls or inlets).
		if d.y > -0.7:
			continue
		while run <= length:
			out.append([a + d * run, Vector2(-d.y, d.x)])
			run += PITCH
		run -= length
	return out


## The arms as one node, children placed relative to the world point `centre`. Null when the
## stretch or the models are missing.
static func make(coast: PackedVector2Array, centre: Vector2) -> Node3D:
	var models: Array[RealPlants.Model] = []
	for id in RealPlants.ROCKS:
		var m := RealPlants.find(id)
		if m == null:
			return null
		models.append(m)
	var spots := places(coast)
	if spots.is_empty():
		return null
	var holder := Node3D.new()
	holder.name = "Breakwaters"
	var shapes: Dictionary[int, Shape] = {}
	for k in spots.size():
		if not shapes.has(k % 4):
			var pair: Array[RealPlants.Model] = [models[k % 4], models[(k + 1) % 4]]
			shapes[k % 4] = _shape(pair)
		holder.add_child(_arm(shapes[k % 4], k, spots[k][0] as Vector2, spots[k][1] as Vector2, centre))
	return holder


## What the arms of one pair of tile kinds share. Coordinates of an arm: `u` across it, `y` up,
## `s` out to sea from its middle.
class Shape:
	extends RefCounted
	var pair: Array[RealPlants.Model] = []
	## Per row: the tiles' transforms with the sea along +Z and `u` along +X.
	var rows: Array[Array] = []
	var fill: ArrayMesh = null
	## The extent of the rock that stands above SOLID_ABOVE: lowest and highest `u`, highest `y`.
	var low: float = INF
	var high: float = -INF
	var top: float = 0.0


## Tiles needed to fill an arm (x) and the distance between their middles (y), for a tile `width` long.
static func row_steps(width: float) -> Vector2:
	var length := INLAND + OUT
	var count := ceili((length - width) / (width - OVERLAP)) + 1
	return Vector2(count, (length - width) / (count - 1))


static func _shape(pair: Array[RealPlants.Model]) -> Shape:
	var shape := Shape.new()
	shape.pair = pair
	var length := INLAND + OUT
	# Height of the open cut at the tiles' ends, per metre of `u`.
	var profile: Dictionary[int, float] = {}
	for row in 2:
		var m := pair[row]
		# The tile's +Z (its high side) faces the arm's middle line; its +X runs along the arm.
		var side := -1.0 if row == 0 else 1.0
		var basis := Basis(Vector3(0.0, 0.0, -side), Vector3.UP, Vector3(-side, 0.0, 0.0))
		if basis.determinant() < 0.0:
			basis = Basis(-basis.x, basis.y, basis.z)
		var box := m.meshes[0].get_aabb()
		var offset := Vector3(side * (m.size.z * 0.5 - 0.5), -SINK, 0.0)
		var steps := row_steps(box.size.x)
		# The tile's own middle (not always its origin) goes to its place in the row.
		var shift := basis * Vector3(box.get_center().x, 0.0, 0.0)
		var xfs: Array[Transform3D] = []
		for i in int(steps.x):
			var s := -length * 0.5 + box.size.x * 0.5 + i * steps.y
			xfs.append(Transform3D(basis, offset + Vector3(0.0, 0.0, s) - shift))
		shape.rows.append(xfs)
		for v in m.points:
			var q := basis * v + offset - shift
			if q.y > SOLID_ABOVE:
				shape.low = minf(shape.low, q.x)
				shape.high = maxf(shape.high, q.x)
				shape.top = maxf(shape.top, q.y)
			if absf(v.x - box.get_center().x) > box.size.x * 0.5 - 1.2:
				var bin := floori(q.x)
				profile[bin] = maxf(float(profile.get(bin, 0.0)), q.y)
	shape.fill = _fill(profile, shape.low, shape.high)
	return shape


## The end walls and the boulders, the same every run (a fixed seed). Boulders stay within the
## solid width `low`..`high`.
static func _fill(profile: Dictionary[int, float], low: float, high: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 671
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bins := profile.keys()
	bins.sort()
	var first: int = bins[0]
	var last: int = bins[bins.size() - 1]
	var half := (INLAND + OUT) * 0.5
	for end: float in [-1.0, 1.0]:
		# The wall behind the heap, just inside the tiles' cut, so no hollow shows between boulders.
		var s := end * (half - 0.35)
		# (Only under the heap's width: past it the cut is ankle high and a wall would stick out.)
		for bin in range(maxi(first, ceili(low)), mini(last, floori(high) - 1)):
			var a := Vector3(bin + 0.5, maxf(0.0, _height(profile, bin) - 0.2), s)
			var b := Vector3(bin + 1.5, maxf(0.0, _height(profile, bin + 1) - 0.2), s)
			var a0 := Vector3(a.x, -0.3, s)
			var b0 := Vector3(b.x, -0.3, s)
			_face(st, a0, a, b, Vector3(0.0, 0.0, end), Color(0.2, 0.2, 0.19))
			_face(st, a0, b, b0, Vector3(0.0, 0.0, end), Color(0.2, 0.2, 0.19))
		# The heap: ranks of boulders, lower the farther out.
		for rank in 4:
			var past := rank * 0.7 - 0.2
			var u := first + 0.6 + (rank % 2) * 0.5
			while u < last + 0.6:
				var top := _height(profile, floori(u)) * (1.0 - maxf(0.0, past) / 3.0)
				var y := 0.05
				while y < top - 0.1:
					var r := rng.randf_range(0.52, 0.8)
					var at := Vector3(u + rng.randf_range(-0.25, 0.25), minf(y, top - r * 0.5), end * (half + past + rng.randf_range(-0.2, 0.2)))
					at.x = clampf(at.x, low + r, high - r)
					_boulder(st, rng, at, r)
					y += 0.6
				u += 1.0
	# Loose boulders over the seam where the two rows meet.
	var along := -half + 0.6
	while along < half - 0.5:
		for k in 2:
			var u := rng.randf_range(-1.4, 0.1) if k == 0 else rng.randf_range(-0.1, 1.4)
			var r := rng.randf_range(0.42, 0.78)
			_boulder(st, rng, Vector3(u, _height(profile, floori(u)) - r * 0.55, along + rng.randf_range(-0.3, 0.3)), r)
		along += 0.85
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	return mesh


static func _height(profile: Dictionary[int, float], bin: int) -> float:
	for d in 4:
		if profile.has(bin - d):
			return profile[bin - d]
		if profile.has(bin + d):
			return profile[bin + d]
	return 0.0


## One flat-shaded triangle seen from `normal`'s side (Godot's front faces wind clockwise).
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, colour: Color) -> void:
	var swap := (b - a).cross(c - a).dot(normal) > 0.0
	for p: Vector3 in [a, c if swap else b, b if swap else c]:
		st.set_color(colour)
		st.set_normal(normal)
		st.add_vertex(p)


## A rough 20-sided rock.
static func _boulder(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, radius: float) -> void:
	const T := 1.618
	var corners: Array[Vector3] = [
		Vector3(-1, T, 0), Vector3(1, T, 0), Vector3(-1, -T, 0), Vector3(1, -T, 0),
		Vector3(0, -1, T), Vector3(0, 1, T), Vector3(0, -1, -T), Vector3(0, 1, -T),
		Vector3(T, 0, -1), Vector3(T, 0, 1), Vector3(-T, 0, -1), Vector3(-T, 0, 1)]
	const FACES: Array[int] = [
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var turn := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
	for i in corners.size():
		var p := turn * corners[i].normalized() * radius * rng.randf_range(0.72, 1.25)
		corners[i] = at + Vector3(p.x, p.y * 0.75, p.z)
	var grey := rng.randf_range(0.3, 0.46)
	for f in range(0, FACES.size(), 3):
		var a := corners[FACES[f]]
		var b := corners[FACES[f + 1]]
		var c := corners[FACES[f + 2]]
		var n := (b - a).cross(c - a).normalized()
		if n.dot((a + b + c) / 3.0 - at) < 0.0:
			n = -n
		var tone := grey + rng.randf_range(-0.025, 0.025)
		_face(st, a, b, c, n, Color(tone * 1.02, tone, tone * 0.96))


static func _arm(shape: Shape, index: int, at: Vector2, sea: Vector2, centre: Vector2) -> Node3D:
	var arm := Node3D.new()
	arm.name = "Arm_%d" % index
	var half := (INLAND + OUT) * 0.5
	var middle := at + sea * (half - INLAND)
	arm.position = Vector3(middle.x - centre.x, 0.0, middle.y - centre.y)
	# `s` (+Z of the shape) to the sea, `u` (+X) to its side.
	var heading := Basis(Vector3.UP, atan2(sea.x, sea.y))
	var turned := Transform3D(heading, Vector3.ZERO)
	for row in 2:
		var xfs: Array[Transform3D] = []
		for xf: Transform3D in shape.rows[row]:
			xfs.append(turned * xf)
		RealPlants.add_static(arm, shape.pair[row], xfs, half, VIEW_END)
	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	fill.mesh = shape.fill
	fill.transform = turned
	fill.visibility_range_end = FILL_END
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.add_child(fill)
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	var box := BoxShape3D.new()
	var start := -half - NOSE_SOLID
	var stop := -half + INLAND + REACHABLE
	var height := shape.top + 0.2
	box.size = Vector3(shape.high - shape.low, height, stop - start)
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.transform = Transform3D(heading, heading * Vector3((shape.low + shape.high) * 0.5, height * 0.5 - 0.2, (start + stop) * 0.5))
	body.add_child(cs)
	arm.add_child(body)
	return arm
