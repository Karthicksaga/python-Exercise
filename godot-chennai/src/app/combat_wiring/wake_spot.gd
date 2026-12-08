class_name WakeSpot
extends RefCounted
## Whether a person may be put down at a point (owner, 7 Dec 2026: "there is no hospital... I'm
## stuck inside the home"; decision G-1351): never inside a mapped building, and never boxed in:
## from there a walk must reach a road. Used for the hospital wake-up, the police release and the
## start of a game (`RespawnFlow`). Pure geometry: what blocks a step and what counts as arrived
## are given as callables, so the same rule runs on physics in play and on map data in tests.
## All points are world metres.

## The walk's grid step and how many squares a search may open (about 45 m round the start).
const STEP := 0.9
const MAX_CELLS := 2600
## A spot, and each step of the walk, keeps this far from a footprint.
const MARGIN := 0.4
## A footprint whose underside is this high does not enclose anyone (a canopy, a bridge part).
const HEADROOM := 2.5
## Arrived: this close to a carriageway's edge (the footpath).
const ROAD_MARGIN := 2.0
## Without road data: arrived once this far from the start.
const FREE_RUN := 12.0
## Rings searched round the wanted point (metres) and the angles tried on each.
const RINGS: Array[float] = [0.0, 3.0, 6.0, 9.0, 12.0, 16.0, 20.0, 25.0, 32.0, 40.0, 50.0, 65.0]
const ANGLES := 12


## The footprints that stand on the ground, from a chunk's buildings.
static func standing(buildings: Array[Building]) -> Array[Building]:
	var out: Array[Building] = []
	for b in buildings:
		if b.min_height < HEADROOM and b.outline.size() >= 3:
			out.append(b)
	return out


## Whether `p` is inside a footprint or within `margin` of one.
static func in_building(buildings: Array[Building], boxes: Array[Rect2], p: Vector2, margin: float = MARGIN) -> bool:
	return StreetFurniture.in_building(buildings, boxes, p, margin)


## Whether a walk from `start` arrives: best first towards `goal` over a grid, never through a
## point `blocked` (Vector2 -> bool) refuses, until `arrived` (Vector2 -> bool). `dead` collects
## the squares of searches that failed, so a second start in the same enclosure fails at once.
static func way_out(start: Vector2, goal: Vector2, blocked: Callable, arrived: Callable, dead: Dictionary[Vector2i, bool] = {}) -> bool:
	if bool(arrived.call(start)):
		return true
	var first := Vector2i((start / STEP).round())
	if dead.has(first):
		return false
	var seen: Dictionary[Vector2i, bool] = {Vector2i.ZERO: true}
	var open: Array[Vector2i] = [Vector2i.ZERO]
	var cost := PackedFloat32Array([start.distance_to(goal)])
	var opened := 0
	while not open.is_empty() and opened < MAX_CELLS:
		var best := 0
		for i in range(1, cost.size()):
			if cost[i] < cost[best]:
				best = i
		var at := open[best]
		open[best] = open[open.size() - 1]
		open.pop_back()
		cost[best] = cost[cost.size() - 1]
		cost.resize(cost.size() - 1)
		opened += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next := at + d
			if seen.has(next):
				continue
			seen[next] = true
			var p := start + Vector2(next) * STEP
			if bool(blocked.call(p)):
				continue
			if bool(arrived.call(p)):
				return true
			open.append(next)
			cost.append(p.distance_to(goal))
	for k: Vector2i in seen:
		dead[Vector2i(((start + Vector2(k) * STEP) / STEP).round())] = true
	return false


## The first point at or round `at` that is out of every footprint, that `stands` (Vector2 ->
## bool: ground there, not a roof, room for a body) and that has a way out. INF when none does.
static func find(at: Vector2, buildings: Array[Building], stands: Callable, blocked: Callable, goal: Vector2, arrived: Callable) -> Vector2:
	var boxes := StreetFurniture.building_boxes(buildings)
	var dead: Dictionary[Vector2i, bool] = {}
	var walk := func(p: Vector2) -> bool: return in_building(buildings, boxes, p) or bool(blocked.call(p))
	for r in RINGS:
		var tries := 1 if r == 0.0 else ANGLES
		for i in tries:
			var a := TAU * i / ANGLES
			var p := at + Vector2(cos(a), sin(a)) * r
			if in_building(buildings, boxes, p) or not bool(stands.call(p)):
				continue
			if way_out(p, goal if goal.is_finite() else p, walk, arrived, dead):
				return p
	return Vector2.INF
