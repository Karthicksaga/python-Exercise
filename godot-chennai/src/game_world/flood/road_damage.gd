class_name RoadDamage
extends RefCounted
## The roads after a flood (decision G-1433): pure logic. While the city floods the highest water
## is remembered; once it has drained, the roads where it stood knee-deep or more are broken up
## (potholes, washed-out patches, mud), as badly as the water was deep, and they are mended over
## the next game days: REPAIR_DAYS in the monsoon season (November, December; `MonsoonCalendar`),
## OFF_SEASON_DAYS otherwise. A damaged road slows a vehicle, shakes it and cuts its grip
## (`feel`, merged into the road's own feel), and the app draws the holes (`spots`).

## Water this deep (metres) leaves damage; full damage from FULL_DEPTH.
const FROM_DEPTH := 0.25
const FULL_DEPTH := 0.8
## Game days to mend the roads: in the monsoon and outside it.
const REPAIR_DAYS := 6.0
const OFF_SEASON_DAYS := 2.0
## What full damage does to a vehicle (the road feel's keys).
const TOP_SPEED_LOSS := 0.35
const GRIP_LOSS := 0.15
const BUMP := 0.07
## Metres between candidate spots along a road, and the most a 100 m of road gets.
const SPOT_STEP := 5.0

## Highest flood datum reached in the flood now going on (-INF: none).
var peak: float = -INF
## The datum that did the damage now being mended (-INF: none), and when it started (game days,
## fractional) and how many days it takes.
var damage_level: float = -INF
var started: float = 0.0
var repair_days: float = REPAIR_DAYS


## Follow the flood: `level` the datum now, `wet` while there is water, `now` in game days.
## Returns true when the water has just gone and the damage starts.
func follow(level: float, wet: bool, now: float, in_season: bool) -> bool:
	if wet:
		peak = maxf(peak, level)
		return false
	if peak == -INF:
		return false
	damage_level = peak
	peak = -INF
	started = now
	repair_days = REPAIR_DAYS if in_season else OFF_SEASON_DAYS
	return true


## Share of the damage left (1 just after the flood, 0 mended).
func strength(now: float) -> float:
	if damage_level == -INF:
		return 0.0
	return clampf(1.0 - (now - started) / repair_days, 0.0, 1.0)


## Damage at a world point, 0…1.
func damage_at(at: Vector2, ground: FloodGround, now: float) -> float:
	var s := strength(now)
	if s <= 0.0 or ground == null:
		return 0.0
	var depth := ground.depth_at(at, damage_level)
	return s * clampf((depth - FROM_DEPTH) / (FULL_DEPTH - FROM_DEPTH), 0.0, 1.0)


## A road's feel with this damage added (only on the carriageway: `on_road` false leaves it).
static func feel(base: Dictionary, damage: float) -> Dictionary:
	if damage <= 0.0 or not bool(base.get("on_road", true)):
		return base
	var f := base.duplicate()
	f["top_speed"] = float(base.get("top_speed", 1.0)) * (1.0 - TOP_SPEED_LOSS * damage)
	f["grip"] = float(base.get("grip", 1.0)) * (1.0 - GRIP_LOSS * damage)
	f["bump"] = maxf(float(base.get("bump", 0.0)), BUMP * damage)
	return f


## Where to draw holes and mud on roads near a point (worker-safe): an Array of
## Vector4(x, z, size, kind) in world metres, kind 0 pothole, 1 mud patch. The same road always
## gets the same spots (hashed by road id and distance), more of them the worse the damage.
static func spots(roads: Array, damage: Callable, at: Vector2, reach: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var reach2 := reach * reach
	for r: Variant in roads:
		var road := r as Road
		if road == null or road.kind == &"footway" or road.bridge or road.tunnel or not road.heights.is_empty():
			continue
		var half := maxf(road.width, 4.0) * 0.5
		var along := road.offset_along
		for i in road.points.size() - 1:
			var a := road.points[i]
			var b := road.points[i + 1]
			var length := a.distance_to(b)
			if length < 0.01:
				continue
			var dir := (b - a) / length
			var side := dir.orthogonal()
			var t := fposmod(-along, SPOT_STEP)
			while t < length:
				var p := a + dir * t
				if p.distance_squared_to(at) <= reach2:
					var h := hash([road.id, roundi(along + t)])
					var roll := float(h & 0xffff) / 65535.0
					var d: float = damage.call(p)
					if d > 0.0 and roll < d * 0.6:
						var across := (float((h >> 16) & 0xff) / 255.0 * 2.0 - 1.0) * half * 0.8
						var size := 0.6 + float((h >> 24) & 0x7f) / 127.0 * 1.4
						var kind := 1.0 if ((h >> 8) & 3) == 0 else 0.0
						var q := p + side * across
						out.append(Vector4(q.x, q.y, size * (2.0 if kind == 1.0 else 1.0), kind))
				t += SPOT_STEP
			along += length
	return out
