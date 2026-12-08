class_name TreePlan
extends RefCounted
## Which plant stands where in one chunk (G-383): takes the trees the chunk file and the road work
## planted, drops the ones that cannot stand (inside a building, on a carriageway, beside a
## railway track), gives each a species from its place (`TreeStyle`), a size, a lean towards the
## road, a tint and a rank, and adds the plants round them (bushes, tufts, scrub, bougainvillea on
## walls). Plain data, deterministic: every choice is a hash of the position (`CityHash.tree_unit`),
## so a tree is the same every time its chunk loads. Runs on a worker.

## Distance from a road's edge a tree needs, metres (a trunk on the kerb is on the road).
const ROAD_MARGIN := 0.55
## Distance from the nearest rail a plant needs, metres.
const RAIL_MARGIN := 3.4
## Trees closer to a road than this (from its centre line, beyond its half width) lean over it.
const LEAN_REACH := 8.5
## Draw-call caps: distinct tree species and distinct understory species per chunk.
const MAX_TREE_SPECIES := 7
const MAX_UNDER_SPECIES := 3
## A species with fewer plants than this in a chunk is folded into a commoner one.
const MIN_COUNT := 3
## Plants added around the trees, at most per chunk.
const MAX_EXTRAS := 260
## Scrub scattered over open country: one cell every so many metres.
const SCRUB_PITCH := 26.0
const SCRUB_MAX := 70
## Bougainvillea on walls: chance per building, at most per chunk.
const WALL_CHANCE := 0.035
const WALL_MAX := 24

# Hash salts (`CityHash.tree_unit`): kept apart from the old chunk builder's 51..56.
const S_SPECIES := 401
const S_SIZE := 402
const S_YAW := 403
const S_TINT := 404
const S_RANK := 405
const S_LEAN := 406
const S_COMPANION := 410


## What the plan needs from the chunk build (everything read-only).
class Context:
	extends RefCounted
	var layout: CityLayout
	var buildings: Array[Building] = []
	var boxes: Array[Rect2] = []
	var areas: Array[WorldArea] = []
	var water: Array[PackedVector2Array] = []
	var palettes: AreaPalettes
	var rail: RailIndex
	var square: Rect2 = Rect2()
	## A chunk with few buildings: open country (RoadDetail.RURAL_BUILDINGS).
	var rural: bool = false
	## Draw-call caps for this build (the preset's, `QualitySettings` "tree_species", "under_species").
	var max_species: int = MAX_TREE_SPECIES
	var max_under: int = MAX_UNDER_SPECIES
	## Junction boxes and roundabout rings near the square (`junctions_near`), filled on first use.
	var junctions: PackedVector3Array = PackedVector3Array()
	var rings: PackedVector3Array = PackedVector3Array()
	var junctions_ready: bool = false


static func for_chunk(ctx: Context, trees: Array[WorldTree]) -> Array[TreeSpot]:
	var out: Array[TreeSpot] = []
	for t in trees:
		var spot := _from_tree(ctx, t)
		if spot != null:
			out.append(spot)
	var extras := _companions(ctx, out)
	extras.append_array(_walls(ctx, out))
	if ctx.rural:
		extras.append_array(_scrub(ctx, out))
	if extras.size() > MAX_EXTRAS:
		extras.resize(MAX_EXTRAS)
	out.append_array(extras)
	_cap_species(out, ctx.max_species, ctx.max_under)
	_pick_models(ctx, out)
	return out


## Which plants wear an approved model (G-670): every bougainvillea if WALL_MODEL is on; and,
## capped per chunk, because they cost far more than the kit's own: twin coconut palms on the coast,
## beaches and parks, the stroke-leaf peepal, banana plants in place of some crotons and hibiscus
## shrubs in place of other crotons. A big model needs open ground round its trunk. By hash, so the
## same plants every time.
const REAL_CAPS: Dictionary[StringName, int] = {
	&"coconut_palms_twin": 3, &"peepal_tree": 2, &"banana_tree": 2, &"hibiscus_clump": 6,
}
const S_REAL := 450
## Off: in the game the card bougainvillea read thinner, darker and more speckled than the kit's
## own bush (checked in screenshots, 28 Nov 2026), so the kit's bush stays until the owner compares.
const WALL_MODEL := false


static func _pick_models(ctx: Context, spots: Array[TreeSpot]) -> void:
	var used: Dictionary[StringName, int] = {}
	for s in spots:
		var id := &""
		var room := 0.0
		var share := 1.0
		match s.species:
			TreeSpecies.BOUGAINVILLEA:
				if WALL_MODEL:
					s.real = &"bougainvillea_wall"
				continue
			TreeSpecies.COCONUT:
				var kind := area_kind(ctx, s.position)
				if kind == &"beach" or kind == &"park" or profile_at(ctx, s.position) == TreeStyle.COASTAL:
					id = &"coconut_palms_twin"
					room = 3.0
			TreeSpecies.PEEPAL:
				id = &"peepal_tree"
				room = 2.5
			TreeSpecies.CROTON:
				if CityHash.tree_unit(s.position, S_REAL + 1) < 0.35:
					id = &"banana_tree"
					room = 2.6
				else:
					id = &"hibiscus_clump"
					room = 0.9
					share = 0.6
		if id == &"" or int(used.get(id, 0)) >= REAL_CAPS[id]:
			continue
		if CityHash.tree_unit(s.position, S_REAL) >= share or not has_room(ctx, s.position, room):
			continue
		s.real = id
		used[id] = int(used.get(id, 0)) + 1


## Open ground within `room` metres of `p`: no carriageway, building, water or track.
static func has_room(ctx: Context, p: Vector2, room: float) -> bool:
	return can_stand(ctx, p, room) and not StreetFurniture.in_building(ctx.buildings, ctx.boxes, p, room)


## Whether a plant can stand at `p`: clear of buildings, carriageways, water and rails.
static func can_stand(ctx: Context, p: Vector2, margin: float = ROAD_MARGIN) -> bool:
	if not ctx.water.is_empty() and WaterMeshes.inside_any(p, ctx.water, -1):
		return false
	if StreetFurniture.in_building(ctx.buildings, ctx.boxes, p, 0.4):
		return false
	var hit := ctx.layout.nearest_road_point(p, false)
	if not hit.is_empty():
		var road: Road = ctx.layout.roads[int(hit["road_index"])]
		if float(hit["distance"]) < road.width / 2.0 + margin:
			return false
	# The nearest centre line may be a lane's or a footway's inside a wide road (G-700).
	if ctx.layout.on_carriageway(p, margin):
		return false
	if ctx.rail != null and ctx.rail.track_distance(p) < RAIL_MARGIN:
		return false
	return true


static func area_kind(ctx: Context, p: Vector2) -> StringName:
	for a in ctx.areas:
		if a.kind == &"water":
			continue
		if StreetFurniture.point_in_polygon(p, a.outline):
			return a.kind
	return &""


static func profile_at(ctx: Context, p: Vector2) -> StringName:
	if ctx.palettes == null:
		return TreeStyle.URBAN
	return TreeStyle.district_profile(ctx.palettes.at(p).id)


static func _from_tree(ctx: Context, t: WorldTree) -> TreeSpot:
	var p := t.position
	var hit := ctx.layout.nearest_road_point(p, false)
	var road: Road = null
	var d_road := INF
	if not hit.is_empty():
		road = ctx.layout.roads[int(hit["road_index"])]
		d_road = float(hit["distance"])
		if d_road < road.width / 2.0 + ROAD_MARGIN:
			return null
	if ctx.layout.on_carriageway(p, ROAD_MARGIN):
		return null
	if not ctx.water.is_empty() and WaterMeshes.inside_any(p, ctx.water, -1):
		return null
	if StreetFurniture.in_building(ctx.buildings, ctx.boxes, p, 0.4):
		return null
	if ctx.rail != null and ctx.rail.track_distance(p) < RAIL_MARGIN:
		return null
	var s := TreeSpot.new()
	s.position = p
	s.from_data = true
	s.origin = t.origin
	var profile := profile_at(ctx, p)
	if ctx.rural and profile != TreeStyle.COASTAL:
		profile = TreeStyle.RURAL
	var kind := area_kind(ctx, p)
	var arterial := road != null and d_road < road.width / 2.0 + 9.0 and (road.is_main() or road.kind == &"primary")
	var named := t.species
	if named != &"" and TreeSpecies.TABLE.has(named):
		s.species = named
	else:
		var w := TreeStyle.weights_for(profile, kind, arterial, t.source == &"osm")
		s.species = RoadStyle.pick_species(w, CityHash.tree_unit(p, S_SPECIES))
	_finish(s, t.scale, road, d_road, hit, ctx.rural)
	if clear_rules and not _clear_of_road(ctx, s, named != &"" and TreeSpecies.TABLE.has(named)):
		return null
	# Only a species OSM maps is kept whatever it is; the avenue planting's species is invented (G-1908).
	if junction_rules:
		_clear_of_junctions(ctx, s, t.source == &"osm" and named != &"" and TreeSpecies.TABLE.has(named))
	return s


## The tree rule of the road guideline (G-1904): a trunk stands TRUNK_MARGIN beyond the carriageway
## edge, and nothing of a tree hangs over a carriageway below CLEAR_HEIGHT (lorry and bus height).
## Off only in tools measuring the trees as they were before (`road_audit.gd --rules=off`).
static var clear_rules := true
const TRUNK_MARGIN := 0.75
const CLEAR_HEIGHT := 5.5
## How far a tree may be moved back from the road to clear it, metres.
const PUSH_MAX := 3.0
## Species a tree that cannot clear the road may become, in order: palms (fronds high on a slim
## trunk), then the rain tree (its canopy above 6 m, but 19 m wide: from above it covered whole
## junctions, so last since G-1908, and never where its crown would reach a junction).
const CLEAR_SPECIES: Array[StringName] = [TreeSpecies.COCONUT, TreeSpecies.PALMYRA, TreeSpecies.RAIN]
## Sizes (of its own) a tree may be planted at instead to clear the road, largest first (0.55, a young
## tree, since G-1908).
const SHRINK: Array[float] = [0.85, 0.7, 0.55]

## Junctions keep their sky (G-1908): a broadleaf tree's crown (at any height) stays off the box of a
## junction of two or more wide roads and off a roundabout's carriageway, seen from above. Off only in
## tools measuring the trees as they were before (`road_audit.gd --junction-trees=off`).
static var junction_rules := true
## A junction box: the disc round a node where three or more ways meet, two of them main roads or
## 6 m wide or more, of the widest one's half width plus this, metres.
const BOX_MARGIN := 1.0
## Ways this wide or wider count as a junction's roads, metres (main roads always).
const BOX_ROAD_WIDTH := 6.0
## How far round the square the junction rule looks for boxes and rings (the widest crown), metres.
const BOX_REACH := 16.0


## Distance from p to the nearest carriageway edge on the ground (negative inside), and the
## direction away from it, as Vector3(distance, away.x, away.y); distance INF when none near.
static func edge_of(layout: CityLayout, p: Vector2, reach: float) -> Vector3:
	var best: Array = [INF, Vector2.ZERO]
	layout.segments_near(p, reach + CityLayout.MAX_HALF_WIDTH, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if road.kind == &"footway" or road.tunnel:
			return false
		var a := road.points[i]
		var b := road.points[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if road.is_raised():
			var t := 0.0 if a.distance_to(b) < 0.01 else a.distance_to(q) / a.distance_to(b)
			# A deck high over the tree's foliage is not in its way.
			if road.height_at(i, t) > CLEAR_HEIGHT + 2.0:
				return false
		var d := q.distance_to(p) - road.width / 2.0
		if d < float(best[0]):
			best[0] = d
			best[1] = (p - q).normalized() if q.distance_to(p) > 0.01 else Vector2.ZERO
		return false)
	var away: Vector2 = best[1]
	return Vector3(float(best[0]), away.x, away.y)


## Whether a tree (trees, palms, dead wood) can stand clear of the roads, after taking away its lean
## over the road, moving it back up to PUSH_MAX, planting it younger (SHRINK), or giving an unnamed
## tree a slim palm's crown.
static func _clear_of_road(ctx: Context, s: TreeSpot, named: bool) -> bool:
	var kind := TreeSpecies.kind_of(s.species)
	if kind != TreeSpecies.TREE and kind != TreeSpecies.PALM and kind != TreeSpecies.DEAD:
		return true
	var widest := TreeSpecies.number(s.species, "width") * s.scale
	var e := edge_of(ctx.layout, s.position, widest)
	if e.x == INF:
		return true
	if e.x < TRUNK_MARGIN:
		return false
	var reach := TreeSpecies.low_reach(s.species, s.scale, CLEAR_HEIGHT)
	var lean_shift := CLEAR_HEIGHT * sin(s.lean) if s.lean > 0.0 else 0.0
	if reach + lean_shift <= e.x:
		return true
	s.lean = 0.0
	if reach <= e.x:
		return true
	var away := Vector2(e.y, e.z)
	var need := reach - e.x + 0.2
	if need <= PUSH_MAX and away != Vector2.ZERO:
		var p := s.position + away * need
		var e2 := edge_of(ctx.layout, p, widest)
		if reach <= e2.x and can_stand(ctx, p, TRUNK_MARGIN):
			s.position = p
			return true
	# A younger tree of the same kind (smaller and its crown lower to scale) keeps the avenue's look.
	for f in SHRINK:
		if TreeSpecies.low_reach(s.species, s.scale * f, CLEAR_HEIGHT) <= e.x:
			s.scale *= f
			return true
	if not named:
		for sp in CLEAR_SPECIES:
			if sp == TreeSpecies.RAIN and junction_rules and junction_room(ctx, s.position) < TreeSpecies.number(sp, "width") / 2.0 * s.scale:
				continue
			if TreeSpecies.low_reach(sp, s.scale, CLEAR_HEIGHT) <= e.x:
				s.species = sp
				return true
	return false


## Room for a crown round p before it reaches a junction box or a roundabout's carriageway, metres
## (INF when none near; negative when p is inside one).
static func junction_room(ctx: Context, p: Vector2) -> float:
	if not ctx.junctions_ready:
		junctions_near(ctx)
	var room := INF
	for j in ctx.junctions:
		room = minf(room, p.distance_to(Vector2(j.x, j.y)) - j.z)
	for k in range(0, ctx.rings.size(), 2):
		var a := ctx.rings[k]
		var b := ctx.rings[k + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.y), Vector2(b.x, b.y))
		room = minf(room, q.distance_to(p) - a.z)
	return room


## Fills `ctx.junctions` (x, z, box radius) and `ctx.rings` (pairs of segment ends, half width in z)
## within BOX_REACH of the square, from the drawn roads (`RoadJoints.vertices_near`).
static func junctions_near(ctx: Context) -> void:
	ctx.junctions_ready = true
	ctx.junctions = PackedVector3Array()
	ctx.rings = PackedVector3Array()
	if ctx.layout == null:
		return
	var rect := ctx.square.grow(BOX_REACH)
	var by := RoadJoints.vertices_near(ctx.layout, rect)
	for key in by:
		var list := by[key]
		var arms := RoadJoints.arms_of(ctx.layout, list)
		if arms.size() < 3:
			continue
		var wide := 0
		var half := 0.0
		for a in arms:
			if a.road.tunnel or a.h > CLEAR_HEIGHT:
				continue
			if a.road.is_main() or a.road.width >= BOX_ROAD_WIDTH:
				wide += 1
				half = maxf(half, a.half)
		if wide < 2:
			continue
		var road := ctx.layout.roads[list[0] >> 16]
		var p := road.points[list[0] & 0xffff]
		ctx.junctions.append(Vector3(p.x, p.y, half + BOX_MARGIN))
	for code in ctx.layout.segments_in(rect):
		var road := ctx.layout.roads[code >> 16]
		if not road.roundabout or road.tunnel:
			continue
		var i := code & 0xffff
		ctx.rings.append(Vector3(road.points[i].x, road.points[i].y, road.width / 2.0))
		ctx.rings.append(Vector3(road.points[i + 1].x, road.points[i + 1].y, road.width / 2.0))


## The junction rule (G-1908): a broadleaf tree whose crown, seen from above, would cover a junction
## box or a roundabout's carriageway loses its lean and is planted younger (SHRINK) while its foliage
## still clears the carriageway below CLEAR_HEIGHT, else (an invented species) becomes a coconut or a
## palmyra palm; a species OSM maps keeps its kind, at the smallest size that still clears the road.
static func _clear_of_junctions(ctx: Context, s: TreeSpot, mapped: bool) -> void:
	if TreeSpecies.kind_of(s.species) != TreeSpecies.TREE:
		return
	var room := junction_room(ctx, s.position)
	var crown := TreeSpecies.number(s.species, "width") / 2.0 * s.scale
	if room >= crown:
		return
	s.lean = 0.0
	var edge := edge_of(ctx.layout, s.position, crown).x
	var base := s.scale
	for f in SHRINK:
		if TreeSpecies.number(s.species, "width") / 2.0 * base * f <= room and _fits(s.species, base * f, edge):
			s.scale = base * f
			return
	if mapped:
		for f in SHRINK:
			if _fits(s.species, base * f, edge):
				s.scale = base * f
		return
	for sp: StringName in [TreeSpecies.COCONUT, TreeSpecies.PALMYRA]:
		if _fits(sp, base, edge):
			s.species = sp
			s.lean_dir = Vector2.from_angle(CityHash.tree_unit(s.position, S_LEAN + 1) * TAU)
			s.lean = 0.02 + CityHash.tree_unit(s.position, S_LEAN) * 0.07
			return


## Whether a tree of `species` at `scale` keeps its foliage below CLEAR_HEIGHT within `edge` metres of
## its trunk (the distance to the nearest carriageway edge; INF: none near).
static func _fits(species: StringName, scale: float, edge: float) -> bool:
	return edge == INF or TreeSpecies.low_reach(species, scale, CLEAR_HEIGHT) <= edge


## Size, yaw, lean, tint and rank from the position.
static func _finish(s: TreeSpot, base_scale: float, road: Road, d_road: float, hit: Dictionary, dry: bool) -> void:
	var p := s.position
	var jitter := TreeSpecies.number(s.species, "jitter")
	var size := clampf(base_scale, 0.7, 1.4) * (1.0 + (CityHash.tree_unit(p, S_SIZE) - 0.5) * 2.0 * jitter)
	s.scale = clampf(size, 0.55, 1.6)
	s.yaw = CityHash.tree_unit(p, S_YAW) * TAU
	var v := 0.88 + CityHash.tree_unit(p, S_TINT) * 0.24
	s.tint = Color(v, v, v * 0.95, 1.0)
	if dry and TreeSpecies.kind_of(s.species) != TreeSpecies.DEAD:
		s.tint = Color(v * 1.06, v * 0.97, v * 0.78, 1.0)
	s.rank = CityHash.tree_unit(p, S_RANK)
	var kind := TreeSpecies.kind_of(s.species)
	if kind == TreeSpecies.PALM:
		s.lean = 0.02 + CityHash.tree_unit(p, S_LEAN) * 0.07
		s.lean_dir = Vector2.from_angle(CityHash.tree_unit(p, S_LEAN + 1) * TAU)
	if road != null and not hit.is_empty() and (kind == TreeSpecies.TREE or kind == TreeSpecies.PALM or kind == TreeSpecies.DEAD):
		var reach := road.width / 2.0 + LEAN_REACH
		if d_road < reach:
			var toward: Vector2 = (hit["point"] as Vector2) - p
			if toward.length() > 0.1:
				# Rain trees and palms lean over the road, the others less; the nearer the more.
				var gain := 0.16 if (s.species == TreeSpecies.RAIN or kind == TreeSpecies.PALM) else 0.08
				s.lean_dir = toward.normalized()
				s.lean = maxf(s.lean, gain * (1.0 - (d_road - road.width / 2.0) / LEAN_REACH) * (0.6 + 0.4 * CityHash.tree_unit(p, S_LEAN + 2)))


## A bush or tuft beside some trees; position and kind by hash.
static func _companions(ctx: Context, trees: Array[TreeSpot]) -> Array[TreeSpot]:
	var out: Array[TreeSpot] = []
	for t in trees:
		if TreeSpecies.is_understory(t.species) or TreeSpecies.kind_of(t.species) == TreeSpecies.DEAD:
			continue
		var kind := area_kind(ctx, t.position)
		var profile := profile_at(ctx, t.position)
		if ctx.rural and profile != TreeStyle.COASTAL:
			profile = TreeStyle.RURAL
		if CityHash.tree_unit(t.position, S_COMPANION) >= TreeStyle.companion_chance(profile, kind):
			continue
		var ang := CityHash.tree_unit(t.position, S_COMPANION + 1) * TAU
		var dist := 1.6 + CityHash.tree_unit(t.position, S_COMPANION + 2) * 2.6 + TreeSpecies.number(t.species, "width") * 0.12
		var at := t.position + Vector2.from_angle(ang) * dist
		if not can_stand(ctx, at, 0.9):
			continue
		var s := TreeSpot.new()
		s.position = at
		s.from_data = false
		s.origin = &"companion"
		var w := TreeStyle.understory_for(profile, kind)
		s.species = RoadStyle.pick_species(w, CityHash.tree_unit(at, S_COMPANION + 3))
		_finish(s, 1.0, null, INF, {}, ctx.rural)
		out.append(s)
		if out.size() >= MAX_EXTRAS:
			break
	return out


## Bougainvillea against some building walls (a corner, a little out from the wall).
static func _walls(ctx: Context, _trees: Array[TreeSpot]) -> Array[TreeSpot]:
	var out: Array[TreeSpot] = []
	if ctx.rural:
		return out
	for b in ctx.buildings:
		if out.size() >= WALL_MAX:
			break
		if b.outline.size() < 3 or CityHash.unit(b.id, 420) >= WALL_CHANCE:
			continue
		var i := floori(CityHash.unit(b.id, 421) * b.outline.size())
		var a := b.outline[i]
		var c := b.outline[(i + 1) % b.outline.size()]
		var edge := c - a
		if edge.length() < 4.0:
			continue
		var along := a + edge * (0.25 + 0.5 * CityHash.unit(b.id, 422))
		var n := Vector2(edge.y, -edge.x).normalized()
		var at := along + n * 0.9
		if StreetFurniture.point_in_polygon(at, b.outline):
			at = along - n * 0.9
		if not ctx.square.has_point(at) or not can_stand(ctx, at, 0.9):
			continue
		var s := TreeSpot.new()
		s.position = at
		s.from_data = false
		s.origin = &"wall"
		s.species = TreeSpecies.BOUGAINVILLEA
		_finish(s, 1.0, null, INF, {}, false)
		out.append(s)
	return out


## Dry scrub and grass over open country, on a jittered grid.
static func _scrub(ctx: Context, _trees: Array[TreeSpot]) -> Array[TreeSpot]:
	var out: Array[TreeSpot] = []
	var x := ctx.square.position.x
	while x < ctx.square.end.x:
		var z := ctx.square.position.y
		while z < ctx.square.end.y:
			var cell := Vector2(x, z)
			var jx := CityHash.tree_unit(cell, 430)
			var jz := CityHash.tree_unit(cell, 431)
			var at := cell + Vector2(jx, jz) * SCRUB_PITCH
			if ctx.square.has_point(at) and CityHash.tree_unit(at, 432) < 0.55 and out.size() < SCRUB_MAX:
				if can_stand(ctx, at, 1.2):
					var s := TreeSpot.new()
					s.position = at
					s.from_data = false
					s.origin = &"scrub"
					s.species = TreeSpecies.SCRUB if CityHash.tree_unit(at, 433) < 0.6 else TreeSpecies.GRASS_TUFT
					_finish(s, 1.0, null, INF, {}, true)
					out.append(s)
			z += SCRUB_PITCH
		x += SCRUB_PITCH
	return out


## At most `max_trees` tree species and `max_under` understory species in a chunk (draw calls), and
## none with fewer than MIN_COUNT plants: the rare ones take the species of a commoner one of the
## same kind, by hash.
static func _cap_species(spots: Array[TreeSpot], max_trees: int, max_under: int) -> void:
	var counts: Dictionary[StringName, int] = {}
	for s in spots:
		counts[s.species] = int(counts.get(s.species, 0)) + 1
	for under: bool in [false, true]:
		var ids: Array[StringName] = []
		for k in counts:
			if TreeSpecies.is_understory(k) == under:
				ids.append(k)
		var cap := max_under if under else max_trees
		ids.sort_custom(func(a: StringName, b: StringName) -> bool:
			return counts[a] > counts[b] or (counts[a] == counts[b] and String(a) < String(b)))
		var keep: Array[StringName] = []
		for i in mini(cap, ids.size()):
			# A species with only a plant or two is not worth its draw calls (unless it is the only one).
			if i > 0 and counts[ids[i]] < MIN_COUNT:
				break
			keep.append(ids[i])
		if keep.size() == ids.size():
			continue
		for s in spots:
			if TreeSpecies.is_understory(s.species) == under and not keep.has(s.species):
				# A dead tree stays dead and a palm stays a palm where the kit has one of the kind.
				var same: Array[StringName] = []
				for k in keep:
					if TreeSpecies.kind_of(k) == TreeSpecies.kind_of(s.species):
						same.append(k)
				var pool := same if not same.is_empty() else keep
				s.species = pool[floori(CityHash.tree_unit(s.position, 440) * pool.size()) % pool.size()]
