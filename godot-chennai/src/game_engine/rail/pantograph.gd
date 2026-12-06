class_name Pantograph
extends RefCounted
## The raised pantograph of the electric cars (EMU motor coaches, the WAP-7's trailing end, the
## Metro's motor cars): a small original single-arm model whose head rests exactly on the contact
## wire (`RailGeometry.CONTACT` above the rail top, so the cars' frame, origin on the rail top).
## The scripted cars' own lowered pantographs are left out of their meshes (`TrainModels`), so each
## car type's raised one is a separate MultiMesh in `TrainsView` (one draw call per car type).

## Car type -> where its pantograph stands: the roof height and the z of its base in the car frame
## (front towards -Z). Positions from the manifests' pantograph pivots (estimated for the Metro).
const SPECS: Dictionary[String, Dictionary] = {
	"emu_motor": {"roof": 4.03, "z": [4.35]},
	"emu_ac_motor": {"roof": 4.03, "z": [4.35]},
	"wap7": {"roof": 4.05, "z": [5.65]},
	"metro_car": {"roof": 3.92, "z": [0.0]},
}
## Half the width of the head across the track, metres.
const HEAD_HALF := 0.8
const STEEL := Color(0.30, 0.31, 0.33)
const CARBON := Color(0.10, 0.10, 0.11)
const CERAMIC := Color(0.78, 0.74, 0.66)


## The raised pantograph for a roof at `roof` metres, base on the car's z = 0 (shift by the spec's z).
static func build(roof: float) -> ArrayMesh:
	var mb := MeshBuilder.new()
	var head_y := RailGeometry.CONTACT - 0.04
	var base_y := roof + 0.32
	# Two insulators and the frame on the roof.
	for sx: float in [-1.0, 1.0]:
		_bar(mb, Vector3(sx * 0.5, roof, 0.45), Vector3(sx * 0.5, roof + 0.3, 0.45), 0.07, CERAMIC)
		_bar(mb, Vector3(sx * 0.5, roof, -0.45), Vector3(sx * 0.5, roof + 0.3, -0.45), 0.07, CERAMIC)
	_bar(mb, Vector3(-0.55, base_y, 0.0), Vector3(0.55, base_y, 0.0), 0.06, STEEL)
	_bar(mb, Vector3(0.0, base_y, 0.5), Vector3(0.0, base_y, -0.5), 0.05, STEEL)
	# Lower arm up to the knee, upper arm on to the head, a thin push rod between them.
	var base := Vector3(0.0, base_y, 0.6)
	var knee := Vector3(0.0, base_y + (head_y - base_y) * 0.62, -0.55)
	var head := Vector3(0.0, head_y, 0.35)
	_bar(mb, base, knee, 0.045, STEEL)
	_bar(mb, knee, head, 0.04, STEEL)
	_bar(mb, Vector3(0.0, base_y + 0.05, -0.3), knee.lerp(head, 0.35), 0.02, STEEL)
	# The head: a carbon strip across the track with the horns bent down at both ends.
	_bar(mb, head + Vector3(-HEAD_HALF, 0.0, 0.0), head + Vector3(HEAD_HALF, 0.0, 0.0), 0.05, CARBON)
	for sx: float in [-1.0, 1.0]:
		_bar(mb, head + Vector3(sx * HEAD_HALF, 0.0, 0.0), head + Vector3(sx * (HEAD_HALF + 0.12), -0.14, 0.0), 0.03, STEEL)
	return mb.commit(material())


static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.6
	m.metallic = 0.3
	return m


## A square bar of side 2 * `half` from `a` to `b` (six faces).
static func _bar(mb: MeshBuilder, a: Vector3, b: Vector3, half: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP
	var u := axis.cross(ref).normalized() * half
	var v := axis.cross(u).normalized() * half
	var corners: Array[Vector3] = [a - u - v, a + u - v, a + u + v, a - u + v, b - u - v, b + u - v, b + u + v, b - u + v]
	var faces: Array[PackedInt32Array] = [
		PackedInt32Array([0, 1, 2, 3]), PackedInt32Array([7, 6, 5, 4]), PackedInt32Array([0, 4, 5, 1]),
		PackedInt32Array([1, 5, 6, 2]), PackedInt32Array([2, 6, 7, 3]), PackedInt32Array([3, 7, 4, 0]),
	]
	var centre := (a + b) * 0.5
	for f in faces:
		var p0 := corners[f[0]]
		var p1 := corners[f[1]]
		var p2 := corners[f[2]]
		var p3 := corners[f[3]]
		var n := (p1 - p0).cross(p3 - p0).normalized()
		# Outward normal and counter-clockwise from outside (MeshBuilder's winding).
		var order: Array[Vector3] = [p0, p1, p2, p3]
		if n.dot((p0 + p1 + p2 + p3) * 0.25 - centre) < 0.0:
			n = -n
			order = [p3, p2, p1, p0]
		var i0 := mb.vertex(order[0], n, Vector2.ZERO, color)
		var i1 := mb.vertex(order[1], n, Vector2.ZERO, color)
		var i2 := mb.vertex(order[2], n, Vector2.ZERO, color)
		var i3 := mb.vertex(order[3], n, Vector2.ZERO, color)
		mb.quad(i0, i1, i2, i3)
