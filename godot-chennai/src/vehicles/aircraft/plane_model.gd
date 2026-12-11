class_name PlaneModel
extends Node3D
## An aeroplane's look (decision G-2002): the original light aircraft or airliner of
## `assets/aircraft/light_aircraft.json` / `airliner.json` (Blender by script,
## `tools/blender/vehicles/aircraft.py`), its LOD GLBs one above the other with visibility ranges
## (as `HeliModel`), and its moving parts driven from the flight state: propeller or fans spinning
## with thrust, flaps, ailerons, elevator(s) and rudder following the controls, the light
## aircraft's nose wheel steering, the airliner's gear legs retracting, wheels rolling, and doors
## swinging on their hinges. Node names are the GLBs' own (checked with a headless script, 11 Dec
## 2026; `test_player_plane` checks they are still there); each part turns about its node origin
## (the manifest's pivot) on the manifest's axis. Frame: metres, +Y up, nose -Z, wheels on y = 0,
## origin on the ground under the main wheels.
##
## LOD 1 and 2 have no door nodes (LOD 2 neither surfaces nor wheels): those parts move only on the
## LODs that have them, so a model made with `near_lod` 1 (phones) shows its doors shut. The
## manifest JSONs are not exported to the APK, so the pivot table is copied here.

const DIR := "res://assets/aircraft/"
## Propeller and fan turn rates at full thrust (rad/s; the manifest's rpm would strobe at 30 fps).
const PROP_SPIN := 32.0
const FAN_SPIN := 14.0
const DOOR_TIME := 1.6

static var _scenes: Dictionary[String, PackedScene] = {}
static var _paint_cache: Dictionary[String, StandardMaterial3D] = {}

var type: StringName = &"light"
var _nodes: Array[Node3D] = []
var _rests: Array[Basis] = []
var _axes: Array[Vector3] = []
var _roles: Array[StringName] = []
var _lo: PackedFloat32Array = PackedFloat32Array()
var _hi: PackedFloat32Array = PackedFloat32Array()
var _spinners: Array[Node3D] = []
var _spin_rates: PackedFloat32Array = PackedFloat32Array()
var _wheels: Array[Node3D] = []
var _wheel_radii: PackedFloat32Array = PackedFloat32Array()
var door_amount := 0.0


static func files(t: StringName) -> Array[String]:
	if t == &"airliner":
		return ["airliner.glb", "airliner_lod1.glb", "airliner_lod2.glb"]
	return ["light_aircraft.glb", "light_aircraft_lod1.glb", "light_aircraft_lod2.glb"]


## Where each LOD stops being drawn (the manifests' max_distance_m).
static func lod_ends(t: StringName) -> Array[float]:
	if t == &"airliner":
		return [90.0, 600.0, 4000.0]
	return [40.0, 250.0, 2000.0]


## The manifest's moving parts: [node, role, axis, degrees at rest/"down", degrees at the other end].
## Roles: flap (0..max with the flaps), aileron, elevator, rudder (min..max both ways, trailing
## edge down/right positive), steer (nose wheel), gear (rest = down, other = up), door (closed, open).
static func parts(t: StringName) -> Array[Array]:
	if t == &"airliner":
		return [
			["flap_r", &"flap", Vector3(0.9639, 0.0843, 0.2526), 0.0, 35.0],
			["flap_l", &"flap", Vector3(-0.9639, 0.0843, 0.2526), 0.0, 35.0],
			["aileron_r", &"aileron_r", Vector3(0.9639, 0.0843, 0.2526), -25.0, 25.0],
			["aileron_l", &"aileron_l", Vector3(-0.9639, 0.0843, 0.2526), -25.0, 25.0],
			["elevator_r", &"elevator", Vector3(0.9472, 0.0758, 0.3116), -25.0, 20.0],
			["elevator_l", &"elevator", Vector3(-0.9472, 0.0758, 0.3116), -25.0, 20.0],
			["rudder", &"rudder", Vector3(0.0, 0.898, 0.44), -30.0, 30.0],
			["gear_nose", &"gear", Vector3(1.0, 0.0, 0.0), 0.0, -95.0],
			["gear_main_r", &"gear", Vector3(0.0, 0.0, -1.0), 0.0, 90.0],
			["gear_main_l", &"gear", Vector3(0.0, 0.0, 1.0), 0.0, 90.0],
			["door_fwd_l", &"door", Vector3(0.0, 1.0, 0.0), 0.0, -150.0],
		]
	return [
		["flap_r", &"flap", Vector3(0.9996, 0.03, 0.0), 0.0, 30.0],
		["flap_l", &"flap", Vector3(-0.9996, 0.03, 0.0), 0.0, 30.0],
		["aileron_r", &"aileron_r", Vector3(0.9961, 0.0299, -0.0825), -20.0, 20.0],
		["aileron_l", &"aileron_l", Vector3(-0.9961, 0.0299, -0.0825), -20.0, 20.0],
		["elevator", &"elevator", Vector3(1.0, 0.0, 0.0), -25.0, 15.0],
		["rudder", &"rudder", Vector3(0.0, 0.9217, 0.388), -25.0, 25.0],
		["gear_nose", &"steer", Vector3(0.0, 1.0, 0.0), -30.0, 30.0],
		["door_r", &"door", Vector3(0.0, 1.0, 0.0), 0.0, 75.0],
		["door_l", &"door", Vector3(0.0, 1.0, 0.0), 0.0, -75.0],
	]


## Spinning parts: [node, rad/s at full thrust].
static func spinners(t: StringName) -> Array[Array]:
	if t == &"airliner":
		return [["fan_l", FAN_SPIN], ["fan_r", FAN_SPIN]]
	return [["propeller", PROP_SPIN]]


static func wheels(t: StringName) -> Array[Array]:
	if t == &"airliner":
		return [["wheel_nose_l", 0.37], ["wheel_nose_r", 0.37], ["wheel_main_li", 0.58], ["wheel_main_lo", 0.58],
			["wheel_main_ri", 0.58], ["wheel_main_ro", 0.58]]
	return [["wheel_nose", 0.19], ["wheel_main_l", 0.25], ["wheel_main_r", 0.25]]


## Loads the LOD scenes on worker threads through `ThreadedLoads` (G-1153); `from_lod` skips the
## nearer ones nobody will draw. "" or the error.
static func load_scenes(tree: SceneTree, t: StringName, from_lod: int = 0) -> String:
	var names := files(t)
	var wanted: Array[String] = []
	for i in range(clampi(from_lod, 0, names.size() - 1), names.size()):
		var p := DIR + names[i]
		if _scenes.has(p):
			continue
		if ThreadedLoads.request(p) != OK:
			return "Could not start loading %s." % p
		wanted.append(p)
	for p in wanted:
		while ThreadedLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var s := ThreadedLoads.take(p) as PackedScene
		if s == null:
			return "Could not load %s." % p
		_scenes[p] = s
	return ""


static func loaded(t: StringName, lod: int) -> bool:
	var names := files(t)
	return _scenes.has(DIR + names[clampi(lod, 0, names.size() - 1)])


## A model of `t` drawn with `near_lod` up close and the coarser ones farther; `paint` on the light
## aircraft's `paint` material (the airliner keeps its invented livery). Null when not loaded.
static func make(t: StringName, near_lod: int, paint: Color) -> PlaneModel:
	var names := files(t)
	var first := clampi(near_lod, 0, names.size() - 1)
	if not loaded(t, first):
		return null
	var m := PlaneModel.new()
	m.name = "PlaneModel"
	m.type = t
	var ends := lod_ends(t)
	var begin := 0.0
	for i in range(first, names.size()):
		var p := DIR + names[i]
		if not _scenes.has(p):
			continue
		var inst := _scenes[p].instantiate() as Node3D
		inst.name = "Lod%d" % i
		if t == &"light" and i == 0:
			_lighten_cabin(inst)
		m.add_child(inst)
		m._style(inst, paint, begin, ends[i], i == first)
		m._find_parts(inst)
		begin = ends[i]
	return m


## The light aircraft's cabin (seats, floor, panel) is baked into the body in one dark swatch of
## the colour atlas, which reads as black holes through an open door, and its floor slab pokes out
## under the hull. Re-point those faces at the light-grey swatch and pull the floor inside the hull.
## Done once on the shared mesh (the rebuilt mesh is cached); the .glb stays as the generator wrote it.
const CABIN_SWATCH_UV := Vector2(0.5625, 0.3125)
const CABIN_DARK_CELL := Vector2(0.6875, 0.1875)  # atlas cell of colour 3f3c38, used only by the cabin
static var _cabin_mesh: ArrayMesh = null


static func _lighten_cabin(inst: Node) -> void:
	var body := inst.get_node_or_null("body") as MeshInstance3D
	var src := body.mesh as ArrayMesh if body != null else null
	if src == null or src.get_surface_count() < 2:
		return
	if _cabin_mesh == null:
		var out := ArrayMesh.new()
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			if si == 1:
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
				for i in v.size():
					var p := v[i]
					var inside := absf(p.x) < 0.5 and p.y > 0.8 and p.y < 1.9 and p.z > -1.6 and p.z < 1.0
					if not inside or not _is_cabin_dark(uv[i]):
						continue
					uv[i] = CABIN_SWATCH_UV
					if p.y < 0.92:  # the floor slab: up and in, inside the hull
						p.y += 0.12
						p.x = clampf(p.x, -0.38, 0.38)
						v[i] = p
				arr[Mesh.ARRAY_VERTEX] = v
				arr[Mesh.ARRAY_TEX_UV] = uv
			out.add_surface_from_arrays(src.surface_get_primitive_type(si), arr)
			out.surface_set_material(si, src.surface_get_material(si))
			out.surface_set_name(si, src.surface_get_name(si))
		_cabin_mesh = out
	body.mesh = _cabin_mesh


## True for a face on the cabin's dark swatch (3f3c38); the glass and the body greys use other cells.
static func _is_cabin_dark(uv: Vector2) -> bool:
	return absf(uv.x - CABIN_DARK_CELL.x) < 0.06 and absf(uv.y - CABIN_DARK_CELL.y) < 0.06


func _style(root: Node, paint: Color, begin: float, end: float, nearest: bool) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.visibility_range_begin = begin
		mi.visibility_range_end = end
		if not nearest:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null or type == &"airliner":
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and mat.resource_name == "paint":
				mi.set_surface_override_material(s, _painted(mat, paint))


static func _painted(base: StandardMaterial3D, paint: Color) -> StandardMaterial3D:
	var key := "%d:%s" % [base.get_instance_id(), paint.to_html()]
	if not _paint_cache.has(key):
		var m := base.duplicate() as StandardMaterial3D
		m.albedo_color = paint
		_paint_cache[key] = m
	return _paint_cache[key]


func _find_parts(root: Node) -> void:
	for entry: Array in parts(type):
		var n := root.find_child(String(entry[0]), true, false) as Node3D
		if n == null:
			continue
		var axis := (entry[2] as Vector3).normalized()
		var role := entry[1] as StringName
		var lo := float(entry[3])
		var hi := float(entry[4])
		# Surfaces: positive = trailing edge down (rudder: to the right). The manifest mirrors the
		# left side's axis without negating the angle, so the sign is found from the motion itself.
		if role in [&"flap", &"aileron_l", &"aileron_r", &"elevator"]:
			if (Basis(axis, 0.2) * Vector3(0.0, 0.0, 1.0)).y > 0.0:
				axis = -axis
		elif role == &"rudder":
			if (Basis(axis, 0.2) * Vector3(0.0, 0.0, 1.0)).x < 0.0:
				axis = -axis
		_nodes.append(n)
		_rests.append(n.basis)
		_axes.append(axis)
		_roles.append(role)
		_lo.append(lo)
		_hi.append(hi)
	for entry: Array in spinners(type):
		var s := root.find_child(String(entry[0]), true, false) as Node3D
		if s != null:
			_spinners.append(s)
			_spin_rates.append(float(entry[1]))
	for entry: Array in wheels(type):
		var w := root.find_child(String(entry[0]), true, false) as Node3D
		if w != null:
			_wheels.append(w)
			_wheel_radii.append(float(entry[1]))


## Parts found for `role` across the LODs (tests).
func part_count(role: StringName) -> int:
	return _roles.count(role)


func spinner_count() -> int:
	return _spinners.size()


func has_doors() -> bool:
	return _roles.has(&"door")


## The angle (degrees) the first part of `role` shows now (tests).
func part_angle(role: StringName) -> float:
	var i := _roles.find(role)
	if i < 0:
		return 0.0
	var delta := _nodes[i].basis * _rests[i].inverse()
	return rad_to_deg(delta.get_rotation_quaternion().get_angle())


func _set_part(i: int, degrees: float) -> void:
	_nodes[i].basis = Basis(_axes[i], deg_to_rad(degrees)) * _rests[i]


## Moves the parts for this step from the flight state and the pilot's controls.
func animate(dt: float, f: PlaneFlight, stick: Vector2, rudder: float) -> void:
	var sx := clampf(stick.x, -1.0, 1.0)
	var sy := clampf(stick.y, -1.0, 1.0)
	var rud := clampf(rudder, -1.0, 1.0)
	for i in _nodes.size():
		var lo := _lo[i]
		var hi := _hi[i]
		match _roles[i]:
			&"flap":
				_set_part(i, lerpf(lo, hi, f.flap_position))
			&"aileron_r":
				# Right roll: the right aileron's trailing edge goes up.
				_set_part(i, -sx * hi)
			&"aileron_l":
				_set_part(i, sx * hi)
			&"elevator":
				# Pull: trailing edge up (to the range's negative end).
				_set_part(i, -sy * absf(lo) if sy > 0.0 else -sy * hi)
			&"rudder":
				_set_part(i, rud * hi)
			&"steer":
				_set_part(i, -rud * hi if f.on_ground else 0.0)
			&"gear":
				_set_part(i, lerpf(hi, lo, f.gear_position))
			&"door":
				_set_part(i, lerpf(lo, hi, door_amount))
	var power := f.thrust_level if f.engine_on else 0.0
	if power > 0.001:
		for i in _spinners.size():
			_spinners[i].rotate_object_local(Vector3(0.0, 0.0, -1.0), _spin_rates[i] * (0.25 + 0.75 * power) * dt)
	if f.on_ground:
		var gs := f.ground_speed()
		if gs > 0.05:
			for i in _wheels.size():
				_wheels[i].rotate_object_local(Vector3.RIGHT, -gs / _wheel_radii[i] * dt)


## Doors 0 shut .. 1 open (only the LODs with door nodes show it).
func set_door(amount: float) -> void:
	door_amount = clampf(amount, 0.0, 1.0)
	for i in _nodes.size():
		if _roles[i] == &"door":
			_set_part(i, lerpf(_lo[i], _hi[i], door_amount))
