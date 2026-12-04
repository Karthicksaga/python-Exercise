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
const SOLID: PackedStringArray = ["terrain", "road", "pad", "parapet", "guardrail", "railing"]
const TREE_MODELS: PackedStringArray = ["tree_broad", "tree_tall"]
## Trees are grouped in blocks of this size (metres) so far blocks are culled.
const TREE_BLOCK := 200.0
const TREE_RANGE := 1100.0
const PLATE_SIZE := Vector2(1.15, 0.75)

var data: HillData
var model: Node3D = null
var _pending: Array[PackedVector3Array] = []
## The model mesh each pending piece comes from (names the bodies: "road_3").
var _pending_names: PackedStringArray = []
var _bodies: Array[StaticBody3D] = []
var _requested: bool = false
var _loaded: bool = false
var _labels: Array[Label3D] = []
var _plate_keys: Array[Array] = []


static func make(hill: HillData) -> HillView:
	var v := HillView.new()
	v.name = "KurinjiHill"
	v.data = hill
	return v


func _enter_tree() -> void:
	position = WorldOrigin.to_scene(data.origin, 0.0)
	add_to_group(WorldOrigin.GROUP)


func _ready() -> void:
	Tr.bus.changed.connect(refresh_words)
	if ResourceLoader.load_threaded_request(data.model_path) == OK:
		_requested = true


## The model is in and every collider has been added.
func is_solid() -> bool:
	return _loaded and _pending.is_empty()


func is_loaded() -> bool:
	return _loaded


func collider_count() -> int:
	return _bodies.size()


func _process(_dt: float) -> void:
	if _loaded or not _requested:
		return
	var status := ResourceLoader.load_threaded_get_status(data.model_path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_requested = false
	var scene := ResourceLoader.load_threaded_get(data.model_path) as PackedScene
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
		if TREE_MODELS.has(key):
			mi.visible = false
		elif key == "terrain":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif key in ["chevrons", "plates", "rocks", "railing", "shelter", "guardrail"]:
			mi.visibility_range_end = 450.0
	for key: String in SOLID:
		if meshes.has(key):
			_queue_faces(meshes[key] as MeshInstance3D)
	_add_trees(meshes)
	_add_plates()
	_loaded = true


# --- materials ------------------------------------------------------------------------------------

static var _materials: Dictionary = {}


static func material_for(name_hint: String) -> StandardMaterial3D:
	if _materials.has(name_hint):
		return _materials[name_hint]
	var m := StandardMaterial3D.new()
	m.roughness = 0.95
	match name_hint:
		"hill_terrain", "hill_parapet", "hill_tree":
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = false
		"hill_road":
			m.albedo_texture = load("res://assets/hill/road_ghat.png") as Texture2D
			m.uv1_scale = Vector3(1, 1, 1)
		"hill_road_bend":
			m.albedo_texture = load("res://assets/hill/road_ghat_bend.png") as Texture2D
		"hill_skirt":
			m.albedo_color = Color(0.36, 0.2, 0.12)
		"hill_pad":
			m.albedo_color = Color(0.45, 0.43, 0.40)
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


func _style(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i)
		var hint := src.resource_name if src != null else ""
		mi.set_surface_override_material(i, material_for(hint))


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

func _add_trees(meshes: Dictionary) -> void:
	for kind in TREE_MODELS.size():
		var proto := meshes.get(TREE_MODELS[kind]) as MeshInstance3D
		if proto == null:
			continue
		var blocks: Dictionary = {}
		for i in data.trees.size():
			if data.tree_kinds[i] != kind:
				continue
			var t := data.trees[i]
			var key := Vector2i(floori(t.x / TREE_BLOCK), floori(t.z / TREE_BLOCK))
			if not blocks.has(key):
				blocks[key] = []
			(blocks[key] as Array).append(i)
		for key: Vector2i in blocks:
			var ids := blocks[key] as Array
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = proto.mesh
			mm.instance_count = ids.size()
			for j in ids.size():
				var t := data.trees[int(ids[j])]
				var yaw := fposmod(t.x * 0.37 + t.z * 0.11, TAU)
				var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * t.w)
				mm.set_instance_transform(j, Transform3D(b, Vector3(t.x, t.y, t.z)))
			var inst := MultiMeshInstance3D.new()
			inst.name = "Trees_%d_%d_%d" % [kind, key.x, key.y]
			inst.multimesh = mm
			inst.material_override = material_for("hill_tree")
			inst.visibility_range_end = TREE_RANGE
			add_child(inst)


func tree_count() -> int:
	return data.trees.size()


# --- words ----------------------------------------------------------------------------------------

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
