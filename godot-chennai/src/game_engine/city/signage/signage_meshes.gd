class_name SignageMeshes
extends RefCounted
## A chunk's street signage as meshes (decisions G-932, G-933), built on the chunk's worker from a
## `SignagePlan`: legs, frames, catwalks, gantry posts and sign posts go into the chunk's objects
## mesh (no draw call of their own); every sign face is one quad of one merged mesh, one draw call
## a chunk: invented art (hoardings, rooftop boards, flyover banners, wall paintings, shop name
## boards, the shelters' advertising panels, the stop header plates) reads the shared atlas
## (`SignageAtlas`), the per-place lettering (stop names, route numbers, gantries, street names) is
## baked into one image for the chunk (`SignPainter`) that the same material reads (U shifted by
## +2). No node per sign, no Label3D. The mesh sits under the chunk's `Near` layer, so far chunks
## draw none of it. Posts are solid.

## The chunk's lettering image: 512 px wide, street signs and route plates in 256 x 64 cells two a
## row, gantries and stop name boards in 512 x 128 cells.
const TEXT_W := 512
const SMALL := Vector2i(256, 64)
const LARGE := Vector2i(512, 128)
const STEEL := 0x6e7378
const DARK_STEEL := 0x3a3f44
const FRAME_D := 0.12

var origin: Vector2 = Vector2.ZERO
var stats: Dictionary[String, int] = {}
var mesh: ArrayMesh
var text_texels: int = 0


## Builds the meshes of `plan` (chunk-local around `origin`); frames into `objects`, solids into
## `solids` (chunk-local faces) and their feet into `obstacles` (world x, z, radius).
static func build(plan: SignagePlan, origin: Vector2, atlas: SignageAtlas, objects: MeshBuilder, solids: PackedVector3Array, obstacles: PackedVector3Array) -> SignageMeshes:
	var m := SignageMeshes.new()
	m.origin = origin
	var faces := MeshBuilder.new()
	var texts: Array[SignagePlan.Board] = []
	var arts := 0
	for b in plan.boards:
		m._frame(b, objects, solids, obstacles)
		if b.art >= 0:
			if atlas != null:
				m._faces(faces, b, atlas.compact_uv(b.art) if b.compact else atlas.uv_of(b.art))
				arts += 2 if b.both_faces else 1
		else:
			texts.append(b)
	if arts > 0:
		m.stats["sign_art_quads"] = arts
	var lettering: ImageTexture = null
	if not texts.is_empty():
		lettering = m._bake_text(texts, faces)
	if faces.is_empty():
		return m
	var art_texture: Texture2D = atlas.texture if atlas != null else null
	m.mesh = faces.commit(SignageAtlas.material_for(art_texture, lettering) if lettering != null else atlas.material)
	return m


## The board's frame: its face looks along local +Z (the board's normal), width along local +X,
## origin at the board's foot on its base (ground, roof or deck).
func transform_of(b: SignagePlan.Board) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(b.normal.x, b.normal.y)), Vector3(b.at.x - origin.x, b.base, b.at.y - origin.y))


## The face quad(s) of a board with UVs `uv`; vertex colour carries the fade and the night glow.
func _faces(into: MeshBuilder, b: SignagePlan.Board, uv: Rect2) -> void:
	var xf := transform_of(b)
	var z := _face_z(b)
	var tint := Color(0.9, 0.88, 0.84, b.lit) if b.mount == &"paint" else Color(1.0, 1.0, 1.0, b.lit)
	_quad(into, xf, b.width, b.bottom, b.height, z, uv, tint, false)
	if b.both_faces:
		_quad(into, xf, b.width, b.bottom, b.height, -z, uv, tint, true)


static func _face_z(b: SignagePlan.Board) -> float:
	match b.mount:
		&"paint":
			return 0.004
		&"none":
			return 0.008 if b.kind == &"stop_ad" or b.kind == &"route" or b.kind == &"stop_header" else 0.066
		&"blade":
			return 0.022
		&"flex":
			return 0.036
		&"kiosk":
			return 0.106
		&"panel":
			return 0.066
		&"pillar":
			return 0.046
	return FRAME_D + 0.006


static func _quad(into: MeshBuilder, xf: Transform3D, width: float, bottom: float, height: float, z: float, uv: Rect2, tint: Color, back: bool) -> void:
	var hw := width / 2.0
	var y0 := bottom
	var y1 := bottom + height
	var n := xf.basis * (Vector3.FORWARD if back else Vector3.BACK)
	# Seen from behind, the left edge of the text is at +X.
	var xl := hw if back else -hw
	var tl := into.vertex(xf * Vector3(xl, y1, z), n, Vector2(uv.position.x, uv.position.y), tint)
	var bl := into.vertex(xf * Vector3(xl, y0, z), n, Vector2(uv.position.x, uv.end.y), tint)
	var br := into.vertex(xf * Vector3(-xl, y0, z), n, Vector2(uv.end.x, uv.end.y), tint)
	var tr := into.vertex(xf * Vector3(-xl, y1, z), n, Vector2(uv.end.x, uv.position.y), tint)
	into.quad(tl, bl, br, tr)


func _count(key: String, n: int = 1) -> void:
	stats[key] = stats.get(key, 0) + n


# --- Frames ------------------------------------------------------------------------------------------

func _frame(b: SignagePlan.Board, objects: MeshBuilder, solids: PackedVector3Array, obstacles: PackedVector3Array) -> void:
	var xf := transform_of(b)
	var f := MeshBuilder.new()
	var hw := b.width / 2.0
	var top := b.bottom + b.height
	var yaw := atan2(b.normal.x, b.normal.y)
	match b.mount:
		&"posts", &"roof":
			CityModels.box(f, Vector3(-hw - 0.1, b.bottom - 0.1, 0.0), Vector3(hw + 0.1, top + 0.1, FRAME_D), DARK_STEEL)
			var legs: Array[float] = [-hw + 0.6, hw - 0.6]
			if b.width >= 7.0:
				legs = [-hw + 0.7, 0.0, hw - 0.7]
			for x in legs:
				CityModels.box(f, Vector3(x - 0.11, 0.0, -0.36), Vector3(x + 0.11, top, -0.14), STEEL)
				CityModels.box(f, Vector3(x - 0.05, b.bottom * 0.45, -0.3), Vector3(x + 0.05, b.bottom * 0.45 + 0.1, 0.0), STEEL)
				if b.mount == &"posts":
					var c := xf * Vector3(x, top / 2.0, -0.25)
					ChunkBuilder.solid_box(solids, c, Vector3(0.14, top / 2.0, 0.14), yaw)
					obstacles.append(Vector3(c.x + origin.x, c.z + origin.y, 0.35))
			# The catwalk under the board and the flood lamps over it.
			CityModels.box(f, Vector3(-hw, b.bottom - 0.24, 0.0), Vector3(hw, b.bottom - 0.16, 0.7), 0x55595c)
			for k in 3:
				var x := -hw + b.width * (k + 0.5) / 3.0
				CityModels.box(f, Vector3(x - 0.03, top + 0.1, 0.0), Vector3(x + 0.03, top + 0.16, 0.8), 0x2b2e31)
				CityModels.box(f, Vector3(x - 0.14, top + 0.02, 0.72), Vector3(x + 0.14, top + 0.12, 0.92), 0x9aa0a6)
		&"deck":
			CityModels.box(f, Vector3(-hw - 0.06, b.bottom - 0.06, 0.0), Vector3(hw + 0.06, top + 0.06, 0.08), DARK_STEEL)
		&"wall":
			CityModels.box(f, Vector3(-hw - 0.05, b.bottom - 0.05, -SignagePlan.SHOP_OFFSET), Vector3(hw + 0.05, top + 0.05, FRAME_D), 0x2f3337)
		&"cantilever":
			var post := b.post
			var ph := top + 0.35
			var post_l := Vector3(post.x - origin.x, 0.0, post.y - origin.y)
			var pf := MeshBuilder.new()
			CityModels.box(pf, Vector3(-0.17, 0.0, -0.17), Vector3(0.17, ph, 0.17), STEEL)
			objects.append(pf, Transform3D(Basis.IDENTITY, post_l))
			ChunkBuilder.solid_box(solids, post_l + Vector3(0.0, ph / 2.0, 0.0), Vector3(0.2, ph / 2.0, 0.2), 0.0)
			obstacles.append(Vector3(post.x, post.y, 0.4))
			# The arm from the post over the board's far end, just above it.
			var board_l := Vector3(b.at.x - origin.x, 0.0, b.at.y - origin.y)
			var reach := Vector2(board_l.x - post_l.x, board_l.z - post_l.z)
			var length := reach.length() + hw + 0.3
			var arm := MeshBuilder.new()
			CityModels.box(arm, Vector3(-0.12, top + 0.05, 0.0), Vector3(0.12, top + 0.3, length), STEEL)
			CityModels.box(arm, Vector3(-0.08, b.bottom + 0.3, 0.0), Vector3(0.08, top + 0.05, 0.25), STEEL)
			objects.append(arm, Transform3D(Basis(Vector3.UP, atan2(reach.x, reach.y)), post_l))
			CityModels.box(f, Vector3(-hw - 0.08, b.bottom - 0.08, 0.0), Vector3(hw + 0.08, top + 0.08, FRAME_D), 0x1d3326)
		&"blade":
			# Two thin posts beside the board's ends, so neither face is crossed by a post.
			var ph := top + 0.06
			for side: float in [-1.0, 1.0]:
				var x := side * (hw + 0.065)
				CityModels.box(f, Vector3(x - 0.03, 0.0, -0.03), Vector3(x + 0.03, ph, 0.03), 0x7a7f84)
			CityModels.box(f, Vector3(-hw - 0.03, b.bottom - 0.03, -0.018), Vector3(hw + 0.03, top + 0.03, 0.018), 0x1c2f55)
			var c := xf * Vector3(0.0, ph / 2.0, 0.0)
			ChunkBuilder.solid_box(solids, c, Vector3(hw + 0.1, ph / 2.0, 0.05), yaw)
			obstacles.append(Vector3(c.x + origin.x, c.z + origin.y, hw * 0.6))
		&"flex":
			# Vinyl on a bamboo frame: two poles past the ends, rails top and bottom.
			CityModels.box(f, Vector3(-hw, b.bottom, 0.0), Vector3(hw, top, 0.03), 0xd8d4cc)
			for side: float in [-1.0, 1.0]:
				var x := side * (hw + 0.06)
				CityModels.box(f, Vector3(x - 0.05, 0.0, -0.05), Vector3(x + 0.05, top + 0.3, 0.05), 0x8a6a3a)
				var c := xf * Vector3(x, (top + 0.3) / 2.0, 0.0)
				ChunkBuilder.solid_box(solids, c, Vector3(0.07, (top + 0.3) / 2.0, 0.07), yaw)
				obstacles.append(Vector3(c.x + origin.x, c.z + origin.y, 0.15))
			for y: float in [b.bottom - 0.05, top + 0.02]:
				CityModels.box(f, Vector3(-hw - 0.06, y, -0.04), Vector3(hw + 0.06, y + 0.05, 0.0), 0x8a6a3a)
		&"kiosk":
			# Two boards back to back clamped round the lamp post.
			CityModels.box(f, Vector3(-hw - 0.03, b.bottom - 0.03, -0.1), Vector3(hw + 0.03, top + 0.03, 0.1), 0x2a2d30)
			for y: float in [b.bottom + 0.08, top - 0.12]:
				CityModels.box(f, Vector3(-0.1, y, -0.12), Vector3(0.1, y + 0.04, 0.12), 0x5f6468)
		&"panel":
			# A lit box on two posts beside the shelter.
			CityModels.box(f, Vector3(-hw - 0.04, b.bottom - 0.04, -0.06), Vector3(hw + 0.04, top + 0.04, 0.06), 0x30353a)
			for side: float in [-1.0, 1.0]:
				var x := side * (hw - 0.12)
				CityModels.box(f, Vector3(x - 0.035, 0.0, -0.035), Vector3(x + 0.035, b.bottom, 0.035), 0x7a7f84)
			var pc := xf * Vector3(0.0, top / 2.0, 0.0)
			ChunkBuilder.solid_box(solids, pc, Vector3(hw, top / 2.0, 0.08), yaw)
			obstacles.append(Vector3(pc.x + origin.x, pc.z + origin.y, hw * 0.6))
		&"pillar":
			CityModels.box(f, Vector3(-hw - 0.04, b.bottom - 0.04, 0.0), Vector3(hw + 0.04, top + 0.04, 0.04), 0x2f3337)
		&"none":
			if b.kind == &"stop":
				CityModels.box(f, Vector3(-hw - 0.04, b.bottom - 0.04, 0.0), Vector3(hw + 0.04, top + 0.04, 0.06), 0x1b3f80)
	if not f.is_empty():
		objects.append(f, xf)


# --- Lettering ---------------------------------------------------------------------------------------

## Paints the lettering of `texts` into one image and adds their faces to `into` (U shifted by +2).
func _bake_text(texts: Array[SignagePlan.Board], into: MeshBuilder) -> ImageTexture:
	# Pack: gantries take a full 128 px row, small boards half of a 64 px row.
	var cells: Array[Rect2i] = []
	var y := 0
	var open_half := -1
	for b in texts:
		if b.style == &"gantry" or b.style == &"stop":
			cells.append(Rect2i(Vector2i(0, y), LARGE))
			y += LARGE.y
		elif open_half >= 0:
			cells.append(Rect2i(Vector2i(SMALL.x, open_half), SMALL))
			open_half = -1
		else:
			cells.append(Rect2i(Vector2i(0, y), SMALL))
			open_half = y
			y += SMALL.y
	var img := Image.create_empty(TEXT_W, maxi(SMALL.y, y), false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.2, 0.4))
	var size := Vector2(img.get_size())
	for i in texts.size():
		var b := texts[i]
		var cell := cells[i]
		SignPainter.paint_text(img, cell, b.style, b.text_ta, b.text_en, b.arrows)
		var uv := Rect2((Vector2(cell.position) + Vector2.ONE * 2.0) / size + Vector2(2.0, 0.0), (Vector2(cell.size) - Vector2.ONE * 4.0) / size)
		_faces(into, b, uv)
	img.convert(SignageAtlas.lean_format())
	img.generate_mipmaps()
	text_texels = img.get_width() * img.get_height()
	stats["sign_text_texels"] = text_texels
	return ImageTexture.create_from_image(img)
