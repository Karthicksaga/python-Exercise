class_name SignageAtlas
extends RefCounted
## The invented signage art baked once into one shared texture (decision G-932): every hoarding
## brand, public service message, shop name board and the bus-stop header of `SignageCatalog`, one
## 512 x 128 cell each, two cells a row, painted by `SignPainter` from the i18n catalogs (Tamil and
## English; English alone when Tamil is hidden for review). Built on the first chunk worker that
## needs it (safe from worker threads), then shared by every chunk through one material, so a
## chunk's art boards are one merged mesh and one draw call.

const SHADER := preload("res://src/game_engine/city/signage/signage.gdshader")
const CELL_W := 512
const CELL_H := 128
const COLUMNS := 2
## Compact 2:1 cells (`SignageCatalog.compacts`) in rows below the main cells.
const COMPACT_W := 192
const COMPACT_H := 96
const COMPACT_COLUMNS := 5
## Texels kept clear at each cell's edge (mipmaps bleed into the neighbour otherwise).
const INSET := 3.0

var image_size: Vector2i = Vector2i.ZERO
## The bus-stop header in both languages (`signage.stop.header`), read with the atlas: `Tr` is not
## safe to load from several worker threads at once, so every signage text is read here, under the lock.
var header_ta: String = ""
var header_en: String = ""
## The word for a flyover on direction boards (`signage.flyover`, G-1905).
var flyover_ta: String = ""
var flyover_en: String = ""
var material: ShaderMaterial
var texture: ImageTexture
var catalog: SignageCatalog
var usec: int = 0

static var _shared: SignageAtlas = null
static var _lock := Mutex.new()
## The texel format chosen by `lean_format` (-1 until asked); `force_format` (tests, shot tools)
## replaces the choice when set before the first ask.
static var _format: int = -1
static var _lock_format := Mutex.new()
static var force_format: int = -1


static func shared() -> SignageAtlas:
	_lock.lock()
	if _shared == null:
		_shared = build(SignageCatalog.shared())
	var out := _shared
	_lock.unlock()
	return out


## The 16-bit texel format the GPU can sample (G-1152). Godot uploads RGB565 as Vulkan's B5G6R5,
## which Vulkan does not require: the Adreno 613 (POCO M6 Pro) refuses it ("Format
## 'B5G6R5_Unorm_Pack16' does not support usage as sampling texture") and every sign drew from
## an empty RID. RGBA4444 goes up as B4G4R4A4, which every Vulkan GPU must sample; the
## Compatibility renderer (OpenGL ES 3) and headless runs keep RGB565. Safe on worker threads
## (the device query takes the device's own lock); asked once.
static func lean_format() -> Image.Format:
	_lock_format.lock()
	if _format < 0:
		_format = Image.FORMAT_RGB565
		var rd := RenderingServer.get_rendering_device()
		if rd != null and not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_B5G6R5_UNORM_PACK16, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
			_format = Image.FORMAT_RGBA4444
			if not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_B4G4R4A4_UNORM_PACK16, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
				_format = Image.FORMAT_RGBA8
		# `-- --signs-4444` shows a desktop run what the Adreno phones get.
		if OS.get_cmdline_user_args().has("--signs-4444"):
			_format = Image.FORMAT_RGBA4444
		if force_format >= 0:
			_format = force_format
	var out := _format as Image.Format
	_lock_format.unlock()
	return out


## A material for a texture of signage (the atlas or a chunk's lettering).
## `text`: a chunk's baked lettering, read by the faces whose U is shifted by +2.
static func material_for(texture: Texture2D, text: Texture2D = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"sign_texture", texture)
	if text != null:
		m.set_shader_parameter(&"text_texture", text)
	return m


static func build(cat: SignageCatalog) -> SignageAtlas:
	var started := Time.get_ticks_usec()
	var a := SignageAtlas.new()
	a.catalog = cat
	a.header_ta = Tr.raw("signage.stop.header", "ta")
	a.header_en = Tr.raw("signage.stop.header", "en")
	a.flyover_ta = Tr.raw("signage.flyover", "ta")
	a.flyover_en = Tr.raw("signage.flyover", "en")
	var img := paint_image(cat)
	# 16 bits a texel: flat painted colours and anti-aliased letters lose nothing visible.
	img.convert(lean_format())
	img.generate_mipmaps()
	a.image_size = img.get_size()
	a.texture = ImageTexture.create_from_image(img)
	a.material = material_for(a.texture)
	a.usec = Time.get_ticks_usec() - started
	return a


## Every art cell painted into one RGBA image (also used by `tests/tools/signage_atlas_shot.gd`).
static func paint_image(cat: SignageCatalog) -> Image:
	var rows := main_rows(cat)
	var compact_rows := ceili(float(cat.compacts.size()) / COMPACT_COLUMNS)
	var img := Image.create_empty(CELL_W * COLUMNS, CELL_H * rows + COMPACT_H * compact_rows, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.5))
	for i in cat.arts.size():
		var art := cat.arts[i]
		var slogan := art.slogan_key()
		SignPainter.paint_art(img, cell_rect(i), art, Tr.raw(art.title_key(), "ta"), Tr.raw(art.title_key(), "en"),
			Tr.raw(slogan, "ta") if slogan != "" else "", Tr.raw(slogan, "en") if slogan != "" else "")
	for slot in cat.compacts.size():
		var art := cat.arts[cat.compacts[slot]]
		SignPainter.paint_compact(img, compact_rect(cat, slot), art, Tr.raw(art.title_key(), "ta"), Tr.raw(art.title_key(), "en"))
	return img


static func main_rows(cat: SignageCatalog) -> int:
	return maxi(1, ceili(float(cat.arts.size()) / COLUMNS))


## Cell of compact slot `slot` (an index into `SignageCatalog.compacts`).
static func compact_rect(cat: SignageCatalog, slot: int) -> Rect2i:
	return Rect2i((slot % COMPACT_COLUMNS) * COMPACT_W, main_rows(cat) * CELL_H + (slot / COMPACT_COLUMNS) * COMPACT_H, COMPACT_W, COMPACT_H)


## UV rectangle of art `i`'s compact cell (its main cell when it has none).
func compact_uv(i: int) -> Rect2:
	var slot := catalog.compacts.find(i)
	if slot < 0:
		return uv_of(i)
	var r := compact_rect(catalog, slot)
	var size := Vector2(image_size)
	return Rect2((Vector2(r.position) + Vector2.ONE * INSET) / size, (Vector2(r.size) - Vector2.ONE * INSET * 2.0) / size)


static func cell_rect(i: int) -> Rect2i:
	return Rect2i((i % COLUMNS) * CELL_W, (i / COLUMNS) * CELL_H, CELL_W, CELL_H)


## UV rectangle of art `i` (inset so mipmaps stay inside the cell).
func uv_of(i: int) -> Rect2:
	var r := cell_rect(i)
	var size := Vector2(image_size)
	return Rect2((Vector2(r.position) + Vector2.ONE * INSET) / size, (Vector2(r.size) - Vector2.ONE * INSET * 2.0) / size)


## Bytes of the texture with its mipmaps (`lean_format`: 2 a texel, 4 where only RGBA8 samples).
func bytes() -> int:
	var per := 4 if lean_format() == Image.FORMAT_RGBA8 else 2
	return roundi(image_size.x * image_size.y * per * 4.0 / 3.0)
