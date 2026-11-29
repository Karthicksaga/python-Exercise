extends SceneTree
## Puts the two "real Chennai" prototype buildings (`assets/buildings/proto_real`) on empty plots
## beside the start and photographs them among the streamed city's own buildings, in the
## Compatibility renderer. Not a test; output is not committed.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 915x412 --script res://tests/tools/proto_in_city_shot.gd -- --out=res://tests/out/shots/proto_city.png [--hour=16.5]
##
## Each prototype has a few candidate plots (world metres, yaw); the first whose corners are in no
## OSM building and on no carriageway is used. Prints where they went.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"
const DIR := "res://assets/buildings/proto_real/"
## [glb, atlas, size (width, depth) in metres, candidates [x, z, yaw_deg]...]
const PROTOS := [
	["proto_anna_nagar_house", Vector2(14.4, 22.4), [Vector3(21.0, 62.0, 90.0), Vector3(21.0, 94.0, 90.0), Vector3(-6.0, 62.0, -90.0), Vector3(-6.0, 94.0, -90.0)]],
	["proto_avenue_shops", Vector2(12.0, 18.0), [Vector3(19.5, 22.0, 90.0), Vector3(19.5, -2.0, 90.0), Vector3(-4.0, 22.0, -90.0), Vector3(-4.0, -2.0, -90.0)]],
]


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	await process_frame
	var out := _arg("out", "user://proto_city.png")
	var hour := float(_arg("hour", "16.5"))
	var source: WorldSource = FileWorldSource.new()
	if RegionalWorldSource.available():
		source = RegionalWorldSource.new()
	source.open()
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
	root.add_child(city)
	await city.call("setup", source)
	var spawn: Dictionary = city.get("spawn")
	var point: Vector2 = spawn["point"]
	var layouts: RefCounted = city.get("layouts")
	var origin: Node = root.get_node("/root/WorldOrigin")
	var placed: Array[Vector3] = []
	var protos: Array = PROTOS.duplicate()
	var models_arg := _arg("models", "")
	if models_arg != "":
		protos = []
		for item in models_arg.split(","):
			var parts := item.split(":")
			var wd := (parts[1] if parts.size() > 1 else "10x10").split("x")
			protos.append([parts[0], Vector2(float(wd[0]), float(wd[1])), []])
	var buildings: Array[Building] = []
	for cell in source.chunks_near(point, 200.0):
		var chunk := source.read_chunk(cell)
		if chunk != null:
			source.apply_fusion(chunk)  # the added estimated buildings count as occupied plots too
			buildings.append_array(chunk.buildings)
	var boxes := StreetFurniture.building_boxes(buildings)
	# Candidate plots: along the start's avenue (north-south through the spawn), both kerbs,
	# every 3 m, nearest the spawn first; the listed candidates are tried before them.
	var road_x := point.x
	var half_w := 5.0
	var taken: Array[Vector3] = []
	for p: Array in protos:
		var size: Vector2 = p[1]
		var cands: Array[Vector3] = []
		for c: Vector3 in p[2]:
			cands.append(c)
		for k in 140:
			var dz := (k / 2 + 1) * 2.0 * (1.0 if k % 2 == 0 else -1.0)
			cands.append(Vector3(road_x + half_w + 2.5, point.y + dz, -90.0))
			cands.append(Vector3(road_x - half_w - 2.5, point.y + dz, 90.0))
		var chosen := Vector3(INF, INF, 0)
		for cand: Vector3 in cands:
			var clash := false
			for t in taken:
				if absf(t.z - cand.z) < 1.0 and absf(t.y - cand.y) < 30.0:
					clash = true
			if clash:
				continue
			if _free(cand, size, buildings, boxes, layouts, source):
				chosen = cand
				break
		if chosen.x != INF:
			taken.append(chosen)
		if chosen.x == INF:
			print("proto_in_city: no free plot for ", p[0])
			continue
		var node := _load(DIR + String(p[0]) + ".glb", DIR + String(p[0]) + "_atlas.png")
		if node == null:
			continue
		node.add_to_group(StringName(origin.get("GROUP")))
		city.add_child(node)
		node.global_position = origin.call("to_scene", Vector2(chosen.x, chosen.y), 0.0)
		node.rotation_degrees.y = chosen.z
		placed.append(chosen)
		print("proto_in_city: %s at %s yaw %.0f" % [p[0], Vector2(chosen.x, chosen.y), chosen.z])
	var game_loop: Node = root.get_node_or_null("/root/GameLoop")
	if game_loop != null and game_loop.get("clock") != null:
		(game_loop.get("clock") as RefCounted).set("hour", hour)
	# One picture per placed prototype from the pavement opposite, and one wide shot of the first.
	var shots: Array = []
	for i in placed.size():
		var c := placed[i]
		var size: Vector2 = protos[i][1] if i < protos.size() else Vector2(14, 20)
		var yaw := deg_to_rad(c.z)
		var ax := Vector2(cos(yaw), -sin(yaw))
		var az := Vector2(sin(yaw), cos(yaw))
		var o := Vector2(c.x, c.y)
		var mid := o + ax * size.x * 0.5
		# The street face is at local +z, which the yaw turns towards the road: the eye goes that way.
		var back := clampf(size.x * 1.1, 9.0, 16.0)
		shots.append([out.get_basename() + "_%d.png" % i, o + az * back + ax * (size.x * 0.5 - back * 0.55), mid + az * 2.0 - ax * 1.0, clampf(size.x * 0.25, 1.9, 2.8)])
		if i == 0:
			shots.append([out.get_basename() + "_wide.png", o + az * 24.0 + ax * (size.x * 0.5 - 16.0), mid - az * 2.0, 4.0])
	if shots.is_empty():
		shots.append([out, point, point + Vector2(0, -10), 3.0])
	var first := true
	for sh: Array in shots:
		var eye: Vector2 = sh[1]
		var at: Vector2 = sh[2]
		var to := at - eye
		var heading := atan2(-to.x, -to.y)
		city.call("look_at_world", eye, heading, 0.5, float(sh[3]))
		if first:
			(city.get("streamer") as Node).call("fill_now")
			await city.call("wait_ready_around", eye)
			for k in 60 * 2:
				await physics_frame
			first = false
		for k in 8:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		print("proto_in_city shot ", sh[0], " ", error_string(img.save_png(String(sh[0]))))
	quit(0)


## No corner of the plot in a building and none on a drivable road's carriageway.
func _free(cand: Vector3, size: Vector2, buildings: Array[Building], boxes: Array[Rect2], layouts: RefCounted, source: WorldSource) -> bool:
	var yaw := deg_to_rad(cand.z)
	# The model's local frame after export: x across the width, +z towards the street, origin at
	# the street-side west corner. In world metres (x east, z south) with a yaw about up.
	var ax := Vector2(cos(yaw), -sin(yaw))  # local +x in world (x, z)
	var az := Vector2(sin(yaw), cos(yaw))   # local +z in world
	var o := Vector2(cand.x, cand.y)
	var layout: RefCounted = layouts.call("layout_for", source.cell_at(o))
	for fx: float in [0.1, 0.5, 0.9]:
		for fz: float in [0.1, 0.5, 0.9]:
			var q := o + ax * size.x * fx - az * size.y * fz
			if StreetFurniture.in_building(buildings, boxes, q, 0.2):
				return false
			if layout.call("on_other_road", q, -1, 0.5):
				return false
	return true


func _load(path: String, atlas: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("cannot load " + path)
		return null
	var scene := doc.generate_scene(state) as Node3D
	var image := Image.load_from_file(ProjectSettings.globalize_path(atlas))
	if image == null:
		return null
	image.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.roughness = 0.92
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	for n in scene.find_children("*", "ImporterMeshInstance3D", true, false):
		var imi := n as ImporterMeshInstance3D
		var mi := MeshInstance3D.new()
		mi.name = imi.name
		mi.transform = imi.transform
		mi.mesh = imi.mesh.get_mesh()
		var parent := imi.get_parent()
		parent.remove_child(imi)
		parent.add_child(mi)
		imi.free()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).begins_with("COL_"):
			mi.visible = false
			continue
		mi.material_override = mat
	return scene
