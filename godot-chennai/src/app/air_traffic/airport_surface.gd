class_name AirportSurface
extends RefCounted
## The height of the pavement of one airfield under a world point (decision G-2302): the runway
## slab (`AirportBuild.Y_RUNWAY`), the taxiways (`Y_TAXI`) and the aprons and stands (`Y_APRON`),
## from the same footprints (`AirportData.footprints`) the airport layer draws and builds its
## colliders from, so an AI aeroplane stands where a ray cast against the layer would find it, with
## nothing built and no physics step (the layer exists only within 3 km of the airfield, the traffic
## flies from 7 km). Off the pavement the ground is 0 (the city is flat at y = 0).
## Pure data; world metres (x, z).

var _polys: Array[PackedVector2Array] = []
var _rects: Array[Rect2] = []
var _heights: PackedFloat32Array = PackedFloat32Array()


static func for_airport(airport: Dictionary) -> AirportSurface:
	var s := AirportSurface.new()
	for fp in AirportData.footprints(airport, 0.0):
		var poly := fp["poly"] as PackedVector2Array
		if poly.size() < 3:
			continue
		var kind := fp["kind"] as StringName
		s._polys.append(poly)
		var lo := poly[0]
		var hi := poly[0]
		for p in poly:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		s._rects.append(Rect2(lo, hi - lo))
		s._heights.append(AirportBuild.Y_RUNWAY if kind == &"runway" else (AirportBuild.Y_TAXI if kind == &"taxiway" else AirportBuild.Y_APRON))
	return s


## Pavement height at `p` (the highest surface that holds it), 0 off the pavement.
func height(p: Vector2) -> float:
	var best := 0.0
	for i in _polys.size():
		if _heights[i] <= best or not _rects[i].has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, _polys[i]):
			best = _heights[i]
	return best


## Whether any pavement holds `p`.
func paved(p: Vector2) -> bool:
	return height(p) > 0.0
