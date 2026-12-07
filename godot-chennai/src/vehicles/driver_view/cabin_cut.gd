class_name CabinCut
extends RefCounted
## The driven vehicle's own body seen from the driver's seat (decision G-1145). None of the closed
## models has see-through glass: the owner's cars bake their windows into the atlas as black
## texels on a double-sided shell, and the scripted buses, taxis and vans paint them as the
## palette's opaque `glass` cell on a solid shell whose boolean-cut cabin walls carry the livery.
## From inside, every window was a wall (the hatchback's view was the inside of its dark
## windscreen 0.22 m ahead, the city bus's the livery of its cabin's front wall 0.79 m ahead).
##
## While the driver's view is drawn, the driven model's near meshes are swapped for copies without
## (1) the glass: triangles in the glasshouse band (above `eye.y - BELT_BELOW`, under the roof
## liner) textured with dark glass (`DARK`) or the palette's glass cell (`PALETTE_GLASS`), never a
## paint surface or a mirror out beyond the doors, and the slivers of trim round it (`TRIM_AREA`);
## and (2) the cabin wall just inside that glass:
## a triangle facing the eye whose sight line meets cut glass within `SKIN` metres behind it. The
## roof, pillars, doors below the windows, mirrors, the bus's own dashboard and wheel stay.
##
## Also measures the roof liner over the eyes (the first body triangle straight up), so the eyes
## keep `roof_clear` under the real roof rather than the manifest's overall height (the
## hatchback's eyes were 0.08 m under its liner). Built once per mesh and vehicle type on first
## entering the view (cached), measured in `tests/unit/test_cabin_cut.gd`.

## The glasshouse band starts this far below the eyes unless the data says (`belt` in
## `driver_views.json`; metres): a city bus's windscreen reaches 1.1 m under its driver's eyes.
const BELT_BELOW := 1.0
## The roof liner is kept from this far under its measured height (metres).
const ROOF_KEEP := 0.03
## Texels darker than this (sRGB luminance) are glass in the owner's atlases (black glass; the
## police SUV's is a dark grey at 0.10).
const DARK := 0.108
## The scripted vehicles' palette glass (`tools/blender/vehicles/vkit.py` role "glass", sRGB) and
## how far a texel may be from it per channel.
const PALETTE_GLASS := Color(0.112, 0.143, 0.168)
const PALETTE_TOLERANCE := 0.04
## Mirrors and their arms stand out beyond this share of the body's half width: kept (a box-sided
## bus's windows are at its full width and its mirrors on long arms: `inside_width` 1.0 in the data).
const INSIDE_WIDTH := 0.92
## Slivers smaller than this (m²) in the glasshouse band go too: the window seals, chrome strips
## and frame edges round the owner's cars' baked glass, left as loose shards once the glass went.
const TRIM_AREA := 0.0012
## A cabin wall is the inside of a window when cut glass lies this close behind it (metres).
const SKIN := 0.35
## The most the eyes come down to see out under the roof's front edge (metres).
const MAX_SIGHT_DROP := 0.12
## Grid cell for finding glass behind a wall (metres).
const CELL := 0.5

## Per mesh instance (`MeshInstance3D` under the near model): its copy without the cut triangles.
var meshes: Dictionary[MeshInstance3D, ArrayMesh] = {}
## The roof liner straight over the eyes (model frame y), INF when nothing is over them.
var liner: float = INF
## How far the eyes must come down to see out straight ahead under the roof's front edge (an auto's
## canopy lip; metres, 0 for most), and the eyes the cut was made for (model frame).
var sight_drop: float = 0.0
var eye: Vector3 = Vector3.ZERO
## Triangles looked at and cut (tests and the log).
var triangles: int = 0
var cut: int = 0
## Milliseconds the build took (0 when it came from the cache).
var build_ms: float = 0.0

## Built copies per source mesh and vehicle type, and the liner per type.
static var _mesh_cache: Dictionary[String, ArrayMesh] = {}
static var _liner_cache: Dictionary[int, float] = {}
static var _drop_cache: Dictionary[int, float] = {}
static var _eye_cache: Dictionary[int, Vector3] = {}


## One triangle in the model frame with where it came from.
class Tri:
	extends RefCounted
	var a: Vector3
	var b: Vector3
	var c: Vector3
	var centre: Vector3
	var glass: bool = false
	var removed: bool = false
	var paint: bool = false
	## A transparent material (the ported auto's real glass): seen through, never cut.
	var see_through: bool = false


## Spreads a build over frames: at most `budget_us` of work per frame (INF: all at once).
class Slicer:
	extends RefCounted
	var budget_us: float = INF
	var tree: SceneTree = null
	var _since: int = 0
	## Microseconds of work done (the frames waited in between not counted).
	var work_us: int = 0

	func _init(budget_ms: float, on: SceneTree) -> void:
		budget_us = budget_ms * 1000.0
		tree = on
		_since = Time.get_ticks_usec()

	## True when this frame's share is used up (then `wait`).
	func due() -> bool:
		return tree != null and float(Time.get_ticks_usec() - _since) > budget_us

	func wait() -> void:
		work_us += Time.get_ticks_usec() - _since
		await tree.process_frame
		_since = Time.get_ticks_usec()

	func finish() -> void:
		work_us += Time.get_ticks_usec() - _since


## True when `model`'s cut for `t` is built (cached): `build` returns at once.
static func ready_for(model: VehicleModel, t: VehicleType) -> bool:
	if t.leans:
		return true
	if not _liner_cache.has(t.get_instance_id()):
		return false
	for mi in near_meshes(model):
		if not _mesh_cache.has(_key(model, mi, t)):
			return false
	return true


## The built cut of `model` for `t` from the cache (`ready_for` true), else null.
static func cached(model: VehicleModel, t: VehicleType) -> CabinCut:
	if not ready_for(model, t):
		return null
	var out := CabinCut.new()
	if t.leans:
		return out
	for mi in near_meshes(model):
		out.meshes[mi] = _mesh_cache[_key(model, mi, t)]
	out.liner = _liner_cache.get(t.get_instance_id(), INF)
	out.sight_drop = _drop_cache.get(t.get_instance_id(), 0.0)
	out.eye = _eye_cache.get(t.get_instance_id(), Vector3.ZERO)
	return out


## The glass cut of `model` (the driven vehicle's drawn model, type `t`, its cut off) for eyes at
## `eye` (model frame), the windows starting `belt_below` under them. Empty (no meshes) for a
## two-wheeler. A coroutine: with `budget_ms` it does at most that much work per frame (the
## composition root starts it on boarding, so it is ready when the view is chosen); null when the
## model went away meanwhile.
static func build(model: VehicleModel, t: VehicleType, eye: Vector3, belt_below: float = BELT_BELOW, budget_ms: float = INF, inside_width: float = INSIDE_WIDTH) -> CabinCut:
	var out := CabinCut.new()
	if t.leans:
		return out
	var slicer := Slicer.new(budget_ms, model.get_tree() if model.is_inside_tree() and budget_ms < INF else null)
	var sources := near_meshes(model)
	if ready_for(model, t):
		return cached(model, t)
	var belt := eye.y - belt_below
	var half_w := t.spec.half_extents.x * inside_width
	var starts: PackedInt32Array = []
	var everything: Array[Tri] = []
	var images: Dictionary[Texture2D, Image] = {}
	for mi in sources:
		starts.append(everything.size())
		everything.append_array(await _triangles(model, mi, belt, half_w, slicer, images))
		if not is_instance_valid(model):
			return null
	starts.append(everything.size())
	out.triangles = everything.size()
	out.liner = _liner(everything, eye)
	var top := out.liner - ROOF_KEEP
	var glass_grid: Dictionary[Vector3i, Array] = {}
	for tri in everything:
		if tri.glass and not tri.paint and _in_band(tri.centre, belt, top, half_w):
			tri.removed = true
			_grid_add(glass_grid, tri)
	for tri in everything:
		if not tri.removed and _in_band(tri.centre, belt, top, half_w) and (tri.b - tri.a).cross(tri.c - tri.a).length() * 0.5 < TRIM_AREA:
			tri.removed = true
	for tri in everything:
		if slicer.due():
			await slicer.wait()
			if not is_instance_valid(model):
				return null
		if tri.removed or not _in_band(tri.centre, belt, top, half_w):
			continue
		if _faces(tri, eye) and _glass_behind(glass_grid, tri, eye):
			tri.removed = true
	for tri in everything:
		if tri.removed:
			out.cut += 1
	for i in sources.size():
		if slicer.due():
			await slicer.wait()
			if not is_instance_valid(model):
				return null
		var mi := sources[i]
		var copy := _without(mi.mesh as ArrayMesh, everything.slice(starts[i], starts[i + 1]))
		_mesh_cache[_key(model, mi, t)] = copy
		out.meshes[mi] = copy
	out.eye = eye
	out.sight_drop = _sight_drop(everything, eye, t.spec.extent().size.z)
	_liner_cache[t.get_instance_id()] = out.liner
	_drop_cache[t.get_instance_id()] = out.sight_drop
	_eye_cache[t.get_instance_id()] = eye
	slicer.finish()
	out.build_ms = float(slicer.work_us) / 1000.0
	return out


## Forgets the built copies (a test that rebuilds them).
static func clear_cache() -> void:
	_mesh_cache.clear()
	_liner_cache.clear()
	_drop_cache.clear()
	_eye_cache.clear()


## The near model's meshes the cut looks at: everything under `Lod0` but the steering wheel and
## the destination boards (their own nodes, kept whole).
static func near_meshes(model: VehicleModel) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var lod := model.get_node_or_null(^"Lod0") as Node3D
	if lod == null:
		return out
	for n in lod.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not (mi.mesh is ArrayMesh):
			continue
		var low := String(mi.name).to_lower()
		if low.begins_with("steering") or low.begins_with("dest"):
			continue
		out.append(mi)
	return out


## Every body triangle of `model` (the near meshes) in the model frame, glass marked. For tests.
static func body_triangles(model: VehicleModel) -> Array[Tri]:
	var out: Array[Tri] = []
	for mi in near_meshes(model):
		out.append_array(await _triangles(model, mi, -INF, INF, Slicer.new(INF, null), {}))
	return out


## The nearest body triangle `tris` hit by the ray from `from` along `dir` within `reach`: its
## distance, or -1. Skips removed and see-through triangles.
static func first_hit(tris: Array[Tri], from: Vector3, dir: Vector3, reach: float) -> float:
	var best := -1.0
	for tri in tris:
		if tri.removed or tri.see_through:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, tri.a, tri.b, tri.c)
		if hit == null:
			continue
		var d := ((hit as Vector3) - from).length()
		if d <= reach and (best < 0.0 or d < best):
			best = d
	return best


## Marks the triangles this cut removes in `tris` (built from the same model, same order).
func mark(model: VehicleModel, tris: Array[Tri]) -> void:
	var i := 0
	for mi in near_meshes(model):
		var copy: ArrayMesh = meshes.get(mi)
		var kept: Dictionary = {} if copy == null else (copy.get_meta(&"kept", {}) as Dictionary)
		var n := _triangle_count(mi.mesh as ArrayMesh)
		for k in n:
			if i + k < tris.size():
				tris[i + k].removed = copy != null and not kept.has(k)
		i += n


## Per vehicle type and mesh node of its model: every instance of a model draws the same meshes
## (the importer gives each instance its own mesh resources, so the resource cannot be the key).
static func _key(model: VehicleModel, mi: MeshInstance3D, t: VehicleType) -> String:
	return "%d:%s:%d" % [t.get_instance_id(), String(model.get_path_to(mi)), (mi.mesh as ArrayMesh).get_surface_count()]


static func _in_band(p: Vector3, belt: float, top: float, half_w: float) -> bool:
	return p.y > belt and p.y < top and absf(p.x) < half_w


## True when `tri`'s front face (Godot: clockwise) is towards `eye`.
static func _faces(tri: Tri, eye: Vector3) -> bool:
	var n := (tri.c - tri.a).cross(tri.b - tri.a)
	return n.dot(eye - tri.centre) > 0.0


static func _cell(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


static func _grid_add(grid: Dictionary[Vector3i, Array], tri: Tri) -> void:
	var lo := _cell(tri.a.min(tri.b).min(tri.c))
	var hi := _cell(tri.a.max(tri.b).max(tri.c))
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var k := Vector3i(x, y, z)
				if not grid.has(k):
					grid[k] = []
				grid[k].append(tri)


## True when cut glass lies within `SKIN` behind `tri` on the sight line from `eye` through it.
static func _glass_behind(grid: Dictionary[Vector3i, Array], tri: Tri, eye: Vector3) -> bool:
	# The centre and a point towards each corner: a big wall panel (the taxi's side, one 0.9 m²
	# triangle) may have glass behind only part of it.
	for p: Vector3 in [tri.centre, (tri.centre + tri.a) * 0.5, (tri.centre + tri.b) * 0.5, (tri.centre + tri.c) * 0.5]:
		if _glass_behind_point(grid, p, eye):
			return true
	return false


static func _glass_behind_point(grid: Dictionary[Vector3i, Array], p: Vector3, eye: Vector3) -> bool:
	var to := p - eye
	var d0 := to.length()
	if d0 < 0.01:
		return false
	var dir := to / d0
	var seen: Dictionary = {}
	for step: float in [0.0, SKIN * 0.5, SKIN]:
		var k := _cell(p + dir * step)
		if not grid.has(k):
			continue
		for g: Tri in grid[k]:
			if seen.has(g):
				continue
			seen[g] = true
			var hit: Variant = Geometry3D.ray_intersects_triangle(eye, dir, g.a, g.b, g.c)
			if hit == null:
				continue
			var d := ((hit as Vector3) - eye).length()
			if d > d0 + 0.002 and d <= d0 + SKIN:
				return true
	return false


## How far below `eye` the sight straight ahead (and 0.15 rad either side) first clears the body
## within `reach` (metres, steps of 0.02, at most `MAX_SIGHT_DROP`; that much when it never does).
static func _sight_drop(tris: Array[Tri], eye: Vector3, reach: float) -> float:
	var drop := 0.0
	while drop <= MAX_SIGHT_DROP + 0.0001:
		var clear := true
		for yaw: float in [-0.15, 0.0, 0.15]:
			if first_hit(tris, eye - Vector3(0.0, drop, 0.0), Vector3(-sin(yaw), 0.0, -cos(yaw)), reach) >= 0.0:
				clear = false
				break
		if clear:
			return drop
		drop += 0.02
	return MAX_SIGHT_DROP


## The roof liner straight over `eye`: the nearest triangle hit going up (model frame y), or INF.
static func _liner(tris: Array[Tri], eye: Vector3) -> float:
	var over: Array[Tri] = []
	for tri in tris:
		if minf(tri.a.x, minf(tri.b.x, tri.c.x)) <= eye.x and maxf(tri.a.x, maxf(tri.b.x, tri.c.x)) >= eye.x 				and minf(tri.a.z, minf(tri.b.z, tri.c.z)) <= eye.z and maxf(tri.a.z, maxf(tri.b.z, tri.c.z)) >= eye.z:
			over.append(tri)
	var d := first_hit(over, eye, Vector3.UP, 10.0)
	return INF if d < 0.0 else eye.y + d


static func _triangle_count(mesh: ArrayMesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		n += (idx.size() if not idx.is_empty() else verts.size()) / 3
	return n


## `mi`'s triangles in `model`'s frame, in surface and index order, paint marked and glass marked
## where the centre is over `belt` and within `half_w` of the middle (the texel is read only there).
static func _triangles(model: VehicleModel, mi: MeshInstance3D, belt: float, half_w: float, slicer: Slicer, images: Dictionary[Texture2D, Image]) -> Array[Tri]:
	var out: Array[Tri] = []
	var xf := model.relative(mi)
	var mesh := mi.mesh as ArrayMesh
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var mat := mi.get_active_material(s) as BaseMaterial3D
		var paint := model.is_paint_surface(mi, s)
		var see_through := mat != null and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		var tint := mat.albedo_color if mat != null else Color.WHITE
		var image: Image = null
		if mat != null and mat.albedo_texture != null and not uvs.is_empty():
			if not images.has(mat.albedo_texture):
				images[mat.albedo_texture] = _readable(mat.albedo_texture)
			image = images[mat.albedo_texture]
		for i in range(0, idx.size() - 2, 3):
			if slicer.due():
				await slicer.wait()
				if not is_instance_valid(mi):
					return out
			var tri := Tri.new()
			tri.a = xf * verts[idx[i]]
			tri.b = xf * verts[idx[i + 1]]
			tri.c = xf * verts[idx[i + 2]]
			tri.centre = (tri.a + tri.b + tri.c) / 3.0
			tri.paint = paint
			tri.see_through = see_through
			if mat != null and not paint and not see_through and tri.centre.y > belt and absf(tri.centre.x) < half_w:
				var colour := tint
				if image != null:
					var uv := (uvs[idx[i]] + uvs[idx[i + 1]] + uvs[idx[i + 2]]) / 3.0
					colour = tint * _texel(image, uv)
				tri.glass = is_glass_colour(colour)
			out.append(tri)
	return out


## True for the colour of a window: black glass (the owner's atlases) or the palette's glass cell.
static func is_glass_colour(c: Color) -> bool:
	var lum := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	if lum < DARK:
		return true
	return absf(c.r - PALETTE_GLASS.r) < PALETTE_TOLERANCE and absf(c.g - PALETTE_GLASS.g) < PALETTE_TOLERANCE and absf(c.b - PALETTE_GLASS.b) < PALETTE_TOLERANCE


static func _readable(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img = img.duplicate() as Image
		if img.decompress() != OK:
			return null
	return img


static func _texel(img: Image, uv: Vector2) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	var x := clampi(int(fposmod(uv.x, 1.0) * float(w)), 0, w - 1)
	var y := clampi(int(fposmod(uv.y, 1.0) * float(h)), 0, h - 1)
	return img.get_pixel(x, y)


## A copy of `mesh` without the removed triangles of `tris` (same surfaces and materials; a surface
## left empty keeps one degenerate triangle so override materials keep their surface index).
static func _without(mesh: ArrayMesh, tris: Array[Tri]) -> ArrayMesh:
	var copy := ArrayMesh.new()
	var kept: Dictionary = {}
	var t := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			copy.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays)
			copy.surface_set_material(copy.get_surface_count() - 1, mesh.surface_get_material(s))
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var out := PackedInt32Array()
		for i in range(0, idx.size() - 2, 3):
			if t < tris.size() and not tris[t].removed:
				out.append(idx[i])
				out.append(idx[i + 1])
				out.append(idx[i + 2])
				kept[t] = true
			t += 1
		if out.is_empty():
			out = PackedInt32Array([0, 0, 0])
		arrays[Mesh.ARRAY_INDEX] = out
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		copy.surface_set_material(copy.get_surface_count() - 1, mesh.surface_get_material(s))
	copy.set_meta(&"kept", kept)
	return copy
