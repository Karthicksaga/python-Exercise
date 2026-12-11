class_name PadFinder
extends RefCounted
## Finds the helipad's place near the start (decision G-1502): the nearest patch of open ground,
## searched outwards in rings, where
## - the ground is solid, level (five probes within `LEVEL` m) and the ground itself, not a roof;
## - nothing on the world or vehicle layers stands in a box `CLEAR_HALF` round it from `CLEAR_FROM`
##   above the ground (buildings, trees, poles, walls, parked vehicles: the rotor's 10.7 m disc
##   with a margin);
## - it is off the carriageway by `ROAD_MARGIN` past the pad's edge (traffic never drives through).
## Done in slices of `PER_STEP` candidates a physics step, once the streets round the start are in;
## if no place passes, the road rule is relaxed once (a wide pavement or a car park), then it gives
## up (no helicopter, `failed`). The OSM data has no helipads near the start to use instead.

const RING_FIRST := 18.0
const RING_LAST := 260.0
const RING_STEP := 7.0
const PER_STEP := 6
const CLEAR_HALF := Vector3(6.6, 4.5, 6.6)
const CLEAR_FROM := 0.55
const LEVEL := 0.45
const ROAD_MARGIN := 3.0
const PAD_RADIUS := 6.5

var candidates := PackedVector2Array()
var tried := 0
var passes := 0
var failed := false
var _world: CityWorld = null
var _start := Vector2.ZERO
var _on := false
var _box := BoxShape3D.new()


## Builds the rings round `start` (world metres) and begins once the world is ready there.
func start(w: CityWorld, start_at: Vector2) -> void:
	_world = w
	_start = start_at
	candidates = rings(start_at)
	tried = 0
	passes = 0
	failed = false
	_on = true
	_box.size = CLEAR_HALF * 2.0


## Candidate points round `c`, nearest first, about `RING_STEP` apart along each ring.
static func rings(c: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := RING_FIRST
	while r <= RING_LAST:
		var n := maxi(8, int(TAU * r / RING_STEP))
		for k in n:
			var a := TAU * (float(k) + 0.5 * fmod(r, 2.0)) / float(n)
			out.append(c + Vector2(cos(a), sin(a)) * r)
		r += RING_STEP
	return out


func busy() -> bool:
	return _on


## A few candidates; [x, y, z, heading] (world x and z, scene y of the ground, the heading facing
## the start) when one passes, else empty.
func step(space: PhysicsDirectSpaceState3D) -> PackedFloat32Array:
	if not _on or space == null or _world == null:
		return PackedFloat32Array()
	if not _world.world_ready_around(_start):
		return PackedFloat32Array()
	for i in PER_STEP:
		if tried >= candidates.size():
			passes += 1
			tried = 0
			if passes >= 2:
				_on = false
				failed = true
				return PackedFloat32Array()
		var p := candidates[tried]
		tried += 1
		var y := fits(space, p, passes == 0)
		if not is_nan(y):
			_on = false
			var d := _start - p
			return PackedFloat32Array([p.x, y, p.y, atan2(-d.x, -d.y)])
	return PackedFloat32Array()


## The ground height (scene y) when a pad fits at `p` (world metres), else NAN.
func fits(space: PhysicsDirectSpaceState3D, p: Vector2, keep_off_road: bool, mask: int = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES) -> float:
	if keep_off_road and _world != null and _world.on_carriageway(p, PAD_RADIUS + ROAD_MARGIN):
		return NAN
	var y := _ground(space, p)
	if is_nan(y):
		return NAN
	for off: Vector2 in [Vector2(5.0, 0.0), Vector2(-5.0, 0.0), Vector2(0.0, 5.0), Vector2(0.0, -5.0)]:
		var yy := _ground(space, p + off)
		if is_nan(yy) or absf(yy - y) > LEVEL:
			return NAN
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.collision_mask = mask
	q.transform = Transform3D(Basis.IDENTITY, WorldOrigin.to_scene_xz(p.x, p.y, y + CLEAR_FROM + CLEAR_HALF.y))
	if not space.intersect_shape(q, 1).is_empty():
		return NAN
	if _world != null and _world.streamer != null:
		for b in _world.streamer.shown_builds():
			if b.chunk != null and b.centre.distance_to(p) < 400.0 and in_building(b.chunk.buildings, p):
				return NAN
	return y


## True when a pad at `p` touches or lies inside one of the buildings (G-1966). A building's collider
## is its walls alone, hollow and open above, so the rays and the box both miss a hall wider than the pad.
static func in_building(buildings: Array[Building], p: Vector2) -> bool:
	var r := CLEAR_HALF.x
	var square := PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)])
	for b in buildings:
		if b.outline.size() < 3:
			continue
		var box := Rect2(b.outline[0], Vector2.ZERO)
		for q in b.outline:
			box = box.expand(q)
		if box.grow(r).has_point(p) and not Geometry2D.intersect_polygons(square, b.outline).is_empty():
			return true
	return false


## The ground under `p` (scene y): the first solid surface from above, when it is level and is the
## drawn ground (not a roof or a deck); NAN otherwise.
func _ground(space: PhysicsDirectSpaceState3D, p: Vector2) -> float:
	var top := WorldOrigin.to_scene_xz(p.x, p.y, 150.0)
	var q := PhysicsRayQueryParameters3D.create(top, top - Vector3(0.0, 220.0, 0.0), PhysicsLayers.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var n: Vector3 = hit["normal"]
	if n.y < 0.97:
		return NAN
	var y := (hit["position"] as Vector3).y
	if _world != null and absf(_world.drawn_ground_y(hit["position"] as Vector3) - y) > 0.6:
		return NAN
	return y
