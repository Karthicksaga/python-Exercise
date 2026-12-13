class_name WeaponIcon
extends RefCounted
## A weapon's side silhouette for the HUD and the weapon wheel (13 Dec 2026), drawn from its own 3D
## mesh (`WeaponModels.mesh`): every triangle projected onto the side (barrel to the right, up up),
## so each gun's icon matches its model and a new gun needs no picture. Built once per id, scaled
## to the box it is drawn in. Fists have no mesh: a drawn fist (rounded knuckles and thumb).

static var _shapes: Dictionary[StringName, PackedVector2Array] = {}
static var _boxes: Dictionary[StringName, Rect2] = {}


## The silhouette's triangles (every three points one triangle), mesh units, y down.
static func shape(id: StringName) -> PackedVector2Array:
	if _shapes.has(id):
		return _shapes[id]
	var out := PackedVector2Array()
	if WeaponModels.is_weapon(id):
		var m := WeaponModels.mesh(id)
		for surf in m.get_surface_count():
			var arrays := m.surface_get_arrays(surf)
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var idx := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var n := idx.size() if idx.size() > 0 else verts.size()
			for i in n:
				var v := verts[idx[i] if idx.size() > 0 else i]
				out.append(Vector2(v.z, -v.y))
	var box := Rect2()
	if out.size() > 0:
		box = Rect2(out[0], Vector2.ZERO)
		for p in out:
			box = box.expand(p)
	_shapes[id] = out
	_boxes[id] = box
	return out


## Draws weapon `id` ("" or fists: a fist) fitted inside `rect` on `canvas`.
static func draw(canvas: CanvasItem, id: StringName, rect: Rect2, colour: Color) -> void:
	if id == &"" or id == &"fists" or not WeaponModels.is_weapon(id):
		_fist(canvas, rect, colour)
		return
	var tris := shape(id)
	var box: Rect2 = _boxes[id]
	if tris.size() < 3 or box.size.x <= 0.0:
		return
	var k := minf(rect.size.x / box.size.x, rect.size.y / maxf(0.0001, box.size.y))
	var off := rect.get_center() - box.get_center() * k
	var cols := PackedColorArray([colour, colour, colour])
	var tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for i in range(0, tris.size() - 2, 3):
		tri[0] = tris[i] * k + off
		tri[1] = tris[i + 1] * k + off
		tri[2] = tris[i + 2] * k + off
		if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) < 0.05:
			continue
		canvas.draw_primitive(tri, cols, PackedVector2Array())


static func _fist(canvas: CanvasItem, rect: Rect2, colour: Color) -> void:
	var s := minf(rect.size.x, rect.size.y)
	var c := rect.get_center()
	var w := s * 0.62
	var h := s * 0.5
	canvas.draw_rect(Rect2(c.x - w * 0.5, c.y - h * 0.2, w, h * 0.75), colour)
	for i in 4:
		canvas.draw_circle(Vector2(c.x - w * 0.375 + w * 0.25 * float(i), c.y - h * 0.22), w * 0.13, colour)
	canvas.draw_circle(Vector2(c.x - w * 0.5, c.y + h * 0.1), w * 0.16, colour)
