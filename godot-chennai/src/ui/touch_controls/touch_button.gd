class_name TouchButton
extends Control
## A round on-screen button for a thumb: drawn, not a Button, because `TouchControls` tracks
## every finger itself (several at once). Drawn as a dashboard plate (`PlateStyle`, G-575): dark
## translucent, a raised bottom edge, a rim that is amber for "go" (`primary`, the ACTION button)
## and white otherwise; held it sinks and glows. `lit` shows it held or switched on; `dim` shows it
## has nothing to do right now (the ACTION button with nothing near; the prototype's 32 % opacity);
## `glyph` is the gamepad or key hint shown above it when the last device used was not touch
## (drawn as a button badge when `glyph_id` names the input).

var text: String = "":
	set(value):
		text = value
		queue_redraw()
var lit: bool = false:
	set(value):
		lit = value
		queue_redraw()
var dim: bool = false:
	set(value):
		dim = value
		modulate.a = DIM_ALPHA if value else 1.0
var glyph: String = "":
	set(value):
		glyph = value
		queue_redraw()
## The bound input behind `glyph` (`InputIds`, G-1233): with one, the hint is a drawn badge (a
## lettered or shaped face button, a shoulder plate, a keycap) in `glyph_family`; without, the text.
var glyph_id: String = "":
	set(value):
		glyph_id = value
		queue_redraw()
var glyph_family: InputIds.Family = InputIds.Family.XBOX:
	set(value):
		glyph_family = value
		queue_redraw()
var accent: Color = UiTheme.AMBER
var font_size: int = UiTheme.BUTTON_SIZE
## The ACTION button is the primary control on foot: the only one with an accent (amber) rim.
var primary: bool = false:
	set(value):
		primary = value
		queue_redraw()
## A `UiIcons` kind. Alone it is drawn instead of the text (JUMP, the text stays as its name for
## tests and screen readers); with `labelled` the icon sits above a small label (ACTION, HIT).
var icon: StringName = &"":
	set(value):
		icon = value
		queue_redraw()
var labelled: bool = false:
	set(value):
		labelled = value
		queue_redraw()
## The drawn plate's share of the node: the rest is padding that still takes a touch.
const VISUAL := 0.88
## The smallest letters the button draws.
const MIN_FONT := 9
## Opacity of a dimmed button (prototype: .32).
const DIM_ALPHA := 0.4
## The label under an icon.
const LABEL_FONT := 13
## Height of the drawn button badge above the plate.
const GLYPH_HEIGHT := 24.0


func _init(label: String = "", diameter: float = 76.0) -> void:
	text = label
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Puts the button on a square of side `side` with its top-left at `at` (parent coordinates).
func place(at: Vector2, side: float) -> void:
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	position = at


## The letters and lines that fit the glass circle (radius `radius`): the largest size up to
## `font_size` at which the text fits as written, else with words moved to more lines (a Tamil or
## two-language label is longer than the English one it replaces). {size, lines, fits}.
func _fitted(font: Font, radius: float, height: float = 1.8, top_size: int = -1, wide: float = 1.7) -> Dictionary:
	var written := text.split("\n")
	var best_lines := written
	for fs in range(font_size if top_size < 0 else top_size, MIN_FONT - 1, -1):
		for lines: PackedStringArray in [written, _wrapped(font, written, fs, radius * wide)]:
			var widest := 0.0
			for line in lines:
				widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			if widest <= radius * wide and fs * 1.1 * lines.size() <= radius * height:
				return {"size": fs, "lines": lines, "fits": true}
		best_lines = written
	return {"size": MIN_FONT, "lines": best_lines, "fits": false}


## `lines` with each line broken at spaces to fit `width` at size `fs`.
static func _wrapped(font: Font, lines: PackedStringArray, fs: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	for line in lines:
		var current := ""
		for word in line.split(" "):
			var tried := word if current == "" else current + " " + word
			if current != "" and font.get_string_size(tried, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
				out.append(current)
				current = word
			else:
				current = tried
		out.append(current)
	return out


## The one-line label under the icon when it fits, else null (the text then fills the plate alone).
func _icon_label() -> Variant:
	if icon == &"" or not labelled or text == "":
		return null
	var fitted := _fitted(UiTheme.font(true), minf(size.x, size.y) * 0.5 * VISUAL, 0.5, LABEL_FONT, 1.45)
	return fitted if bool(fitted["fits"]) else null


## Whether the text fits the glass circle at the smallest size the button will draw it (tests).
func text_fits() -> bool:
	if text == "":
		return true
	if icon != &"" and not labelled:
		return true
	if _icon_label() != null:
		return true
	var r := minf(size.x, size.y) * 0.5 * VISUAL
	return bool(_fitted(UiTheme.font(true), r)["fits"])


## True when `at` (canvas position) is on the button; `slop` UI units of forgiveness round it.
func hit(at: Vector2, slop: float = 6.0) -> bool:
	if not is_visible_in_tree() or dim:
		return false
	var r := get_global_rect()
	return at.distance_to(r.get_center()) <= minf(r.size.x, r.size.y) * 0.5 + slop


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 * VISUAL
	var tone := PlateStyle.Tone.GO if (primary and not dim) else PlateStyle.Tone.NEUTRAL
	PlateStyle.draw_plate(self, Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0), Vector4.ONE * r, tone, lit)
	var font := UiTheme.font(true)
	var shift := Vector2(0.0, PlateStyle.EM * 0.15) if lit else Vector2.ZERO
	var under: Variant = _icon_label()
	if under != null:
		# The icon above, a small label under it.
		var fitted := under as Dictionary
		var fs: int = fitted["size"]
		var lines: PackedStringArray = fitted["lines"]
		UiIcons.draw(self, icon, c + shift + Vector2(0.0, -r * 0.2), r * 0.95)
		var y := c.y + shift.y + r * 0.58 + fs * 0.35
		for line in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			var at := Vector2(c.x - w * 0.5, y)
			draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
			y += fs * 1.1
	elif icon != &"" and not labelled:
		UiIcons.draw(self, icon, c + shift, r)
	else:
		var fitted := _fitted(font, r)
		var lines: PackedStringArray = fitted["lines"]
		var fs: int = fitted["size"]
		var y := c.y + shift.y + fs * 0.35 - (lines.size() - 1) * fs * 0.55
		for line in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			var at := Vector2(c.x - w * 0.5, y)
			draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
			y += fs * 1.1
	if glyph_id != "":
		var h := GLYPH_HEIGHT
		InputGlyphs.draw(self, glyph_id, glyph_family, Vector2(c.x, h * 0.5), h)
	elif glyph != "":
		var gs := 12
		var gw := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, gs).x
		var badge := Rect2(c.x - gw * 0.5 - 6.0, 0.0, gw + 12.0, 18.0)
		draw_rect(badge, Color(0, 0, 0, 0.6), true)
		draw_string(font, Vector2(badge.position.x + 6.0, 11.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, UiTheme.TEXT)
