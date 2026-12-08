class_name HillView
extends Node3D
## Kurinji Hill as drawn and felt (G-890): the Blender-built model (`assets/hill/kurinji_hill.glb`:
## terrain, ghat road, parapets, W-beam guard rails and chevrons on the bends, number plates, the view
## point), its trees as MultiMeshes, the words on its plates (`Tr`), and its colliders.
##
## The city's ground is one flat plane (G-55) that cannot rise, so the hill is a body of its own laid
## over it: the terrain, road, pads, parapets and rails as `ConcavePolygonShape3D` pieces of at most
## `PIECE_TRIANGLES` triangles on the world layer, added one per physics step like the city's wall
## pieces (adding a piece costs about a millisecond). The model loads on a worker thread
## (`ResourceLoader` threaded request); nothing simulates on the hill before `is_solid()`.
##
## Positions: the node stands at the hill's origin (world metres through `WorldOrigin`, G-7) and
## joins `origin_shifted`; children are in the hill's local metres (+X east, +Z south).

## Triangles per collision piece (as the deck pieces, G-151).
const PIECE_TRIANGLES := 1200
## Collision pieces are cut on this grid first (metres), so one piece is one patch of hill.
const PIECE_CELL := 120.0
## Meshes that collide; the rest (chevrons, plates, rocks, shelter, trees) are only drawn.
const SOLID: PackedStringArray = ["terrain", "road", "pad", "parapet", "guardrail", "railing", "falls_bay", "falls_cliff", "falls_kerb", "falls_bench"]
## Trees are planted in blocks of this size (metres), one `TreeBatch` each, as the city's chunks are.
const TREE_BLOCK := 100.0
## Beyond the kit's own reach (`TreeQuality.far`, 340 m) each block's trees are drawn again at their
## farthest LOD from this distance of the block's middle to `TREE_RANGE`, so the slopes stay wooded
## from the plain. They overlap the near ones a little; the two draw the same mesh in the same place.
const TREE_FAR_FROM := 260.0
const TREE_RANGE := 2400.0
const TERRAIN_SHADER := preload("res://src/game_engine/hill/hill_terrain.gdshader")
const GROUND_SHADER := preload("res://src/game_engine/city/shaders/ground.gdshader")
const WATER_SHADER := preload("res://src/game_engine/city/shaders/water.gdshader")
const FALLS_SHADER := preload("res://src/game_engine/hill/falls_water.gdshader")
## Metres of water a texture repeat in the model (`build_hill.py` WATER_REPEAT).
const WATER_REPEAT := 4.0
## The hill stands this far above the city's ground (G-899): its level foot road is at the plain's
## height and the city's own ground (OSM forest there) drew over it, leaving only the paint.
const LIFT := 0.08
## The far plain round the hill (G-895): its half size and depth under the city's ground, metres.
const PLAIN_HALF := 3200.0
const PLAIN_SINK := 2.0
const PLATE_SIZE := Vector2(1.15, 0.75)

var data: HillData
var model: Node3D = null
## The city's tree kit and ground material, so the hill's trees, road and paint are the streets' own
## (`HillWiring` passes `CityWorld`'s). Left null (tests, screenshots) the view makes its own.
var tree_kit: TreeKit = null
var ground: ShaderMaterial = null
## The city's water material (rivers and ponds) for the falls' pool; null makes its own.
var water: ShaderMaterial = null
## The falls' flow, 0..1 (`FallsRules.flow_for_month`); `set_flow` changes it.
var flow: float = 1.0
var _fall_material: ShaderMaterial = null
var _stream_material: ShaderMaterial = null
var _foam_material: ShaderMaterial = null
var _spray: CPUParticles3D = null
var _mist: CPUParticles3D = null
## The plants on the slopes (built once the kit is in).
var tree_spots: Array[TreeSpot] = []
var _kit_task: BackgroundTask = null
var _pending: Array[PackedVector3Array] = []
## The model mesh each pending piece comes from (names the bodies: "road_3").
var _pending_names: PackedStringArray = []
var _bodies: Array[StaticBody3D] = []
var _requested: bool = false
var _loaded: bool = false
var _labels: Array[Label3D] = []
var _plate_keys: Array[Array] = []


static func make(hill: HillData, kit: TreeKit = null, ground_material: ShaderMaterial = null, water_material: ShaderMaterial = null) -> HillView:
	var v := HillView.new()
	v.name = "KurinjiHill"
	v.data = hill
	v.tree_kit = kit
	v.ground = ground_material
	v.water = water_material
	return v


func _enter_tree() -> void:
	position = WorldOrigin.to_scene(data.origin, LIFT)
	add_to_group(WorldOrigin.GROUP)


func _ready() -> void:
	Tr.bus.changed.connect(refresh_words)
	# Through ThreadedLoads (G-1153): never more threaded mesh loads at once than the phone allows.
	if ThreadedLoads.request(data.model_path) == OK:
		_requested = true


func _exit_tree() -> void:
	# A load that finished but was never taken is handed back, so it is not held for good.
	if _requested and not _loaded and ThreadedLoads.is_done(data.model_path):
		_requested = false
		ThreadedLoads.take(data.model_path)


## The model is in and every collider has been added.
func is_solid() -> bool:
	return _loaded and _pending.is_empty()


func is_loaded() -> bool:
	return _loaded


func collider_count() -> int:
	return _bodies.size()


func _process(_dt: float) -> void:
	if _kit_task != null and _kit_task.is_done():
		var built := _kit_task.result() as TreeModels
		_kit_task = null
		tree_kit = TreeKit.commit(built, TreeKit.make_material())
		_add_trees()
	if _loaded or not _requested:
		return
	var status := ThreadedLoads.status(data.model_path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_requested = false
	var scene := ThreadedLoads.take(data.model_path) as PackedScene
	if scene == null:
		push_error("HillView: could not load %s" % data.model_path)
		return
	_build(scene)


func _physics_process(_dt: float) -> void:
	if _pending.is_empty():
		return
	var faces: PackedVector3Array = _pending.pop_back()
	var body := StaticBody3D.new()
	body.name = "%s_%d" % [_pending_names[_pending_names.size() - 1], _bodies.size()]
	_pending_names.resize(_pending_names.size() - 1)
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	_bodies.append(body)


func _build(scene: PackedScene) -> void:
	model = scene.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	var meshes: Dictionary = {}
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		meshes[String(mi.name)] = mi
	for key: String in meshes:
		var mi := meshes[key] as MeshInstance3D
		_style(mi)
		if key == "terrain":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif key in ["chevrons", "plates", "rocks", "railing", "shelter", "guardrail"]:
			mi.visibility_range_end = 450.0
	for key: String in SOLID:
		if meshes.has(key):
			_queue_faces(meshes[key] as MeshInstance3D)
	if tree_kit != null:
		_add_trees()
	else:
		_kit_task = BackgroundTask.start(TreeKit.build_models)
	_add_plates()
	_add_plain()
	if data.has_falls:
		_add_falls()
	_loaded = true


# --- materials ------------------------------------------------------------------------------------

static var _materials: Dictionary = {}


static func material_for(name_hint: String) -> StandardMaterial3D:
	if _materials.has(name_hint):
		return _materials[name_hint]
	var m := StandardMaterial3D.new()
	m.roughness = 0.95
	match name_hint:
		"hill_parapet":
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = false
		"hill_metal":
			m.albedo_color = Color(0.66, 0.68, 0.70)
			m.metallic = 0.4
			m.roughness = 0.5
		"hill_chevron":
			m.albedo_texture = load("res://assets/hill/chevron.png") as Texture2D
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"hill_plate":
			m.albedo_color = Color(0.95, 0.76, 0.1)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"hill_stone":
			m.albedo_color = Color(0.64, 0.58, 0.5)
		"hill_rock":
			m.albedo_color = Color(0.42, 0.39, 0.36)
		_:
			m.albedo_color = Color(0.5, 0.5, 0.5)
	_materials[name_hint] = m
	return m


## The city's ground atlas texture (`CityMaterials`), or null before a bake.
static func ground_atlas() -> Texture2D:
	var path := CityAtlas.DIR.path_join("ground.png")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A ground material like the city's (`CityMaterials.create`), for a view with none passed in.
static func own_ground() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	m.set_shader_parameter(&"atlas", ground_atlas())
	m.set_shader_parameter(&"tiles", float(CityAtlas.GROUND_TILES))
	return m


var _terrain_material: ShaderMaterial = null


## The material a model surface is drawn with: the city's ground (road, paint, cut faces), the
## slopes' shader on the same tiles, or the hill's own plain materials.
func surface_material(name_hint: String) -> Material:
	match name_hint:
		"hill_road", "hill_road_bend", "hill_skirt", "hill_paint", "hill_pad":
			if ground == null:
				ground = own_ground()
			return ground
		"hill_cliff":
			var cliff := (surface_material("hill_terrain") as ShaderMaterial).duplicate() as ShaderMaterial
			cliff.set_shader_parameter(&"wall", true)
			return cliff
		"falls_pool":
			if water == null:
				water = ShaderMaterial.new()
				water.shader = WATER_SHADER
			return water
		"falls_water":
			if _fall_material == null:
				_fall_material = ShaderMaterial.new()
				_fall_material.shader = FALLS_SHADER
				_fall_material.set_shader_parameter(&"speed", 1.6)
				_fall_material.set_shader_parameter(&"foot", data.falls_drop / WATER_REPEAT)
				_fall_material.set_shader_parameter(&"flow", flow)
			return _fall_material
		"falls_foam":
			if _foam_material == null:
				_foam_material = ShaderMaterial.new()
				_foam_material.shader = FALLS_SHADER
				_foam_material.set_shader_parameter(&"mode", 1)
				_foam_material.set_shader_parameter(&"flow", flow)
			return _foam_material
		"falls_stream":
			if _stream_material == null:
				_stream_material = ShaderMaterial.new()
				_stream_material.shader = FALLS_SHADER
				_stream_material.set_shader_parameter(&"speed", 0.45)
				_stream_material.set_shader_parameter(&"flow", flow)
			return _stream_material
		"hill_terrain":
			if _terrain_material == null:
				_terrain_material = ShaderMaterial.new()
				_terrain_material.shader = TERRAIN_SHADER
				_terrain_material.set_shader_parameter(&"atlas", ground_atlas())
				_terrain_material.set_shader_parameter(&"tiles", float(CityAtlas.GROUND_TILES))
			return _terrain_material
	return material_for(name_hint)


func _style(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i)
		var hint := src.resource_name if src != null else ""
		mi.set_surface_override_material(i, surface_material(hint))


# --- colliders ------------------------------------------------------------------------------------

## Cuts a mesh's triangles (in the hill's frame) into pieces of one grid cell and at most
## PIECE_TRIANGLES triangles, queued for `_physics_process`.
func _queue_faces(mi: MeshInstance3D) -> void:
	var xf := _relative(mi)
	var faces := mi.mesh.get_faces()
	var cells: Dictionary = {}
	var i := 0
	while i + 2 < faces.size():
		var a := xf * faces[i]
		var b := xf * faces[i + 1]
		var c := xf * faces[i + 2]
		var m := (a + b + c) / 3.0
		var key := Vector2i(floori(m.x / PIECE_CELL), floori(m.z / PIECE_CELL))
		if not cells.has(key):
			cells[key] = PackedVector3Array()
		var arr: PackedVector3Array = cells[key]
		arr.append(a)
		arr.append(b)
		arr.append(c)
		cells[key] = arr
		i += 3
	for key: Vector2i in cells:
		var arr: PackedVector3Array = cells[key]
		var start := 0
		while start < arr.size():
			var end := mini(arr.size(), start + PIECE_TRIANGLES * 3)
			_pending.append(arr.slice(start, end))
			_pending_names.append(String(mi.name))
			start = end


func _relative(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


# --- trees ----------------------------------------------------------------------------------------

func _add_trees() -> void:
	tree_spots = plant(data)
	var blocks: Dictionary[Vector2i, Array] = {}
	for t in tree_spots:
		var key := Vector2i(floori(t.position.x / TREE_BLOCK), floori(t.position.y / TREE_BLOCK))
		if not blocks.has(key):
			blocks[key] = []
		blocks[key].append(t)
	for key: Vector2i in blocks:
		var spots: Array[TreeSpot] = []
		spots.assign(blocks[key])
		var centre := (Vector2(key) + Vector2(0.5, 0.5)) * TREE_BLOCK
		var holder := Node3D.new()
		holder.name = "Trees_%d_%d" % [key.x, key.y]
		holder.position = Vector3(centre.x, 0.0, centre.y)
		add_child(holder)
		holder.add_child(TreeBatch.build(tree_kit, spots, centre))
		_add_far_trees(holder, spots, centre)
	_add_plain_trees()


## The plain's forest seen from up the hill (G-895): the city kit's far trees scattered over the far
## plain, drawn only beyond PLAIN_TREES_FROM of the camera, where the city's own streamed trees end.
const PLAIN_TREES := 9000
const PLAIN_TREES_FROM := 650.0
const PLAIN_BLOCK := 1600.0
const PLAIN_SPECIES: Array[StringName] = [TreeSpecies.TAMARIND, TreeSpecies.NEEM, TreeSpecies.MANGO, TreeSpecies.PALMYRA]


func _add_plain_trees() -> void:
	# Blocks of PLAIN_BLOCK metres, each with its own origin: a visibility range is measured to it.
	var blocks: Dictionary[Vector2i, Dictionary] = {}
	var reach := PLAIN_HALF - 100.0
	var i := 0
	var placed := 0
	while placed < PLAIN_TREES and i < PLAIN_TREES * 4:
		i += 1
		var hx := _hash(float(i) * 1.37, 0.71) * 2.0 - 1.0
		var hz := _hash(0.29, float(i) * 2.11) * 2.0 - 1.0
		var p := Vector2(hx * reach, hz * reach)
		if absf(p.x) < data.half.x + 30.0 and absf(p.y) < data.half.y + 30.0:
			continue
		var key := Vector2i(floori(p.x / PLAIN_BLOCK), floori(p.y / PLAIN_BLOCK))
		if not blocks.has(key):
			blocks[key] = {}
		var by: Dictionary = blocks[key]
		var centre := (Vector2(key) + Vector2(0.5, 0.5)) * PLAIN_BLOCK
		var h := _hash(p.x, p.y)
		var sp := PLAIN_SPECIES[int(h * PLAIN_SPECIES.size()) % PLAIN_SPECIES.size()]
		if not by.has(sp):
			by[sp] = []
		(by[sp] as Array).append(Transform3D(Basis(Vector3.UP, h * TAU * 3.0).scaled(Vector3.ONE * (0.85 + 0.45 * fposmod(h * 7.0, 1.0))), Vector3(p.x - centre.x, 0.0, p.y - centre.y)))
		placed += 1
	for key: Vector2i in blocks:
		var centre := (Vector2(key) + Vector2(0.5, 0.5)) * PLAIN_BLOCK
		var by: Dictionary = blocks[key]
		for sp: StringName in by:
			var list := by[sp] as Array
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = tree_kit.mesh_of(sp, TreeSpecies.LODS - 1)
			mm.instance_count = list.size()
			for k in list.size():
				var xf := list[k] as Transform3D
				mm.set_instance_transform(k, xf)
				var shade := 0.85 + 0.2 * _hash(xf.origin.x, xf.origin.z)
				mm.set_instance_color(k, Color(shade, shade, shade))
			var inst := MultiMeshInstance3D.new()
			inst.name = "Plain_%d_%d_%s" % [key.x, key.y, sp]
			inst.multimesh = mm
			inst.position = Vector3(centre.x, 0.0, centre.y)
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			inst.visibility_range_begin = PLAIN_TREES_FROM
			inst.visibility_range_end = PLAIN_HALF * 1.5
			add_child(inst)


## The block's trees (not the undergrowth) at their farthest LOD, for the view from the plain.
func _add_far_trees(holder: Node3D, spots: Array[TreeSpot], centre: Vector2) -> void:
	var by: Dictionary[StringName, Array] = {}
	for t in spots:
		if TreeSpecies.is_understory(t.species) or t.real != &"":
			continue
		if not by.has(t.species):
			by[t.species] = []
		by[t.species].append(t)
	for species: StringName in by:
		var list := by[species]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = tree_kit.mesh_of(species, TreeSpecies.LODS - 1)
		mm.instance_count = list.size()
		for i in list.size():
			var t := list[i] as TreeSpot
			var b := Basis(Vector3.UP, t.yaw).scaled(Vector3.ONE * t.scale)
			mm.set_instance_transform(i, Transform3D(b, Vector3(t.position.x - centre.x, t.height, t.position.y - centre.y)))
			mm.set_instance_color(i, t.tint)
		var inst := MultiMeshInstance3D.new()
		inst.name = "Far_%s" % species
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_begin = TREE_FAR_FROM
		inst.visibility_range_end = TREE_RANGE
		holder.add_child(inst)


## Species of the slopes: the dry deciduous trees of the Eastern Ghats' lower slopes from the city's
## kit, palmyras near the foot, casuarinas and silver-grey peepals higher up; some peepals are the
## approved peepal model (G-670). Weights per height band (0 foot, 1 middle, 2 top).
const SLOPE_TREES: Array[Array] = [
	[[TreeSpecies.TAMARIND, 3.0], [TreeSpecies.NEEM, 3.0], [TreeSpecies.PALMYRA, 2.0], [TreeSpecies.MANGO, 1.5], [TreeSpecies.RAIN, 1.0], [TreeSpecies.GULMOHAR, 1.2]],
	[[TreeSpecies.TAMARIND, 2.5], [TreeSpecies.NEEM, 2.0], [TreeSpecies.PEEPAL, 1.5], [TreeSpecies.BANYAN, 1.0], [TreeSpecies.MANGO, 1.5], [TreeSpecies.GULMOHAR, 1.0], [TreeSpecies.DEAD_BARE, 0.3]],
	[[TreeSpecies.CASUARINA, 2.5], [TreeSpecies.PEEPAL, 1.5], [TreeSpecies.TAMARIND, 1.5], [TreeSpecies.BANYAN, 1.0], [TreeSpecies.NEEM, 1.0], [TreeSpecies.DEAD_SNAG, 0.3]],
]
## Undergrowth on the data file's places round the trees: scrub, grass tufts and bushes, and (G-895)
## flowering shrubs, oleander and bougainvillea, for colour on the slopes.
const UNDER: Array[StringName] = [TreeSpecies.SCRUB, TreeSpecies.GRASS_TUFT, TreeSpecies.SCRUB, TreeSpecies.GRASS_TUFT, TreeSpecies.CROTON, TreeSpecies.OLEANDER, TreeSpecies.BOUGAINVILLEA]


## The plants of the hill: a tree from the city's kit on every tree spot of the data file, chosen by
## height and a hash of the place (the same every run), and undergrowth on its places. Pure.
static func plant(hill: HillData) -> Array[TreeSpot]:
	var out: Array[TreeSpot] = []
	var top := maxf(1.0, hill.top)
	for i in hill.trees.size():
		var p := hill.trees[i]
		var h := _hash(p.x, p.z)
		var band := clampi(int(p.y / top * 3.0), 0, 2)
		var t := TreeSpot.new()
		t.position = Vector2(p.x, p.z)
		t.height = p.y
		t.species = _pick(SLOPE_TREES[band], h)
		t.scale = p.w * (0.9 if band == 2 else 1.0)
		t.yaw = h * TAU * 7.0
		t.rank = fposmod(h * 13.0, 1.0)
		var shade := 0.88 + 0.2 * fposmod(h * 5.0, 1.0)
		t.tint = Color(shade, shade, shade)
		t.origin = &"hill"
		if t.species == TreeSpecies.PEEPAL and fposmod(h * 3.0, 1.0) < 0.5 and RealPlants.find(RealPlants.PEEPAL) != null:
			t.real = RealPlants.PEEPAL
		out.append(t)
	for i in hill.undergrowth.size():
		var q := hill.undergrowth[i]
		var hk := _hash(q.x, q.z)
		var u := TreeSpot.new()
		u.position = Vector2(q.x, q.z)
		u.height = q.y
		u.species = UNDER[int(fposmod(hk * 11.0, 1.0) * UNDER.size()) % UNDER.size()]
		u.scale = q.w
		u.yaw = hk * TAU * 5.0
		u.rank = fposmod(hk * 17.0, 1.0)
		u.from_data = false
		u.origin = &"scrub"
		out.append(u)
	return out


static func _hash(x: float, z: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)


static func _pick(table: Array, h: float) -> StringName:
	var total := 0.0
	for row: Array in table:
		total += float(row[1])
	var at := h * total
	for row: Array in table:
		at -= float(row[1])
		if at <= 0.0:
			return row[0] as StringName
	return (table[table.size() - 1] as Array)[0] as StringName


func tree_count() -> int:
	return data.trees.size()


## The tree kit is in and the slopes are planted.
func is_planted() -> bool:
	return not tree_spots.is_empty()


# --- Thendral Falls -------------------------------------------------------------------------------

## The mist where the water meets the pool.
func _add_falls() -> void:
	var lip := data.falls_lip
	_mist = CPUParticles3D.new()
	_mist.name = "FallsMist"
	_mist.position = Vector3(lip.x, data.falls_water_y + 0.4, lip.z + 2.4)
	_mist.amount = 70
	_mist.lifetime = 3.2
	_mist.preprocess = 3.2
	_mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_mist.emission_box_extents = Vector3(2.8, 0.3, 1.2)
	_mist.direction = Vector3(0, 1, 0.4)
	_mist.spread = 35.0
	_mist.initial_velocity_min = 0.8
	_mist.initial_velocity_max = 2.2
	_mist.gravity = Vector3(0, 0.15, 0)
	_mist.scale_amount_min = 1.2
	_mist.scale_amount_max = 2.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.4))
	_mist.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	_mist.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.no_depth_test = false
	quad.material = m
	_mist.mesh = quad
	_mist.visibility_aabb = AABB(Vector3(-8, -2, -6), Vector3(16, 10, 12))
	add_child(_mist)
	# Spray: droplets thrown up and out of the plunge, falling back.
	_spray = CPUParticles3D.new()
	_spray.name = "FallsSpray"
	_spray.position = _mist.position + Vector3(0, -0.2, 0.4)
	_spray.amount = 90
	_spray.lifetime = 1.1
	_spray.preprocess = 1.1
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(2.2, 0.1, 0.8)
	_spray.direction = Vector3(0, 1, 0.5)
	_spray.spread = 40.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 4.5
	_spray.gravity = Vector3(0, -9.8, 0)
	_spray.scale_amount_min = 0.08
	_spray.scale_amount_max = 0.2
	var drop_mesh := QuadMesh.new()
	drop_mesh.size = Vector2(1, 1)
	drop_mesh.material = m
	_spray.mesh = drop_mesh
	_spray.visibility_aabb = AABB(Vector3(-6, -1, -4), Vector3(12, 6, 10))
	add_child(_spray)
	set_flow(flow)


## The falls' flow, 0..1: the water's strands and the mist thin out with it.
func set_flow(f: float) -> void:
	flow = clampf(f, 0.0, 1.0)
	if _fall_material != null:
		_fall_material.set_shader_parameter(&"flow", flow)
	if _stream_material != null:
		_stream_material.set_shader_parameter(&"flow", flow)
	if _foam_material != null:
		_foam_material.set_shader_parameter(&"flow", flow)
	if _spray != null:
		_spray.color = Color(1, 1, 1, 0.25 + 0.75 * flow)
		_spray.initial_velocity_max = 2.0 + 2.5 * flow
	if _mist != null:
		# CPU particles keep their count: a thin flow makes fainter, smaller mist.
		_mist.color = Color(1, 1, 1, 0.3 + 0.7 * flow)
		_mist.scale_amount_max = 1.4 + 1.2 * flow


## The bench by the pool, in the scene (where a visitor rests).
func relax_point() -> Vector3:
	return global_transform * data.falls_relax


static var _dot: ImageTexture = null


static func _soft_dot() -> ImageTexture:
	if _dot != null:
		return _dot
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 2))
	_dot = ImageTexture.create_from_image(img)
	return _dot


# --- words ----------------------------------------------------------------------------------------

## The plain seen from up the hill (G-895): the view point opens the haze to about 2 km, past the
## city's streamed ground, so a wide sheet of forest floor (the slopes' own shader, forest tint) lies
## just under the city's ground and fills the view out to the haze. Where the city has drawn its
## ground, that ground is on top and hides it.
func _add_plain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k := 16
	var cell := PLAIN_HALF * 2.0 / float(k)
	for iz in k + 1:
		for ix in k + 1:
			st.set_color(Color(0.0, 0.18, 1.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(-PLAIN_HALF + cell * ix, -PLAIN_SINK, -PLAIN_HALF + cell * iz))
	for iz in k:
		for ix in k:
			var a := iz * (k + 1) + ix
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + k + 1)
			st.add_index(a + 1)
			st.add_index(a + k + 2)
			st.add_index(a + k + 1)
	var mi := MeshInstance3D.new()
	mi.name = "Plain"
	mi.mesh = st.commit()
	mi.material_override = surface_material("hill_terrain")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add_plates() -> void:
	var font := RailFonts.with_tamil()
	var total := data.hairpin_count()
	for p in data.plates:
		var pos: Vector3 = p["position"]
		var yaw := float(p["yaw"]) + PI
		_add_label(["hill.hairpin", [int(p["number"]), total]], Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, 2.1, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.03)), PLATE_SIZE, Color(0.08, 0.08, 0.08), font)
	# A board where the ghat road leaves the plain, and one at the view point.
	var s0 := 150.0
	var foot := data.lane_point(s0, 1, 3.4)
	var h := data.heading_at(s0)
	var foot_yaw := atan2(-h.x, -h.y)
	_add_board(["hill.board", [total]], foot, foot_yaw, Vector2(3.2, 1.6), font)
	if data.has_falls:
		# Facing a visitor driving into the bay (east).
		_add_board(["hill.falls", null], data.falls_board, -PI / 2.0, Vector2(2.8, 1.0), font)
	var top_s := data.length() - 25.0
	var top := data.lane_point(top_s, 1, 2.8)
	var ht := data.heading_at(top_s)
	_add_board(["hill.viewpoint", null], top, atan2(-ht.x, -ht.y), Vector2(2.6, 1.0), font)


func _add_board(key: Array, at: Vector3, yaw: float, size: Vector2, font: Font) -> void:
	var post := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 2.2, 0.12)
	post.mesh = bm
	post.position = at + Vector3(0, 1.1, 0)
	post.material_override = material_for("hill_metal")
	add_child(post)
	var plate := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	plate.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.13, 0.36, 0.2)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	plate.material_override = m
	var turn := Basis(Vector3.UP, yaw + PI)
	plate.transform = Transform3D(turn, at + Vector3(0, 2.2 + size.y * 0.5, 0))
	add_child(plate)
	_add_label(key, Transform3D(turn, at + Vector3(0, 2.2 + size.y * 0.5, 0) + turn * Vector3(0, 0, 0.02)), size, Color(0.97, 0.97, 0.94), font)


func _add_label(key: Array, xf: Transform3D, size: Vector2, colour: Color, font: Font) -> void:
	var label := Label3D.new()
	label.font = font
	label.font_size = 64
	label.outline_size = 0
	label.modulate = colour
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.line_spacing = -8.0
	label.transform = xf
	label.visibility_range_end = 160.0
	label.set_meta("size", size)
	add_child(label)
	_labels.append(label)
	_plate_keys.append(key)
	_set_text(_labels.size() - 1)


func _set_text(i: int) -> void:
	var key: Array = _plate_keys[i]
	var label := _labels[i]
	label.text = Tr.stacked(String(key[0]), key[1])
	label.pixel_size = fit_pixel_size(label.font, label.text, 64, label.get_meta("size") as Vector2)


## The pixel size at which `text` fills a plate of `size` metres with a margin (as `PlaceView`).
static func fit_pixel_size(font: Font, text: String, font_size: int, size: Vector2) -> float:
	if font == null:
		return 0.004
	var px := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, font_size)
	if px.x <= 0.0 or px.y <= 0.0:
		return 0.004
	return minf(size.x * 0.88 / px.x, size.y * 0.8 / px.y)


## The language changed: every plate says its words again.
func refresh_words() -> void:
	for i in _labels.size():
		_set_text(i)


## The plates' texts as drawn (tests).
func plate_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for l in _labels:
		out.append(l.text)
	return out
