class_name TransportScenery
extends Node3D
## Standing transport scenery (G-686): the stabled scenery train (its wheels never turn: it is
## not a train of the timetable), airliners and a helicopter on the airport's apron, a parked bus
## at every bus stand and rowing boats by the Marina's boat landings. Nothing here can be driven
## or boarded. One `MultiMesh` per model and LOD, so all the copies in view cost a few draw
## calls; the manifests' LOD and hide distances; solid boxes only close to the player. Spots in
## `transport_spots.json` (world metres, TD-2). The node stays at the scene's zero and writes
## scene positions, again after a floating-origin move.

const SPOTS_PATH := "res://src/game_engine/transport_scenery/transport_spots.json"
const SITES_PATH := "res://data/places/sites.json"
## Spots this close to the player are solid, metres.
const SOLID_RANGE := 150.0
const CHECK_EVERY := 0.25
## Most copies of one model and LOD drawn at once.
const CAPACITY := 64


class Spot:
	extends RefCounted
	var model: String = ""
	var at: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	## Height of the model's origin above the drawn ground.
	var lift: float = 0.0
	## The LOD drawn now (-1: not drawn).
	var lod: int = -1
	var body: StaticBody3D = null


## Streams round `world.streamer.focus`; null (tests) uses `focus` and flat, ready ground.
var world: CityWorld = null
var focus: Vector2 = Vector2.ZERO
var spots: Array[Spot] = []
var models: Dictionary[String, TransportModels.Model] = {}
## Counts for tests and the measuring tool.
var drawn: int = 0
var solid_spots: int = 0
var drawn_triangles: int = 0
var _multi: Dictionary[String, MultiMeshInstance3D] = {}
var _clock: float = CHECK_EVERY


static func make(city: CityWorld) -> TransportScenery:
	var s := TransportScenery.new()
	s.name = "TransportScenery"
	s.world = city
	return s


## The fixed spots of the data file plus, for each of its site rules, one spot at every place of
## that kind (`data/places/sites.json`), set off in the place's own frame. Pure data.
static func load_spots(path: String = SPOTS_PATH, sites_path: String = SITES_PATH) -> Array[Spot]:
	var out: Array[Spot] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return out
	var doc: Dictionary = parsed
	for e: Dictionary in doc.get("fixed", []) as Array:
		var s := Spot.new()
		s.model = str(e["model"])
		s.at = Vector2(float(e["x"]), float(e["z"]))
		s.yaw = deg_to_rad(float(e.get("yaw_deg", 0.0)))
		s.lift = float(e.get("lift", 0.0))
		out.append(s)
	var sites_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(sites_path))
	var rows: Array = []
	if sites_parsed is Dictionary:
		rows = (sites_parsed as Dictionary).get("sites", [])
	var rules: Array = doc.get("sites", [])
	for row: Array in rows:
		for rule: Dictionary in rules:
			if str(rule["kind"]) != str(row[0]):
				continue
			var site := PlaceCatalog.Site.new()
			site.origin = Vector2(float(row[1]), float(row[2]))
			site.yaw = deg_to_rad(float(row[3]))
			var local: Array = rule["at"]
			var s := Spot.new()
			s.model = str(rule["model"])
			s.at = site.to_world(Vector3(float(local[0]), 0.0, float(local[1])))
			s.yaw = site.yaw + deg_to_rad(float(rule.get("yaw_deg", 0.0)))
			s.lift = float(rule.get("lift", 0.0))
			out.append(s)
	return out


func _ready() -> void:
	WorldOrigin.shifted.connect(_on_shifted)
	if spots.is_empty():
		setup(load_spots())


## Loads each model the spots use once and makes its batches.
func setup(list: Array[Spot], dir: String = TransportModels.DIR) -> void:
	spots = list
	for s in spots:
		if models.has(s.model):
			continue
		var m := TransportModels.load_model(s.model, dir)
		if m == null:
			continue
		models[s.model] = m
		for lod in m.lods.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m.lods[lod]
			mm.instance_count = CAPACITY
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d" % [s.model, lod]
			mmi.multimesh = mm
			mmi.visible = false
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(mmi)
			_multi["%s:%d" % [s.model, lod]] = mmi


func _process(delta: float) -> void:
	_clock += delta
	if _clock < CHECK_EVERY:
		return
	_clock = 0.0
	if world != null:
		if not world.streamer.active:
			return
		focus = world.streamer.focus
	refresh()


## Places every spot within its model's hide distance of the focus, on ground that has loaded.
func refresh() -> void:
	var placed: Dictionary[String, Array] = {}
	drawn = 0
	solid_spots = 0
	drawn_triangles = 0
	for s in spots:
		var m: TransportModels.Model = models.get(s.model, null)
		if m == null:
			continue
		var d := s.at.distance_to(focus)
		s.lod = m.lod_at(d)
		if s.lod >= 0 and world != null and not world.world_ready_around(s.at, 1.0):
			s.lod = -1
		if s.lod < 0:
			_unsolid(s)
			continue
		var xf := transform_of(s)
		var key := "%s:%d" % [s.model, s.lod]
		if not placed.has(key):
			placed[key] = []
		if placed[key].size() < CAPACITY:
			placed[key].append(xf)
			drawn += 1
			drawn_triangles += m.triangles[s.lod]
		if d < SOLID_RANGE:
			solid_spots += 1
			if s.body == null:
				_solidify(s, m)
			s.body.transform = xf
		else:
			_unsolid(s)
	for key: String in _multi.keys():
		var mmi := _multi[key]
		var list: Array = placed.get(key, [])
		mmi.visible = not list.is_empty()
		mmi.multimesh.visible_instance_count = list.size()
		var box := AABB()
		for i in list.size():
			var xf: Transform3D = list[i]
			mmi.multimesh.set_instance_transform(i, xf)
			var one := xf * mmi.multimesh.mesh.get_aabb()
			box = one if i == 0 else box.merge(one)
		mmi.custom_aabb = box


## How many copies of a model are drawn at a LOD.
func shown(model: String, lod: int) -> int:
	var key := "%s:%d" % [model, lod]
	return _multi[key].multimesh.visible_instance_count if _multi.has(key) else 0


## Batches with something in them (each costs its mesh's surfaces in draw calls).
func draw_calls() -> int:
	var n := 0
	for key: String in _multi.keys():
		if _multi[key].visible:
			n += _multi[key].multimesh.mesh.get_surface_count()
	return n


## Where a spot's model stands in the scene.
func transform_of(s: Spot) -> Transform3D:
	var ground := 0.0
	if world != null and world.drawn_ground != null:
		ground = clampf(world.drawn_ground.height_at(s.at, 0.0), 0.0, 0.4)
	return Transform3D(Basis(Vector3.UP, s.yaw), WorldOrigin.to_scene(s.at, ground + s.lift))


func _solidify(s: Spot, m: TransportModels.Model) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	for solid in m.solids:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = solid.size
		cs.shape = box
		cs.position = solid.centre
		body.add_child(cs)
	add_child(body)
	s.body = body


func _unsolid(s: Spot) -> void:
	if s.body != null:
		s.body.queue_free()
		s.body = null


func _on_shifted(_offset: Vector3) -> void:
	refresh()
