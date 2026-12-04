class_name SignPainter
extends RefCounted
## Paints sign faces into images on worker threads (decisions G-932, G-933): the invented
## hoardings, messages and shop names of the shared atlas (`SignageAtlas`) and the per-chunk
## lettering of stop boards, route plates, gantries and street name signs (`SignageMeshes`).
## Text is shaped by the TextServer (HarfBuzz: Tamil conjuncts and vowel signs order correctly)
## with the name boards' font (`NameBoardText.font()`: bold Latin with Noto Sans Tamil as its
## fallback), and the glyphs are copied out of the font's caches in any colour. Tamil above
## English, each at the largest size that fits; English alone when a sign has no Tamil.
## Shapes (emblems, arrows) are plain geometry drawn here: no logo of anyone.

const SIZES: PackedInt32Array = [72, 64, 56, 50, 44, 40, 36, 32, 28, 25, 22, 19, 16, 14, 12]
const TAMIL_SHARE := 0.56


## Black or white, whichever reads better on `bg`.
static func contrast(bg: Color) -> Color:
	return Color(0.08, 0.08, 0.08) if bg.get_luminance() > 0.55 else Color.WHITE


static func _rect_border(img: Image, r: Rect2i, t: int, c: Color) -> void:
	img.fill_rect(Rect2i(r.position.x, r.position.y, r.size.x, t), c)
	img.fill_rect(Rect2i(r.position.x, r.end.y - t, r.size.x, t), c)
	img.fill_rect(Rect2i(r.position.x, r.position.y, t, r.size.y), c)
	img.fill_rect(Rect2i(r.end.x - t, r.position.y, t, r.size.y), c)


## Tamil over English in `box`; whichever is empty is left out. Returns the largest size drawn.
static func two_lines(img: Image, box: Rect2i, ta: String, en: String, colour: Color, share: float = TAMIL_SHARE) -> int:
	var t := ta.strip_edges()
	var e := en.strip_edges()
	if t != "" and e != "":
		var h := roundi(box.size.y * share)
		var a := draw_text(img, t, Rect2i(box.position, Vector2i(box.size.x, h)), colour)
		var b := draw_text(img, e, Rect2i(box.position + Vector2i(0, h), Vector2i(box.size.x, box.size.y - h)), colour)
		return maxi(a, b)
	if t != "" or e != "":
		return draw_text(img, t if t != "" else e, box, colour)
	return 0


static func _shape(ts: TextServer, lines: PackedStringArray, size: int) -> Array[RID]:
	var out: Array[RID] = []
	for line in lines:
		var rid := ts.create_shaped_text()
		ts.shaped_text_add_string(rid, line, NameBoardText.font().get_rids(), size)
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


## Draws `text` centred in `box` on one line, or two when that is much bigger. Returns the size used.
static func draw_text(img: Image, text: String, box: Rect2i, colour: Color) -> int:
	if text == "" or box.size.x <= 2 or box.size.y <= 2:
		return 0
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
			if size <= chosen_size * 1.2:
				break
			var rids := _shape(ts, two, size)
			if _fits(ts, rids, box.size):
				_free(ts, chosen)
				chosen = rids
				chosen_size = size
				break
			_free(ts, rids)
	if chosen.is_empty():
		chosen = _shape(ts, one, SIZES[SIZES.size() - 1])
		chosen_size = SIZES[SIZES.size() - 1]
	var total := 0.0
	for rid in chosen:
		total += ts.shaped_text_get_ascent(rid) + ts.shaped_text_get_descent(rid)
	var y := box.position.y + (box.size.y - total * 0.92) / 2.0
	var solid: Dictionary[Vector2i, Image] = {}
	# Every glyph of every line into the font's caches first, then one copy of each cache page, under
	# the lock every glyph painter shares (another worker may be rendering into the same pages).
	NameBoardText.glyph_lock.lock()
	for rid in chosen:
		for g: Dictionary in ts.shaped_text_get_glyphs(rid):
			var font_rid: RID = g["font_rid"]
			if font_rid.is_valid():
				ts.font_render_glyph(font_rid, Vector2i(int(g["font_size"]), 0), int(g["index"]))
	var pages: Dictionary[String, Image] = {}
	for rid in chosen:
		var asc := ts.shaped_text_get_ascent(rid)
		var desc := ts.shaped_text_get_descent(rid)
		var width := ts.shaped_text_get_size(rid).x
		_draw_line(ts, img, rid, Vector2(box.position.x + (box.size.x - width) / 2.0, y + asc * 0.96), box, colour, solid, pages)
		y += (asc + desc) * 0.92
	NameBoardText.glyph_lock.unlock()
	_free(ts, chosen)
	return chosen_size


## Copies one shaped line's glyphs, tinted `colour` through each glyph's coverage.
static func _draw_line(ts: TextServer, img: Image, rid: RID, origin: Vector2, clip: Rect2i, colour: Color, solid: Dictionary[Vector2i, Image], pages: Dictionary[String, Image]) -> void:
	var glyphs := ts.shaped_text_get_glyphs(rid)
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
				var page: Image = pages.get(key)
				if page == null:
					page = ts.font_get_texture_image(font_rid, size, tex).duplicate() as Image
					if page.get_format() != Image.FORMAT_RGBA8:
						page.convert(Image.FORMAT_RGBA8)
					pages[key] = page
				var uv := ts.font_get_glyph_uv_rect(font_rid, size, index)
				var glyph_off := ts.font_get_glyph_offset(font_rid, size, index)
				var at := Vector2i((Vector2(x, origin.y) + offset + glyph_off).round())
				var src_rect := Rect2i(Vector2i(uv.position), Vector2i(uv.size))
				var dst := Rect2i(at, src_rect.size).intersection(clip)
				if dst.size.x > 0 and dst.size.y > 0:
					src_rect = Rect2i(src_rect.position + (dst.position - at), dst.size)
					if colour.is_equal_approx(Color.WHITE):
						# The glyph pages are white with coverage in alpha: copy as they are.
						img.blend_rect(page, src_rect, dst.position)
					else:
						var mask := page.get_region(src_rect)
						var fill: Image = solid.get(dst.size)
						if fill == null:
							fill = Image.create_empty(dst.size.x, dst.size.y, false, Image.FORMAT_RGBA8)
							fill.fill(Color(colour.r, colour.g, colour.b, 1.0))
							solid[dst.size] = fill
						img.blend_rect_mask(fill, mask, Rect2i(Vector2i.ZERO, dst.size), dst.position)
		x += float(g["advance"]) * int(g.get("repeat", 1))


# --- Shared atlas art -------------------------------------------------------------------------------

## One invented piece of art: a hoarding, a message, a shop name board or the stop header.
static func paint_art(img: Image, cell: Rect2i, art: SignageCatalog.Art, title_ta: String, title_en: String, slogan_ta: String, slogan_en: String) -> void:
	img.fill_rect(cell, art.bg)
	var h := cell.size.y
	if art.kind == SignageCatalog.BRAND:
		var band_h := roundi(h * 0.27)
		var band := Rect2i(cell.position.x, cell.end.y - band_h, cell.size.x, band_h)
		img.fill_rect(band, art.band)
		var mark_d := h - band_h - 16
		var mark := Rect2i(cell.position.x + 10, cell.position.y + 8, mark_d, mark_d)
		_emblem(img, mark, art.mark, art.accent, art.bg)
		var text := Rect2i(mark.end.x + 10, cell.position.y + 6, cell.end.x - mark.end.x - 18, h - band_h - 10)
		two_lines(img, text, title_ta, title_en, art.fg, 0.62)
		var slogan := slogan_ta if slogan_ta != "" else slogan_en
		var band_ink := art.fg if art.band.is_equal_approx(art.bg) else contrast(art.band)
		draw_text(img, slogan, band.grow(-4), band_ink)
	elif art.kind == SignageCatalog.PSA:
		_rect_border(img, cell.grow(-5), 4, art.fg)
		two_lines(img, cell.grow(-16), title_ta, title_en, art.fg, 0.6)
	else:
		# Shop name boards and the stop header: a painted board with a rule.
		_rect_border(img, cell.grow(-4), 3, art.fg)
		two_lines(img, cell.grow(-12), title_ta, title_en, art.fg, 0.58)


## A compact 2:1 cell of a brand or a message (pole kiosks, pillar boards, shelter side panels):
## the name in Tamil over English, a brand's colour band below.
static func paint_compact(img: Image, cell: Rect2i, art: SignageCatalog.Art, title_ta: String, title_en: String) -> void:
	img.fill_rect(cell, art.bg)
	var h := cell.size.y
	if art.kind == SignageCatalog.BRAND:
		var band_h := roundi(h * 0.18)
		img.fill_rect(Rect2i(cell.position.x, cell.end.y - band_h, cell.size.x, band_h), art.band if not art.band.is_equal_approx(art.bg) else art.accent)
		two_lines(img, Rect2i(cell.position.x + 6, cell.position.y + 5, cell.size.x - 12, h - band_h - 9), title_ta, title_en, art.fg, 0.7)
	else:
		_rect_border(img, cell.grow(-4), 3, art.fg)
		two_lines(img, cell.grow(-10), title_ta, title_en, art.fg, 0.68)


## A simple invented emblem in `box`: circle, ring, diamond, leaf, drop, stripes or sun.
static func _emblem(img: Image, box: Rect2i, mark: StringName, ink: Color, bg: Color) -> void:
	var c := Vector2(box.get_center())
	var r := box.size.x / 2.0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5) - c) / r
			var on := false
			match mark:
				&"ring":
					on = p.length() <= 1.0 and p.length() >= 0.62
				&"diamond":
					on = absf(p.x) + absf(p.y) <= 1.0 and absf(p.x) + absf(p.y) >= 0.55 or absf(p.x) + absf(p.y) <= 0.3
				&"leaf":
					on = (p - Vector2(0.35, 0.0)).length() <= 0.9 and (p + Vector2(0.35, 0.0)).length() <= 0.9 and absf(p.x + p.y * 0.0) > 0.04
				&"drop":
					on = (p.y > -0.1 and p.length() <= 0.75) or (p.y <= -0.1 and absf(p.x) <= (p.y + 1.0) * 0.68)
				&"stripes":
					on = p.length() <= 1.0 and fmod(p.y + 1.0, 0.5) < 0.28
				&"sun":
					var a := atan2(p.y, p.x)
					on = p.length() <= 0.5 or (p.length() <= 1.0 and fmod(a + PI + 0.2, PI / 4.0) < 0.3 and p.length() >= 0.62)
				_:
					on = p.length() <= 1.0
			if on:
				img.set_pixel(x, y, ink)


# --- Per-chunk lettering -----------------------------------------------------------------------------

const STREET_BLUE := Color(0.09, 0.26, 0.55)
const GANTRY_GREEN := Color(0.06, 0.4, 0.24)
const STOP_BLUE := Color(0.12, 0.31, 0.62)
const STOP_YELLOW := Color(0.98, 0.78, 0.18)
const ROUTE_YELLOW := Color(0.99, 0.84, 0.25)


## One text board of `style` in `cell`.
static func paint_text(img: Image, cell: Rect2i, style: StringName, ta: String, en: String, arrows: int) -> void:
	var h := cell.size.y
	match style:
		&"gantry":
			img.fill_rect(cell, GANTRY_GREEN)
			_rect_border(img, cell.grow(-maxi(2, h / 24)), maxi(2, h / 28), Color.WHITE)
			var side := roundi(h * 0.62)
			var inner := cell.grow(-maxi(4, h / 12))
			var text := inner
			if arrows & SignagePlan.ARROW_LEFT:
				_arrow(img, Rect2i(inner.position.x + 2, inner.position.y + (inner.size.y - side) / 2, side, side), -1)
				text = Rect2i(text.position.x + side + 6, text.position.y, text.size.x - side - 6, text.size.y)
			if arrows & SignagePlan.ARROW_AHEAD:
				_arrow_up(img, Rect2i(inner.position.x + 2, inner.position.y + (inner.size.y - side) / 2, side, side))
				text = Rect2i(text.position.x + side + 6, text.position.y, text.size.x - side - 6, text.size.y)
			if arrows & SignagePlan.ARROW_RIGHT:
				_arrow(img, Rect2i(inner.end.x - side - 2, inner.position.y + (inner.size.y - side) / 2, side, side), 1)
				text = Rect2i(text.position.x, text.position.y, text.size.x - side - 6, text.size.y)
			two_lines(img, text, ta, en, Color.WHITE)
		&"route":
			img.fill_rect(cell, ROUTE_YELLOW)
			draw_text(img, en, cell.grow(-maxi(2, h / 10)), Color(0.08, 0.08, 0.1))
		&"stop":
			img.fill_rect(cell, STOP_BLUE)
			img.fill_rect(Rect2i(cell.position.x, cell.position.y, cell.size.x, maxi(2, h / 9)), STOP_YELLOW)
			img.fill_rect(Rect2i(cell.position.x, cell.end.y - maxi(2, h / 9), cell.size.x, maxi(2, h / 9)), STOP_YELLOW)
			two_lines(img, cell.grow(-maxi(3, h / 7)), ta, en, Color.WHITE)
		_:
			img.fill_rect(cell, STREET_BLUE)
			_rect_border(img, cell.grow(-maxi(1, h / 20)), maxi(1, h / 24), Color.WHITE)
			two_lines(img, cell.grow(-maxi(3, h / 9)), ta, en, Color.WHITE)


## A white arrow in `box` pointing left (-1) or right (1).
static func _arrow(img: Image, box: Rect2i, way: int) -> void:
	var head := box.size.x * 0.48
	var shaft := maxi(2, box.size.y / 5)
	var cy := box.position.y + box.size.y / 2
	for i in roundi(head):
		var half := roundi((float(i) / head) * box.size.y * 0.48)
		var x := box.position.x + i if way < 0 else box.end.x - 1 - i
		img.fill_rect(Rect2i(x, cy - half, 1, half * 2 + 1), Color.WHITE)
	var sx := box.position.x + roundi(head) if way < 0 else box.position.x
	img.fill_rect(Rect2i(sx, cy - shaft / 2, box.size.x - roundi(head), shaft), Color.WHITE)


## A white arrow in `box` pointing up (straight on).
static func _arrow_up(img: Image, box: Rect2i) -> void:
	var head := roundi(box.size.y * 0.48)
	var shaft := maxi(2, box.size.x / 5)
	var cx := box.position.x + box.size.x / 2
	for i in head:
		var half := roundi((float(i) / float(head)) * box.size.x * 0.48)
		img.fill_rect(Rect2i(cx - half, box.position.y + i, half * 2 + 1, 1), Color.WHITE)
	img.fill_rect(Rect2i(cx - shaft / 2, box.position.y + head, shaft, box.size.y - head), Color.WHITE)
