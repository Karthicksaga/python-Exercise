class_name ChunkBuilder
extends RefCounted
## Builds everything one chunk shows and blocks, on a worker thread (decision G-51): decodes the
## chunk file, places the street furniture and props, merges the meshes, makes the colliders,
## and assembles node trees that are **not** in the scene. The streamer adds them on the main
## thread a few at a time (`ChunkStreamer`), so the frame only pays for `add_child`.
##
## Layers (children of `view`, G-53): Ground (one surface: earth, parks, water, sand, verges,
## tarmac, paint, kerbs) and Trees (one `TreeBatch` of MultiMeshes) always; under `Near`, the walls, roofs,
## kit and objects (poles, shelters, props, AC units, dishes); under `Far`, one quad per wall
## and flat roofs. The streamer shows Near or Far by the chunk's distance from the focus
## (`ChunkStreamer.near_distance`): per-node visibility ranges hid chunks 160 m from the camera
## under the Compatibility renderer, so the switch is explicit and testable.
## Colliders: building walls as trimesh pieces of at most PIECE_BUILDINGS buildings, and one
## trimesh of closed boxes for trees, poles, shelters and props.

## Render layer of every merged chunk mesh (bit 2, value 2). Street lights leave it out of
## their cull mask (G-259): a merged chunk mesh spans 250 m, so on the Mobile renderer each lamp
## near it was evaluated for every pixel of the chunk's ground and walls.
const EdgeDropsScript := preload("res://src/game_world/city/edge_drops.gd")
const RENDER_LAYER := 2
const PIECE_BUILDINGS := 48
const AC_UNITS := 0.3
const DISHES := 0.2
const AC_ABOVE_FLOOR := 0.3


## What the streamer needs to build chunks: shared, read-only once set up.
class Kit:
	extends RefCounted
	var source: WorldSource
	var layouts: CityLayouts
	## What the chunks' roads do to vehicles (G-450): each build reports its open-country flag and
	## puddles. Null: nobody asks.
	var surface: RoadSurface
	var models: CityModels
	var materials: CityMaterials
	## The tree kit (G-381): eighteen species with three LODs each on the one atlas material.
	## Null draws no trees (tools that do not need them).
	var trees: TreeKit
	## The railway's index once it is built (G-383): plants keep clear of tracks. Null until then
	## (`CityWorld.set_rail_index` also removes what was planted too near in chunks already built).
	var rail_index: RailIndex
	## What must stay clear (G-700): buildings are cut back from the carriageways and the railway's
	## corridor, street objects and plants are left out there. Null: the rule is off (tools that
	## compare before and after).
	var clearway: Clearway
	## Where the camera is (world metres) when a build starts: the plants sort to a LOD for it
	## on the worker, so adding the chunk costs the main thread no sorting.
	var focus: Vector2 = Vector2.ZERO
	## Draw-call caps (the preset's): distinct tree species and distinct understory species a chunk.
	var tree_species: int = TreePlan.MAX_TREE_SPECIES
	var under_species: int = TreePlan.MAX_UNDER_SPECIES
	## Road detail (G-310 to G-313): off for a before and after comparison in tests and tools.
	var road_detail: bool = true
	## Quality of the optional road detail (G-317), the preset's number (`QualitySettings.LOW` 0,
	## `MEDIUM` 1, `HIGH` 2): Low drops tree guards, median shrubs, wires and rubble; Medium drops
	## guards, shrubs and rubble but keeps wires; High everything. Markings, kerbs, footpaths, the
	## ground tiles and the lamps are kept at every level.
	var road_extras: int = 2
	## The sea's outline (world metres), cut to each chunk it covers and drawn as ground water;
	## its bounding box for a quick reject. Empty when the map has no coast.
	var sea := PackedVector2Array()
	var sea_box := Rect2()
	## Landmark specs: OSM buildings whose centroid lies in a landmark footprint are left out
	## (the landmark's model stands there; world-format.md, G-185).
	var landmarks: Array[LandmarkSpec] = []
	## The built hospitals (G-1350): what stands under one (buildings, plants, street objects,
	## mapped walls and boards) is left out; `HospitalLayer` draws the hospital there.
	var hospitals: Array[HospitalSites.Site] = []
	## Distance (m, from the camera to a layer's centre) where the near look ends.
	var shadows: bool = true
	## Format 2.2 (G-190): area palettes (colours, roof types, storeys where OSM maps none) and
	## the sign categories. Null palettes mean today's generic Chennai palette.
	var palettes: AreaPalettes
	var signs: SignCategories
	## Optional Blender 100-building pack (`BuildingPack`): replaces eligible non-protected OSM
	## buildings with sculpted GLB instances (`LOD0` MultiMesh in `Near`, `LOD2` merged in `Far`).
	var building_pack: BuildingPack
	## OSM ids drawn from their own footprint and never replaced by a pack model (G-2480): the homes
	## for sale, whose door, doorstep and FOR SALE board stand on that footprint's wall.
	var own_footprint: Dictionary[int, bool] = {}
	## Bridge name boards and public place name plates (G-570 to G-573): off for a before and after
	## comparison in tests and tools.
	var name_boards: bool = true
	## Lamp light baked into the ground and walls (G-760): off for a before and after comparison.
	var lamp_bake: bool = true
	## Street furniture a vehicle can knock over (G-991): off puts every pole and prop back in the
	## merged trimesh (a before and after comparison).
	var knockables: bool = true
	## Colliders for what was drawn without one (G-1450, owner 7 Dec 2026: "some places the car is
	## just going inside, like all the props"): bus stop poles and waste baskets that give way, whole
	## benches, kilometre stones, tree guards, median railings, shelter screens, benches and bins, and
	## the lamp poles' foot blocks. Off: as before (a before and after comparison).
	var prop_colliders: bool = ChunkBuilder.prop_colliders_default
	## Street signage (G-932, G-933): hoardings, rooftop boards, flyover banners, wall paintings, shop
	## name boards, gantries, street name signs and the bus stops' boards. Off for a before and after
	## comparison in tests and tools.
	var signage: bool = true
	## The lamp heads of chunks already built, so a chunk's edge is lit by its neighbours' lamps.
	var lamp_cache := LampBake.Cache.new()


## A finished build, ready to add.
class Build:
	extends RefCounted
	var cell: Vector2i
	var chunk: ChunkData
	## World metres of the chunk's centre: the local origin of every mesh and collider.
	var centre: Vector2
	var view: Node3D
	## Collider bodies, each a child-to-be of the chunk's physics root.
	var bodies: Array[StaticBody3D] = []
	var furniture: StreetFurniture.Result
	var props: Array[StreetProps.Prop] = []
	## Triangles per layer, surfaces (draw calls without shadows), build time.
	var triangles: Dictionary[String, int] = {}
	## Mapped vs estimated counts and object counts of this chunk (G-190, G-191): wall_mapped,
	## roof_estimated, sign_mapped, object:bench, zone:pitch, …
	var detail: Dictionary[String, int] = {}
	var surfaces: int = 0
	## Lamp heads for the night glow (G-316): (x, height, z) in world metres and a tint each.
	var lamp_points: PackedVector3Array = PackedVector3Array()
	var lamp_tints: PackedColorArray = PackedColorArray()
	## Open shops' tube-light pools on the footpath (G-763): world x, world z, the wall's outward yaw,
	## the shop's width. `StreetLights` draws them in the lamps' glow until the shops close.
	var shop_lights: PackedVector4Array = PackedVector4Array()
	## The open shop fronts of this chunk (G-1700): `ShopsLayer` puts counters, goods and keepers in them.
	var shop_spots: Array[OpenFronts.Spot] = []
	## The road detail planned for this chunk (null when switched off).
	var roads: RoadDetail.Plan
	## The street signage planned for this chunk (G-932; null when switched off).
	var signage: SignagePlan
	## The chunk's trees, bushes and grass (G-384); null when there are none.
	var tree_batch: TreeBatch
	## The plants as planned (after the clearway), for audits (G-791).
	var spots: Array[TreeSpot] = []
	## Static roadside poles and solid tree trunks in world XZ + radius (for pedestrian avoidance).
	var street_obstacles: PackedVector3Array = PackedVector3Array()
	## Street furniture a vehicle can knock over (G-991): one body with a box per item (also in
	## `bodies`), null when the chunk has none; each item's drawing; the objects mesh they are in.
	var street: BreakableBody = null
	var knocks: Array[Knockables.Item] = []
	var objects_mesh: MeshInstance3D = null
	## Vertex range (x first, y end) in the objects mesh of each placed pole, prop and post (by object).
	var drawn: Dictionary = {}
	## Raised top faces of the drawn ground (kerbs, footpath slabs, covers, platforms) as world
	## polygons with heights, and whether the chunk is open country: `GroundSurface` (G-530).
	var surface_tops: Array[PackedVector2Array] = []
	var surface_ys: PackedFloat32Array = PackedFloat32Array()
	var rural: bool = false
	var usec: int = 0
	var error: String = ""
	## 2 for the full build, 0 for the quick first level of phones (`build_l0`).
	var level: int = 2

	func total_triangles(near: bool = true) -> int:
		var n := 0
		for k in triangles:
			if k == "collider" or (near and (k == "far" or k == "pack_far")):
				continue
			if not near and k in ["walls", "roofs", "kit", "objects"]:
				continue
			n += triangles[k]
		return n


static func centre_of(source: WorldSource, cell: Vector2i) -> Vector2:
	return source.get_grid_origin() + (Vector2(cell) + Vector2(0.5, 0.5)) * source.get_chunk_size()


## Street furniture and road detail out of the hospitals' compounds (G-1350).
static func _clear_hospitals(out: Build, hospitals: Array[HospitalSites.Site]) -> void:
	var clear := func(o: Variant) -> bool:
		var at: Vector2 = (o as Object).get(&"position")
		return not HospitalSites.covered(hospitals, at)
	out.furniture.poles = out.furniture.poles.filter(clear)
	out.furniture.shelters = out.furniture.shelters.filter(clear)
	out.props = out.props.filter(clear)
	if out.roads != null:
		out.roads.poles = out.roads.poles.filter(clear)
		out.roads.trees = out.roads.trees.filter(clear)
		out.roads.chevrons = out.roads.chevrons.filter(clear)
		out.roads.stones = out.roads.stones.filter(clear)


static func _line_in(points: PackedVector2Array, hospitals: Array[HospitalSites.Site]) -> bool:
	for s in hospitals:
		var ring := s.outline(HospitalSites.MARGIN)
		if points.size() >= 2 and not Geometry2D.intersect_polyline_with_polygon(points, ring).is_empty():
			return true
	return false


## The buildings that no landmark replaces: one whose vertex average lies in a landmark's
## exclude footprint is left out (as the world builder does, `world-format.md`).
static func without_landmark_buildings(buildings: Array[Building], landmarks: Array[LandmarkSpec]) -> Array[Building]:
	var kept: Array[Building] = []
	for b in buildings:
		var mid := Vector2.ZERO
		for p in b.outline:
			mid += p
		mid /= maxf(1.0, float(b.outline.size()))
		var hidden := false
		for spec in landmarks:
			if spec.excludes(mid):
				hidden = true
				break
		if not hidden:
			kept.append(b)
	return kept


## `-- --trace-chunks`: each build prints its phases with the time and the engine's static memory
## (G-1154 probe of the first ring's memory jump; off in play).
static var trace: bool = OS.get_cmdline_user_args().has("--trace-chunks")
## What new kits take for `Kit.prop_colliders` (G-1450): false with `--no-prop-colliders` on the
## command line, or set false by the collision audit's `--before` before the city makes its kit.
static var prop_colliders_default: bool = not OS.get_cmdline_user_args().has("--no-prop-colliders")


static func _trace(cell: Vector2i, phase: String, started: int) -> void:
	if trace:
		print("[chunk] %d,%d %-16s %6d ms  static %d MB  peak %d MB  thread %d" % [cell.x, cell.y, phase, (Time.get_ticks_usec() - started) / 1000, OS.get_static_memory_usage() >> 20, OS.get_static_memory_peak_usage() >> 20, OS.get_thread_caller_id()])


## The buildings a chunk draws and collides with: one rule for the full build, the quick level and
## the audits. Merged from every source, then cleared of what stands there already.
static func plan_buildings(kit: Kit, cell: Vector2i, chunk: ChunkData, layout: CityLayout, square: Rect2, detail: DetailTile) -> void:
	# Buildings other datasets add where OSM has none (G-221).
	kit.source.apply_fusion(chunk)
	if not kit.landmarks.is_empty():
		chunk.buildings = without_landmark_buildings(chunk.buildings, kit.landmarks)
	apply_detail(chunk, cell, detail, kit.palettes, kit.signs if kit.signs != null else SignCategories.shared())
	# No two footprints drawn inside each other (owner's bug list 6 Dec 2026: overlapping homes).
	chunk.buildings = EdgeDropsScript.apply(BuildingOverlap.drop_overlaps(chunk.buildings))
	# After every source is merged: no footprint stays on a carriageway or a running line (G-700).
	if kit.clearway != null:
		chunk.buildings = kit.clearway.clear_chunk(chunk.buildings, layout, square)
	chunk.buildings = HospitalSites.without_buildings(chunk.buildings, kit.hospitals)


## The footprints a chunk draws, after every step that changes them (`plan_buildings`, G-2480).
## `build` draws exactly these; the homes' doors (`HomeSite`) are placed on them, not on the raw
## OSM outline. Returns the detail tile `build` goes on with. Worker-thread safe.
static func settle_buildings(kit: Kit, chunk: ChunkData, cell: Vector2i, started: int = 0) -> DetailTile:
	var layout := kit.layouts.layout_for(cell)
	_trace(cell, "layout", started)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var detail := kit.source.detail_for(cell)
	_trace(cell, "detail", started)
	plan_buildings(kit, cell, chunk, layout, square, detail)
	_trace(cell, "footprints", started)
	return detail


## The footprints one chunk draws (`settle_buildings` on a fresh read), or [] when it cannot be read.
static func drawn_buildings(kit: Kit, cell: Vector2i) -> Array[Building]:
	var chunk := kit.source.read_chunk(cell)
	if not chunk.ok():
		return [] as Array[Building]
	settle_buildings(kit, chunk, cell)
	return chunk.buildings


static func build(kit: Kit, cell: Vector2i) -> Build:
	var started := Time.get_ticks_usec()
	var out := Build.new()
	out.cell = cell
	out.centre = centre_of(kit.source, cell)
	var chunk := kit.source.read_chunk(cell)
	_trace(cell, "read_chunk", started)
	out.chunk = chunk
	if not chunk.ok():
		out.error = chunk.error
		return out
	var layout := kit.layouts.layout_for(cell)
	var spans := layout.spans_in(cell)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var detail := settle_buildings(kit, chunk, cell, started)
	var hospitals := HospitalSites.in_square(kit.hospitals, square.grow(80.0))
	if not hospitals.is_empty():
		chunk.trees = chunk.trees.filter(func(t: WorldTree) -> bool: return not HospitalSites.covered(hospitals, t.position))
	out.furniture = StreetFurniture.for_chunk(layout, chunk, cell)
	var near_objects := _objects_near(kit.source, cell)
	_trace(cell, "objects_near", started)
	use_mapped_lamps(out.furniture, near_objects, layout, square)
	add_platform_shelters(out.furniture, near_objects, layout, chunk, square)
	out.props = StreetProps.for_chunk(layout, chunk, cell, out.furniture)
	if kit.road_detail:
		out.roads = RoadDetail.for_chunk(layout, chunk, cell, square, out.furniture, kit.road_extras)
		if kit.surface != null:
			kit.surface.note_chunk(cell, out.roads.rural, out.roads.decals)
		if out.roads.rural:
			# Open country has no kerbs along the road: a dust shoulder instead (G-314).
			out.furniture.kerbs.clear()
			for pole in out.furniture.poles:
				pole.kind = &"rural"

	# Whoever placed them: no pole, shelter, prop, post or avenue tree in a carriageway (crossing
	# roads and junctions too) or on the railway (G-701).
	if kit.clearway != null:
		out.props = kit.clearway.clear_street(layout, out.furniture, out.props, out.roads)
	if not hospitals.is_empty():
		_clear_hospitals(out, hospitals)
	# The poles are final: their lamp heads light the ground and walls built below (G-760).
	_collect_lamps(out)
	_trace(cell, "streets", started)
	var lamps: LampBake.Lamps = null
	if kit.lamp_bake:
		lamps = LampBake.lamps_of(out.lamp_points, out.lamp_tints)
		kit.lamp_cache.put(cell, LampBake.lamps_of(out.lamp_points, out.lamp_tints))
		kit.lamp_cache.add_neighbours(cell, square, lamps)
		lamps.index(square)

	var view := Node3D.new()
	view.name = "Chunk_%d_%d" % [cell.x, cell.y]
	out.view = view

	var water := WaterMeshes.new()
	water.origin = out.centre
	water.polygons = WaterMeshes.gather(chunk.areas, layout.water_in(cell), square)
	var ground := GroundMeshes.new()
	ground.origin = out.centre
	ground.layout = layout
	ground.lamps = lamps
	ground.lamp_square = square
	ground.build(spans, chunk.areas, square, out.furniture.kerbs, water.polygons, out.furniture.medians, out.roads)
	out.detail["kerbs_cut"] = ground.kerbs_cut
	# Zebra crossings and speed breakers (G-153), on the road at its height.
	var bump_faces := PackedVector3Array()
	for sp: WorldSpot in layout.spots_in(cell):
		if sp.is_zebra():
			ground.zebra(sp, 0.0)
		elif sp.is_bump():
			bump_faces.append_array(ground.bump(RoadBumps.from_spot(sp), 0.0))
	if not kit.sea.is_empty() and kit.sea_box.intersects(square):
		ground.sea(kit.sea, square)
	var near := Node3D.new()
	near.name = "Near"
	view.add_child(near)
	var far := Node3D.new()
	far.name = "Far"
	far.visible = false
	view.add_child(far)
	# Bridges, flyovers, ramps and covered roads (G-151): always drawn (seen from afar).
	var decks := DeckMeshes.new()
	decks.cross_cache = ground.deck_cross
	decks.origin = out.centre
	decks.layout = layout
	decks.clearway = kit.clearway
	for span: CityLayout.RoadSpan in spans:
		decks.add_span(span)
	water.build(square, decks, layout)
	# Mapped zones (pitches, courts, tracks, pools, platforms) and barriers (G-191).
	var objects := MeshBuilder.new()
	var dm := DetailMeshes.new()
	dm.origin = out.centre
	dm.square = square
	dm.layout = layout
	dm.models = kit.models
	dm.objects = objects
	dm.knockables = kit.knockables
	dm.more_solids = kit.prop_colliders
	dm.ground = ground
	dm.water = water
	dm.buildings = chunk.buildings
	dm.boxes = StreetFurniture.building_boxes(chunk.buildings)
	if kit.clearway != null:
		dm.station_decks = kit.clearway.drawn_platforms_in(square.grow(60.0))
		dm.envelope = kit.clearway.envelope
	var line_trees: Array[WorldTree] = []
	if detail != null:
		var lines := _lines_near(kit.source, cell, size)
		var zones := detail.zones_in(cell)
		if not hospitals.is_empty():
			lines = lines.filter(func(l: DetailTile.LineFeature) -> bool: return not _line_in(l.points, hospitals))
			zones = zones.filter(func(z: DetailTile.Zone) -> bool: return not _line_in(z.outline, hospitals))
		line_trees = dm.add_lines(lines, water.polygons)
		dm.add_zones(zones, kit.models, water.polygons)
	if lamps != null:
		out.detail["lamp_baked_ground"] = LampBake.bake(ground.mesh, out.centre, lamps)
	_trace(cell, "ground", started)
	_add_mesh(out, view, "ground", ground.mesh, kit.materials.ground, false, lamps != null)
	_add_mesh(out, view, "water", water.mesh, kit.materials.water, false)
	_add_mesh(out, view, "decks", decks.mesh, kit.materials.decks, kit.shadows)
	if not bump_faces.is_empty():
		decks.solid_faces(bump_faces)
	for piece in decks.faces:
		if not piece.is_empty():
			_body(out, "Decks", piece)

	var meshes := BuildingMeshes.new()
	meshes.origin = out.centre
	meshes.table = kit.signs if kit.signs != null else SignCategories.shared()
	meshes.signs = _signs_near(kit.source, cell)
	meshes.fronts = OpenFronts.shared()
	if not hospitals.is_empty():
		meshes.signs = meshes.signs.filter(func(sg: DetailTile.SignSpot) -> bool: return not HospitalSites.covered(hospitals, sg.position, 6.0))
	var boxes := StreetFurniture.building_boxes(chunk.buildings)
	var clear_strips: Array[Clearway.Strip] = Clearway.road_strips_for(chunk.buildings, layout, square) if kit.clearway != null else ([] as Array[Clearway.Strip])
	var pack_near: Dictionary[int, Array] = {}
	var pack_far := MeshBuilder.new()
	var pack_rects: Array[Rect2] = []
	var pack_polys: Array[PackedVector2Array] = []
	var pack_replaced: Dictionary[int, bool] = {}
	var pack_footprints: Dictionary[int, PackedVector2Array] = {}
	for bi in chunk.buildings.size():
		var b := chunk.buildings[bi]
		var lookup_id := b.source_id if b.source_id > 0 else b.id
		var aidx := kit.building_pack.asset_index_for(lookup_id) if kit.building_pack != null and b.min_height <= 0.0 and b.outline.size() >= 3 and not kit.own_footprint.has(b.id) else -1
		if aidx >= 0 and kit.building_pack.lod0_meshes[aidx] != null:
			var mesh_aabb: AABB = kit.building_pack.lod0_meshes[aidx].get_aabb()
			var fit := BuildingPack.checked_placement(b, spans, kit.building_pack.asset_dims[aidx], mesh_aabb, out.centre, boxes, chunk.buildings, bi, pack_rects, pack_polys, kit.clearway, clear_strips)
			if bool(fit.get("ok", false)):
				var xform := fit["xform"] as Transform3D
				if not pack_near.has(aidx):
					pack_near[aidx] = []
				(pack_near[aidx] as Array).append(xform)
				if kit.building_pack.lod2_builders[aidx] != null:
					pack_far.append(kit.building_pack.lod2_builders[aidx], xform)
				pack_rects.append(fit["rect"] as Rect2)
				var world_footprint: PackedVector2Array = fit["fp"]
				pack_polys.append(world_footprint)
				# Solid where its walls are drawn: each model's own wall outline (G-1974). One inset of
				# 0.35 m for all let the player 0.35 m into the 60 models whose walls reach the box.
				var local_footprint := BuildingPack.wall_outline(kit.building_pack.asset_ids[aidx], mesh_aabb, xform)
				pack_footprints[bi] = local_footprint
				out.detail["pack100_replaced"] = out.detail.get("pack100_replaced", 0) + 1
				pack_replaced[bi] = true
				continue
			out.detail["pack100_fallback"] = out.detail.get("pack100_fallback", 0) + 1
		var plan := BuildingMeshes.plan_facade(b, spans)
		meshes.palette = kit.palettes.at(BuildingMeshes.centre_of(b)) if kit.palettes != null else null
		meshes.add(b, plan)
		if b.min_height <= 0.0:
			_fixtures(kit.models, objects, b, plan, chunk.buildings, boxes, out.centre)
	if lamps != null:
		out.detail["lamp_baked_walls"] = LampBake.bake(meshes.walls, out.centre, lamps)
	out.shop_lights = meshes.shop_lights
	out.shop_spots = meshes.shop_spots
	_add_mesh(out, near, "walls", meshes.walls, kit.materials.walls, kit.shadows, true)
	_add_mesh(out, near, "roofs", meshes.roofs, kit.materials.roofs, kit.shadows)
	_add_mesh(out, near, "kit", meshes.kit, kit.materials.kit, false)
	_add_mesh(out, far, "far", meshes.far, kit.materials.objects, kit.shadows)
	_add_pack_buildings(kit, out, near, far, pack_near, pack_far)
	_trace(cell, "buildings", started)

	for pole in out.furniture.poles:
		var pv := objects.vertex_count()
		CityModels.place(objects, kit.models.pole_of(pole.kind), _local3(pole.position, out.centre), pole.yaw)
		if kit.knockables:
			out.drawn[pole] = Vector2i(pv, objects.vertex_count())
	for s in out.furniture.shelters:
		CityModels.place(objects, kit.models.shelter, _local3(s.position, out.centre), s.yaw)
	for p in out.props:
		var model: MeshBuilder = kit.models.props.get(p.kind)
		if model != null:
			var mv := objects.vertex_count()
			CityModels.place(objects, model, _local3(p.position, out.centre), p.yaw)
			if kit.knockables:
				out.drawn[p] = Vector2i(mv, objects.vertex_count())
	if out.roads != null:
		var all_poles: Array[StreetFurniture.Pole] = []
		all_poles.append_array(out.furniture.poles)
		for pole in out.roads.poles:
			var rv := objects.vertex_count()
			CityModels.place(objects, kit.models.pole_of(pole.kind), _local3(pole.position, out.centre), pole.yaw)
			if kit.knockables:
				out.drawn[pole] = Vector2i(rv, objects.vertex_count())
			if pole.kind == &"arm" or pole.kind == &"rural":
				all_poles.append(pole)
		if kit.road_extras >= 1:
			out.detail["wires"] = RoadObjects.wires(objects, all_poles, out.centre)
		if kit.road_extras >= 2:
			out.detail["median_shrubs"] = RoadObjects.shrubs(objects, kit.models, out.furniture.medians, out.centre)
			out.detail["median_railings"] = RoadObjects.railings(objects, out.furniture.medians, out.centre)
			if kit.prop_colliders:
				railing_solids(dm.solids, out.furniture.medians, out.centre)
		out.detail["crossings"] = out.roads.crossings.size()
		for post in out.roads.chevrons:
			var cv := objects.vertex_count()
			CityModels.place(objects, kit.models.chevron, _local3(post.position, out.centre), post.yaw)
			if kit.knockables:
				out.drawn[post] = Vector2i(cv, objects.vertex_count())
		for post in out.roads.stones:
			CityModels.place(objects, kit.models.stone, _local3(post.position, out.centre), post.yaw)
			if kit.prop_colliders:
				solid_box(dm.solids, _local3(post.position, out.centre, STONE_HALF.y), STONE_HALF, post.yaw)
		# Dead-end barricades (G-1901), solid like the kilometre stones.
		for post in out.roads.barricades:
			CityModels.place(objects, kit.models.barricade, _local3(post.position, out.centre), post.yaw)
			if kit.prop_colliders:
				solid_box(dm.solids, _local3(post.position, out.centre, 0.6), Vector3(1.2, 0.6, 0.3), post.yaw)
		out.detail["barricades"] = out.roads.barricades.size()
		out.detail["barrier_segments"] = RoadObjects.barriers(objects, out.roads.barriers, out.centre)
		out.detail["chevrons"] = out.roads.chevrons.size()
	if detail != null:
		var spots_here := detail.objects_in(cell)
		if not hospitals.is_empty():
			spots_here = spots_here.filter(func(o: DetailTile.ObjectSpot) -> bool: return not HospitalSites.covered(hospitals, o.position))
		dm.add_objects(spots_here, water.polygons)
	# Every shelter has its stop pole, whether or not the tile has detail data (G-930).
	for s in out.furniture.shelters:
		var across := Vector2(cos(s.yaw), -sin(s.yaw))
		var stop_model: MeshBuilder = kit.models.detail.models[&"stop_pole"]
		var stop_at := _local3(s.position + across * (StreetFurniture.SHELTER_WIDTH / 2.0 + 0.7), out.centre)
		var sv := objects.vertex_count()
		CityModels.place(objects, stop_model, stop_at, s.yaw)
		dm.stats["stop_pole"] = dm.stats.get("stop_pole", 0) + 1
		if kit.prop_colliders and kit.knockables:
			# The stop's sign pole gives way to a vehicle (G-1450; it had no collider).
			var k := DetailMeshes.Knock.new()
			k.kind = &"stop_pole"
			k.model = stop_model
			k.base = stop_at
			k.half = DetailModels.HALF[&"stop_pole"]
			k.yaw = s.yaw
			k.v0 = sv
			k.v1 = objects.vertex_count()
			dm.knocks.append(k)
	if kit.name_boards:
		_add_name_boards(kit, out, near, layout, square, chunk, boxes, water.polygons, meshes.signs, objects, dm.solids)
	_trace(cell, "objects", started)
	if kit.signage:
		_add_signage(kit, out, near, layout, square, chunk, boxes, water.polygons, spans, meshes.signs, pack_replaced, objects, dm.solids, decks)
	for t in chunk.trees:
		t.origin = t.source
	for t in line_trees:
		t.origin = &"row"
	var all_trees: Array[WorldTree] = chunk.trees.duplicate()
	all_trees.append_array(line_trees)
	if out.roads != null:
		for t in out.roads.trees:
			t.origin = &"avenue"
		all_trees.append_array(out.roads.trees)
	_trace(cell, "signs", started)
	if not hospitals.is_empty():
		all_trees = all_trees.filter(func(t: WorldTree) -> bool: return not HospitalSites.covered(hospitals, t.position))
	var trees := standing_trees(all_trees, water.polygons, layout)
	if out.roads != null and kit.road_extras >= 2:
		var caged := RoadDetail.guarded(layout, trees)
		RoadObjects.guards(objects, kit.models, caged, out.centre)
		out.detail["tree_guards"] = caged.size()
		if kit.prop_colliders:
			# The cage is solid round its tree (G-1450): the trunk's box alone let a car 0.25 m into it.
			for p in caged:
				solid_box(dm.solids, _local3(p, out.centre, GUARD_HALF.y), GUARD_HALF, CityHash.tree_unit(p, 74) * PI)
	_add_mesh(out, near, "objects", objects, kit.materials.objects, kit.shadows)
	out.objects_mesh = near.get_node_or_null(^"Objects") as MeshInstance3D
	for k in dm.knocks:
		out.street = Knockables.add(out.street, out.knocks, k.kind, k.model, k.base, k.half, k.yaw, k.v0, k.v1)
	for k in meshes.stats:
		out.detail[k] = meshes.stats[k]
	for k in dm.stats:
		out.detail[k] = dm.stats[k]

	var plan := TreePlan.Context.new()
	plan.layout = layout
	plan.buildings = chunk.buildings
	plan.boxes = boxes
	plan.areas = chunk.areas
	plan.water = water.polygons
	plan.palettes = kit.palettes
	plan.rail = kit.rail_index
	plan.square = square
	plan.max_species = kit.tree_species
	plan.max_under = kit.under_species
	plan.rural = out.roads.rural if out.roads != null else chunk.buildings.size() < RoadDetail.RURAL_BUILDINGS
	var spots := TreePlan.for_chunk(plan, trees)
	if kit.clearway != null:
		spots = trunks_clear(kit.clearway.clear_plants(spots), chunk.buildings, boxes, out.props)
	if not hospitals.is_empty():
		spots = spots.filter(func(sp: TreeSpot) -> bool: return not HospitalSites.covered(hospitals, sp.position))
	out.spots = spots
	_add_trees(kit, out, spots)
	_add_colliders(out, chunk, spots, kit.prop_colliders, pack_footprints)
	if not dm.solids.is_empty():
		_body(out, "DetailSolids", dm.solids)
	if not dm.slab_faces.is_empty():
		_body(out, "Platforms", dm.slab_faces)
	out.surface_tops = ground.tops
	out.surface_ys = ground.top_ys
	out.surface_tops.append_array(dm.tops)
	out.surface_ys.append_array(dm.top_ys)
	out.rural = out.roads.rural if out.roads != null else chunk.buildings.size() < RoadDetail.RURAL_BUILDINGS
	_trace(cell, "trees_colliders", started)
	out.usec = Time.get_ticks_usec() - started
	return out


## The quick first level of a chunk (G-1155 L0, G-1341; phones): the ground with the roads in their
## final materials (carriageways, verges, lane marks, parks, water; no kerbs, footpaths or road
## furniture), the bridges and flyovers with their colliders, and one box per building footprint (its
## far look: walls in the palette colour and a flat roof) with the wall colliders. The same footprints
## as the full build (fusion, landmarks, overlaps and the clear ways applied), so nothing moves when
## the full build replaces it. `level` is 0; `ChunkStreamer` swaps in `build` when it is ready.
static func build_l0(kit: Kit, cell: Vector2i) -> Build:
	var started := Time.get_ticks_usec()
	var out := Build.new()
	out.level = 0
	out.cell = cell
	out.centre = centre_of(kit.source, cell)
	var chunk := kit.source.read_chunk(cell)
	out.chunk = chunk
	if not chunk.ok():
		out.error = chunk.error
		return out
	var layout := kit.layouts.layout_for(cell)
	var spans := layout.spans_in(cell)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	plan_buildings(kit, cell, chunk, layout, square, kit.source.detail_for(cell))
	_trace(cell, "l0 footprints", started)
	var view := Node3D.new()
	view.name = "Chunk_%d_%d" % [cell.x, cell.y]
	out.view = view
	var water := WaterMeshes.new()
	water.origin = out.centre
	water.polygons = WaterMeshes.gather(chunk.areas, layout.water_in(cell), square)
	var ground := GroundMeshes.new()
	ground.origin = out.centre
	ground.layout = layout
	ground.build(spans, chunk.areas, square, [] as Array[StreetFurniture.KerbRun], water.polygons)
	if not kit.sea.is_empty() and kit.sea_box.intersects(square):
		ground.sea(kit.sea, square)
	var decks := DeckMeshes.new()
	decks.cross_cache = ground.deck_cross
	decks.origin = out.centre
	decks.layout = layout
	decks.clearway = kit.clearway
	for span: CityLayout.RoadSpan in spans:
		decks.add_span(span)
	water.build(square, decks, layout)
	_trace(cell, "l0 ground", started)
	# No lamp light baked in this level (the full build bakes it), so no UV2, like a build without lamps.
	_add_mesh(out, view, "ground", ground.mesh, kit.materials.ground, false, false)
	_add_mesh(out, view, "water", water.mesh, kit.materials.water, false)
	# No city shadows at this level: it is on screen a few seconds, on phones (Low/Medium draw none, G-1261).
	_add_mesh(out, view, "decks", decks.mesh, kit.materials.decks, false)
	for piece in decks.faces:
		if not piece.is_empty():
			_body(out, "Decks", piece)
	var meshes := BuildingMeshes.new()
	meshes.origin = out.centre
	meshes.table = kit.signs if kit.signs != null else SignCategories.shared()
	for b in chunk.buildings:
		if b.outline.size() < 3:
			continue
		meshes.palette = kit.palettes.at(BuildingMeshes.centre_of(b)) if kit.palettes != null else null
		meshes.add_proxy(b)
	_add_mesh(out, view, "proxies", meshes.far, kit.materials.objects, false)
	_add_wall_colliders(out, chunk)
	out.surface_tops = ground.tops
	out.surface_ys = ground.top_ys
	out.rural = chunk.buildings.size() < RoadDetail.RURAL_BUILDINGS
	_trace(cell, "l0 done", started)
	out.usec = Time.get_ticks_usec() - started
	return out


## Building walls as trimesh pieces (from 1 m below ground), as the full build makes them.
static func _add_wall_colliders(out: Build, chunk: ChunkData, packed_footprints: Dictionary[int, PackedVector2Array] = {}) -> void:
	var faces := PackedVector3Array()
	var count := 0
	for bi in chunk.buildings.size():
		var b := chunk.buildings[bi]
		var o: PackedVector2Array = packed_footprints.get(bi, PackedVector2Array())
		var packed := not o.is_empty()
		if not packed:
			o = b.outline
		for i in o.size():
			var a := o[i] if packed else o[i] - out.centre
			var c := o[(i + 1) % o.size()] if packed else o[(i + 1) % o.size()] - out.centre
			var low := -1.0 if b.min_height <= 0.0 else b.min_height
			faces.append_array([Vector3(a.x, low, a.y), Vector3(c.x, b.height, c.y), Vector3(c.x, low, c.y), Vector3(a.x, low, a.y), Vector3(a.x, b.height, a.y), Vector3(c.x, b.height, c.y)])
		count += 1
		if count >= PIECE_BUILDINGS:
			_body(out, "Walls", faces)
			faces = PackedVector3Array()
			count = 0
	for spot in out.shop_spots:
		if spot.kind == &"":
			continue
		var hw := spot.width * 0.5
		var a0 := spot.to_world(-hw, 0.0) - out.centre
		var b0 := spot.to_world(hw, 0.0) - out.centre
		var a1 := spot.to_world(-hw, -spot.depth) - out.centre
		var b1 := spot.to_world(hw, -spot.depth) - out.centre
		var top := OpenFronts.OPENING_TOP
		for edge: Array in [[a0, a1], [a1, b1], [b1, b0]]:
			var p: Vector2 = edge[0]
			var q: Vector2 = edge[1]
			faces.append_array([Vector3(p.x, 0.0, p.y), Vector3(q.x, top, q.y), Vector3(q.x, 0.0, q.y), Vector3(p.x, 0.0, p.y), Vector3(p.x, top, p.y), Vector3(q.x, top, q.y)])
	if not faces.is_empty():
		_body(out, "Walls", faces)


## Bridge name boards and public place name plates of the chunk (G-570 to G-573): frames and posts
## into the objects mesh, post colliders into `solids`, the baked lettering as one mesh in `Near`.
static func _add_name_boards(kit: Kit, out: Build, near: Node3D, layout: CityLayout, square: Rect2, chunk: ChunkData, boxes: Array[Rect2], water: Array[PackedVector2Array], signs: Array[DetailTile.SignSpot], objects: MeshBuilder, solids: PackedVector3Array) -> void:
	var boards := NameBoards.new()
	boards.origin = out.centre
	var bridges := BridgeBoards.for_square(layout, square, RoadNamesTa.shared())
	for b in bridges.boards:
		boards.add_bridge(b, layout, chunk.buildings, boxes, water)
	var table := kit.signs if kit.signs != null else SignCategories.shared()
	var plates := PlacePlates.for_square(signs, square, layout, chunk.buildings, boxes, water, table)
	for p in plates.plates:
		boards.add_plate(p)
	for k in plates.stats:
		out.detail["name_plate_" + k] = plates.stats[k]
	var mesh := boards.build(objects)
	boards.add_solids(solids, out.street_obstacles)
	for k in boards.stats:
		out.detail[k] = boards.stats[k]
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "NameBoards"
	mi.mesh = mesh
	mi.layers = RENDER_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near.add_child(mi)
	out.triangles["name_boards"] = mesh.surface_get_array_len(0) / 2
	out.surfaces += 1


## The chunk's street signage (G-932, G-933): plan, frames into the objects mesh, post colliders
## into `solids`, the art boards and the lettering as one mesh each under `Near`.
static func _add_signage(kit: Kit, out: Build, near: Node3D, layout: CityLayout, square: Rect2, chunk: ChunkData, boxes: Array[Rect2], water: Array[PackedVector2Array], spans: Array, signs: Array[DetailTile.SignSpot], replaced: Dictionary[int, bool], objects: MeshBuilder, solids: PackedVector3Array, decks: DeckMeshes) -> void:
	var started := Time.get_ticks_usec()
	var ctx := SignagePlan.Context.new()
	ctx.poles = out.furniture.poles
	ctx.pier_spots = decks.pier_spots
	ctx.pier_sizes = decks.pier_sizes
	ctx.layout = layout
	ctx.square = square
	ctx.buildings = chunk.buildings
	ctx.boxes = boxes
	ctx.water = water
	ctx.spans = spans
	ctx.shelters = out.furniture.shelters
	ctx.catalog = SignageCatalog.shared()
	ctx.tamil = RoadNamesTa.shared()
	ctx.skip_buildings = replaced
	var atlas := SignageAtlas.shared()
	ctx.header_ta = atlas.header_ta
	ctx.header_en = atlas.header_en
	ctx.flyover_ta = atlas.flyover_ta
	ctx.flyover_en = atlas.flyover_en
	var index := kit.source.index_at(square.get_center()) if kit.source != null else null
	if index != null:
		ctx.districts = index.districts
	var table := kit.signs if kit.signs != null else SignCategories.shared()
	for sg in signs:
		if table.is_public(sg.category):
			ctx.plates.append(sg.position)
	var clear := kit.clearway
	var hospitals := HospitalSites.in_square(kit.hospitals, square.grow(80.0))
	if clear != null or not hospitals.is_empty():
		ctx.blocked = func(p: Vector2) -> bool: return (clear != null and clear.on_rail(p, Clearway.RAIL_HARD, 1.0)) or HospitalSites.covered(hospitals, p, 4.0)
	var plan := SignagePlan.for_chunk(ctx)
	out.signage = plan
	for k in plan.stats:
		out.detail[k] = plan.stats[k]
	if plan.boards.is_empty():
		return
	var m := SignageMeshes.build(plan, out.centre, atlas, objects, solids, out.street_obstacles)
	for k in m.stats:
		out.detail[k] = m.stats[k]
	if m.mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "Signs"
		mi.mesh = m.mesh
		mi.layers = RENDER_LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		near.add_child(mi)
		out.triangles["signage"] = m.mesh.surface_get_array_len(0) / 2
		out.surfaces += 1
	out.detail["usec_signage"] = Time.get_ticks_usec() - started


## Lamp heads of every pole of the chunk (G-316), for the night glow.
static func _collect_lamps(out: Build) -> void:
	var poles: Array[StreetFurniture.Pole] = []
	poles.append_array(out.furniture.poles)
	if out.roads != null:
		poles.append_array(out.roads.poles)
	var fill := 0
	for pole in poles:
		var heads := RoadLamps.heads(pole)
		for h in heads:
			out.lamp_points.append(h)
			out.lamp_tints.append(RoadLamps.tint_of(pole))
		fill += 1 if pole.fill else 0
	out.detail["lamp_fill"] = fill


static func _local3(p: Vector2, centre: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x - centre.x, y, p.y - centre.y)


static func _add_mesh(out: Build, parent: Node3D, layer: String, builder: MeshBuilder, material: Material, shadows: bool, with_uv2: bool = false) -> void:
	var mesh := builder.commit(material, with_uv2)
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = layer.capitalize()
	mi.mesh = mesh
	mi.layers = RENDER_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	out.triangles[layer] = builder.triangle_count()
	out.surfaces += 1


static func _add_pack_buildings(kit: Kit, out: Build, near: Node3D, far: Node3D, pack_near: Dictionary[int, Array], pack_far: MeshBuilder) -> void:
	if kit.building_pack == null or pack_near.is_empty():
		return
	var holder := BuildingPack.Batch.build(kit.building_pack, pack_near, out.centre, kit.focus, kit.materials.landmark, kit.shadows, RENDER_LAYER)
	near.add_child(holder)
	out.surfaces += holder.draw_calls()

	var far_mesh := pack_far.commit(kit.materials.landmark)
	if far_mesh != null:
		var far_mi := MeshInstance3D.new()
		far_mi.name = "PackFar"
		far_mi.mesh = far_mesh
		far_mi.layers = RENDER_LAYER
		far_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.add_child(far_mi)
		out.triangles["pack_far"] = pack_far.triangle_count()


## Wall AC units and rooftop dishes (`buildingFixtures`), invented: AC units only on buildings
## without balconies, between the two middle bays of walls without shops; dishes on flat roofs
## near a corner, all pointing the same way.
static func _fixtures(models: CityModels, into: MeshBuilder, b: Building, plan: BuildingMeshes.Plan, buildings: Array[Building], boxes: Array[Rect2], centre: Vector2) -> void:
	var outline := b.outline
	var frame := BuildingMeshes.frame_of(b)
	var upper_floors := b.floors - 1
	var ac: MeshBuilder = models.props.get(&"ac_unit")
	var dish: MeshBuilder = models.props.get(&"dish")
	if ac != null and not ac.is_empty() and upper_floors > 0 and not plan.balconies and CityHash.unit(b.id, 301) < AC_UNITS:
		var storey := (float(frame["upper_top"]) - float(frame["ground_floor"])) / upper_floors
		for i in outline.size():
			if plan.shop_walls.has(i):
				continue
			var p := outline[i]
			var q := outline[(i + 1) % outline.size()]
			var length := p.distance_to(q)
			var bays := maxi(1, roundi(length / float(frame["bay"])))
			if bays < 2 or length / bays < 1.6:
				continue
			if CityHash.unit(b.id, 310 + i) >= 0.3:
				continue
			var s := float(bays / 2) / bays * length
			var floor_i := floori(CityHash.unit(b.id, 330 + i) * upper_floors)
			var u := (q - p) / length
			var n := Vector2(u.y, -u.x)
			if StreetFurniture.in_building(buildings, boxes, p + u * s + n * 0.6, 0.0):
				continue
			var at := p + u * s + n * 0.02
			CityModels.place(into, ac, _local3(at, centre, float(frame["ground_floor"]) + floor_i * storey + AC_ABOVE_FLOOR), atan2(n.x, n.y))
	if dish != null and not dish.is_empty() and not frame["tiled"] and outline.size() >= 3 and CityHash.unit(b.id, 302) < DISHES:
		var c := Vector2.ZERO
		for p in outline:
			c += p
		c /= outline.size()
		var corner := outline[floori(CityHash.unit(b.id, 303) * outline.size())]
		var d := corner.distance_to(c)
		if d > 3.5:
			var at := corner + (c - corner) * (1.3 / d)
			if StreetFurniture.point_in_polygon(at, outline):
				CityModels.place(into, dish, _local3(at, centre, float(frame["roof_y"])), (CityHash.unit(b.id, 304) - 0.5) * 0.4)


## Trees that can stand where they are (G-151, G-152): not in the water and not through a deck
## (avenue trees were planted along roads that turn out to be flyovers and bridges).
static func standing_trees(all: Array[WorldTree], water: Array[PackedVector2Array], layout: CityLayout) -> Array[WorldTree]:
	var out: Array[WorldTree] = []
	for t in all:
		if not water.is_empty() and WaterMeshes.inside_any(t.position, water, -1):
			continue
		var blocked := [false]
		layout.segments_near(t.position, 20.0, func(ri: int, i: int) -> bool:
			var road := layout.roads[ri]
			if not road.is_raised():
				return false
			var a := road.points[i]
			var ab := road.points[i + 1] - a
			var len2 := ab.length_squared()
			var u := 0.0 if len2 < 1e-9 else clampf((t.position - a).dot(ab) / len2, 0.0, 1.0)
			var reach := road.width / 2.0 + 2.5
			if (a + ab * u).distance_squared_to(t.position) < reach * reach and road.height_at(i, u) > 1.0:
				blocked[0] = true
			return blocked[0])
		if not blocked[0]:
			out.append(t)
	return out


## The plants whose trunk does not stand well into a building's wall or a street prop (the plan only
## asks whether the trunk's middle is inside: a thick one half out of its wall passed).
static func trunks_clear(spots: Array[TreeSpot], buildings: Array[Building], boxes: Array[Rect2], props: Array[StreetProps.Prop]) -> Array[TreeSpot]:
	return spots.filter(func(t: TreeSpot) -> bool:
		if not TreeSpecies.solid(t.species):
			return true
		var r := maxf(0.22, TreeSpecies.number(t.species, "trunk") * t.scale * 0.9)
		var p := t.position
		var trunk := PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)])
		var box := Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0)
		var most := box.get_area() * 0.2
		for k in buildings.size():
			if boxes[k].intersects(box) and buildings[k].min_height < 4.0 and Clearway.overlap_area(trunk, buildings[k].outline) > most:
				return false
		for prop in props:
			if prop.position.distance_squared_to(p) < 9.0:
				var c := StreetProps.corners(prop)
				if Clearway.overlap_area(trunk, PackedVector2Array([c[0], c[1], c[3], c[2]])) > most * 0.5:
					return false
		return true)


## The chunk's plants as one `TreeBatch` (G-384): per species three MultiMeshes, sorted to a LOD by
## distance. `triangles["trees"]` and `["palms"]` are the LOD 0 triangles of the chunk's trees and
## palms (the budget of the nearest ring); `detail["tree_species"]` and `["tree_instances"]` count.
static func _add_trees(kit: Kit, out: Build, spots: Array[TreeSpot]) -> void:
	if kit.trees == null or spots.is_empty():
		return
	var batch := TreeBatch.build(kit.trees, spots, out.centre, kit.focus)
	out.view.add_child(batch)
	out.tree_batch = batch
	var trees_tris := 0
	var palm_tris := 0
	for g in batch.groups:
		var tris := batch.triangles_of(g)
		if TreeSpecies.kind_of(g.species) == TreeSpecies.PALM:
			palm_tris += tris[0] * g.count
		else:
			trees_tris += tris[0] * g.count
	out.triangles["trees"] = trees_tris
	out.triangles["palms"] = palm_tris
	out.detail["tree_species"] = batch.species_counts().size()
	var worn := 0
	for n: int in batch.model_counts().values():
		worn += n
	out.detail["tree_models"] = worn
	out.detail["tree_instances"] = spots.size()


## Building walls (from 1 m below ground, so nothing slips under) as trimesh pieces, and closed
## boxes for trees, poles, shelters and props (`chunkSolids`, `furnitureSolids`, `propSolids`).
static func _add_colliders(out: Build, chunk: ChunkData, trees: Array[TreeSpot], more: bool = true, packed_footprints: Dictionary[int, PackedVector2Array] = {}) -> void:
	_add_wall_colliders(out, chunk, packed_footprints)
	var solids := PackedVector3Array()
	var tree_faces := PackedVector3Array()
	for t in trees:
		if not TreeSpecies.solid(t.species):
			var bush := TreeSpecies.bush_half(t.species) * t.scale
			# Only a bush the preset draws (a thinned-out one is not there to walk round).
			if bush > 0.0 and t.rank < TreeQuality.kept(t.species):
				var up := TreeSpecies.number(t.species, "height") * t.scale * 0.5
				solid_box(tree_faces, Vector3(t.position.x - out.centre.x, t.height + up, t.position.y - out.centre.y), Vector3(bush, up, bush), 0.0)
				out.street_obstacles.append(Vector3(t.position.x, t.position.y, bush + 0.15))
			continue
		var r := maxf(0.22, TreeSpecies.number(t.species, "trunk") * t.scale * 0.9)
		solid_box(tree_faces, Vector3(t.position.x - out.centre.x, 2.75, t.position.y - out.centre.y), Vector3(r, 2.75, r), 0.0)
		out.street_obstacles.append(Vector3(t.position.x, t.position.y, r + 0.15))
	if not tree_faces.is_empty():
		_body(out, "Trees", tree_faces)
	var all_poles: Array[StreetFurniture.Pole] = out.furniture.poles.duplicate()
	if out.roads != null:
		all_poles.append_array(out.roads.poles)
	# The lamp heads in `lamp_points` follow the same order (`_collect_lamps`).
	var lamp_at := 0
	for p in all_poles:
		# The concrete block at the pole's foot (G-1450): wider than the pole's own box.
		var foot: Vector3 = Knockables.FEET.get(p.kind, Vector3.ZERO) if more else Vector3.ZERO
		var pr := maxf(StreetFurniture.POLE_HALF, foot.x) + 0.12
		out.street_obstacles.append(Vector3(p.position.x, p.position.y, pr))
		var h := StreetFurniture.POLE_HEIGHT / 2.0
		var half := Vector3(StreetFurniture.POLE_HALF + 0.02, h, StreetFurniture.POLE_HALF + 0.02)
		var heads := RoadLamps.heads(p).size()
		if Knockables.knockable(p.kind) and out.drawn.has(p):
			# A pole that falls when hit hard (G-991): a box of its own, not the chunk's trimesh.
			var r: Vector2i = out.drawn[p]
			out.street = Knockables.add(out.street, out.knocks, p.kind, null, _local3(p.position, out.centre), half, p.yaw, r.x, r.y, lamp_at, heads, foot)
		else:
			if more and p.kind == &"mast":
				half = Vector3(0.24, 12.0, 0.24)
			solid_box(solids, _local3(p.position, out.centre, half.y), half, p.yaw)
			if foot != Vector3.ZERO:
				solid_box(solids, _local3(p.position, out.centre, foot.y), foot, p.yaw)
		lamp_at += heads
	for s in out.furniture.shelters:
		var basis := Basis(Vector3.UP, s.yaw)
		var c := _local3(s.position, out.centre)
		solid_box(solids, c + basis * Vector3(0, 1.2, StreetFurniture.SHELTER_DEPTH / 2.0 - 0.08), Vector3(StreetFurniture.SHELTER_WIDTH / 2.0, 1.2, 0.08), s.yaw)
		for side: float in [-1.0, 1.0]:
			solid_box(solids, c + basis * Vector3(side * (StreetFurniture.SHELTER_WIDTH / 2.0 - 0.1), 1.25, -StreetFurniture.SHELTER_DEPTH / 2.0 + 0.1), Vector3(0.08, 1.25, 0.08), s.yaw)
		if more:
			shelter_solids(solids, c, s.yaw)
	for p in out.props:
		var size: Vector3 = StreetProps.SIZE[p.kind]
		var half := Vector3(size.x, size.z / 2.0, size.y)
		if Knockables.knockable(p.kind) and out.drawn.has(p):
			var r: Vector2i = out.drawn[p]
			out.street = Knockables.add(out.street, out.knocks, p.kind, null, _local3(p.position, out.centre), half, p.yaw, r.x, r.y)
		else:
			solid_box(solids, _local3(p.position, out.centre, size.z / 2.0), half, p.yaw)
	if out.roads != null:
		var standing: Array[RoadDetail.Post] = []
		for post in out.roads.chevrons:
			if out.drawn.has(post):
				var r: Vector2i = out.drawn[post]
				out.street = Knockables.add(out.street, out.knocks, &"chevron", null, _local3(post.position, out.centre), Vector3(0.1, 0.95, 0.1), post.yaw, r.x, r.y)
			else:
				standing.append(post)
		barrier_solids(solids, out.roads.barriers, standing, out.centre)
	if not solids.is_empty():
		_body(out, "Solids", solids)
	if out.street != null:
		out.street.set_meta(&"cell", out.cell)
		out.bodies.append(out.street)


## Height of the rural crash barrier's collider (the beam's top, `RoadObjects.barriers`).
const BARRIER_TOP := 0.78
## Half sizes of the kilometre stone (`RoadModels.stone`) and the tree guard's cage (`RoadModels.guard`).
const STONE_HALF := Vector3(0.17, 0.36, 0.08)
const GUARD_HALF := Vector3(0.48, 0.55, 0.48)


## What a bus shelter had drawn without a collider (G-1450, `CityModels._build_shelter`): the two
## frosted side screens, the slatted bench and the litter bin at its end. `c` is the shelter's
## chunk-local foot, `yaw` its turn; the model's open front faces -Z.
static func shelter_solids(faces: PackedVector3Array, c: Vector3, yaw: float) -> void:
	var w := StreetFurniture.SHELTER_WIDTH / 2.0
	var d := StreetFurniture.SHELTER_DEPTH / 2.0
	var h := StreetFurniture.SHELTER_HEIGHT
	var basis := Basis(Vector3.UP, yaw)
	for x: float in [-w + 0.08, w - 0.08]:
		var z0 := -0.05
		var z1 := d - 0.12
		solid_box(faces, c + basis * Vector3(x, h / 2.0, (z0 + z1) / 2.0), Vector3(0.03, h / 2.0 - 0.45, (z1 - z0) / 2.0), yaw)
	solid_box(faces, c + basis * Vector3(0.0, 0.235, d - 0.36), Vector3(w - 0.45, 0.235, 0.2), yaw)
	solid_box(faces, c + basis * Vector3(-w - 0.55, 0.375, 0.0), Vector3(0.2, 0.375, 0.2), yaw)


## The median railings are solid (G-1450): a wall quad along each railed median's middle line, as
## drawn by `RoadObjects.railings`, from below the road to the posts' top.
static func railing_solids(faces: PackedVector3Array, medians: Array[StreetFurniture.KerbRun], centre: Vector2) -> void:
	for run in medians:
		if not RoadObjects.railed(run) or run.inner.size() < 2:
			continue
		for i in run.inner.size() - 1:
			var a := (run.inner[i] + run.outer[i]) / 2.0 - centre
			var b := (run.inner[i + 1] + run.outer[i + 1]) / 2.0 - centre
			if a.distance_squared_to(b) < 0.0025:
				continue
			var a0 := Vector3(a.x, -0.3, a.y)
			var b0 := Vector3(b.x, -0.3, b.y)
			var a1 := Vector3(a.x, RoadObjects.RAIL_POST_TOP, a.y)
			var b1 := Vector3(b.x, RoadObjects.RAIL_POST_TOP, b.y)
			faces.append_array([a0, b1, b0, a0, a1, b1])


## Crash barriers and chevron posts are solid (G-643; docs/roads.md listed "no barrier or chevron
## collider"): a wall quad along each barrier run's inner line from below the road to the beam's
## top (the body collides with both faces), a thin box round each chevron post.
static func barrier_solids(faces: PackedVector3Array, barriers: Array[StreetFurniture.KerbRun], chevrons: Array[RoadDetail.Post], centre: Vector2) -> void:
	for run in barriers:
		for i in run.inner.size() - 1:
			var a := run.inner[i] - centre
			var b := run.inner[i + 1] - centre
			if a.distance_squared_to(b) < 0.0025:
				continue
			var a0 := Vector3(a.x, -0.3, a.y)
			var b0 := Vector3(b.x, -0.3, b.y)
			var a1 := Vector3(a.x, BARRIER_TOP, a.y)
			var b1 := Vector3(b.x, BARRIER_TOP, b.y)
			faces.append_array([a0, b1, b0, a0, a1, b1])
	for post in chevrons:
		solid_box(faces, _local3(post.position, centre, 0.95), Vector3(0.1, 0.95, 0.1), post.yaw)


## A closed box as 12 triangles, half-sizes `half`, turned by yaw about +Y.
static func solid_box(faces: PackedVector3Array, centre: Vector3, half: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var c: Array[Vector3] = []
	for i in 8:
		var v := Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z if i & 4 else -half.z)
		c.append(centre + basis * v)
	for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		faces.append_array([c[q[0]], c[q[1]], c[q[2]], c[q[0]], c[q[2]], c[q[3]]])


## Most triangles in one collider body (G-257): Jolt builds a mesh shape when its body enters the
## world, on the main thread, and one chunk's boxes for trees, poles and props (or its barriers)
## in a single trimesh took up to 33 ms to add. A multiple of 12 (a box) and of 2 (a wall quad).
const MAX_BODY_TRIANGLES := 1200


static func _body(out: Build, label: String, faces: PackedVector3Array) -> void:
	var limit := MAX_BODY_TRIANGLES * 3
	if faces.size() > limit:
		for start in range(0, faces.size(), limit):
			_body(out, label, faces.slice(start, mini(start + limit, faces.size())))
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.name = "%s%d" % [label, out.bodies.size()]
	if label == "Trees":
		body.add_to_group(&"tree_collider")
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	out.bodies.append(body)
	out.triangles["collider"] = out.triangles.get("collider", 0) + faces.size() / 3



## Fills the buildings of a chunk with what `detail.bin` maps (G-190): wall and roof colours,
## materials, the sign category; hides a building that is only the outline of its parts and adds
## the parts (`building:part`, drawn from their `min_height` up). Where the area palette has
## storey weights, houses whose height OSM does not map take them (estimated).
static func apply_detail(chunk: ChunkData, cell: Vector2i, detail: DetailTile, palettes: AreaPalettes, table: SignCategories) -> void:
	var kept: Array[Building] = []
	for b in chunk.buildings:
		var palette: AreaPalettes.Palette = palettes.at(BuildingMeshes.centre_of(b)) if palettes != null else null
		if palette != null and palette.id != "default" and palette.has_storeys() and b.kind == &"house" and b.height_from == &"estimated":
			b.floors = palette.pick_storeys(CityHash.unit(b.id, 71))
			b.height = b.floors * BuildingMeshes.FLOOR_HEIGHT + BuildingMeshes.PARAPET
		if detail != null:
			var info: DetailTile.BuildingInfo = detail.buildings.get(b.id)
			if info != null:
				if info.is_parts_host():
					continue
				if info.has_wall_colour():
					b.color_hex = info.wall
					b.wall_mapped = true
				if info.has_roof_colour():
					b.detail_roof = info.roof
				b.detail_material = info.material
				b.detail_roof_material = info.roof_material
				b.detail_category = info.category
				b.detail_shop = info.category > 0 and (table == null or not table.is_public(info.category))
		kept.append(b)
	if detail != null:
		for part in detail.parts_in(cell):
			var area: AreaPalettes.Palette = palettes.at(BuildingMeshes.centre_of(part)) if palettes != null else null
			if not part.wall_mapped and area != null and area.id != "default" and not area.walls.is_empty():
				part.color_hex = area.walls[floori(CityHash.unit(part.id, 7) * area.walls.size())]
			kept.append(part)
	chunk.buildings = kept


## Mapped objects (street lamps, bus platforms) of a cell and its eight neighbours.
static func _objects_near(source: WorldSource, cell: Vector2i) -> Array[DetailTile.ObjectSpot]:
	var out: Array[DetailTile.ObjectSpot] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			var t := source.detail_for(c)
			if t != null:
				for o in t.objects_in(c):
					if o.kind == &"street_lamp" or o.kind == &"bus_platform":
						out.append(o)
	return out


static func _signs_near(source: WorldSource, cell: Vector2i) -> Array[DetailTile.SignSpot]:
	var out: Array[DetailTile.SignSpot] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			var t := source.detail_for(c)
			if t != null:
				out.append_array(t.signs_in(c))
	return out


## Barrier and platform lines touching a cell.
static func _lines_near(source: WorldSource, cell: Vector2i, _size: float) -> Array[DetailTile.LineFeature]:
	var t := source.detail_for(cell)
	return t.lines_in(cell) if t != null else ([] as Array[DetailTile.LineFeature])


## Mapped street lamps replace the generated poles within LAMP_CLEAR of them (G-191).
const LAMP_CLEAR := 14.0

static func use_mapped_lamps(furniture: StreetFurniture.Result, objects: Array[DetailTile.ObjectSpot], layout: CityLayout, square: Rect2) -> void:
	var lamps: Array[Vector2] = []
	for o in objects:
		if o.kind == &"street_lamp":
			lamps.append(o.position)
	if lamps.is_empty():
		return
	var kept: Array[StreetFurniture.Pole] = []
	for pole in furniture.poles:
		var near := false
		for l in lamps:
			near = near or l.distance_to(pole.position) < LAMP_CLEAR
		if not near:
			kept.append(pole)
	for l in lamps:
		if not square.has_point(l):
			continue
		var hit := layout.nearest_road_point(l, false)
		if hit.is_empty() or float(hit["distance"]) > 30.0:
			continue
		var road: Road = layout.roads[int(hit["road_index"])]
		if road.is_raised():
			continue
		# A lamp mapped in a carriageway (on the way itself, or beside a road whose width is a
		# guess) moves out to that road's pole line; one that then stands in another road is left
		# out. A lamp on a raised median stays (G-700).
		var at: Vector2 = hit["point"]
		var in_median := StreetFurniture.has_median(road) and at.distance_to(l) < StreetFurniture.MEDIAN_HALF + 0.3
		if not in_median and layout.on_carriageway(l, 0.3):
			var away := l - at
			if away.length() < 0.05:
				var heading: float = hit["heading"]
				away = Vector2(-cos(heading), sin(heading))
			l = at + away.normalized() * (road.width / 2.0 + StreetFurniture.POLE_SETBACK)
			if layout.on_carriageway(l, 0.3):
				continue
		var pole := StreetFurniture.Pole.new()
		pole.position = l
		pole.yaw = StreetFurniture.facing((hit["point"] as Vector2) - l)
		pole.road_id = road.id
		kept.append(pole)
	furniture.poles = kept


## A shelter at a mapped bus platform (`public_transport=platform`) that has none within 20 m.
static func add_platform_shelters(furniture: StreetFurniture.Result, objects: Array[DetailTile.ObjectSpot], layout: CityLayout, chunk: ChunkData, square: Rect2) -> void:
	var boxes := StreetFurniture.building_boxes(chunk.buildings)
	for o in objects:
		if o.kind != &"bus_platform" or not square.has_point(o.position):
			continue
		var covered := false
		for s in furniture.shelters:
			covered = covered or s.position.distance_to(o.position) < 20.0
		if covered:
			continue
		var place := Place.new()
		place.position = o.position
		place.kind = &"bus_stop"
		var shelter := StreetFurniture.place_shelter(layout, place)
		if shelter != null and not StreetFurniture.in_building(chunk.buildings, boxes, shelter.position, 0.5):
			furniture.shelters.append(shelter)
