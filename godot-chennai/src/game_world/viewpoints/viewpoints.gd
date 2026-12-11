class_name Viewpoints
extends RefCounted
## Viewpoints (owner request, 10 Dec 2026): the tall landmarks the player can climb to see the
## world from. Nothing here names a coordinate: each site is read from the landmark's own spec
## (`assets/landmarks/<id>/spec.json`): the outline of its tall part, its height and its names.
## CLIMB is offered on foot within `REACH` of the footprint's edge; it puts the player on an
## invisible disc `platform_height()` above the ground, round the structure's top.
## Plain data: runs on a worker thread.

## The ACTION button offers CLIMB within this distance of the footprint's edge (metres).
const REACH := 6.0
## The platform stands at this share of the structure's height, clamped to MIN..MAX metres.
const HEIGHT_SHARE := 0.8
const MIN_HEIGHT := 12.0
const MAX_HEIGHT := 60.0
## The disc's radius: this much more than the footprint's circumradius share, clamped.
const RADIUS_MIN := 4.0
const RADIUS_MAX := 14.0
const RADIUS_SHARE := 0.7
const RADIUS_PAD := 2.5
## Where on the disc the player stands, as a share of its radius, towards the side they came from.
const STAND_SHARE := 0.8
## Landmark id -> the spec part that is the tall structure (its outline is the footprint).
const TALL_PART: Dictionary[String, String] = {
	"chennai-lighthouse": "tower",
	"anna-nagar-tower": "tower",
	"ripon-building": "building",
	"chennai-central": "frontage",
	"kapaleeshwarar-temple": "east_gopuram",
}


## One climbable structure.
class Site extends RefCounted:
	var id: String = ""
	var name_en: String = ""
	var name_ta: String = ""
	## World metres: the middle of the footprint's box.
	var centre: Vector2 = Vector2.ZERO
	var outline: PackedVector2Array = PackedVector2Array()
	var height: float = 0.0
	var radius: float = RADIUS_MIN

	## Metres above the ground the platform's top stands at.
	func platform_height() -> float:
		return Viewpoints.platform_height(height)

	## Metres from `p` to the footprint's edge (0 inside it).
	func edge_distance(p: Vector2) -> float:
		return Viewpoints.edge_distance(outline, p)

	## Where on the disc (world x, z) the player stands, on the side `from` lies.
	func stand_point(from: Vector2) -> Vector2:
		var dir := from - centre
		if dir.length_squared() < 0.0001:
			dir = Vector2.RIGHT
		return centre + dir.normalized() * radius * STAND_SHARE


## The platform's height above the ground for a structure `height` metres tall.
static func platform_height(height: float) -> float:
	return clampf(height * HEIGHT_SHARE, MIN_HEIGHT, MAX_HEIGHT)


## Distance from `p` to the polygon's edge; 0 when inside it.
static func edge_distance(ring: PackedVector2Array, p: Vector2) -> float:
	if ring.size() < 3:
		return INF
	if Geometry2D.is_point_in_polygon(p, ring):
		return 0.0
	var best := INF
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## The sites of these specs (those in `TALL_PART` with an outline and a height).
static func sites(specs: Array[LandmarkSpec]) -> Array[Site]:
	var out: Array[Site] = []
	for s in specs:
		if not TALL_PART.has(s.id) or s.height <= 0.0:
			continue
		var ring := s.outline(TALL_PART[s.id])
		if ring.size() < 3:
			continue
		var box := Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			box = box.expand(p)
		var site := Site.new()
		site.id = s.id
		site.name_en = s.name_en
		site.name_ta = s.name_ta
		site.centre = box.get_center()
		site.outline = ring
		site.height = s.height
		var circum := 0.0
		for p in ring:
			circum = maxf(circum, p.distance_to(site.centre))
		site.radius = clampf(circum * RADIUS_SHARE + RADIUS_PAD, RADIUS_MIN, RADIUS_MAX)
		out.append(site)
	return out


## The nearest site within REACH of `p` (world x, z), or null.
static func nearest(all: Array[Site], p: Vector2) -> Site:
	var best: Site = null
	var best_d := REACH
	for s in all:
		var d := s.edge_distance(p)
		if d <= best_d:
			best_d = d
			best = s
	return best
