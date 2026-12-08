class_name PadMarker
extends Node3D
## The painted helipad (decision G-1502): a grey concrete disc with a yellow edge ring and a white
## "H", flat on the ground. Five flat meshes with a plain material each, no shadows;
## the H's long bars run along the helicopter's length. Joins the floating origin's group.

const CONCRETE := Color(0.46, 0.45, 0.43)
const RING := Color(1.0, 0.72, 0.01)
const PAINT := Color(0.93, 0.93, 0.9)


static func make(radius: float) -> PadMarker:
	var m := PadMarker.new()
	m.name = "Helipad"
	m.add_to_group(WorldOrigin.GROUP)
	m._disc(radius, RING, 0.0)
	m._disc(radius - 0.45, CONCRETE, 0.006)
	var h := radius * 0.42
	for part: Array in [[Vector3(-h * 0.45, 0.03, 0.0), Vector3(0.7, 0.02, h * 1.6)], [Vector3(h * 0.45, 0.03, 0.0), Vector3(0.7, 0.02, h * 1.6)], [Vector3(0.0, 0.03, 0.0), Vector3(h * 0.9, 0.02, 0.6)]]:
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1] as Vector3
		box.material = _mat(PAINT)
		bar.mesh = box
		bar.position = part[0] as Vector3
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(bar)
	return m


func _disc(radius: float, colour: Color, lift: float) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 0.02
	c.radial_segments = 32
	c.rings = 1
	c.cap_bottom = false
	c.material = _mat(colour)
	mi.mesh = c
	mi.position = Vector3(0.0, lift, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _mat(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.9
	return m
