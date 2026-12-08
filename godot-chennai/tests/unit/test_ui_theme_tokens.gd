extends TestCase
## The Kerb Stripe tokens (G-1200, G-1201): the palette as data matches the theme's constants, the
## shared buttons are chips (amber with ink letters when on), focus is an amber ring 3 wide, plates
## are rectangles with small corners (G-1209), the display face is the condensed italic one, and another
## palette switches the shared theme in place.


func test_kerb_stripe_tokens() -> bool:
	var p := UiPalette.kerb_stripe()
	assert_eq(p.ink, Color("#0B0F1A"), "ink ground")
	assert_eq(p.night, Color("#141B2D"), "night-blue panels")
	assert_eq(p.amber, Color("#FFB703"), "amber: primary, focus, money")
	assert_eq(p.teal, Color("#19D3C5"), "Marina teal: on and progress")
	assert_eq(p.chilli, Color("#FF4D3D"), "chilli: danger and health")
	assert_eq(p.jasmine, Color("#FFF6E5"), "jasmine text")
	assert_eq(p.sandstone, Color("#B9B2A3"), "sandstone secondary text")
	# The constants code uses are the same tokens.
	assert_eq(UiTheme.AMBER, p.amber, "UiTheme.AMBER")
	assert_eq(UiTheme.TEXT, p.jasmine, "UiTheme.TEXT is jasmine")
	assert_eq(UiTheme.TEXT_DIM, p.sandstone, "UiTheme.TEXT_DIM is sandstone")
	assert_eq(UiTheme.DANGER, p.chilli, "UiTheme.DANGER is chilli")
	assert_eq(UiTheme.BACKDROP, p.ink, "UiTheme.BACKDROP is ink")
	assert_eq(PlateStyle.CORAL, p.chilli, "the touch plates' stop tone is chilli")
	assert_eq(UiTheme.FOCUS_WIDTH, 3, "focus 3 wide")
	assert_eq(p.focus_width, UiTheme.FOCUS_WIDTH, "and in the palette")
	# Text over panels stays readable: jasmine on night-blue is well past 7:1.
	assert_true(_contrast(p.jasmine, p.night) >= 7.0, "jasmine on night %.1f:1" % _contrast(p.jasmine, p.night))
	assert_true(_contrast(p.sandstone, p.night) >= 4.5, "sandstone on night %.1f:1" % _contrast(p.sandstone, p.night))
	assert_true(_contrast(p.ink, p.amber) >= 4.5, "ink letters on amber %.1f:1" % _contrast(p.ink, p.amber))
	return true


func test_shared_buttons_are_chips_with_an_amber_ring() -> bool:
	var t := UiTheme.get_theme()
	var on := t.get_stylebox("pressed", "Button") as StyleBoxFlat
	assert_eq(on.bg_color, UiTheme.AMBER, "a switched-on button is amber")
	assert_eq(t.get_color("font_pressed_color", "Button"), UiTheme.INK, "with ink letters")
	var focus := t.get_stylebox("focus", "Button") as StyleBoxFlat
	assert_eq(focus.border_color, UiTheme.AMBER, "focus is amber")
	assert_eq(focus.get_border_width(SIDE_TOP), 3, "focus is 3 wide")
	assert_true(focus.bg_color.a == 0.0, "focus draws only the ring")
	assert_eq(t.get_font_size("font_size", "Button"), UiTheme.BUTTON_SIZE, "buttons 16")
	assert_true(UiTheme.BUTTON_SIZE >= 16 and UiTheme.BODY_SIZE >= 14, "body 14, buttons 16")
	var fill := t.get_stylebox("grabber_area", "HSlider") as StyleBoxFlat
	assert_eq(fill.bg_color, UiTheme.TEAL, "a slider's filled part is teal (progress)")
	return true


## G-1209 (owner, 7 Dec 2026): plates are plain rectangles with small corners, no lean.
func test_plates_are_rectangles_with_the_amber_edge() -> bool:
	var b := Button.new()
	b.size = Vector2(240, 60)
	UiTheme.style_plate(b)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := b.get_theme_stylebox(state) as StyleBoxFlat
		assert_eq(box.skew, Vector2.ZERO, "%s: no lean" % state)
		assert_true(box.corner_radius_top_left >= 6 and box.corner_radius_top_left <= 8, "%s: a 6-8 unit corner (%d)" % [state, box.corner_radius_top_left])
	var box := b.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(box.expand_margin_left, 0.0, "drawn inside its rect")
	assert_eq(box.border_width_left, UiTheme.EDGE, "the amber edge")
	assert_eq(box.border_color, UiTheme.AMBER, "amber")
	var pressed := b.get_theme_stylebox("pressed") as StyleBoxFlat
	assert_eq(pressed.bg_color, UiTheme.AMBER, "pressed fills amber")
	assert_eq(b.get_theme_color("font_pressed_color"), UiTheme.INK, "with ink letters")
	var ring := b.get_theme_stylebox("focus") as StyleBoxFlat
	assert_eq([ring.border_color, ring.get_border_width(SIDE_LEFT)], [UiTheme.AMBER, 3], "the focus ring")
	assert_eq(ring.expand_margin_left, 2.0, "just outside the plate")
	b.free()
	var panel := UiTheme.get_theme().get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	assert_true(panel.corner_radius_top_left >= 6 and panel.corner_radius_top_left <= 8, "panels too (%d)" % panel.corner_radius_top_left)
	return true


func test_display_face_is_condensed_italic() -> bool:
	var f := UiTheme.display_font()
	for c in "SETTINGS 24/7":
		assert_true(f.has_char(c.unicode_at(0)), "display face has %s" % c)
	assert_true(ResourceLoader.exists(UiPalette.kerb_stripe().display_font), "Barlow Condensed ExtraBold Italic is in the project")
	var w := f.get_string_size("SETTINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var body := UiTheme.font(true).get_string_size("SETTINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	assert_true(w < body, "condensed: narrower than the body face (%.0f < %.0f)" % [w, body])
	assert_true(f.has_char("ச".unicode_at(0)), "Tamil falls back to Noto Sans Tamil")
	return true


func test_another_palette_switches_the_theme_in_place() -> bool:
	var t := UiTheme.get_theme()
	var other := UiPalette.new()
	other.id = &"test"
	other.amber = Color("#00E5FF")
	UiTheme.use_palette(other)
	assert_true(UiTheme.get_theme() == t, "the same Theme object")
	assert_eq((t.get_stylebox("pressed", "Button") as StyleBoxFlat).bg_color, Color("#00E5FF"), "now in the other accent")
	UiTheme.use_palette(null)
	assert_eq((t.get_stylebox("pressed", "Button") as StyleBoxFlat).bg_color, UiTheme.AMBER, "back to Kerb Stripe")
	assert_eq(UiTheme.palette().id, &"kerb_stripe", "Kerb Stripe is what ships")
	return true


static func _lum(c: Color) -> float:
	var ch := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * float(ch.call(c.r)) + 0.7152 * float(ch.call(c.g)) + 0.0722 * float(ch.call(c.b))


static func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)
