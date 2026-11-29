class_name TransportModels
extends RefCounted
## The owner-approved real transport models (`assets/transport/`, Sketchfab, CC BY: the credit is
## in each manifest) flattened into one mesh per LOD, one surface per material, so any number of
## copies draws through one `MultiMesh` per model and LOD (G-685). A model whose real files are
## missing falls back to the scripted model of the same kind; one with no scripted stand-in (the
## boat; the track falls back to `RailGeometry`) is left out. Safe on a worker thread.

const DIR := "res://assets/transport"
## The scripted model (path without ".json") each real id falls back to.
const FALLBACKS: Dictionary[String, String] = {
	"coach_express": "res://assets/trains/lhb_coach",
	"loco_wap7": "res://assets/trains/wap7",
	"airliner_narrowbody": "res://assets/aircraft/airliner",
	"helicopter_utility": "res://assets/aircraft/helicopter",
	"bus_suburban": "res://assets/vehicles/bus_mofussil",
}


## Train shells stand on a scripted car's bogies and underframe (`RealShell`): real id -> car.
const TRAIN_CARS: Dictionary[String, String] = {"coach_express": "lhb_coach", "loco_wap7": "wap7"}


## A solid box in the model's frame.
class Solid:
	extends RefCounted
	var centre: Vector3 = Vector3.ZERO
	var size: Vector3 = Vector3.ONE


class Model:
	extends RefCounted
	var id: String = ""
	## True for the real model, false for the scripted stand-in.
	var real: bool = false
	## One merged mesh per LOD (0 near … 2 far), the distance each is drawn to (the last is the
	## manifest's hide distance) and the manifest's triangle counts.
	var lods: Array[Mesh] = []
	var lod_end: PackedFloat32Array = PackedFloat32Array()
	var triangles: PackedInt32Array = PackedInt32Array()
	var solids: Array[Solid] = []

	func hide_distance() -> float:
		return lod_end[lod_end.size() - 1] if not lod_end.is_empty() else 0.0

	## The LOD drawn at `distance`, or -1 beyond the hide distance.
	func lod_at(distance: float) -> int:
		for l in lods.size():
			if distance < lod_end[l]:
				return l
		return -1


## The model `id` from `dir`, else its scripted stand-in, else null.
static func load_model(id: String, dir: String = DIR) -> Model:
	var out := _read_train(id, dir) if TRAIN_CARS.has(id) else _read(id, dir.path_join(id), true)
	if out == null and FALLBACKS.has(id):
		out = _read(id, FALLBACKS[id], false)
	return out


## A standing rail car: the real shell on the scripted car's running gear, doors shut, the
## length and solid box of the game's car (so a stabled rake couples up like a running one).
static func _read_train(id: String, dir: String) -> Model:
	var car_name: String = TRAIN_CARS[id]
	var car := TrainModels.load_car(car_name)
	if car == null:
		return null
	# The coach comes fitted from the shipped folder already: start again from `dir`.
	if car.real_id != "":
		car.lods = car.scripted_lods
		car.door_left = car.scripted_door_left
		car.door_right = car.scripted_door_right
		car.real_id = ""
	if not TrainModels.fit_real(car, id, dir):
		return null
	var out := Model.new()
	out.id = id
	out.real = true
	out.lod_end = car.lod_end
	for l in car.lods.size():
		var mesh := car.lods[l]
		if l == 0 and not car.doors.is_empty():
			var parts := RealShell.read_mesh(mesh, "")
			for door in car.doors:
				var leaf := car.door_left if door.side < 0 else car.door_right
				if leaf == null:
					continue
				var shut := RealShell.read_mesh(leaf, "")
				for part in shut:
					for poly in part.polys:
						for i in poly.size():
							var c := (poly[i] as PackedVector3Array).duplicate()
							c[0] = door.rest * c[0]
							poly[i] = c
				parts.append_array(shut)
			mesh = RealShell.commit(parts)
		out.lods.append(mesh)
		out.triangles.append(RealShell.triangles(mesh))
	var scripted := _manifest("%s/%s" % [TrainModels.DIR, car_name])
	for c: Variant in scripted.get("collision", []) as Array:
		var solid := _solid(c as Dictionary)
		if solid != null:
			out.solids.append(solid)
	return out


static func _manifest(base: String) -> Dictionary:
	if not FileAccess.file_exists(base + ".json"):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


static func _read(id: String, base: String, real: bool) -> Model:
	var m := _manifest(base)
	var lods: Array = m.get("lods", [])
	if lods.is_empty():
		return null
	var distances: Array = m.get("lod_distances_m", [])
	var out := Model.new()
	out.id = id
	out.real = real
	for i in lods.size():
		var ld: Dictionary = lods[i]
		var path := base.get_base_dir().path_join(str(ld.get("file", "")))
		if not ResourceLoader.exists(path):
			return null
		var scene := load(path) as PackedScene
		if scene == null:
			return null
		var root := scene.instantiate() as Node3D
		out.lods.append(merged_mesh(root))
		root.free()
		out.lod_end.append(float(distances[i]) if i < distances.size() else float(ld.get("max_distance_m", 900.0)))
		out.triangles.append(int(ld.get("triangles", 0)))
	for c: Variant in m.get("collision", []) as Array:
		var solid := _solid(c as Dictionary)
		if solid != null:
			out.solids.append(solid)
	return out


## Boxes of a manifest's collision list ("size", or the scripted manifests' "half_extents"; a
## fuselage capsule becomes its box). The overall bounds and the rotor disc are not solid.
static func _solid(c: Dictionary) -> Solid:
	var note := str(c.get("note", ""))
	if note.begins_with("overall") or note.contains("rotor"):
		return null
	var s := Solid.new()
	var at: Array = c.get("centre", [0, 0, 0])
	s.centre = Vector3(float(at[0]), float(at[1]), float(at[2]))
	var shape := str(c.get("shape", ""))
	if shape == "box":
		var size: Array = c.get("size", [])
		var half: Array = c.get("half_extents", [])
		if size.size() == 3:
			s.size = Vector3(float(size[0]), float(size[1]), float(size[2]))
		elif half.size() == 3:
			s.size = Vector3(float(half[0]), float(half[1]), float(half[2])) * 2.0
		else:
			return null
	elif shape == "capsule":
		var r := float(c.get("radius", 1.0))
		s.size = Vector3(r * 2.0, r * 2.0, float(c.get("height", r * 2.0)))
	else:
		return null
	return s


## Every mesh under `root` in one mesh with one surface per material. `fit` (when given) may
## change a part's placement: (name of its top node under the root, transform) -> transform.
static func merged_mesh(root: Node3D, fit: Callable = Callable()) -> ArrayMesh:
	var by_material: Dictionary[Material, SurfaceTool] = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c: Node in node.get_children():
			stack.append(c)
		if not node is MeshInstance3D:
			continue
		var mi := node as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var top: Node = mi
		var cur: Node = mi
		while cur != null and cur != root:
			xf = (cur as Node3D).transform * xf
			top = cur
			cur = cur.get_parent()
		if fit.is_valid():
			xf = fit.call(String(top.name), xf) as Transform3D
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat == null:
				mat = StandardMaterial3D.new()
			if not by_material.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_material[mat] = st
			by_material[mat].append_from(mesh, s, xf)
	var out := ArrayMesh.new()
	for mat: Material in by_material.keys():
		var st: SurfaceTool = by_material[mat]
		st.set_material(mat)
		st.commit(out)
	return out
