class_name UiTheme
extends RefCounted
## The game's one UI theme (chennai-game-design §3): light text on dark translucent panels over
## the 3D view, body text 14 and buttons 16 at the 915x412 base size, buttons at least 48 tall.
## Built in code so every screen shares it.
##
## The look is "Kerb Stripe" (owner's choice, 7 Dec 2026; G-1200): ink ground, night-blue panels,
## amber for the primary action, focus and money, Marina teal for "on" and progress, chilli for
## danger, jasmine text, sandstone secondary text, plates with an amber edge, a kerb
## stripe under headings and a condensed italic display face; plates are plain rectangles with a
## 6-unit corner (the owner turned the slanted plates down, G-1209). The constants below are Kerb
## Stripe's tokens (code that needs a constant keeps compiling); the same tokens as data are a
## `UiPalette` (`palette()`), so another look is one more palette for `use_palette`.
## Rule: amber FILL means selected or on; an amber 3 px RING means focus (G-1201).

## Kerb Stripe tokens (`UiPalette.kerb_stripe()` holds the same values).
const INK := Color("#0B0F1A")
const NIGHT := Color("#141B2D")
const AMBER := Color("#FFB703")
const TEAL := Color("#19D3C5")
const CHILLI := Color("#FF4D3D")
## The police light bar's blue (BUSTED, the prototype's #3d7bff); red is CHILLI.
const SIREN_BLUE := Color("#3D7BFF")
const JASMINE := Color("#FFF6E5")
const SANDSTONE := Color("#B9B2A3")
const TEXT := JASMINE
const TEXT_DIM := SANDSTONE
const PANEL := Color(0.078, 0.106, 0.176, 0.9)
const BACKDROP := INK
const DANGER := CHILLI
## The focus ring (always amber) and the plates' amber edge, in UI units.
const FOCUS_WIDTH := 3
const EDGE := 5
## Plates are plain rectangles with this corner radius (owner, 7 Dec 2026: no slanted plates).
const PLATE_RADIUS := 6
## Kept for code that reserved room for a lean: plates no longer lean (owner feedback, G-1209).
const SLANT := 0.0
## The glass look of the HUD and touch buttons (decision G-290): dark translucent fill, a thin
## light outline, light icons. The accent shows only on the primary action and on a pressed button.
const GLASS_FILL := Color(0.043, 0.059, 0.102, 0.42)
const GLASS_HOVER := Color(0.078, 0.106, 0.176, 0.6)
const GLASS_OUTLINE := Color(1.0, 0.965, 0.898, 0.42)
const GLASS_PRESSED := Color(1.0, 0.718, 0.012, 0.5)
const ICON := Color(1.0, 0.965, 0.898, 0.95)
## Plates and chips (the prototype's `.pl` and `.ch`).
const PLATE_FILL := Color(0.078, 0.106, 0.176, 0.94)
const PLATE_HOVER := Color(0.118, 0.157, 0.259, 0.96)
const LINE := Color(1.0, 0.965, 0.898, 0.5)
## Corner radius of a text pill, which is 48 tall. (A huge radius is not used: StyleBoxFlat clamps
## it against the control's rect, not the inset one, and draws a seam down the middle.)
const ROUND := 24
## Smallest touch target in UI units (48 dp at the base size).
const MIN_TARGET := 48.0
const BODY_SIZE := 14
const BUTTON_SIZE := 16
const TITLE_SIZE := 30

## The Tamil faces behind the theme's Latin font (G-444, Noto Sans Tamil, SIL OFL).
const TAMIL_REGULAR := "res://assets/fonts/ui/noto-sans-tamil-400.woff2"
const TAMIL_BOLD := "res://assets/fonts/ui/noto-sans-tamil-700.woff2"

static var _theme: Theme = null
static var _fonts: Dictionary[bool, Font] = {}
static var _display: Font = null
static var _palette: UiPalette = null


static func get_theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_fill(_theme)
	return _theme


## The look in use (Kerb Stripe unless `use_palette` chose another).
static func palette() -> UiPalette:
	if _palette == null:
		_palette = UiPalette.kerb_stripe()
	return _palette


## Switches the shared theme to `p` in place: every control that uses the theme follows. (Boxes
## a screen made for itself from the constants keep Kerb Stripe until it is rebuilt.)
static func use_palette(p: UiPalette) -> void:
	_palette = p if p != null else UiPalette.kerb_stripe()
	_display = null
	if _theme != null:
		_theme.clear()
		_fill(_theme)


## The display face (headings, plates, tabs): Barlow Condensed ExtraBold Italic with Noto Sans
## Tamil behind it. Without the file (not imported yet) the title's ExtraBold is slanted instead.
static func display_font() -> Font:
	if _display == null:
		var v := FontVariation.new()
		var path := palette().display_font
		var base: Font = null
		if path != "" and ResourceLoader.exists(path):
			base = load(path) as Font
		if base == null:
			base = TitleFonts.display(true)
			v.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.2, 1), Vector2.ZERO)
		v.base_font = base
		var tamil_path := TAMIL_BOLD
		if ResourceLoader.exists(tamil_path):
			var tamil := load(tamil_path) as Font
			if tamil != null:
				v.fallbacks = [tamil]
		_display = v
	return _display


## The UI font: the engine's default Latin face with Noto Sans Tamil behind it, so a line of Tamil
## (or of both languages) never shows empty boxes. `bold` is for buttons.
static func font(bold: bool = false) -> Font:
	if not _fonts.has(bold):
		var v := FontVariation.new()
		v.base_font = ThemeDB.fallback_font
		var path := TAMIL_BOLD if bold else TAMIL_REGULAR
		if ResourceLoader.exists(path):
			var tamil := load(path) as Font
			if tamil != null:
				v.fallbacks = [tamil]
		_fonts[bold] = v
	return _fonts[bold]


## One glass StyleBox for every HUD button and plate. `inset` shrinks what is drawn inside the
## control's rect, so a round button can be 40 dp to the eye and still have a 48 dp hit area.
static func glass_box(fill: Color = GLASS_FILL, outline: Color = GLASS_OUTLINE, radius: int = ROUND, inset: float = 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = outline
	box.set_border_width_all(1 if outline.a > 0.0 else 0)
	box.set_corner_radius_all(radius)
	box.set_expand_margin_all(-inset)
	box.anti_aliasing = true
	return box


## A glass plate for text read over the 3D view (mission column, toasts, credit, readouts).
static func glass_plate(alpha: float = 0.5, radius: int = 12) -> StyleBoxFlat:
	var box := glass_box(Color(GLASS_FILL, alpha), Color(1, 1, 1, 0.12), radius)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


## Dresses `b` as a round (or pill) glass button: `inset` is the padding of the hit area round the
## drawn shape, `primary` gives the thin accent outline, pressed fills with the translucent accent.
static func style_glass(b: Button, primary: bool = false, inset: float = 0.0, radius: int = ROUND) -> void:
	wire_button_sounds(b)
	# G-575: the same dark plate as the touch buttons (`PlateStyle`): a darker fill, a soft shadow,
	# a thin rim (amber when primary), the translucent accent when pressed.
	var outline := Color(AMBER, 0.95) if primary else PlateStyle.RIM
	var normal := glass_box(PlateStyle.PLATE, outline, radius, inset)
	var hover := glass_box(Color(0.09, 0.105, 0.14, 0.78), outline, radius, inset)
	var pressed := glass_box(GLASS_PRESSED, AMBER, radius, inset)
	pressed.set_border_width_all(2)
	for box: StyleBoxFlat in [normal, hover, pressed]:
		box.shadow_color = Color(0, 0, 0, 0.4)
		box.shadow_size = 5
		box.shadow_offset = Vector2(0, 3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", glass_box(Color(GLASS_FILL, 0.2), Color(1, 1, 1, 0.15), radius, inset))
	var ring := glass_box(Color.TRANSPARENT, AMBER, radius, inset)
	ring.set_border_width_all(FOCUS_WIDTH)
	b.add_theme_stylebox_override("focus", ring)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(colour, TEXT)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	b.add_theme_constant_override("outline_size", 3)


## Makes the glass boxes of `b` an exact circle of the drawn size (its smaller side minus
## 2 x `inset`); call it again after the button is resized.
static func set_round(b: Button, inset: float) -> void:
	var radius := maxi(1, int((minf(b.size.x, b.size.y) - inset * 2.0) * 0.5) - 1)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := b.get_theme_stylebox(state) as StyleBoxFlat
		if box != null:
			box.set_corner_radius_all(radius)


## A round icon-only button (`UiIcons` kind): `visual` dp across to the eye, `target` dp of hit
## area (at least `MIN_TARGET`). The icon is a child control so it draws over the glass.
static func icon_button(kind: StringName, visual: float = 40.0, target: float = MIN_TARGET) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(target, target)
	b.focus_mode = Control.FOCUS_NONE
	style_glass(b, false, (target - visual) * 0.5, int(visual * 0.5) - 1)
	var overlay := IconOverlay.new()
	overlay.kind = kind
	overlay.visual = visual
	b.add_child(overlay)
	return b


## Draws a `UiIcons` icon centred in its parent button.
class IconOverlay:
	extends Control
	var kind: StringName = &""
	var visual: float = 40.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		UiIcons.draw(self, kind, size * 0.5, visual * 0.5)


static func _box(fill: Color, border: Color = Color.TRANSPARENT, radius: int = 10, border_width: int = 2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width if border.a > 0.0 else 0)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	box.anti_aliasing = true
	return box


## The focus ring: amber, `FOCUS_WIDTH` wide, drawn just outside the control (the prototype's
## `outline: 3px; outline-offset: 2px`), over whatever the control draws.
static func focus_ring(radius: int = 10) -> StyleBoxFlat:
	var p := palette()
	var ring := _box(Color.TRANSPARENT, p.amber, radius + 2, p.focus_width)
	ring.set_expand_margin_all(2.0)
	return ring


static func _fill(t: Theme) -> void:
	var p := palette()
	var line := Color(p.jasmine, 0.5)
	t.default_font_size = BODY_SIZE
	t.default_font = font()
	t.set_font("font", "Button", font(true))
	t.set_color("font_color", "Label", p.jasmine)
	t.set_stylebox("panel", "PanelContainer", _box(Color(p.night, p.panel_alpha), Color(p.jasmine, 0.16), 8, 1))
	# Buttons are the prototype's chips (`.ch`): a 2 px light line, amber when switched on or
	# pressed (ink letters), the amber ring on focus.
	t.set_font_size("font_size", "Button", BUTTON_SIZE)
	t.set_color("font_color", "Button", p.jasmine)
	t.set_color("font_hover_color", "Button", p.jasmine)
	t.set_color("font_pressed_color", "Button", p.ink)
	t.set_color("font_hover_pressed_color", "Button", p.ink)
	t.set_color("font_focus_color", "Button", p.jasmine)
	t.set_color("font_disabled_color", "Button", Color(p.sandstone, 0.6))
	t.set_stylebox("normal", "Button", _box(Color(p.night, 0.72), line, 8))
	t.set_stylebox("hover", "Button", _box(Color(p.night.lightened(0.12), 0.85), Color(p.jasmine, 0.75), 8))
	t.set_stylebox("pressed", "Button", _box(p.amber, p.amber, 8))
	t.set_stylebox("hover_pressed", "Button", _box(p.amber.lightened(0.1), p.amber, 8))
	t.set_stylebox("disabled", "Button", _box(Color(p.night, 0.4), Color(p.jasmine, 0.15), 8))
	t.set_stylebox("focus", "Button", focus_ring(8))
	# Sliders (G-1203): a 6-tall track, the filled part teal (progress), a round jasmine grabber
	# with an amber centre, 48 tall to the thumb (the slider's minimum height).
	var track := _box(Color(p.jasmine, 0.18), Color.TRANSPARENT, 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var filled := _box(p.teal, Color.TRANSPARENT, 3)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", _knob(p.jasmine, p.amber, 26))
	t.set_icon("grabber_highlight", "HSlider", _knob(p.amber, p.ink, 26))
	t.set_icon("grabber_disabled", "HSlider", _knob(p.sandstone, p.night, 26))
	t.set_stylebox("focus", "HSlider", focus_ring(6))
	# A scrollbar a thumb can see and grab: an 18-wide light bar (TouchScroll.BAR_WIDTH, G-350) on a faint track (G-293).
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var bar_track := glass_box(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 5)
		bar_track.content_margin_left = TouchScroll.BAR_WIDTH / 2
		bar_track.content_margin_right = TouchScroll.BAR_WIDTH / 2
		bar_track.content_margin_top = 10
		bar_track.content_margin_bottom = 10
		t.set_stylebox("scroll", bar, bar_track)
		for grabber: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var g := glass_box(Color(1, 1, 1, 0.55 if grabber == "grabber" else 0.8), Color.TRANSPARENT, 5)
			g.content_margin_left = TouchScroll.BAR_WIDTH / 2
			g.content_margin_right = TouchScroll.BAR_WIDTH / 2
			g.content_margin_top = 10
			g.content_margin_bottom = 10
			t.set_stylebox(grabber, bar, g)


## A round slider knob: `ring` outside, `dot` in the middle, `px` across.
static func _knob(ring: Color, dot: Color, px: int) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := (float(px) - 1.0) * 0.5
	for y in px:
		for x in px:
			var d := Vector2(float(x) - c, float(y) - c).length()
			var a := clampf(c - d + 0.5, 0.0, 1.0)
			var col := dot if d < c * 0.42 else ring
			img.set_pixel(x, y, Color(col, col.a * a))
	return ImageTexture.create_from_image(img)


## A plate box (the prototype's `.pl`, as a rectangle since G-1209): `fill`, an `edge` wide strip of
## `edge_colour` on the left, `PLATE_RADIUS` corners.
static func plate_box(fill: Color, edge_colour: Color, edge: int = EDGE, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.anti_aliasing = true
	box.set_corner_radius_all(PLATE_RADIUS)
	if border.a > 0.0 and border_width > 0:
		box.border_color = border
		box.set_border_width_all(border_width)
	if edge > 0:
		box.border_color = edge_colour if border_width <= 0 else border
		box.border_width_left = maxi(edge, border_width)
		if border_width <= 0:
			box.border_blend = false
	box.content_margin_left = 16 + edge
	box.content_margin_right = 16 + SLANT * 0.5
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


## Dresses `b` as a plate: night fill with the amber edge, lighter on hover, amber fill
## with ink letters when pressed or switched on, the amber ring on focus. `primary` adds a thin
## amber outline (RESUME, CONTINUE). The display face unless `display` is false.
static func style_plate(b: Button, primary: bool = false, display: bool = true) -> void:
	wire_button_sounds(b)
	var p := palette()
	var outline := p.amber if primary else Color.TRANSPARENT
	var bw := 2 if primary else 0
	b.add_theme_stylebox_override("normal", plate_box(Color(p.night, p.plate_alpha), p.amber, p.edge, outline, bw))
	b.add_theme_stylebox_override("hover", plate_box(PLATE_HOVER, p.amber, p.edge, outline, bw))
	b.add_theme_stylebox_override("pressed", plate_box(p.amber, p.ink, p.edge))
	b.add_theme_stylebox_override("hover_pressed", plate_box(p.amber.lightened(0.08), p.ink, p.edge))
	b.add_theme_stylebox_override("disabled", plate_box(Color(p.night, 0.45), Color(p.sandstone, 0.4), p.edge))
	var ring := plate_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, p.amber, p.focus_width)
	ring.set_expand_margin_all(2.0)
	b.add_theme_stylebox_override("focus", ring)
	for colour: String in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(colour, p.jasmine)
	b.add_theme_color_override("font_pressed_color", p.ink)
	b.add_theme_color_override("font_hover_pressed_color", p.ink)
	b.add_theme_color_override("font_disabled_color", Color(p.sandstone, 0.6))
	b.add_theme_constant_override("outline_size", 0)
	if display:
		b.add_theme_font_override("font", display_font())
	fit_slant(b)


## Squares a plate's boxes to its rect: no lean (G-1209), the focus ring 2 units outside. Kept as
## the one place a plate's geometry is fixed, so screens that call it after a resize stay right.
static func fit_slant(c: Control) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if not c.has_theme_stylebox_override(state):
			continue
		var box := c.get_theme_stylebox(state) as StyleBoxFlat
		if box == null:
			continue
		box.skew = Vector2.ZERO
		box.set_expand_margin_all(2.0 if state == "focus" else 0.0)


## Dresses `b` as a chip (the prototype's `.ch`, a segment of a choice or a small action): the
## theme's button, 48 tall, the body face, amber with ink letters when on.
static func style_chip(b: Button) -> void:
	wire_button_sounds(b)
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, MIN_TARGET)
	b.focus_mode = Control.FOCUS_ALL
	var p := palette()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := (get_theme().get_stylebox(state, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.content_margin_left = 12
		box.content_margin_right = 12
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		b.add_theme_stylebox_override(state, box)
	b.add_theme_stylebox_override("focus", focus_ring(8))
	b.add_theme_color_override("font_pressed_color", p.ink)
	b.add_theme_color_override("font_hover_pressed_color", p.ink)


## A heading in the display face (upper case, condensed italic).
static func heading(text: String, size: int = TITLE_SIZE, colour: Color = TEXT) -> Label:
	var l := label(text, size, colour)
	l.add_theme_font_override("font", display_font())
	l.uppercase = true
	return l


## The yellow-black kerb stripe under a heading (the prototype's 115° stripes, 6 tall).
static func kerb_stripe(height: float = 6.0) -> KerbStripe:
	var k := KerbStripe.new()
	k.custom_minimum_size = Vector2(0, height)
	return k


## The kerb stripe: amber and ink bands leaning like a painted kerb, drawn as polygons.
class KerbStripe:
	extends Control
	const BAND := 12.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var p := UiTheme.palette()
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), p.ink, true)
		var lean := h * 0.47  # tan(25°): the prototype's 115° stripes
		var x := -lean
		while x < size.x:
			var pts := PackedVector2Array([Vector2(x + lean, 0), Vector2(x + lean + BAND, 0), Vector2(x + BAND, h), Vector2(x, h)])
			var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, h)]))
			for piece in clipped:
				draw_colored_polygon(piece, p.amber)
			x += BAND * 2.0


## Wires GTA-style hover/focus ticks and select/back clicks to any BaseButton safely (no-op if Sound autoload is absent).
static func wire_button_sounds(b: BaseButton, is_back: bool = false) -> void:
	if b == null or b.has_meta(&"ui_sound_wired"):
		return
	b.set_meta(&"ui_sound_wired", true)
	var cue_play := func(cue_name: String) -> void:
		if not b.is_inside_tree() or not b.is_visible_in_tree():
			return
		var tree := b.get_tree()
		if tree == null or tree.root == null:
			return
		var sound := tree.root.get_node_or_null(^"Sound")
		if sound != null:
			sound.call(&"cue", cue_name)
	b.mouse_entered.connect(func() -> void: cue_play.call("hover"))
	b.focus_entered.connect(func() -> void: cue_play.call("hover"))
	b.pressed.connect(func() -> void: cue_play.call("back" if is_back else "select"))


## A scroll container that works under a thumb: `TouchScroll` (G-350), with focus scrolled into view.
static func touch_scroll() -> TouchScroll:
	var sc := TouchScroll.new()
	sc.name = "Scroll"
	return sc


## A button sized for a thumb.
static func button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, MIN_TARGET)
	b.focus_mode = Control.FOCUS_ALL
	return b


static func label(text: String, size: int = BODY_SIZE, colour: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l
