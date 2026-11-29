class_name SandWalk
extends RefCounted
## Where the beach animals may go (G-556): points on mapped sand round an anchor, found on a worker
## from the chunk data (inside a `beach` area, outside the sea and buildings), and an animal's wander
## between them: walk to a point, stand a while, sometimes trot. Pure data and logic.

## Sand points every PITCH metres within REACH of an anchor.
const PITCH := 4.0
const REACH := 46.0


## Sand points round `centre` (world metres), or none. Worker thread (reads chunks).
static func sand_points(source: WorldSource, centre: Vector2, reach: float = REACH) -> PackedVector2Array:
	var out := PackedVector2Array()
	var areas: Array[WorldArea] = []
	var buildings: Array[Building] = []
	for cell in source.chunks_near(centre, reach + 10.0):
		var c := source.read_chunk(cell)
		if c == null:
			continue
		for a in c.areas:
			if a.kind == &"beach":
				areas.append(a)
		buildings.append_array(c.buildings)
	if areas.is_empty():
		return out
	var boxes := StreetFurniture.building_boxes(buildings)
	var sea := source.get_sea()
	var x := -reach
	while x <= reach:
		var z := -reach
		while z <= reach:
			var p := centre + Vector2(x, z)
			z += PITCH
			if p.distance_to(centre) > reach:
				continue
			var on_sand := false
			for a in areas:
				if StreetFurniture.point_in_polygon(p, a.outline):
					on_sand = true
					break
			if not on_sand:
				continue
			if sea != null and sea.outline.size() >= 3 and StreetFurniture.point_in_polygon(p, sea.outline):
				continue
			if StreetFurniture.in_building(buildings, boxes, p, 1.0):
				continue
			out.append(p)
		x += PITCH
	return out


## One animal's wander over its sand points.
class Wanderer:
	extends RefCounted
	var at: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var target: Vector2 = Vector2.ZERO
	## Metres per second now (0 standing).
	var speed: float = 0.0
	## Seconds left standing still.
	var rest: float = 0.0
	var walk_speed: float = 1.1
	var trot_speed: float = 2.8
	## How often a new leg is a trot rather than a walk, 0..1.
	var trot_share: float = 0.25
	var _seed: int = 1

	func _rand() -> float:
		_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
		return float(_seed % 10000) / 10000.0

	static func make(start: Vector2, seed_value: int, walk: float, trot: float, trot_share_: float) -> Wanderer:
		var w := Wanderer.new()
		w.at = start
		w.target = start
		w._seed = maxi(1, seed_value)
		w.walk_speed = walk
		w.trot_speed = trot
		w.trot_share = trot_share_
		w.rest = w._rand() * 4.0
		w.yaw = w._rand() * TAU
		return w

	## Moves on by `dt` seconds; `points` are the sand points it may pick; `avoid` a point to keep
	## `keep` metres from (the player) when it stands still or chooses where to go.
	func step(dt: float, points: PackedVector2Array, avoid: Vector2, keep: float) -> void:
		if rest > 0.0:
			rest -= dt
			speed = 0.0
			if rest <= 0.0 and not points.is_empty():
				_choose(points, avoid, keep)
			return
		var to := target - at
		var d := to.length()
		if d < 0.3 or points.is_empty():
			speed = 0.0
			rest = 1.5 + _rand() * 6.0
			return
		var dir := to / d
		# Turn towards the target smoothly (3 rad/s), walk along the facing.
		var want := atan2(-dir.x, -dir.y)
		var diff := wrapf(want - yaw, -PI, PI)
		yaw += clampf(diff, -3.0 * dt, 3.0 * dt)
		var facing := Vector2(-sin(yaw), -cos(yaw))
		at += facing * minf(speed * dt, d)

	func _choose(points: PackedVector2Array, avoid: Vector2, keep: float) -> void:
		for attempt in 6:
			var p := points[int(_rand() * points.size()) % points.size()]
			if p.distance_to(at) < 3.0 or p.distance_to(at) > 26.0 or p.distance_to(avoid) < keep:
				continue
			target = p
			speed = trot_speed if _rand() < trot_share else walk_speed
			return
		rest = 2.0
