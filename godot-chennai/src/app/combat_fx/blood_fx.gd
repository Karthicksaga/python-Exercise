class_name BloodFx
extends RefCounted
## The blood of a death (owner, 10 Dec 2026: "some blood during the death, but not red: choose
## another colour"). A dark green-black spray (CPU particles, one shot, 14 specks) and a flat stain
## on the ground that fades after STAIN_LIFE seconds. Joins the floating origin's group, one draw
## call each, freed by itself.

const COLOUR := Color(0.10, 0.30, 0.14, 1.0)
const STAIN_LIFE := 25.0
const SPRAY_LIFE := 0.8


## `at`: scene point of the body's chest; `ground_y`: scene height of the ground under it.
static func death(parent: Node, at: Vector3, ground_y: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var root := Node3D.new()
	root.name = "Blood"
	parent.add_child(root)
	root.global_position = Vector3(at.x, ground_y, at.z)
	root.add_to_group(WorldOrigin.GROUP)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLOUR
	var spray := CPUParticles3D.new()
	spray.one_shot = true
	spray.amount = 14
	spray.lifetime = SPRAY_LIFE
	spray.explosiveness = 1.0
	spray.direction = Vector3.UP
	spray.spread = 70.0
	spray.initial_velocity_min = 1.2
	spray.initial_velocity_max = 3.2
	spray.gravity = Vector3(0.0, -9.0, 0.0)
	var bit := SphereMesh.new()
	bit.radius = 0.04
	bit.height = 0.08
	bit.radial_segments = 6
	bit.rings = 3
	bit.material = mat
	spray.mesh = bit
	spray.position = Vector3(0.0, maxf(0.2, at.y - ground_y), 0.0)
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(spray)
	spray.emitting = true
	var stain := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.55
	disc.height = 0.01
	disc.radial_segments = 12
	disc.rings = 1
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(COLOUR.r, COLOUR.g, COLOUR.b, 0.85)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc.material = smat
	stain.mesh = disc
	stain.position = Vector3(0.0, 0.04, 0.0)
	stain.scale = Vector3(0.2, 1.0, 0.2)
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(stain)
	var tw := root.create_tween()
	tw.tween_property(stain, "scale", Vector3.ONE, 0.6)
	tw.tween_interval(STAIN_LIFE)
	tw.tween_property(smat, "albedo_color:a", 0.0, 3.0)
	tw.tween_callback(root.queue_free)
