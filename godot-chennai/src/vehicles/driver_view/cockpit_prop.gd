class_name CockpitProp
extends Node3D
## A generic dashboard and steering wheel for the driver's view (decision G-1101), for models that
## draw no cabin of their own (the owner's cars have a `steering` marker and grips, no wheel, no
## dashboard). Original low-poly shapes built in code, one vertex-coloured material, two meshes
## (the dashboard, the wheel), no shadows: two draw calls, and only while the driver's view is on
## (the composition root fits it to the model and frees it on leaving the view or the vehicle).
##
## Placed in the model's frame from the type's own seat: the wheel's centre is the steering hub (the
## grips' midpoint), its radius reaches the grips and its column is the seat pose's steering axis,
## so the palms (`SeatPose`, turned about the same hub and axis) stay on the rim as it turns.

const PLASTIC := Color(0.13, 0.13, 0.14)
const DASH_TOP := Color(0.19, 0.185, 0.18)
const RIM := Color(0.07, 0.07, 0.075)
const TRIM := Color(0.5, 0.5, 0.52)
const DIAL := Color(0.03, 0.03, 0.035)
const DIAL_RING := Color(0.62, 0.62, 0.6)
const NEEDLE := Color(1.0, 0.72, 0.01)
## The rim's tube radius, the hub's half size and the spokes' half width, metres.
const TUBE := 0.016
const HUB := 0.04
const SPOKE := 0.014
const RIM_SEGMENTS := 20
const TUBE_SIDES := 6

static var _material: StandardMaterial3D = null

var wheel: MeshInstance3D = null
var dash: MeshInstance3D = null
var _wheel_rest: Basis = Basis.IDENTITY
var _axis: Vector3 = Vector3.BACK
## The steering turn shown now (radians, already times the type's ratio).
var steer: float = 0.0


## The prop for `t` (`style` "car" or "van"); `model_offset` is the model node's place in the
## chassis frame (`VehicleModel.position`), so chassis points map to the model frame.
static func build(t: VehicleType, view: DriverView, model_offset: Vector3, style: String) -> CockpitProp:
	var p := CockpitProp.new()
	p.name = "Cockpit"
	var hip := t.driver - model_offset
	var hub := hip + t.pose.hub
	var grip := hip + t.pose.hand
	var radius := maxf(0.12, Vector2(grip.x - hub.x, grip.y - hub.y).length())
	p._axis = t.pose.steer_axis.normalized() if t.pose.steer_axis.length() > 0.01 else Vector3.BACK
	p.wheel = MeshInstance3D.new()
	p.wheel.name = "Wheel"
	p.wheel.mesh = _wheel_mesh(radius)
	p.wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.wheel.position = hub
	p._wheel_rest = _facing(p._axis)
	p.wheel.basis = p._wheel_rest
	p.add_child(p.wheel)
	p.dash = MeshInstance3D.new()
	p.dash.name = "Dash"
	p.dash.mesh = _dash_mesh(t, view, model_offset, hub, radius, style)
	p.dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(p.dash)
	return p


## Turns the wheel `angle` radians about its column (+ left, as `VehicleModel.set_steering`).
func set_steer(angle: float) -> void:
	steer = angle
	wheel.basis = Basis(_axis, angle) * _wheel_rest


## The column the wheel turns about (model frame).
func axis() -> Vector3:
	return _axis


## Where a point on the rim at `clock` radians (0 at the right, 3 o'clock; PI/2 at the top) is now,
## in the model frame (tests: the palms should be there).
func rim_point(clock: float) -> Vector3:
	var r := (wheel.mesh as ArrayMesh).get_meta(&"radius", 0.17) as float
	return wheel.transform * Vector3(cos(clock) * r, sin(clock) * r, 0.0)


## A basis whose +Z is `axis` and whose +X stays level (the wheel's right, 3 o'clock).
static func _facing(axis: Vector3) -> Basis:
	var z := axis.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	if x.dot(Vector3.RIGHT) < 0.0:
		x = -x
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.85
		_material.resource_name = "cockpit"
	return _material


## The wheel in its own frame: rim in the XY plane, column along +Z (towards the driver).
static func _wheel_mesh(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rim: a torus of RIM_SEGMENTS x TUBE_SIDES quads.
	for i in RIM_SEGMENTS:
		var a0 := TAU * float(i) / RIM_SEGMENTS
		var a1 := TAU * float(i + 1) / RIM_SEGMENTS
		for j in TUBE_SIDES:
			var b0 := TAU * float(j) / TUBE_SIDES
			var b1 := TAU * float(j + 1) / TUBE_SIDES
			var q: Array[Vector3] = [_torus(radius, a0, b0), _torus(radius, a1, b0), _torus(radius, a1, b1), _torus(radius, a0, b1)]
			var n: Array[Vector3] = [_torus_n(a0, b0), _torus_n(a1, b0), _torus_n(a1, b1), _torus_n(a0, b1)]
			_quad_n(st, q, n, RIM)
	# Three spokes (left, right, down) and the hub.
	for ang: float in [0.0, PI, -PI / 2.0]:
		var d := Vector3(cos(ang), sin(ang), 0.0)
		var side := Vector3(-d.y, d.x, 0.0)
		var c := d * (radius * 0.5 + HUB * 0.5)
		_box(st, c, d * (radius * 0.5 - HUB * 0.5), side * SPOKE, Vector3(0, 0, SPOKE * 0.6), PLASTIC)
	_box(st, Vector3(0, 0, 0.005), Vector3(HUB, 0, 0), Vector3(0, HUB, 0), Vector3(0, 0, 0.025), PLASTIC)
	var mesh := st.commit()
	mesh.surface_set_material(0, material())
	mesh.set_meta(&"radius", radius)
	return mesh


static func _torus(r: float, a: float, b: float) -> Vector3:
	var ring := Vector3(cos(a), sin(a), 0.0)
	return ring * (r + TUBE * cos(b)) + Vector3(0, 0, TUBE * sin(b))


static func _torus_n(a: float, b: float) -> Vector3:
	return (Vector3(cos(a), sin(a), 0.0) * cos(b) + Vector3(0, 0, sin(b))).normalized()


## The dashboard, column, instrument hood with two dials, centre console and the rear-view mirror,
## model frame.
static func _dash_mesh(t: VehicleType, view: DriverView, model_offset: Vector3, hub: Vector3, radius: float, style: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := t.spec.extent()
	var left := box.position.x + 0.1
	var right := box.end.x - 0.1
	if box.size == Vector3.ZERO:
		left = hub.x - 0.8
		right = hub.x + 0.8
	var mid_x := (left + right) * 0.5
	var half_w := (right - left) * 0.5
	var tall := 0.05 if style == "van" else 0.0
	var top := hub.y + 0.06 + tall
	var rear := hub.z - 0.13
	var depth := 0.55
	var low := hub.y - 0.3
	# The dashboard: a block across the cabin, its top a little lighter.
	_box(st, Vector3(mid_x, (top + low) * 0.5, rear - depth * 0.5), Vector3(half_w, 0, 0), Vector3(0, (top - low) * 0.5, 0), Vector3(0, 0, depth * 0.5), PLASTIC)
	_box(st, Vector3(mid_x, top + 0.006, rear - depth * 0.5), Vector3(half_w, 0, 0), Vector3(0, 0.006, 0), Vector3(0, 0, depth * 0.5), DASH_TOP)
	# The instrument hood in front of the driver and its two dials facing the driver.
	var hood_top := top + 0.07
	_box(st, Vector3(hub.x, (hood_top + top) * 0.5, rear - 0.1), Vector3(0.16, 0, 0), Vector3(0, (hood_top - top) * 0.5 + 0.002, 0), Vector3(0, 0, 0.1), PLASTIC)
	var face := rear + 0.002
	for dx: float in [-0.068, 0.068]:
		var c := Vector3(hub.x + dx, top - 0.035, face)
		_disc(st, c, 0.048, DIAL_RING)
		_disc(st, c + Vector3(0, 0, 0.001), 0.042, DIAL)
		_box(st, c + Vector3(-0.012, 0.012, 0.0025), Vector3(0.022, 0.022, 0).normalized() * 0.022, Vector3(-0.003, 0.003, 0), Vector3(0, 0, 0.0005), NEEDLE)
	# The column from the wheel's hub into the dashboard.
	var axis := t.pose.steer_axis.normalized()
	var col_len := 0.22
	var col_c := hub - axis * (col_len * 0.5 + 0.03)
	var bz := _facing(axis)
	_box(st, col_c, bz.x * 0.035, bz.y * 0.035, axis * (col_len * 0.5), PLASTIC)
	# The centre console between the front seats.
	var hip := t.driver - model_offset
	var floor_y := hip.y - 0.4
	_box(st, Vector3(mid_x, (floor_y + low) * 0.5 + 0.05, rear + 0.2), Vector3(0.11, 0, 0), Vector3(0, (low - floor_y) * 0.5 + 0.05, 0), Vector3(0, 0, 0.22), PLASTIC)
	_box(st, Vector3(mid_x, low + 0.02, rear - 0.02), Vector3(0.09, 0, 0), Vector3(0, 0.03, 0), Vector3(0, 0, 0.03), TRIM)
	# The rear-view mirror under the roof, ahead of the eyes on the cabin's centre line.
	var eye := view.eye - model_offset
	var mirror := Vector3(mid_x, eye.y + 0.1, eye.z - 0.62)
	if box.size != Vector3.ZERO:
		mirror.y = minf(mirror.y, box.end.y - model_offset.y - 0.12)
	_box(st, mirror, Vector3(0.11, 0, 0), Vector3(0, 0.03, 0), Vector3(0, 0, 0.012), PLASTIC)
	_box(st, mirror + Vector3(0, 0, 0.013), Vector3(0.1, 0, 0), Vector3(0, 0.024, 0), Vector3(0, 0, 0.001), DIAL_RING.darkened(0.3))
	var mesh := st.commit()
	mesh.surface_set_material(0, material())
	return mesh


## A box from its centre and three half-axis vectors (any orientation), outward normals.
static func _box(st: SurfaceTool, c: Vector3, hx: Vector3, hy: Vector3, hz: Vector3, colour: Color) -> void:
	var faces: Array[Array] = [[hx, hy, hz], [-hx, hz, hy], [hy, hz, hx], [-hy, hx, hz], [hz, hx, hy], [-hz, hy, hx]]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var nn := n.normalized() if n.length() > 0.0 else Vector3.UP
		# Keep the winding outward: u x v must point along n.
		if u.cross(v).dot(nn) < 0.0:
			var tmp := u
			u = v
			v = tmp
		var q: Array[Vector3] = [c + n - u - v, c + n + u - v, c + n + u + v, c + n - u + v]
		var normals: Array[Vector3] = [nn, nn, nn, nn]
		_quad_n(st, q, normals, colour)


## A flat disc facing +Z (towards the driver).
static func _disc(st: SurfaceTool, c: Vector3, r: float, colour: Color) -> void:
	var n := Vector3.BACK
	for i in 12:
		var a0 := TAU * float(i) / 12.0
		var a1 := TAU * float(i + 1) / 12.0
		st.set_color(colour)
		st.set_normal(n)
		st.add_vertex(c)
		st.set_color(colour)
		st.set_normal(n)
		st.add_vertex(c + Vector3(cos(a1), sin(a1), 0) * r)
		st.set_color(colour)
		st.set_normal(n)
		st.add_vertex(c + Vector3(cos(a0), sin(a0), 0) * r)


## A quad a, b, c, d (counter-clockwise seen from outside) as two triangles. Godot's front faces
## are clockwise, so the triangles are added a, c, b and a, d, c.
static func _quad_n(st: SurfaceTool, q: Array[Vector3], n: Array[Vector3], colour: Color) -> void:
	for k: int in [0, 2, 1, 0, 3, 2]:
		st.set_color(colour)
		st.set_normal(n[k])
		st.add_vertex(q[k])
