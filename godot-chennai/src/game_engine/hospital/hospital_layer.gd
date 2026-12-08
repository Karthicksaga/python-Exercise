class_name HospitalLayer
extends Node
## The built hospitals in the streamed city (decision G-1350). A site (`HospitalSites`) appears
## when the chunk of its front gate is shown and goes when that chunk is hidden:
## - its colliders (the boxes of `hospital.json`) at once, so nobody walks through a wall that is
##   about to be drawn;
## - the model (`hospital_lod0..2.glb` and the paving `hospital_ground.glb`, one vertex-colour
##   material shared by every site: two draw calls; the paving casts no shadow, or a low sun
##   stripes it), asked for through `ThreadedLoads` the first time a hospital is near;
## - the boards (Tamil over English, `SignPainter`, painted on a worker): one more draw call.
## Holds no gameplay. The city leaves out what stands under a site (`ChunkBuilder`).

const LODS := 3
## Texels of the board image: the name board above, the emergency strip below.
const BOARD_W := 896
const NAME_H := 128
const EMERGENCY_H := 72
const TEAL := Color(0.043, 0.36, 0.345)

var world: CityWorld
var sites: Array[HospitalSites.Site] = []
## Site id -> its node, while shown.
var views: Dictionary[String, Node3D] = {}
var meshes: Array[Mesh] = []
var _manifest: Dictionary = {}
var _material: StandardMaterial3D
var _requested := false
## The requested loads have been taken (loaded or not).
var _taken := false
var _paints: Dictionary[String, BackgroundTask] = {}
var _waiting_models: Array[String] = []


static func make(city: CityWorld, list: Array[HospitalSites.Site]) -> HospitalLayer:
	var l := HospitalLayer.new()
	l.name = "Hospitals"
	l.world = city
	l.sites = list
	return l


## The model of a LOD; `LODS` is the paving.
static func model_path(lod: int) -> String:
	if lod == LODS:
		return HospitalSites.DIR + "hospital_ground.glb"
	return HospitalSites.DIR + "hospital_lod%d.glb" % lod


func _ready() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HospitalSites.MANIFEST))
	if parsed is Dictionary:
		_manifest = parsed
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 0.9
	_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	world.streamer.chunk_shown.connect(_on_chunk_shown)
	world.streamer.chunk_hidden.connect(_on_chunk_hidden)
	for cell in world.streamer.shown_cells():
		_on_chunk_shown(cell)


func _on_chunk_shown(cell: Vector2i) -> void:
	for s in sites:
		if world.source.cell_at(s.centre) == cell and not views.has(s.id):
			show_site(s)


func _on_chunk_hidden(cell: Vector2i) -> void:
	for s in sites:
		if world.source.cell_at(s.centre) != cell or not views.has(s.id):
			continue
		views[s.id].queue_free()
		views.erase(s.id)
		_waiting_models.erase(s.id)
		if _paints.has(s.id):
			_paints[s.id].result()
			_paints.erase(s.id)


## The site's node: colliders now, the model and the boards when they are ready.
func show_site(s: HospitalSites.Site) -> void:
	var node := Node3D.new()
	node.name = s.id.to_pascal_case()
	node.position = WorldOrigin.to_scene(s.centre, 0.0)
	node.rotation.y = s.yaw
	node.add_child(solid_body(HospitalSites.solids()))
	add_child(node)
	node.add_to_group(WorldOrigin.GROUP)
	views[s.id] = node
	_request_models()
	if meshes.is_empty():
		_waiting_models.append(s.id)
	else:
		_add_models(node)
	var emergency: Dictionary = _manifest.get("emergency", {})
	_paints[s.id] = BackgroundTask.start(paint_boards.bind(s.name_ta, s.name_en, str(emergency.get("ta", "")), str(emergency.get("en", ""))))


static func solid_body(boxes: Array[Array]) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Solids"
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	for solid: Array in boxes:
		var shape := BoxShape3D.new()
		shape.size = solid[1] as Vector3
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = solid[0] as Vector3
		body.add_child(cs)
	return body


func _request_models() -> void:
	if _requested:
		return
	_requested = true
	for i in LODS + 1:
		ThreadedLoads.request(model_path(i), "PackedScene")


func _process(_dt: float) -> void:
	if _requested and not _taken:
		_collect_models()
	for id: String in _paints.keys():
		var task: BackgroundTask = _paints[id]
		if not task.is_done():
			continue
		_paints.erase(id)
		var img := task.result() as Image
		if views.has(id) and img != null:
			_add_boards(views[id], img)


func _collect_models() -> void:
	for i in LODS + 1:
		if ThreadedLoads.status(model_path(i)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	_taken = true
	var found: Array[Mesh] = []
	for i in LODS + 1:
		var mesh := RoadWorksLayer.mesh_of(ThreadedLoads.take(model_path(i)) as PackedScene)
		if mesh == null:
			push_warning("hospital: %s did not load" % model_path(i))
		else:
			found.append(mesh)
	if found.size() != LODS + 1:
		_waiting_models.clear()
		return
	meshes = found
	for id in _waiting_models:
		if views.has(id):
			_add_models(views[id])
	_waiting_models.clear()


func _add_models(node: Node3D) -> void:
	var ends: Array = _manifest.get("lod_distances_m", [55.0, 140.0, 420.0])
	var paving := MeshInstance3D.new()
	paving.name = "Ground"
	paving.mesh = meshes[LODS]
	paving.material_override = _material
	paving.visibility_range_end = float(ends[LODS - 1])
	paving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(paving)
	for i in LODS:
		var mi := MeshInstance3D.new()
		mi.name = "Lod%d" % i
		mi.mesh = meshes[i]
		mi.material_override = _material
		mi.visibility_range_begin = 0.0 if i == 0 else float(ends[i - 1])
		mi.visibility_range_end = float(ends[i])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)


## The board image of a site (worker thread): white on teal, the name and the emergency strip.
static func paint_boards(name_ta: String, name_en: String, emergency_ta: String, emergency_en: String) -> Image:
	var img := Image.create_empty(BOARD_W, NAME_H + EMERGENCY_H, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, BOARD_W, NAME_H), TEAL)
	img.fill_rect(Rect2i(0, NAME_H, BOARD_W, EMERGENCY_H), TEAL)
	SignPainter.two_lines(img, Rect2i(14, 4, BOARD_W - 28, NAME_H - 8), name_ta, name_en, Color.WHITE, 0.52)
	var half := BOARD_W / 2
	SignPainter.draw_text(img, emergency_ta, Rect2i(10, NAME_H + 4, half - 20, EMERGENCY_H - 8), Color.WHITE)
	SignPainter.draw_text(img, emergency_en, Rect2i(half + 10, NAME_H + 4, half - 20, EMERGENCY_H - 8), Color.WHITE)
	img.generate_mipmaps()
	return img


func _add_boards(node: Node3D, img: Image) -> void:
	var letters := MeshBuilder.new()
	var total := float(NAME_H + EMERGENCY_H)
	for e: Variant in _manifest.get("boards", []) as Array:
		var d: Dictionary = e
		var at: Array = d["at"]
		var size: Array = d["size"]
		var face := float(d["face"])
		var c := Vector3(float(at[0]), float(at[1]), float(at[2]))
		var right := Vector3(face * float(size[0]) / 2.0, 0.0, 0.0)
		var up := Vector3(0.0, float(size[1]) / 2.0, 0.0)
		var n := Vector3(0.0, 0.0, face)
		var emergency := str(d["text"]) == "emergency"
		var v0 := (NAME_H if emergency else 0) / total
		var v1 := (total if emergency else float(NAME_H)) / total
		var z := n * 0.012
		var tl := letters.vertex(c - right + up + z, n, Vector2(0.0, v0))
		var bl := letters.vertex(c - right - up + z, n, Vector2(0.0, v1))
		var br := letters.vertex(c + right - up + z, n, Vector2(1.0, v1))
		var tr := letters.vertex(c + right + up + z, n, Vector2(1.0, v0))
		letters.quad(tl, bl, br, tr)
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(img)
	material.roughness = 0.85
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mi := MeshInstance3D.new()
	mi.name = "Boards"
	mi.mesh = letters.commit(material)
	mi.visibility_range_end = 140.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)


func _exit_tree() -> void:
	# A load left in flight at shutdown crashes the engine: finish what was asked for.
	if _requested and not _taken:
		_taken = true
		for i in LODS + 1:
			ThreadedLoads.take(model_path(i))
	for id: String in _paints:
		_paints[id].result()
	_paints.clear()
