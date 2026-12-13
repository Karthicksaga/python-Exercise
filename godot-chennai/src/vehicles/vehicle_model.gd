class_name VehicleModel
extends Node3D
## A vehicle's look: the GLB of its manifest (decision G-73), placed with its ground at the
## settled ride height, wheels moved to the physics wheels, doors swung about their hinges, paint
## and siren beacons. The node's origin is on the ground under the chassis centre, so a lean or a
## topple (`set_roll`) pivots on the road. LOD: the `_lod1` GLB replaces the model beyond 28 m
## (chennai-game-design §6); wheels and doors animate on the near model only.

const LOD_DISTANCE := 28.0
const BEACON_ON := 3.0
const BEACON_OFF := 0.1

var _wheels: Array[Node3D] = []
## Uniform scale of each wheel mesh, so its radius matches the physics wheel.
var _wheel_scale: PackedFloat32Array = []
var _wheel_xz: Array[Vector2] = []
## Per door node: its leaf, its angle when fully open, and its rest basis.
var _doors: Array[Node3D] = []
var _door_leaf: PackedInt32Array = []
var _door_open: PackedFloat32Array = []
var _door_rest: Array[Basis] = []
## Per door node: its hinge (the manifest's frame), to find the door that mirrors the driver's.
var _door_hinge: PackedVector3Array = []
var _leaf_amount: Dictionary = {}
var _beacons: Array[StandardMaterial3D] = []
var _beacon_colour: Array[int] = []
## Scale of a stand-in model (premium and race cars until their own GLBs exist).
var _stretch := Vector3.ONE
## True when the model is a stand-in (fallback GLB or the code box).
var stand_in := false
## The handlebar or steering wheel (the model's `steering` node), its rest basis and the axis it
## turns about in its parent's frame (G-261); null when the model has none.
var _steering: Node3D = null
var _steering_rest: Basis = Basis.IDENTITY
var _steering_axis: Vector3 = Vector3.UP

static var _paint_cache: Dictionary = {}
static var _paint_mutex := Mutex.new()
static var _pose_mutex := Mutex.new()
static var _box_wheel_mat: StandardMaterial3D = null
static var _roof_sign_mat: StandardMaterial3D = null

## Per damage stage (G-272): the paint darkens by this share (soot, scuffs), the body sags at
## the front (pitch, radians) and leans (roll, radians), as a bent frame would.
const DENT_DARKEN := 0.2
const DENT_SAG := 0.025
const DENT_LEAN := 0.015
## A burned-out wreck's paint: soot over scorched metal (not pure black, the art direction).
const CHARRED := Color(0.11, 0.095, 0.085)

## The paint slots (mesh, surface, base material) and colour, so damage can darken them.
var _paint_meshes: Array[MeshInstance3D] = []
var _paint_surfaces: PackedInt32Array = []
var _paint_bases: Array[StandardMaterial3D] = []
var _paint_colour := Color.WHITE
var _box_material: StandardMaterial3D = null
var _damage_stage := 0


static func build(t: VehicleType, variant: VehicleCatalog.VariantInfo) -> VehicleModel:
	var m := VehicleModel.new()
	m.name = "Model"
	m.position = Vector3(0, settled_ground(t.spec), 0)
	var manifest := VehicleCatalog.manifest_for(t)
	var roof := -m.position.y + t.spec.half_extents.y
	if manifest == null:
		m.stand_in = true
		m._build_box(t, variant)
	else:
		m._build_glb(t, variant, manifest)
		roof = manifest.roof()
	m._build_extras(variant, roof)
	return m


## Height of the ground below the chassis centre when settled on its springs (negative).
static func settled_ground(s: VehicleSpec) -> float:
	var sag := RaycastVehicle.GRAVITY / (s.wheels.size() * RaycastVehicle.SUSPENSION_STIFFNESS)
	var sum := 0.0
	for w in s.wheels:
		sum += w.at.y - (RaycastVehicle.SUSPENSION_REST - sag) - w.radius
	return sum / maxi(1, s.wheels.size())


func _build_glb(t: VehicleType, variant: VehicleCatalog.VariantInfo, manifest: VehicleManifest) -> void:
	var lods := manifest.lods()
	if manifest.id != t.model:
		# A stand-in: stretch the fallback model to the type's footprint.
		stand_in = true
		var model_half := manifest.half_extents()
		_stretch = Vector3(t.spec.half_extents.x / model_half.x, 1.0, t.spec.half_extents.z / model_half.z)
	var paint_names := manifest.paint_materials()
	var body: Node3D = null
	for i in lods.size():
		var path := String(lods[i]["file"])
		if not ResourceLoader.exists(path):
			continue
		var node := (load(path) as PackedScene).instantiate() as Node3D
		node.name = "Lod%d" % i
		node.scale = _stretch
		add_child(node)
		# LOD0 animates (wheels, doors); the others swap in by distance (visibility ranges).
		var begin := 0.0 if i == 0 else float(lods[i]["min"])
		var end := float(lods[i]["max"]) if i < lods.size() - 1 else 0.0
		if i > 0 and begin <= 0.0:
			begin = float(lods[i - 1]["max"])
		_style_meshes(node, paint_names, manifest.beacons() if i == 0 else {}, variant.paint, begin, end)
		if i == 0:
			body = node
	if body == null:
		return
	var wheels := manifest.wheels()
	for i in t.spec.wheels.size():
		var at := t.spec.wheels[i].at
		var best: Dictionary = {}
		var best_d := INF
		for w in wheels:
			var c: Vector3 = w["centre"]
			var d := Vector2(c.x * _stretch.x, c.z * _stretch.z).distance_to(Vector2(at.x, at.z))
			if d < best_d:
				best_d = d
				best = w
		var node: Node3D = body.find_child(String(best.get("node", "")), true, false) as Node3D if not best.is_empty() else null
		if node == null or best_d > 0.6:
			_wheels.append(null)
			_wheel_scale.append(1.0)
			_wheel_xz.append(Vector2.ZERO)
			continue
		wheels.erase(best)
		node.get_parent().remove_child(node)
		node.owner = null
		add_child(node)
		_wheels.append(node)
		_wheel_scale.append(t.spec.wheels[i].radius / maxf(0.05, float(best["radius"])))
		_wheel_xz.append(Vector2(at.x, at.z))
	if not stand_in:
		measure_ride_pose(t, body)
		if t.leans:
			_two_wheeler_parts(t)
	var st: Variant = manifest.data.get("steering")
	if st is Dictionary and not stand_in and _steering == null:
		var sd: Dictionary = st
		var node := body.find_child(String(sd.get("node", "steering")), true, false) as Node3D
		if node != null:
			_steering = node
			_steering_rest = node.basis
			var ax: Variant = sd.get("axis")
			if ax is Array:
				var a: Array = ax
				_steering_axis = Vector3(float(a[0]), float(a[1]), float(a[2])).normalized()
	for d in manifest.doors():
		var door := body.find_child(String(d["node"]), true, false) as Node3D
		if door == null:
			continue
		_doors.append(door)
		_door_leaf.append(int(d["leaf"]))
		_door_open.append(float(d["open"]))
		_door_rest.append(door.basis)
		_door_hinge.append(d["hinge"] as Vector3)


## Paint, beacons and the visibility range (`begin`/`end` metres, 0: none) on every mesh under `root`.
func _style_meshes(root: Node, paint_names: Array[String], beacons: Dictionary, paint: Color, begin: float, end: float) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.visibility_range_begin = begin
		mi.visibility_range_end = end
		# Only the near model casts a shadow (G-258): beyond LOD 0 a vehicle's shadow is a few
		# pixels inside the shadow map's short reach.
		if begin > 0.0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			var mname := mat.resource_name
			if mname in paint_names and mat is StandardMaterial3D:
				mi.set_surface_override_material(s, _painted(mat as StandardMaterial3D, paint))
				_paint_meshes.append(mi)
				_paint_surfaces.append(s)
				_paint_bases.append(mat as StandardMaterial3D)
				_paint_colour = paint
			for colour: String in beacons:
				var names: Array = beacons[colour]
				if mname in names and mat is StandardMaterial3D:
					var own := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					own.emission_enabled = true
					own.emission = Color(1, 0.1, 0.08) if colour == "red" else Color(0.15, 0.35, 1)
					own.emission_energy_multiplier = BEACON_OFF
					mi.set_surface_override_material(s, own)
					_beacons.append(own)
					_beacon_colour.append(0 if colour == "red" else 1)


## One shared material per base material and colour.
static func _painted(base: StandardMaterial3D, paint: Color) -> StandardMaterial3D:
	var key := "%s:%s" % [base.get_instance_id(), paint.to_html()]
	_paint_mutex.lock()
	if not _paint_cache.has(key):
		var m := base.duplicate() as StandardMaterial3D
		m.albedo_color = paint
		m.albedo_texture = null if base.albedo_texture == null else base.albedo_texture
		CarPaint.finish(m)  # the clear coat by quality level (G-970)
		_paint_cache[key] = m
	var res: StandardMaterial3D = _paint_cache[key]
	_paint_mutex.unlock()
	return res


## No GLB yet: a plain painted box the size of the chassis with four wheels (a placeholder).
func _build_box(t: VehicleType, variant: VehicleCatalog.VariantInfo) -> void:
	var h := t.spec.half_extents
	var body := MeshInstance3D.new()
	body.name = "Lod0"
	var box := BoxMesh.new()
	box.size = h * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = variant.paint
	mat.roughness = 0.35
	mat.metallic = 0.3
	box.material = mat
	_box_material = mat
	_paint_colour = variant.paint
	body.mesh = box
	body.position = Vector3(0, -position.y, 0)
	add_child(body)
	for w in t.spec.wheels:
		var wheel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = w.radius
		cyl.bottom_radius = w.radius
		cyl.height = 0.2
		if _box_wheel_mat == null:
			_box_wheel_mat = StandardMaterial3D.new()
			_box_wheel_mat.albedo_color = Color(0.08, 0.08, 0.08)
		cyl.material = _box_wheel_mat
		var holder := Node3D.new()
		wheel.mesh = cyl
		wheel.rotation = Vector3(0, 0, PI / 2)
		holder.add_child(wheel)
		add_child(holder)
		_wheels.append(holder)
		_wheel_scale.append(1.0)
		_wheel_xz.append(Vector2(w.at.x, w.at.z))


## Variant extras made in code: the police light bar, the taxi roof sign.
## `roof`: height of the roof above the ground, metres (the manifest's `roof`, else the box top).
func _build_extras(variant: VehicleCatalog.VariantInfo, roof_height: float) -> void:
	var roof := roof_height * _stretch.y + 0.05
	# A siren vehicle whose model has no beacon materials (the redesigned ambulance) gets the bar too.
	if variant.light_bar or (variant.siren and _beacons.is_empty()):
		for i in 2:
			var lamp := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.36, 0.1, 0.18)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.8, 0.1, 0.1) if i == 0 else Color(0.1, 0.25, 0.85)
			mat.emission_enabled = true
			mat.emission = Color(1, 0.1, 0.08) if i == 0 else Color(0.15, 0.35, 1)
			mat.emission_energy_multiplier = BEACON_OFF
			box.material = mat
			lamp.mesh = box
			lamp.name = "LightBar%d" % i
			lamp.position = Vector3(-0.19 if i == 0 else 0.19, roof, 0.15)
			add_child(lamp)
			_beacons.append(mat)
			_beacon_colour.append(i)
	if variant.roof_sign:
		var sign := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.55, 0.16, 0.22)
		if _roof_sign_mat == null:
			_roof_sign_mat = StandardMaterial3D.new()
			_roof_sign_mat.albedo_color = Color("#ffb703")
			_roof_sign_mat.emission_enabled = true
			_roof_sign_mat.emission = Color("#ffb703")
			_roof_sign_mat.emission_energy_multiplier = 0.4
		box.material = _roof_sign_mat
		sign.mesh = box
		sign.name = "RoofSign"
		sign.position = Vector3(0, roof, 0.2)
		add_child(sign)


## The driver's palms and feet from the model's own nodes (G-261): `grip_r`/`grip_steer_r` and
## `foot_r` relative to `seat_driver`, and the steering hub, into `t.pose` (the manifest's numbers
## were typed beside the model and disagree with it in places, the city bus's grips by 22 cm).
## The `foot_*` anchors mark the sole on the footboard; the pose wants the ankle, a little above
## and behind it. Once per type (the first model built).
static func measure_ride_pose(t: VehicleType, body: Node3D) -> void:
	_pose_mutex.lock()
	if t.pose.measured:
		_pose_mutex.unlock()
		return
	_measure_ride_pose_locked(t, body)
	_pose_mutex.unlock()


static func _measure_ride_pose_locked(t: VehicleType, body: Node3D) -> void:
	if t.pose.measured:
		return
	t.pose.measured = true
	var seat := body.find_child("seat_driver", true, false) as Node3D
	if seat == null:
		return
	# Relative to the hips as seated: lowered for headroom when the roof is low (G-1100).
	var hip := _in(body, seat) - Vector3(0.0, t.pose.seat_drop, 0.0)
	# Across and along, the hips are where the figure sits (`t.driver`, the manifest's seat): the
	# auto_chennai GLB's `seat_driver` is 4.4 cm behind it and the palms missed the grips by that.
	hip.x = t.driver.x
	hip.z = t.driver.z
	var grips: Array[Vector3] = []
	for pair: Array in [["grip_r", "grip_l"], ["grip_steer_r", "grip_steer_l"]]:
		var g := body.find_child(String(pair[0]), true, false) as Node3D
		if g != null:
			t.pose.hand = _in(body, g) - hip
			grips.append(_in(body, g))
			var gl := body.find_child(String(pair[1]), true, false) as Node3D
			if gl != null:
				grips.append(_in(body, gl))
			break
	var foot := body.find_child("foot_r", true, false) as Node3D
	if foot != null:
		t.pose.foot = _in(body, foot) - hip + Vector3(0, 0.08, 0.05)
	var wheel := body.find_child("steering", true, false) as Node3D
	if wheel != null:
		t.pose.hub = _in(body, wheel) - hip
	# A `steering` marker with no wheel drawn (the owner's cars, G-1100) was placed by eye and sits
	# up to 0.8 m from the grips (a lorry): the palms then circled a point in the dashboard. The
	# wheel is where the grips are, so the hub is their midpoint (the driver's view draws a wheel
	# there, `CockpitProp`).
	t.pose.wheel_drawn = wheel is MeshInstance3D
	if grips.size() == 2 and not t.pose.wheel_drawn:
		t.pose.hub = (grips[0] + grips[1]) * 0.5 - hip
	# A handlebar drawn as part of the body (auto_chennai: its `steering` node is a marker with no
	# mesh, so nothing turns): the palms stay on the fixed grips instead of turning off them (16 cm
	# off at 0.6 rad of bar, 7 Dec 2026), as on the owner's two-wheelers (G-1102).
	if wheel != null and t.pose.steer_ratio <= 1.0 and not (wheel is MeshInstance3D) and wheel.find_children("*", "MeshInstance3D", true, false).is_empty():
		t.pose.steer_ratio = 0.0


## A node's origin in `root`'s frame.
static func _in(root: Node3D, node: Node3D) -> Vector3:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf.origin


## Turns the handlebar or steering wheel by `angle` radians about its column (+ left), and the
## driver's-view wheel when one is fitted (`attach_cockpit`).
func set_steering(angle: float) -> void:
	_steer_angle = angle
	if _steering != null:
		_steering.basis = Basis(_steering_axis, angle) * _steering_rest
	if _cockpit != null and is_instance_valid(_cockpit):
		_cockpit.set_steer(angle)


# --- Driver's view and two-wheelers (G-1100, G-1102) ----------------------------------------------

## The steering head's rake: a handlebar freed from a two-wheeler's body turns about this axis
## (up and back, about 25 degrees from upright, model frame).
const BIKE_RAKE := Vector3(0.0, 0.906, 0.423)
## Headless runs (the dummy renderer's mesh store is not thread-safe while the city builds chunk
## meshes on workers) skip the mesh split unless a test that builds no city turns it on.
static var split_headless := false
## The side stand pieces (shown parked, hidden ridden) and the bodies whose handlebar can be freed.
var _stands: Array[MeshInstance3D] = []
var _bar_bodies: Array[MeshInstance3D] = []
var _bar_splits: Array[TwoWheelerParts.Split] = []
var _bar_pivot: Vector3 = Vector3.ZERO
var _bar_freed := false
## The driver's-view prop (a generic dashboard and wheel, `CockpitProp`), when fitted.
var _cockpit: CockpitProp = null


## Cuts the side stand (and finds the handlebar) out of a two-wheeler's near model, once per model.
func _two_wheeler_parts(t: VehicleType) -> void:
	if DisplayServer.get_name() == "headless" and not split_headless:
		return
	var hip := t.driver - position
	var grip := hip + t.pose.hand
	var span := Vector2(INF, -INF)
	for w in t.spec.wheels:
		span.x = minf(span.x, w.at.z + w.radius)
		span.y = maxf(span.y, w.at.z - w.radius)
	if span.x >= span.y:
		span = Vector2(-0.3, 0.3)
	var any_bar := false
	for child in get_children():
		var lod := child as Node3D
		if lod == null or not String(lod.name).begins_with("Lod"):
			continue
		for n in lod.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var xf := _relative_to_self(mi)
			var s := TwoWheelerParts.split(mi.mesh, xf, grip, span)
			if s.body == null:
				continue
			mi.mesh = s.body
			if lod.name != &"Lod0":
				continue  # far away: the stand is a few pixels, it simply goes
			if s.stand != null:
				var stand := MeshInstance3D.new()
				stand.name = "Stand"
				stand.mesh = s.stand
				stand.transform = xf
				stand.visibility_range_end = mi.visibility_range_end
				add_child(stand)
				_stands.append(stand)
			if s.bar != null:
				any_bar = true
				_bar_bodies.append(mi)
				_bar_splits.append(s)
	_bar_pivot = Vector3(0.0, grip.y, grip.z)
	if not t.pose.bar_checked:
		# Once per type: the palms turn with a bar that can turn, about its rake; with a bar baked into
		# the body they stay on the grips (a steering they could not follow left them in the air).
		t.pose.bar_checked = true
		t.pose.wheel_drawn = any_bar
		t.pose.hub = Vector3(0.0, t.pose.hand.y, t.pose.hand.z)
		t.pose.steer_axis = BIKE_RAKE.normalized() if any_bar else Vector3.UP
		t.pose.steer_ratio = 1.0 if any_bar else 0.0


## The side stand down (parked) or up (ridden). No-op without one.
func set_stand(down: bool) -> void:
	for s in _stands:
		s.visible = down


func stand_down() -> bool:
	return not _stands.is_empty() and _stands[0].visible


func has_stand() -> bool:
	return not _stands.is_empty()


## Ridden by the player: the handlebar becomes its own node turning about the rake (a few extra draw
## calls, so only for a bike someone rides, never for parked bikes or traffic).
func free_handlebar() -> void:
	if _bar_freed or _bar_bodies.is_empty():
		return
	_bar_freed = true
	var pivot := Node3D.new()
	pivot.name = "Handlebar"
	pivot.position = _bar_pivot
	add_child(pivot)
	for i in _bar_bodies.size():
		var mi := _bar_bodies[i]
		var s := _bar_splits[i]
		var xf := _relative_to_self(mi)
		mi.mesh = s.body_no_bar
		var bar := MeshInstance3D.new()
		bar.name = "Bar"
		bar.mesh = s.bar
		bar.transform = Transform3D(Basis.IDENTITY, -_bar_pivot) * xf
		bar.visibility_range_end = mi.visibility_range_end
		pivot.add_child(bar)
	_steering = pivot
	_steering_rest = Basis.IDENTITY
	_steering_axis = BIKE_RAKE.normalized()


func handlebar_freed() -> bool:
	return _bar_freed


## Fits (or with null removes) the driver's-view prop, a child of this model; it turns with
## `set_steering`.
func attach_cockpit(prop: CockpitProp) -> void:
	if _cockpit != null and is_instance_valid(_cockpit) and _cockpit != prop:
		_cockpit.queue_free()
	_cockpit = prop
	if prop != null and prop.get_parent() == null:
		add_child(prop)


func cockpit() -> CockpitProp:
	return _cockpit if _cockpit != null and is_instance_valid(_cockpit) else null


## The driver's-view glass cut (G-1145): with a `CabinCut` the near meshes are drawn without their
## windows; null puts the whole meshes back.
func set_cabin_cut(cut: CabinCut) -> void:
	for mi: MeshInstance3D in _uncut:
		if is_instance_valid(mi):
			mi.mesh = _uncut[mi]
	_uncut.clear()
	_cabin_cut = cut
	if cut == null:
		return
	for mi: MeshInstance3D in cut.meshes:
		if is_instance_valid(mi) and is_ancestor_of(mi):
			_uncut[mi] = mi.mesh
			mi.mesh = cut.meshes[mi]


func cabin_cut() -> CabinCut:
	return _cabin_cut


var _cabin_cut: CabinCut = null
var _uncut: Dictionary[MeshInstance3D, Mesh] = {}


## How the drawn steering of `t` is turned now, model frame: maps a point on the wheel or bar at
## rest to where it is drawn, a turn about its pivot (the driver's-view wheel when fitted, else the
## model's own wheel or handlebar node, else, a marker with nothing drawn, the pose's hub). With
## `max_turn` the turn is clamped to it (where hands that stop following the wheel hold its rim).
func steering_turn(t: VehicleType, max_turn: float = INF) -> Transform3D:
	var pivot := t.driver - position + t.pose.hub
	var axis := t.pose.steer_axis.normalized()
	var angle := _steer_angle
	var prop := cockpit()
	if prop != null:
		pivot = prop.wheel.position
		axis = prop.axis()
		angle = prop.steer
	elif _steering != null and is_instance_valid(_steering) and t.pose.wheel_drawn:
		var parent := _relative_to_self(_steering.get_parent() as Node3D)
		pivot = parent * _steering.position
		axis = (parent.basis * _steering_axis).normalized()
	angle = clampf(angle, -max_turn, max_turn)
	var at := Transform3D(Basis.IDENTITY, pivot)
	return at * Transform3D(Basis(axis, angle), Vector3.ZERO) * at.affine_inverse()


## Where the palm of `side` (0 left, 1 right) should be on the drawn wheel or bar of `t` now, model
## frame: the ride pose's grip carried round by `steering_turn` (G-1145, the grip tests).
func drawn_grip(t: VehicleType, side: int, max_turn: float = INF) -> Vector3:
	var hip := t.driver - position
	var h := t.pose.hand if side == 1 else Vector3(2.0 * t.pose.hub.x - t.pose.hand.x, t.pose.hand.y, t.pose.hand.z)
	return steering_turn(t, max_turn) * (hip + h)


var _steer_angle: float = 0.0


## True when surface `s` of `mi` carries the body paint (never cut as glass, G-1145).
func is_paint_surface(mi: MeshInstance3D, s: int) -> bool:
	for i in _paint_meshes.size():
		if _paint_meshes[i] == mi and _paint_surfaces[i] == s:
			return true
	return false


## A node's transform in this model's frame.
func relative(node: Node3D) -> Transform3D:
	return _relative_to_self(node)


## A node's transform in this model's frame.
func _relative_to_self(node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != self:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf


## The body's lean and dip on its springs (radians: pitch + nose up, roll + left side down), drawn only;
## the wheels stay on the road.
func set_sway(pitch: float, roll: float) -> void:
	_sway = Vector2(pitch, roll)


var _sway := Vector2.ZERO


## Draws wheel `i` with its hub at `hub_y` (chassis frame), steered and spun.
func set_wheel(i: int, hub_y: float, steer: float, spin: float) -> void:
	if i >= _wheels.size() or _wheels[i] == null:
		return
	var w := _wheels[i]
	var at := Vector3(_wheel_xz[i].x, hub_y - position.y, _wheel_xz[i].y)
	var s := _wheel_scale[i]
	var b := Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, -spin).scaled(Vector3(s, s, s))
	if _sway != Vector2.ZERO:
		# The body leans on its springs, the wheels do not.
		var level := Basis.from_euler(Vector3(_sway.x, 0.0, _sway.y)).inverse()
		at = level * at
		b = level * b
	w.position = at
	w.basis = b


## Lean or topple: roll about the forward axis, pivoting on the ground.
func set_roll(angle: float) -> void:
	var st := float(_damage_stage)
	rotation = Vector3(-DENT_SAG * st + _sway.x, 0, angle + DENT_LEAN * st + _sway.y)


## Show damage stage 0 (clean), 1 (dented), 2 (battered: smoking or burning) or 3 (a burned-out
## wreck, G-990: soot-dark paint): darker paint (shared materials per colour, so no per-vehicle
## copies) and a sagging body. Called on a stage change only.
func set_damage(stage: int) -> void:
	_damage_stage = clampi(stage, 0, 3)
	var colour := _paint_colour.darkened(DENT_DARKEN * float(_damage_stage)) if _damage_stage < 3 else CHARRED
	for i in _paint_meshes.size():
		if is_instance_valid(_paint_meshes[i]):
			_paint_meshes[i].set_surface_override_material(_paint_surfaces[i], _painted(_paint_bases[i], colour))
	if _box_material != null:
		_box_material.albedo_color = colour


## `merged` (a traffic view's single mesh) now draws what `gone` drew: its painted surfaces take the
## damage looks from here on. Until then a traffic car's dents never showed (the meshes `set_damage`
## painted were gone), and the same car turned darker the moment it was taken.
func adopt_merged(merged: MeshInstance3D, gone: Array[Node]) -> void:
	var bases: Dictionary[Material, StandardMaterial3D] = {}
	var meshes: Array[MeshInstance3D] = []
	var surfaces := PackedInt32Array()
	var kept: Array[StandardMaterial3D] = []
	for i in _paint_meshes.size():
		if not is_instance_valid(_paint_meshes[i]):
			continue
		if _paint_meshes[i] in gone:
			bases[_painted(_paint_bases[i], _paint_colour)] = _paint_bases[i]
		else:
			meshes.append(_paint_meshes[i])
			surfaces.append(_paint_surfaces[i])
			kept.append(_paint_bases[i])
	for s in merged.mesh.get_surface_count():
		var base: StandardMaterial3D = bases.get(merged.mesh.surface_get_material(s))
		if base != null:
			meshes.append(merged)
			surfaces.append(s)
			kept.append(base)
	_paint_meshes = meshes
	_paint_surfaces = surfaces
	_paint_bases = kept


func damage_stage() -> int:
	return _damage_stage


func set_door(leaf: int, amount: float) -> void:
	# Past 1: flung wide (a carjack).
	var a := clampf(amount, 0.0, 1.25)
	_leaf_amount[leaf] = minf(a, 1.0)
	for i in _doors.size():
		if _door_leaf[i] == leaf:
			_doors[i].basis = Basis(Vector3.UP, _door_open[i] * Boarding.ease_in_out(minf(a, 1.0)) * maxf(a, 1.0)) * _door_rest[i]


func door_amount(leaf: int) -> float:
	return float(_leaf_amount.get(leaf, 0.0))


## The box round door `leaf` as it stands shut, in the model's frame (zero-sized without one).
func door_box(leaf: int) -> AABB:
	var out := AABB()
	var first := true
	for i in _doors.size():
		if _door_leaf[i] != leaf:
			continue
		var door := _doors[i]
		var above := door.get_parent() as Node3D
		var xf := (relative(above) if above != null and above != self else Transform3D.IDENTITY) * Transform3D(_door_rest[i], door.position)
		var inside := relative(door).affine_inverse()
		var parts: Array[Node] = [door]
		parts.append_array(door.find_children("*", "MeshInstance3D", true, false))
		for n in parts:
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var box := xf * inside * relative(mi) * mi.mesh.get_aabb()
			out = box if first else out.merge(box)
			first = false
	return out


func has_doors() -> bool:
	return not _doors.is_empty()


## The leaf of the door on the other side hinged level with the driver's (leaf 0): a car's front
## passenger door, which the player may get in by and slide across. -1 when there is none.
func mirror_leaf() -> int:
	var driver := _door_leaf.find(0)
	if driver < 0:
		return -1
	var h := _door_hinge[driver]
	for i in _doors.size():
		var o := _door_hinge[i]
		if _door_leaf[i] != 0 and signf(o.x) == -signf(h.x) and absf(o.z - h.z) < 0.3:
			return _door_leaf[i]
	return -1


## True when `n` is a door node or inside one (it swings with `set_door`).
func is_door_part(n: Node) -> bool:
	var at := n
	while at != null and at != self:
		var n3 := at as Node3D
		if n3 != null and _doors.has(n3):
			return true
		at = at.get_parent()
	return false


## Light the red beacons (phase 0) or the blue ones (phase 1); -1 turns them all off.
func flash_beacons(phase: int) -> void:
	for i in _beacons.size():
		_beacons[i].emission_energy_multiplier = BEACON_ON if _beacon_colour[i] == phase else BEACON_OFF


## Whether this model has a light bar or siren beacon to flash at all (a police car, an
## ambulance), so callers can tell a real light bar from a vehicle with none.
func has_light_bar() -> bool:
	return not _beacons.is_empty()


## Which beacon colour is lit now (0 red, 1 blue), or -1 while every beacon is off
## (`flash_beacons(-1)`, or a model with none); for light-bar tests.
func lit_colour() -> int:
	for i in _beacons.size():
		if _beacons[i].emission_energy_multiplier > BEACON_OFF + 0.01:
			return _beacon_colour[i]
	return -1


## Whether any beacon is lit now (`flash_beacons` set it to `BEACON_ON`); for light-bar tests.
func beacons_lit() -> bool:
	return lit_colour() != -1
