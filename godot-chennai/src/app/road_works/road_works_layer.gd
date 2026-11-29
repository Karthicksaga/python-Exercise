class_name RoadWorksLayer
extends Node
## Road works in the streamed city (G-635 to G-639): the sites of `RoadWorks` in the shown chunks,
## drawn by `WorksModels` (three draw calls a site), solid to the player, with people at work and
## blinking lamps at night, and the closed lanes and pavements handed to the traffic and walkers
## (`RoadClosures`, between the AI's steps).
##
## - A chunk shown: its site is planned on a worker (`RoadWorks.for_chunk`, from the chunk's layout,
##   the peace zones and the chunk's buildings); the heights of its road and footpath are read on
##   the main thread from the drawn ground; its meshes are built on a worker; then one node joins
##   the scene (in `WorldOrigin.GROUP`). A chunk hidden: its site goes.
## - People: the nearest sites within FIGURE_REACH get figures of the cast in work poses (adults
##   only: construction workers, a plumber, an electrician, a sanitation worker, a guard), at most
##   FIGURES_MAX, one made per check. Fewer at night (a digger and a watchman on a lane site, the
##   watchman alone on a footpath site). Tools are three MultiMeshes for every site.
## - Barriers and cones: the owner-approved RDF1 models (G-640, `assets/props/road_works/`, loaded on
##   a worker before the first site is built) as one MultiMesh per kind and level of detail a site,
##   switched by distance (`PROP_LOD_M`): a lane site draws 3 + 3 calls at any distance, a footpath
##   site 3 + 2. A kind whose files are missing is drawn as its scripted shape in the body.
## - Night: each site's work flood light (`WorksModels.Built.floods`) joins the street lights
##   (`lamps_to`, G-644): it glows with them (no draw call of its own) and the nearest lamps of all
##   get the few real lights; its pool of light lies on the ground under the head (`flood_grounds`).
## - Parking spots: no site is planned within SPOT_KEEP of one (`spot_zones`), so the missions' own
##   vehicles and the taxis keep their places; the two rules below only catch what is left.
## - Parked vehicles (`parked`): none is parked in a planned site's closed band or lead-in, and those
##   parked there before the site was planned are taken away (`ParkedVehicles.evict_closed`).
## Holds no gameplay.

const FIGURE_REACH := 70.0
const FIGURES_MAX := 10
## Work poses (and tools) only on figures this near and in view (they are advanced every frame).
const POSE_REACH := 28.0
const CHECK_EVERY := 0.25
const NIGHT_FROM := 19.5
const NIGHT_TO := 6.0
## The RDF1 barrier set (CC BY 4.0, "Road Barrier Collection" by Miguel Teixeira; G-640): each kind's
## levels of detail, nearest first, and where each level ends (metres from the camera; the last one
## ends with the site's view, VIEW_END). The crowd rail has no far level (its manifest): its middle
## one is kept to the end.
const PROP_DIR := "res://assets/props/road_works/"
const PROP_FILES: Dictionary[StringName, Array] = {
	&"cone": ["traffic_cone.glb", "traffic_cone_lod1.glb", "traffic_cone_lod2.glb"],
	&"concrete": ["barrier_concrete.glb", "barrier_concrete_lod1.glb", "barrier_concrete_lod2.glb"],
	&"sawhorse": ["barrier_sawhorse.glb", "barrier_sawhorse_lod1.glb", "barrier_sawhorse_lod2.glb"],
	&"rail": ["barrier_crowd_rail.glb", "barrier_crowd_rail_lod1.glb"],
}
const PROP_LOD_M: Array[float] = [20.0, 80.0]
const VIEW_END := 260.0
## Who plays each role (cast ids; the first one present is used, by the site's hash).
const CAST: Dictionary[StringName, Array] = {
	&"dig": ["construction-worker", "plumber", "electrician"],
	&"carry": ["sanitation-worker-f", "construction-worker"],
	&"flag": ["construction-worker", "electrician"],
	&"watch": ["security-guard", "plumber", "facility-staff"],
}

var world: CityWorld
var life: CityLife = null
var pool: PeoplePool = null
## Circles with no works, Vector3(x, z, radius) world metres (the peace zones).
var keep_out: PackedVector3Array = PackedVector3Array()
var active: bool = true
## Hour override for tests and screenshots (-1: the game clock through `life`).
var hour_override: float = -1.0
## Site id -> site, view and built geometry, for the shown chunks.
var sites: Dictionary[int, RoadWorks.Site] = {}
var views: Dictionary[int, Node3D] = {}
var builts: Dictionary[int, WorksModels.Built] = {}
## Site id -> its figures (one slot per worker of the site; null when none).
var figures: Dictionary[int, Array] = {}
var stats: Dictionary = {"planned": 0, "shown": 0, "figures": 0, "closures_set": 0}
var closures: RoadClosures = RoadClosures.new()

var body_material: StandardMaterial3D
var sign_material: StandardMaterial3D
var lamp_material: ShaderMaterial
var _sign_task: BackgroundTask = null
var _plans: Dictionary[Vector2i, BackgroundTask] = {}
var _builds: Dictionary[int, BackgroundTask] = {}
var _by_cell: Dictionary[Vector2i, PackedInt64Array] = {}
var _closures_dirty := false
var _check := 0.0
var _clock := 0.0
var _tools: Array[MultiMeshInstance3D] = []
## Kind -> its meshes, nearest level first (only kinds whose every file loaded).
var prop_meshes: Dictionary[StringName, Array] = {}
## Off: every piece is a scripted shape (tests, or to compare).
var use_models: bool = true
var _prop_loads: PackedStringArray = PackedStringArray()
var _props_ready := false
## The street lights that glow the sites' work flood lights at night and give the nearest a real
## light (G-644; null: the floods are not lit, as in the unit tests).
var lamps_to: EnvironmentWiring = null
## Halogen work light: warmer and whiter than the sodium street lamps.
const FLOOD_TINT := Color(1.0, 0.87, 0.66)
const FLOOD_KEY := &"road_works"
## A work light's real light is this many times a street lamp's and falls off more gently
## (attenuation FLOOD_FALLOFF, not the street lamps' 2.2): it is there to light the hut's front and
## the works round it, 1 to 4 m from the head (with 2.2 they got a tenth of its energy and stayed
## black while the tree over the head lit up).
const FLOOD_GAIN := 3.0
const FLOOD_FALLOFF := 1.0
var _floods_dirty := false
## The city's parked vehicles: none is parked in a site's closed band or lead-in, and one parked
## there before its site was planned is taken away (null: none to keep out, as in the unit tests).
var parked: ParkedVehicles = null
var _evict := false
## No works are planned this near a parking spot (metres): the parked vehicles are authored (the
## missions' own, the taxis at the stations), the works are invented, so the works go elsewhere.
const SPOT_KEEP := 8.0


static func make(city: CityWorld, street: CityLife, people: PeoplePool) -> RoadWorksLayer:
	var l := RoadWorksLayer.new()
	l.name = "RoadWorksLayer"
	l.world = city
	l.life = street
	l.pool = people
	return l


## The peace zones' circles (no works inside them).
static func zones_of(peace: PeaceZones) -> PackedVector3Array:
	var out := PackedVector3Array()
	if peace == null:
		return out
	for z in peace.zones:
		out.append(Vector3(z.centre.x, z.centre.y, z.radius + 20.0))
	return out


## Circles round the parking spots inside `within`, like `keep_out`: at a spot's kerb point once it
## is resolved, else at the point it was given (spots off the map have none).
static func spot_zones(spots: Array[ParkingSpots.Spot], within: Rect2 = Rect2()) -> PackedVector3Array:
	var out := PackedVector3Array()
	for sp in spots:
		if sp.state == &"off_map":
			continue
		var p := sp.point if sp.state == &"ready" else sp.near
		if within.has_area() and not within.has_point(p):
			continue
		out.append(Vector3(p.x, p.y, SPOT_KEEP))
	return out


## Sign texts in both languages (road signs carry both, whatever the player's language).
static func sign_texts() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for k in WorksModels.SIGNS:
		var key := "works.sign.%s" % k
		out.append(PackedStringArray([Tr.lang(key, "ta"), Tr.lang(key, "en")]))
	return out


func _ready() -> void:
	body_material = StandardMaterial3D.new()
	body_material.vertex_color_use_as_albedo = true
	body_material.roughness = 0.9
	body_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	sign_material = StandardMaterial3D.new()
	sign_material.roughness = 0.6
	sign_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	sign_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lamp_material = ShaderMaterial.new()
	lamp_material.shader = load("res://src/game_engine/road_works/works_lamp.gdshader") as Shader
	var texts := sign_texts()
	_sign_task = BackgroundTask.start(func() -> Image: return WorksModels.sign_image(texts))
	for mb: MeshBuilder in [WorksModels.shovel(), WorksModels.basin(), WorksModels.flag()]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mb.commit(body_material)
		mm.instance_count = FIGURES_MAX
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Tool instances repack dynamically per frustum in _process: disable physics interpolation.
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_tools.append(mi)
	if use_models:
		for kind: StringName in PROP_FILES:
			for f: String in PROP_FILES[kind]:
				var path := PROP_DIR + f
				if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
					_prop_loads.append(path)
	_props_ready = _prop_loads.is_empty()
	if parked != null:
		parked.keep_clear = closed_footprint
	world.streamer.chunk_shown.connect(_on_chunk_shown)
	world.streamer.chunk_hidden.connect(_on_chunk_hidden)
	if life != null:
		life.between_steps.connect(_between_steps)
	for cell in world.streamer.shown_cells():
		_on_chunk_shown(cell)


## Loading work: the sites of the chunks round the start in place (game time, bounded). Returns ""
## or what went wrong.
func prepare() -> String:
	if pool != null:
		var ids := PackedStringArray()
		for role: StringName in CAST:
			for id: String in CAST[role]:
				if not ids.has(id) and pool.manifest.model_path(id) != "" and not bool(pool.manifest.entry(id).get("child", false)):
					ids.append(id)
		var error := await pool.prepare(ids)
		if error != "":
			return error
	for i in 60 * 30:
		_collect()
		if _plans.is_empty() and _builds.is_empty() and _sign_task == null:
			return ""
		await get_tree().process_frame
	return ""


func hour() -> float:
	if hour_override >= 0.0:
		return hour_override
	return life.hour() if life != null else GameLoop.clock.hour


func is_night() -> bool:
	var h := hour()
	return h >= NIGHT_FROM or h < NIGHT_TO


func _on_chunk_shown(cell: Vector2i) -> void:
	if _plans.has(cell) or _by_cell.has(cell):
		return
	var layout := world.layouts.layout_for(cell)
	if layout == null:
		return
	var size := layout.chunk_size
	var square := Rect2(world.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var zones := keep_out
	if parked != null and is_instance_valid(parked):
		# A new array: `keep_out` itself stays as it was given.
		zones = keep_out + spot_zones(parked.spots, square.grow(SPOT_KEEP + 60.0))
	var solid := Callable()
	var b := world.streamer.build_of(cell)
	if b != null and b.chunk != null:
		var buildings := b.chunk.buildings
		var boxes := StreetFurniture.building_boxes(buildings)
		solid = func(p: Vector2) -> bool: return StreetFurniture.in_building(buildings, boxes, p, 0.3)
	_plans[cell] = BackgroundTask.start(func() -> Array: return RoadWorks.for_chunk(layout, cell, square, zones, solid))


func _on_chunk_hidden(cell: Vector2i) -> void:
	if _plans.has(cell):
		_plans[cell].result()
		_plans.erase(cell)
	if not _by_cell.has(cell):
		return
	for id in _by_cell[cell]:
		_drop_site(id)
	_by_cell.erase(cell)
	_closures_dirty = true


func _drop_site(id: int) -> void:
	if _builds.has(id):
		_builds[id].result()
		_builds.erase(id)
	for f: Variant in figures.get(id, []):
		if f is PersonView:
			(f as PersonView).queue_free()
	figures.erase(id)
	if views.has(id):
		views[id].queue_free()
		views.erase(id)
	builts.erase(id)
	sites.erase(id)
	_floods_dirty = true


## Finished worker tasks: planned sites get their heights read and their meshes built; built sites
## join the scene.
func _collect() -> void:
	if _sign_task != null and _sign_task.is_done():
		var img := _sign_task.result() as Image
		_sign_task = null
		if img != null:
			sign_material.albedo_texture = ImageTexture.create_from_image(img)
	if not _props_ready:
		_collect_props()
		if not _props_ready:
			return
	for cell: Vector2i in _plans.keys():
		var task: BackgroundTask = _plans[cell]
		if not task.is_done():
			continue
		_plans.erase(cell)
		var planned: Array = task.result()
		var ids := PackedInt64Array()
		for s: RoadWorks.Site in planned:
			if sites.has(s.id):
				continue
			if on_a_spot(s):
				# Its spot was resolved while the site was being planned: the vehicle keeps it.
				stats["yielded"] = int(stats.get("yielded", 0)) + 1
				continue
			sites[s.id] = s
			ids.append(s.id)
			stats["planned"] = int(stats["planned"]) + 1
			_evict = true
			var lift := _path_lift(s)
			_builds[s.id] = BackgroundTask.start(_build.bind(s, lift, body_material, sign_material, lamp_material, model_kinds()))
		_by_cell[cell] = ids
		_closures_dirty = true
	if _evict:
		_evict = false
		if parked != null and is_instance_valid(parked):
			stats["parked_evicted"] = int(stats.get("parked_evicted", 0)) + parked.evict_closed()
	for id: int in _builds.keys():
		var t: BackgroundTask = _builds[id]
		if not t.is_done():
			continue
		_builds.erase(id)
		var r: Array = t.result()
		if sites.has(id):
			_show(sites[id], r)


## The RDF1 models once all have loaded (or failed: that kind stays scripted).
func _collect_props() -> void:
	for path in _prop_loads:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	for kind: StringName in PROP_FILES:
		var meshes: Array[Mesh] = []
		for f: String in PROP_FILES[kind]:
			var path := PROP_DIR + f
			var mesh: Mesh = null
			if _prop_loads.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				mesh = mesh_of(ResourceLoader.load_threaded_get(path) as PackedScene)
			if mesh == null:
				meshes.clear()
				break
			meshes.append(mesh)
		if not meshes.is_empty():
			prop_meshes[kind] = meshes
	_prop_loads.clear()
	_props_ready = true


## The first mesh of a model's scene (the RDF1 files hold one mesh at the origin, unscaled).
static func mesh_of(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found == null:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			found = (n as MeshInstance3D).mesh
		stack.append_array(n.get_children())
	root.free()
	return found


## The RDF1 kinds this layer draws (the others are scripted shapes).
func model_kinds() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in prop_meshes:
		out.append(k)
	return out


## Whether a vehicle footprint (world centre, heading, half width and length) stands in a planned
## site's closed band or its lead-in (`ParkedVehicles.keep_clear`).
func closed_footprint(at: Vector2, heading: float, half: Vector2) -> bool:
	for id: int in sites:
		var s := sites[id]
		if s.centre.distance_to(at) <= s.length / 2.0 + RoadWorks.TAPER + s.band.y + half.length() + 4.0 and s.overlaps(at, heading, half):
			return true
	return false


## Whether a resolved parking spot's vehicle would stand in the site's closed band or lead-in.
func on_a_spot(s: RoadWorks.Site) -> bool:
	if parked == null or not is_instance_valid(parked):
		return false
	for sp in parked.spots:
		if sp.state != &"ready" or s.centre.distance_to(sp.point) > s.length / 2.0 + RoadWorks.TAPER + s.band.y + 12.0:
			continue
		var v := VehicleCatalog.variant(sp.variant)
		if v == null or v.type == null:
			continue
		var half := v.type.spec.half_extents
		if s.overlaps(sp.point, sp.yaw, Vector2(half.x, half.z)):
			return true
	return false


## How much higher the footpath (or verge) beside a site is than its carriageway, metres.
func _path_lift(s: RoadWorks.Site) -> float:
	if world.drawn_ground == null:
		return 0.06
	var road := world.drawn_ground.height_at(s.point(0.0, s.half_width - 1.0), 0.0)
	var path := world.drawn_ground.height_at(s.point(0.0, s.half_width + 1.2), 0.0)
	return clampf(path - road, 0.0, 0.2)


## Worker: a site's geometry and its three meshes.
static func _build(s: RoadWorks.Site, lift: float, body: Material, signs: Material, lamps: Material, models: Array[StringName] = []) -> Array:
	var b := WorksModels.build(s, lift, models)
	return [b, b.body.commit(body), b.signs.commit(signs), b.lamps.commit(lamps)]


func _show(s: RoadWorks.Site, r: Array) -> void:
	var b := r[0] as WorksModels.Built
	var node := Node3D.new()
	node.name = "Works_%d" % s.id
	var y := 0.0
	if world.drawn_ground != null:
		y = world.drawn_ground.height_at(s.point(0.0, s.half_width - 1.0), 0.0)
	node.position = WorldOrigin.to_scene(s.centre, y)
	node.rotation.y = s.yaw()
	var labels: Array[String] = ["Body", "Signs", "Lamps"]
	for k in 3:
		var mesh := r[k + 1] as ArrayMesh
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = labels[k]
		mi.mesh = mesh
		mi.visibility_range_end = VIEW_END
		if k == 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	add_props(node, b, prop_meshes)
	var body := StaticBody3D.new()
	body.name = "Solids"
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	for solid: Array in b.solids:
		var shape := BoxShape3D.new()
		shape.size = solid[1] as Vector3
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = solid[0] as Transform3D
		body.add_child(cs)
	node.add_child(body)
	add_child(node)
	node.add_to_group(WorldOrigin.GROUP)
	views[s.id] = node
	builts[s.id] = b
	var slots: Array = []
	slots.resize(b.workers.size())
	figures[s.id] = slots
	stats["shown"] = views.size()
	_floods_dirty = true


## The shown sites' work flood light heads (G-644): world x and z, y the head's scene height
## (`EnvironmentWiring.set_extra_lamps`).
func flood_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for id: int in views:
		var xf := views[id].global_transform
		for p: Vector3 in builts[id].floods:
			var at := xf * p
			var w := WorldOrigin.to_world(at)
			out.append(Vector3(w.x, at.y, w.y))
	return out


## Scene height of the ground under each of `flood_points` (same order): the street lights lay the
## flood's pool of light there, on the road or the footpath (G-644).
func flood_grounds() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for id: int in views:
		var xf := views[id].global_transform
		var b := builts[id]
		for i in b.floods.size():
			var p := b.floods[i]
			var g := b.flood_grounds[i] if i < b.flood_grounds.size() else 0.0
			out.append((xf * Vector3(p.x, g, p.z)).y)
	return out


func _push_floods() -> void:
	_floods_dirty = false
	var points := flood_points()
	stats["floods"] = points.size()
	if lamps_to == null:
		return
	var tints := PackedColorArray()
	tints.resize(points.size())
	tints.fill(FLOOD_TINT)
	lamps_to.set_extra_lamps(FLOOD_KEY, points, tints, flood_grounds(), FLOOD_GAIN, FLOOD_FALLOFF)


func _between_steps(_dt: float) -> void:
	if not _closures_dirty or life == null or life.population == null or life.population.traffic == null:
		return
	_closures_dirty = false
	var list: Array[RoadWorks.Site] = []
	for id: int in sites:
		list.append(sites[id])
	closures = RoadClosures.from_sites(list)
	life.population.traffic.closures = closures
	life.population.walkers.closures = closures
	stats["closures_set"] = int(stats["closures_set"]) + 1


func _process(dt: float) -> void:
	_collect()
	if _floods_dirty:
		_push_floods()
	_clock += dt
	_check -= dt
	if _check <= 0.0:
		_check = CHECK_EVERY
		_choose_figures()
	_pose_figures(dt)


# --- people -----------------------------------------------------------------------------------

## Whether worker `i` of a site works now (fewer at night).
func works_now(s: RoadWorks.Site, role: StringName, i: int) -> bool:
	if not is_night():
		return true
	if s.kind == &"pavement":
		return role == &"watch"
	return role == &"watch" or (role == &"dig" and i == 0)


func cast_for(s: RoadWorks.Site, role: StringName, i: int) -> String:
	if pool == null:
		return ""
	var list := PackedStringArray()
	var names: Array = CAST.get(role, [])
	for id: String in names:
		if pool.has_person(id):
			list.append(id)
	if list.is_empty():
		return ""
	return list[(s.seed + i * 7) % list.size()]


func _focus() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else WorldOrigin.to_scene(world.streamer.focus)


func _choose_figures() -> void:
	if pool == null:
		return
	var at := _focus()
	var wanted: Array[Array] = []
	for id: int in views:
		var node := views[id]
		var b := builts[id]
		var s := sites[id]
		var slots: Array = figures[id]
		var near := node.global_position.distance_to(at) <= FIGURE_REACH + s.length / 2.0 and active
		for i in b.workers.size():
			var role: StringName = b.workers[i][2]
			if near and works_now(s, role, i):
				var p := node.global_transform * (b.workers[i][0] as Vector3)
				wanted.append([p.distance_to(at), id, i])
			elif slots[i] != null:
				(slots[i] as PersonView).queue_free()
				slots[i] = null
	wanted.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) < float(c[0]))
	var made := 0
	var shown := 0
	for rank in wanted.size():
		var id := int(wanted[rank][1])
		var i := int(wanted[rank][2])
		var slots: Array = figures[id]
		if rank < FIGURES_MAX:
			if slots[i] == null and made < 1:
				var role: StringName = builts[id].workers[i][2]
				var who := cast_for(sites[id], role, i)
				var fig := pool.make_view(who) if who != "" else null
				if fig != null:
					views[id].add_child(fig)
					slots[i] = fig
					made += 1
			if slots[i] != null:
				shown += 1
		elif slots[i] != null:
			(slots[i] as PersonView).queue_free()
			slots[i] = null
	stats["figures"] = shown


func _pose_figures(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var at := _focus()
	var counts: Array[int] = [0, 0, 0]
	for id: int in figures:
		var slots: Array = figures[id]
		var b := builts[id]
		var node := views[id]
		for i in slots.size():
			var fig := slots[i] as PersonView
			if fig == null:
				continue
			var w: Array = b.workers[i]
			var role: StringName = w[2]
			fig.transform = Transform3D(Basis(Vector3.UP, float(w[1])), w[0] as Vector3)
			var phase := float((sites[id].seed + i * 131) % 700) * 0.01
			fig.play(&"talk" if role == &"watch" and i % 2 == 0 else &"idle", 0.0, phase)
			var d := fig.global_position.distance_to(at)
			var seen := cam == null or cam.is_position_in_frustum(fig.global_position + Vector3(0, 1.0, 0))
			fig.advance(dt, d, seen)
			if fig.poser == null or not seen or d > POSE_REACH:
				continue
			var t := _clock + phase
			var tool := -1
			var xf := Transform3D.IDENTITY
			match role:
				&"dig":
					xf = WorkPoses.dig(fig.poser, t)
					tool = 0
				&"carry":
					xf = WorkPoses.carry(fig.poser, t)
					tool = 1
				&"flag":
					xf = WorkPoses.flag(fig.poser, t)
					tool = 2
			if tool >= 0 and counts[tool] < FIGURES_MAX:
				_tools[tool].multimesh.set_instance_transform(counts[tool], node.global_transform * fig.transform * xf)
				counts[tool] += 1
	for k in 3:
		_tools[k].multimesh.visible_instance_count = counts[k]


## The RDF1 pieces of a built site under its view: per kind, one MultiMesh per level of detail, each
## shown over its own distance band (only one level of a kind draws at a time).
static func add_props(node: Node3D, b: WorksModels.Built, meshes: Dictionary[StringName, Array]) -> void:
	for kind: StringName in b.props:
		var levels: Array = meshes.get(kind, [])
		var xfs: Array = b.props[kind]
		if levels.is_empty() or xfs.is_empty():
			continue
		for lod in levels.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = levels[lod] as Mesh
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, xfs[i] as Transform3D)
			var mi := MultiMeshInstance3D.new()
			mi.name = "Props_%s_%d" % [kind, lod]
			mi.multimesh = mm
			mi.visibility_range_begin = 0.0 if lod == 0 else PROP_LOD_M[lod - 1]
			mi.visibility_range_end = VIEW_END if lod == levels.size() - 1 else PROP_LOD_M[lod]
			if lod > 0:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)


## Draw calls of one site's view seen from `distance` metres (its mesh surfaces and the MultiMeshes
## whose distance band holds it; < 0: every one), for the budget test and the HUD.
static func draw_calls_of(view: Node3D, distance: float = -1.0) -> int:
	var n := 0
	for c in view.get_children():
		var g := c as GeometryInstance3D
		if g == null:
			continue
		if distance >= 0.0 and (distance < g.visibility_range_begin or (g.visibility_range_end > 0.0 and distance >= g.visibility_range_end)):
			continue
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			n += (c as MeshInstance3D).mesh.get_surface_count()
		elif c is MultiMeshInstance3D and (c as MultiMeshInstance3D).multimesh != null and (c as MultiMeshInstance3D).multimesh.mesh != null:
			n += (c as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
	return n


func _exit_tree() -> void:
	for cell: Vector2i in _plans:
		_plans[cell].result()
	_plans.clear()
	for id: int in _builds:
		_builds[id].result()
	_builds.clear()
	if _sign_task != null:
		_sign_task.result()
		_sign_task = null
	if lamps_to != null and is_instance_valid(lamps_to):
		lamps_to.set_extra_lamps(FLOOD_KEY, PackedVector3Array(), PackedColorArray())
	if parked != null and is_instance_valid(parked) and parked.keep_clear == Callable(self, &"closed_footprint"):
		parked.keep_clear = Callable()
