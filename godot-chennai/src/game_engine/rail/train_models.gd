class_name TrainModels
extends RefCounted
## The trains' cars as merged meshes for instancing (G-328): each car type's GLB of each LOD
## (`assets/trains/*`, built by `tools/blender/vehicles/trains.py`) flattened into one mesh per
## material (body, bogies, wheelsets, pantographs), with the sliding door leaves kept apart so
## they can open, and the manifest's door, seat and length data. The trains view draws every car
## of a type and LOD with one `MultiMesh`, so a whole train is a few draw calls (the manifest's
## `draw_note`). Loads and merges on a worker thread.

const DIR := "res://assets/trains"
## Car types drawn with an owner-approved real shell (G-687, `assets/transport/`, `RealShell`).
## Only the looks change: doors, seats, length and floor stay the scripted car's, so boarding and
## driving are as before. The scripted bogies, wheels and underframe stay under the shell.
const REAL_COACHES: Dictionary[String, String] = {"lhb_coach": "coach_express"}
## The gap left between a fitted real shell and the car's coupler faces, metres (both ends).
const COUPLER_GAP := 0.6
## The game's four-car rakes per train type (estimated: real Chennai EMUs run 9 or 12 cars and
## expresses 18-24 coaches; the platforms and timetable are sized for four, as in the Three.js
## game). `@reversed` turns the car round (the rear cab).
const FORMATIONS := {
	"emu": ["emu_cab", "emu_motor", "emu_trailer", "emu_cab@reversed"],
	"emu_ac": ["emu_ac_cab", "emu_ac_motor", "emu_ac_trailer", "emu_ac_cab@reversed"],
	"express": ["wap7", "lhb_coach", "lhb_coach", "lhb_coach"],
	# G-464: the Metro's four-car set (real Chennai Metro sets are four cars too).
	"metro": ["metro_cab", "metro_car", "metro_car", "metro_cab@reversed"],
}


## One door leaf of a car: where it rests, which side, and how it slides open.
class Door:
	extends RefCounted
	var rest: Transform3D
	## -1 on the car's left (-X), +1 on its right (+X).
	var side: int = 1
	var slide: Vector3 = Vector3(0, 0, -1)
	var slide_m: float = 1.2


class CarType:
	extends RefCounted
	var name: String = ""
	## Merged meshes per LOD (0 near … 2 far) and the distance each is drawn to.
	var lods: Array[Mesh] = []
	var lod_end: PackedFloat32Array = PackedFloat32Array()
	var door_left: Mesh = null
	var door_right: Mesh = null
	var doors: Array[Door] = []
	var length: float = 21.95
	var width: float = 3.5
	var height: float = 4.1
	## The driver's seat (cab cars), car frame; and the floor height inside.
	var driver_seat: Vector3 = Vector3.ZERO
	var has_cab: bool = false
	var floor_height: float = 1.2
	var triangles: PackedInt32Array = PackedInt32Array()
	## The real model drawn for this car ("" = the scripted one), and the scripted meshes and
	## door leaves it stands in for (the measuring tool draws both).
	var real_id: String = ""
	var scripted_lods: Array[Mesh] = []
	var scripted_door_left: Mesh = null
	var scripted_door_right: Mesh = null


var types: Dictionary[String, CarType] = {}
var error: String = ""


## Loads every car type the formations use (worker thread).
static func load_all() -> TrainModels:
	var out := TrainModels.new()
	var names: Dictionary[String, bool] = {}
	for f: String in FORMATIONS.keys():
		for car: Variant in FORMATIONS[f] as Array:
			names[str(car).get_slice("@", 0)] = true
	for n: String in names.keys():
		var t := _load_type(n, true)
		if t == null:
			out.error = "Could not load the train car %s." % n
			continue
		out.types[n] = t
	return out


## `moving`: the car runs under the wire (`TrainsView`), so its lowered pantograph is left out.
static func _load_type(n: String, moving: bool = false) -> CarType:
	var manifest_text := FileAccess.get_file_as_string("%s/%s.json" % [DIR, n])
	var parsed: Variant = JSON.parse_string(manifest_text)
	if not parsed is Dictionary:
		return null
	var m: Dictionary = parsed
	var t := CarType.new()
	t.name = n
	var size: Dictionary = m.get("size_m", {})
	t.width = float(size.get("width", 3.5))
	t.height = float(size.get("height", 4.1))
	var faces: Dictionary = m.get("coupler_faces_z", {})
	t.length = absf(float(faces.get("front", -10.975))) + absf(float(faces.get("rear", 10.975)))
	var door_specs: Dictionary[String, Dictionary] = {}
	for d: Variant in m.get("doors", []) as Array:
		var dd: Dictionary = d
		door_specs[str(dd.get("node", ""))] = dd
	for lod: Variant in m.get("lods", []) as Array:
		var ld: Dictionary = lod
		var scene := load("%s/%s" % [DIR, str(ld.get("file", ""))]) as PackedScene
		if scene == null:
			return null
		var root := scene.instantiate() as Node3D
		var keep_doors := t.lods.is_empty()
		var merged := _merge(root, keep_doors, t, door_specs, moving)
		root.free()
		t.lods.append(merged)
		t.lod_end.append(float(ld.get("max_distance_m", 900.0)))
		t.triangles.append(int(ld.get("triangles", 0)))
	if REAL_COACHES.has(n):
		fit_real(t, REAL_COACHES[n])
	return t


## A car as the scripted manifest has it, with no real shell on it (`TransportModels` puts one
## on for the standing scenery).
static func load_car(n: String) -> CarType:
	return _load_type(n)


## Draws `t` with the real shell `id` from `dir` (`RealShell`): the shell above the floor, its
## painted doors on the car's doorways and cut out as the sliding leaves, over the scripted
## car's bogies, wheels and underframe. False, and `t` left as it was, when the real files are
## not all there.
static func fit_real(t: CarType, id: String, dir: String = TransportModels.DIR) -> bool:
	var base := dir.path_join(id)
	if not RealShell.SPECS.has(id) or not FileAccess.file_exists(base + ".json") or t.lods.is_empty():
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	if not parsed is Dictionary:
		return false
	var m: Dictionary = parsed
	var spec: Dictionary = RealShell.SPECS[id]
	var knots: Array = (spec.get("knots", []) as Array).duplicate(true)
	if not knots.is_empty():
		knots[0][1] = -(t.length - COUPLER_GAP) / 2.0
		knots[knots.size() - 1][1] = (t.length - COUPLER_GAP) / 2.0
	var shell_only := func(top: String) -> bool: return top == "body" or top.begins_with("pantograph")
	var lods: Array[Mesh] = []
	var ends := PackedFloat32Array()
	var tris := PackedInt32Array()
	var leaves: Dictionary[int, Mesh] = {}
	var distances: Array = m.get("lod_distances_m", [])
	var files: Array = m.get("lods", [])
	for i in files.size():
		var ld: Dictionary = files[i]
		var path := dir.path_join(str(ld.get("file", "")))
		if not ResourceLoader.exists(path):
			return false
		var scene := load(path) as PackedScene
		if scene == null:
			return false
		var root := scene.instantiate() as Node3D
		var shell := RealShell.read_scene(root, shell_only, spec.get("drop", []) as Array)
		root.free()
		RealShell.clip(shell, 1, float(spec["cut"]), true)
		RealShell.fit(shell, knots, float(spec["cut"]), float(spec["floor"]), float(spec["top"]))
		if i == 0 and spec.has("door") and not t.doors.is_empty():
			var door: Array = spec["door"]
			for side: int in [-1, 1]:
				# The doorways at both ends, each side; the +Z one's paint becomes the leaf.
				var taken := RealShell.cut_doorway(shell, side, door)
				RealShell.cut_doorway(shell, side, [-float(door[1]), -float(door[0]), door[2], door[3]])
				if not taken.is_empty():
					leaves[side] = RealShell.leaf_mesh(taken, side, Vector3(side * 1.575, 0.0, float(door[0])))
		# The scripted bogies, wheelsets and underframe (not its painted body).
		var under := RealShell.read_mesh(t.lods[mini(i, t.lods.size() - 1)], "livery")
		RealShell.clip(under, 1, float(spec["under"]), false)
		shell.append_array(under)
		if spec.has("lining") and i == 0:
			shell.append(RealShell.lining(spec["lining"] as Array))
		var mesh := RealShell.commit(shell)
		lods.append(mesh)
		ends.append(float(distances[i]) if i < distances.size() else 900.0)
		tris.append(RealShell.triangles(mesh))
	if lods.is_empty():
		return false
	t.scripted_lods = t.lods
	t.scripted_door_left = t.door_left
	t.scripted_door_right = t.door_right
	t.lods = lods
	t.lod_end = ends
	t.triangles = tris
	t.door_left = leaves.get(-1, t.door_left)
	t.door_right = leaves.get(1, t.door_right)
	t.real_id = id
	return true


## Flattens every mesh under `root` into one mesh per material; door leaves (LOD 0) become the
## type's door meshes. Seats and the floor come from the named marker nodes.
static func _merge(root: Node3D, keep_doors: bool, t: CarType, door_specs: Dictionary[String, Dictionary], moving: bool = false) -> Mesh:
	var by_material: Dictionary[Material, SurfaceTool] = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c: Node in node.get_children():
			stack.append(c)
		if node is Node3D and keep_doors:
			var n3 := node as Node3D
			if n3.name == &"seat_driver":
				t.driver_seat = _relative(root, n3).origin
				t.has_cab = true
			elif n3.name == &"standing_area":
				t.floor_height = _relative(root, n3).origin.y
		if not node is MeshInstance3D:
			continue
		var mi := node as MeshInstance3D
		var xform := _relative(root, mi)
		# The lowered pantograph is left out: `Pantograph` draws the raised one on the wire.
		if moving and String(mi.name).begins_with("pantograph") and Pantograph.SPECS.has(t.name):
			continue
		var is_door := String(mi.name).begins_with("door_")
		if is_door:
			if not keep_doors:
				continue
			var spec: Dictionary = door_specs.get(String(mi.name), {})
			var door := Door.new()
			door.rest = xform
			door.side = -1 if String(mi.name).begins_with("door_l") else 1
			var sl: Array = spec.get("slide", [0, 0, -1])
			door.slide = Vector3(float(sl[0]), float(sl[1]), float(sl[2]))
			door.slide_m = float(spec.get("slide_m", 1.2))
			t.doors.append(door)
			if door.side < 0 and t.door_left == null:
				t.door_left = mi.mesh
			elif door.side > 0 and t.door_right == null:
				t.door_right = mi.mesh
			continue
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat == null:
				mat = StandardMaterial3D.new()
			if not by_material.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_material[mat] = st
			by_material[mat].append_from(mesh, s, xform)
	var out := ArrayMesh.new()
	for mat: Material in by_material.keys():
		var st: SurfaceTool = by_material[mat]
		st.set_material(mat)
		st.commit(out)
	return out


static func _relative(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static var _formations: Dictionary[String, Array] = {}


## The cars of a train type, front first: car type names and whether each is turned round (cached).
static func formation(train_type: String) -> Array[Array]:
	if _formations.has(train_type):
		return _formations[train_type]
	var out: Array[Array] = []
	var cars: Array = FORMATIONS.get(train_type, FORMATIONS["emu"])
	for c: Variant in cars:
		var s := str(c)
		out.append([s.get_slice("@", 0), s.ends_with("@reversed")])
	_formations[train_type] = out
	return out


## Distance from the middle of a train to each car's middle (front car first, positive ahead).
var _offsets: Dictionary[String, PackedFloat32Array] = {}


func car_offsets(train_type: String) -> PackedFloat32Array:
	if _offsets.has(train_type):
		return _offsets[train_type]
	var f := formation(train_type)
	var lengths := PackedFloat32Array()
	var total := 0.0
	for c in f:
		var t: CarType = types.get(str(c[0]), null)
		var l := t.length if t != null else 21.95
		lengths.append(l)
		total += l
	var out := PackedFloat32Array()
	var at := total / 2.0
	for l in lengths:
		out.append(at - l / 2.0)
		at -= l
	_offsets[train_type] = out
	return out


func train_length(train_type: String) -> float:
	var offsets := car_offsets(train_type)
	var f := formation(train_type)
	var first: CarType = types.get(str(f[0][0]), null)
	var last: CarType = types.get(str(f[f.size() - 1][0]), null)
	var lf := first.length if first != null else 21.95
	var ll := last.length if last != null else 21.95
	return offsets[0] - offsets[offsets.size() - 1] + (lf + ll) / 2.0
