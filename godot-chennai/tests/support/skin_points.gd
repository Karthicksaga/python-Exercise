class_name SkinPoints
extends RefCounted
## The skinned vertices of a figure as drawn now, on the CPU (for measuring where the drawn body is,
## G-1451): every `every`-th vertex of each visible skinned mesh under the skeleton, posed with the
## skeleton's current bone poses and skin binds, in scene space. Not a test file.

var skeleton: Skeleton3D
## Per surface: [verts, bones, weights, influences per vertex, bind bones, bind poses].
var parts: Array[Array] = []


static func of(sk: Skeleton3D, every: int = 2) -> SkinPoints:
	var s := SkinPoints.new()
	s.skeleton = sk
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin == null or not mi.is_visible_in_tree():
			continue
		var bind_bones := PackedInt32Array()
		var bind_poses: Array[Transform3D] = []
		for i in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(i)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(i))
			bind_bones.append(bone)
			bind_poses.append(mi.skin.get_bind_pose(i))
		for surf in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surf)
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var bones := arrays[Mesh.ARRAY_BONES] as PackedInt32Array
			var weights := arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			if verts.is_empty() or bones.is_empty() or weights.size() != bones.size():
				continue
			var per := bones.size() / verts.size()
			var keep_v := PackedVector3Array()
			var keep_b := PackedInt32Array()
			var keep_w := PackedFloat32Array()
			for v in range(0, verts.size(), every):
				keep_v.append(verts[v])
				keep_b.append_array(bones.slice(v * per, v * per + per))
				keep_w.append_array(weights.slice(v * per, v * per + per))
			s.parts.append([keep_v, keep_b, keep_w, per, bind_bones, bind_poses])
	return s


func vertex_count() -> int:
	var n := 0
	for part in parts:
		n += (part[0] as PackedVector3Array).size()
	return n


## The vertices in scene space now.
func points() -> PackedVector3Array:
	var out := PackedVector3Array()
	var to_scene := skeleton.global_transform
	for part in parts:
		var verts: PackedVector3Array = part[0]
		var bones: PackedInt32Array = part[1]
		var weights: PackedFloat32Array = part[2]
		var per: int = part[3]
		var bind_bones: PackedInt32Array = part[4]
		var bind_poses: Array[Transform3D] = part[5]
		var mats: Array[Transform3D] = []
		for i in bind_bones.size():
			mats.append(skeleton.get_bone_global_pose(bind_bones[i]) * bind_poses[i] if bind_bones[i] >= 0 else bind_poses[i])
		for v in verts.size():
			var p := Vector3.ZERO
			var wsum := 0.0
			for k in per:
				var w := weights[v * per + k]
				if w <= 0.0:
					continue
				var bi := bones[v * per + k]
				if bi < 0 or bi >= mats.size():
					continue
				p += (mats[bi] * verts[v]) * w
				wsum += w
			if wsum > 0.0:
				out.append(to_scene * (p / wsum))
	return out
