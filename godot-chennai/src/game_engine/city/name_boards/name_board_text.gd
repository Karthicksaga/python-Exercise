class_name NameBoardText
extends RefCounted
## Bakes a name board's lettering into an image on the chunk's worker thread (decision G-573): the
## names are shaped with the TextServer (HarfBuzz: Tamil conjuncts and vowel signs reorder
## correctly) and their glyphs are copied out of the font's glyph cache, so a board costs no
## `Label3D`, no node and no draw call of its own. Tamil above English when both exist, else the one
## that does, each on one line or wrapped onto two, at the largest size of `SIZES` that fits. White
## letters and a white rule on the board colour, as Tamil Nadu road and institution boards are.
##
## Font: the default Latin font with Noto Sans Tamil Bold (the whole Tamil block,
## `assets/city/noto-sans-tamil-categories.woff2`, OFL) as its fallback, as the station boards use.

const TAMIL_FONT := "res://assets/city/noto-sans-tamil-categories.woff2"
## One board's cell in the chunk's lettering image (px), 4:1 like every board.
const CELL_W := 512
const CELL_H := 128
const MARGIN := 14
const RULE := 4
## The font sizes used (px). A short list keeps the glyph caches small.
const SIZES: PackedInt32Array = [64, 56, 50, 44, 40, 36, 32, 28, 25, 22, 19, 16]
## Share of the cell's inner height for the Tamil line when both languages are drawn.
const TAMIL_SHARE := 0.56

static var _font: Font = null
static var _lock := Mutex.new()
## Held while glyphs are rendered into the shared font's caches and their pages copied out, by
## every painter that does it (`NameBoardText`, `SignPainter`): one worker rendering a new glyph
## can reallocate a cache page another worker is copying (a crash in the test run, G-934).
static var glyph_lock := Mutex.new()


## The shared board font (created once; safe from worker threads).
static func font() -> Font:
	_lock.lock()
	if _font == null:
		var v := FontVariation.new()
		v.base_font = ThemeDB.fallback_font
		v.variation_embolden = 0.6
		var tamil := load(TAMIL_FONT) as Font
		if tamil != null:
			v.fallbacks = [tamil]
		_font = v
	var out := _font
	_lock.unlock()
	return out


## How many characters of `text` no font of the board has (drawn as nothing): 0 for every name.
static func missing_glyphs(text: String) -> int:
	var ts := TextServerManager.get_primary_interface()
	var rid := ts.create_shaped_text()
	ts.shaped_text_add_string(rid, text, font().get_rids(), 32)
	var missing := 0
	for g: Dictionary in ts.shaped_text_get_glyphs(rid):
		if not (g["font_rid"] as RID).is_valid():
			missing += 1
	ts.free_rid(rid)
	return missing


## Paints one board into `img` (RGBA8) at `cell`: the board colour, a white rule, the lettering.
## Returns the font size of the largest line drawn (0 when there is no text).
static func paint(img: Image, cell: Rect2i, name_ta: String, name_en: String, board: Color) -> int:
	img.fill_rect(cell, board)
	var inner := cell.grow(-RULE - 2)
	for r: Rect2i in [Rect2i(inner.position.x, inner.position.y, inner.size.x, RULE), Rect2i(inner.position.x, inner.end.y - RULE, inner.size.x, RULE), Rect2i(inner.position.x, inner.position.y, RULE, inner.size.y), Rect2i(inner.end.x - RULE, inner.position.y, RULE, inner.size.y)]:
		img.fill_rect(r, Color.WHITE)
	var text_box := inner.grow(-RULE - MARGIN / 2)
	text_box = Rect2i(text_box.position.x + MARGIN / 2, text_box.position.y, text_box.size.x - MARGIN, text_box.size.y)
	var blocks: Array[Array] = []
	var ta := name_ta.strip_edges()
	var en := name_en.strip_edges()
	if ta != "" and en != "":
		var h_ta := roundi(text_box.size.y * TAMIL_SHARE)
		blocks.append([ta, Rect2i(text_box.position, Vector2i(text_box.size.x, h_ta))])
		blocks.append([en, Rect2i(text_box.position + Vector2i(0, h_ta), Vector2i(text_box.size.x, text_box.size.y - h_ta))])
	elif ta != "" or en != "":
		blocks.append([ta if ta != "" else en, text_box])
	var biggest := 0
	var cache: Dictionary[String, Image] = {}
	for blk in blocks:
		biggest = maxi(biggest, _draw_block(img, str(blk[0]), blk[1] as Rect2i, cache))
	return biggest


## Shaped lines of `text` at `size`: one line, or two split at the space nearest the middle.
static func _shape(ts: TextServer, lines: PackedStringArray, size: int) -> Array[RID]:
	var out: Array[RID] = []
	for line in lines:
		var rid := ts.create_shaped_text()
		ts.shaped_text_add_string(rid, line, font().get_rids(), size)
		out.append(rid)
	return out


static func _free(ts: TextServer, rids: Array[RID]) -> void:
	for rid in rids:
		ts.free_rid(rid)


static func _fits(ts: TextServer, rids: Array[RID], box: Vector2i) -> bool:
	var h := 0.0
	for rid in rids:
		if ts.shaped_text_get_size(rid).x > box.x:
			return false
		h += ts.shaped_text_get_ascent(rid) + ts.shaped_text_get_descent(rid)
	return h * 0.92 <= box.y


static func _split(text: String) -> PackedStringArray:
	var mid := text.length() / 2
	var best := -1
	for i in text.length():
		if text[i] == " " and (best < 0 or absi(i - mid) < absi(best - mid)):
			best = i
	if best <= 0:
		return PackedStringArray([text])
	return PackedStringArray([text.substr(0, best).strip_edges(), text.substr(best + 1).strip_edges()])


static func _draw_block(img: Image, text: String, box: Rect2i, cache: Dictionary[String, Image]) -> int:
	var ts := TextServerManager.get_primary_interface()
	var one := PackedStringArray([text])
	var two := _split(text)
	var chosen: Array[RID] = []
	var chosen_size := 0
	for size in SIZES:
		var rids := _shape(ts, one, size)
		if _fits(ts, rids, box.size):
			chosen = rids
			chosen_size = size
			break
		_free(ts, rids)
	if two.size() == 2:
		for size in SIZES:
			if size <= chosen_size * 1.15:
				break
			var rids := _shape(ts, two, size)
			if _fits(ts, rids, box.size):
				_free(ts, chosen)
				chosen = rids
				chosen_size = size
				break
			_free(ts, rids)
	if chosen.is_empty():
		# Too long even at the smallest size: the smallest two lines, clipped at the cell.
		chosen = _shape(ts, two, SIZES[SIZES.size() - 1])
		chosen_size = SIZES[SIZES.size() - 1]
	var total := 0.0
	for rid in chosen:
		total += ts.shaped_text_get_ascent(rid) + ts.shaped_text_get_descent(rid)
	var y := box.position.y + (box.size.y - total * 0.92) / 2.0
	for rid in chosen:
		var asc := ts.shaped_text_get_ascent(rid)
		var desc := ts.shaped_text_get_descent(rid)
		var width := ts.shaped_text_get_size(rid).x
		_draw_line(ts, img, rid, Vector2(box.position.x + (box.size.x - width) / 2.0, y + asc * 0.96), box, cache)
		y += (asc + desc) * 0.92
	_free(ts, chosen)
	return chosen_size


## Copies the glyphs of one shaped line out of the font caches, white, alpha-blended.
static func _draw_line(ts: TextServer, img: Image, rid: RID, origin: Vector2, clip: Rect2i, cache: Dictionary[String, Image]) -> void:
	glyph_lock.lock()
	_draw_line_locked(ts, img, rid, origin, clip, cache)
	glyph_lock.unlock()


static func _draw_line_locked(ts: TextServer, img: Image, rid: RID, origin: Vector2, clip: Rect2i, cache: Dictionary[String, Image]) -> void:
	var glyphs := ts.shaped_text_get_glyphs(rid)
	for g: Dictionary in glyphs:
		var font_rid: RID = g["font_rid"]
		if font_rid.is_valid():
			ts.font_render_glyph(font_rid, Vector2i(int(g["font_size"]), 0), int(g["index"]))
	var x := origin.x
	for g: Dictionary in glyphs:
		var font_rid: RID = g["font_rid"]
		var size := Vector2i(int(g["font_size"]), 0)
		var index := int(g["index"])
		var offset: Vector2 = g["offset"]
		if font_rid.is_valid():
			var tex := ts.font_get_glyph_texture_idx(font_rid, size, index)
			if tex >= 0:
				var key := "%d:%d:%d" % [font_rid.get_id(), size.x, tex]
				var src: Image = cache.get(key)
				if src == null:
					src = ts.font_get_texture_image(font_rid, size, tex).duplicate() as Image
					if src.get_format() != Image.FORMAT_RGBA8:
						src.convert(Image.FORMAT_RGBA8)
					cache[key] = src
				var uv := ts.font_get_glyph_uv_rect(font_rid, size, index)
				var glyph_off := ts.font_get_glyph_offset(font_rid, size, index)
				var at := Vector2i((Vector2(x, origin.y) + offset + glyph_off).round())
				var src_rect := Rect2i(Vector2i(uv.position), Vector2i(uv.size))
				# Clip to the text box so a too-long name never paints over the rule.
				var dst := Rect2i(at, src_rect.size).intersection(clip)
				if dst.size.x > 0 and dst.size.y > 0:
					src_rect = Rect2i(src_rect.position + (dst.position - at), dst.size)
					img.blend_rect(src, src_rect, dst.position)
		x += float(g["advance"]) * int(g.get("repeat", 1))
