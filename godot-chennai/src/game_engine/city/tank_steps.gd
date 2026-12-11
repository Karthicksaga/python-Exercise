class_name TankSteps
extends RefCounted
## Walkable collision for a landmark's stepped tank (the Kapaleeshwarar temple tank). The GLB
## draws the steps (tools/blender/landmarks/gopuram_complex.py `tank()`) but has no collider for
## them, so a capsule stood at ground height with its legs inside the steps. This rebuilds the
## same stair from the spec (`recipe.params.tank`) as tread tops and risers, in the landmark's
## local frame (x east, y up, z = game z), so `LandmarkModels.build` can add one concave shape.
## The ring maths are a port of `lkit.offset`; everything here is plain data (unit tested).


static func _area(ring: Array[Vector2]) -> float:
	var a := 0.0
	for i in ring.size():
		var p := ring[i]
		var q := ring[(i + 1) % ring.size()]
		a += p.x * q.y - q.x * p.y
	return a / 2.0


static func _ccw(ring: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = ring.duplicate()
	if _area(ring) <= 0.0:
		out.reverse()
	return out


## Miter offset of a simple polygon in Blender xy: d > 0 outwards, d < 0 inwards (miters capped).
static func offset(ring: Array[Vector2], d: float) -> Array[Vector2]:
	var r := _ccw(ring)
	var n := r.size()
	var out: Array[Vector2] = []
	for i in n:
		var p0 := r[(i - 1 + n) % n]
		var p1 := r[i]
		var p2 := r[(i + 1) % n]
		var e0 := (p1 - p0).normalized()
		var e1 := (p2 - p1).normalized()
		var n0 := Vector2(e0.y, -e0.x)
		var n1 := Vector2(e1.y, -e1.x)
		var m := n0 + n1
		if m.length() < 1e-6:
			m = n0
		m = m.normalized()
		var k := d / maxf(0.35, m.dot(n1))
		out.append(p1 + m * k)
	return out


## The tank's ring in Blender xy (game x, -z), relative to the spec origin.
static func ring_of(spec: LandmarkSpec, part: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var fp: PackedVector2Array = spec.footprints.get(part, PackedVector2Array())
	for p in fp:
		out.append(Vector2(p.x - spec.origin.x, -(p.y - spec.origin.y)))
	return out


## Tread tops: one dictionary per step, {outer, inner (rings, Blender xy), z (tread height)}.
static func treads(ring: Array[Vector2], steps: int, rise: float, tread: float, rim: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var outer := _ccw(ring)
	var z := rim
	for i in steps:
		var inner := offset(ring, -tread * float(i + 1))
		z -= rise
		out.append({"outer": outer, "inner": inner, "z": z})
		outer = inner
	return out


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, -p.y)


## Triangle soup (3 vertices per face, both windings are collidable) for the stair, or empty when
## the spec has no tank. Heights are relative to the landmark origin.
static func faces(spec: LandmarkSpec) -> PackedVector3Array:
	var params: Dictionary = (spec.data.get("recipe", {}) as Dictionary).get("params", {})
	var tp: Dictionary = params.get("tank", {})
	if tp.is_empty():
		return PackedVector3Array()
	var ring := ring_of(spec, str(tp.get("part", "tank")))
	if ring.size() < 3:
		return PackedVector3Array()
	return faces_for(ring, int(tp["steps"]), float(tp["rise"]), float(tp["tread"]), float(tp.get("rim", 0.05)))


static func faces_for(ring: Array[Vector2], steps: int, rise: float, tread: float, rim: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var last_inner: Array[Vector2] = []
	var last_z := rim
	for t in treads(ring, steps, rise, tread, rim):
		var o: Array[Vector2] = t["outer"]
		var inn: Array[Vector2] = t["inner"]
		var z: float = t["z"]
		for k in o.size():
			var j := (k + 1) % o.size()
			# Riser on the outer edge, from the previous level down to this tread.
			_quad(out, _v(o[k], z + rise), _v(o[j], z + rise), _v(o[j], z), _v(o[k], z))
			# Tread between the outer and inner edges.
			_quad(out, _v(o[k], z), _v(o[j], z), _v(inn[j], z), _v(inn[k], z))
		last_inner = inn
		last_z = z
	# Floor of the last level inside the innermost ring (fan; the tank is near convex).
	if last_inner.size() >= 3:
		var c := Vector2.ZERO
		for p in last_inner:
			c += p
		c /= float(last_inner.size())
		for k in last_inner.size():
			var j := (k + 1) % last_inner.size()
			out.append_array([_v(c, last_z), _v(last_inner[k], last_z), _v(last_inner[j], last_z)])
	return out


static func _quad(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	out.append_array([a, b, c, a, c, d])
