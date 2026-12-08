class_name RenderBudget
extends RefCounted
## What the 3D scene asks the GPU to draw, counted from the scene itself (G-1263), so a headless test
## (which has no renderer to ask) can hold a budget per quality level and the cost cannot creep back
## unseen: draw calls (one per mesh surface, one per surface of a MultiMesh), triangles (instances
## times the surface's triangles, LOD 0: an upper bound), skinned figures, and the same for the
## sun's shadow map (casters within its reach of the camera).
##
## The renderer's own counts (`RenderingServer.viewport_get_render_info`) are a little different:
## it splits by material passes, skips what the depth test or LOD removes, and adds the sky and
## post passes. `PerfProbe` prints both on the phone so the two can be compared.

## Counts for one camera. `shadow_reach` 0: no shadow counts.
static func count(root: Node, cam: Camera3D, shadow_reach: float = 0.0) -> Dictionary:
	var out := {"draws": 0, "triangles": 0, "skinned": 0, "shadow_draws": 0, "shadow_triangles": 0, "instances": 0}
	if cam == null or root == null:
		return out
	var planes := cam.get_frustum()
	var eye := cam.global_position
	var far := cam.far
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or (g.layers & cam.cull_mask) == 0:
			continue
		var tris := 0
		var surfaces := 0
		var aabb := g.get_aabb()
		if g is MeshInstance3D:
			var mesh := (g as MeshInstance3D).mesh
			if mesh == null:
				continue
			surfaces = mesh.get_surface_count()
			tris = mesh_triangles(mesh)
		elif g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null:
				continue
			var shown := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			if shown <= 0:
				continue
			surfaces = mm.mesh.get_surface_count()
			tris = mesh_triangles(mm.mesh) * shown
		else:
			continue
		var box := g.global_transform * aabb
		var centre := box.get_center()
		var radius := box.size.length() * 0.5
		var dist := maxf(0.0, eye.distance_to(centre) - radius)
		if g.visibility_range_end > 0.0 and dist > g.visibility_range_end:
			continue
		if dist < g.visibility_range_begin - radius:
			continue
		if dist > far:
			continue
		var on_screen := _in_frustum(planes, box)
		if on_screen:
			out["draws"] = int(out["draws"]) + surfaces
			out["triangles"] = int(out["triangles"]) + tris
			out["instances"] = int(out["instances"]) + 1
			if g is MeshInstance3D and (g as MeshInstance3D).skin != null:
				out["skinned"] = int(out["skinned"]) + 1
		if shadow_reach > 0.0 and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and dist <= shadow_reach:
			out["shadow_draws"] = int(out["shadow_draws"]) + surfaces
			out["shadow_triangles"] = int(out["shadow_triangles"]) + tris
	return out


## Triangles of every surface of a mesh (LOD 0).
static func mesh_triangles(mesh: Mesh) -> int:
	var t := 0
	var am := mesh as ArrayMesh
	for s in mesh.get_surface_count():
		if am != null:
			var idx := am.surface_get_array_index_len(s)
			t += (idx if idx > 0 else am.surface_get_array_len(s)) / 3
		else:
			var arrays := mesh.surface_get_arrays(s)
			var ind: Variant = arrays[Mesh.ARRAY_INDEX]
			var ver: Variant = arrays[Mesh.ARRAY_VERTEX]
			if ind is PackedInt32Array and (ind as PackedInt32Array).size() > 0:
				t += (ind as PackedInt32Array).size() / 3
			elif ver is PackedVector3Array:
				t += (ver as PackedVector3Array).size() / 3
	return t


## A box is outside the frustum when all eight corners are outside one plane.
static func _in_frustum(planes: Array[Plane], box: AABB) -> bool:
	for p in planes:
		var inside := false
		for i in 8:
			if not p.is_point_over(box.get_endpoint(i)):
				inside = true
				break
		if not inside:
			return false
	return true


## One line for logs.
static func line(c: Dictionary) -> String:
	return "scene estimate: draws %d · triangles %dk · instances %d · skinned %d · shadow draws %d · shadow triangles %dk" % [
		int(c["draws"]), int(c["triangles"]) / 1000, int(c["instances"]), int(c["skinned"]), int(c["shadow_draws"]), int(c["shadow_triangles"]) / 1000]
