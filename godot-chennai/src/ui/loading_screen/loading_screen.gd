class_name LoadingScreen
extends CanvasLayer
## The loading screen as a short film of the game itself (decision G-577; before it the static
## screen of G-166): six stills captured in the real game, one day from light to dark (the Marina
## at golden hour, an auto in traffic, the monsoon, a temple tower at dusk, Chennai Central at night,
## the temple tank at night) cross-fade with slow Ken Burns
## pans and zooms between letterbox bars, the title card MADRAS 24/7 opens the film and one short
## caption names each shot. The loading itself stays honest (chennai-game-design §4): one bar
## segment per step, lit only when a real step finishes, the current step's name, no percentage,
## and one tip that changes only when a step begins. On failure it shows what failed with TRY
## AGAIN and CLOSE, never a black screen; when a step is slow `Main` calls `show_slow`.
##
## Cheap on a weak phone GPU (the Adreno 613 once failed to draw an animated loading screen of many
## layers): the film is ONE control that draws at most two textured quads (two only during a
## cross-fade), one shade quad over it (and a soft oval behind the title card while it shows), and
## the bars are the black clear behind. No shader, no
## grain, no particles. The stills are VRAM-compressed textures loaded on the loader's threads
## (`ResourceLoader.load_threaded_request`), so the main thread never decodes them; a shot joins the
## film when it has arrived. A slow frame slows the film instead of making it jump. With reduced
## motion (the platform's flag) nothing moves or runs on its own: the shot changes only when a step
## begins, like the tip.
##
## It knows nothing about what the steps do: the composition root (`Main`) runs them.

signal retry_requested
signal close_requested

## The keys of the steps' names, by their English text (`Main.STEPS`): the screen shows each step
## in the chosen language (G-166, G-440). A step without a key shows its English text.
const STEP_KEYS: Dictionary[String, String] = {
	"Reading the map of Chennai": "loading.step.0",
	"Reading the streets": "loading.step.1",
	"Building the streets around you": "loading.step.2",
	"Parking the vehicles": "loading.step.3",
	"Running the trains": "loading.step.4",
}
## One short line per step: facts from public sources, then control hints. The tip for step `i`
## is `TIP_KEYS[i % size]`, so it changes between steps and never on a timer.
const TIP_KEYS: Array[String] = ["loading.tip.0", "loading.tip.1", "loading.tip.2", "loading.tip.3", "loading.tip.4"]
## The film: each still (captured in the game, `assets/branding/loading/`), its caption and its
## Ken Burns move: zoom from `z0` to `z1` while the view pans from `p0` to `p1` (-1..1 of the room
## the zoom leaves on each axis).
const SHOTS: Array[Dictionary] = [
	{"path": "res://assets/branding/loading/shot_0_marina.jpg", "caption": "loading.film.0", "z0": 1.0, "z1": 1.12, "p0": Vector2(-0.6, 0.2), "p1": Vector2(0.5, -0.2)},
	{"path": "res://assets/branding/loading/shot_1_auto.jpg", "caption": "loading.film.1", "z0": 1.02, "z1": 1.16, "p0": Vector2(-0.4, 0.3), "p1": Vector2(0.0, 0.4)},
	{"path": "res://assets/branding/loading/shot_2_monsoon.jpg", "caption": "loading.film.2", "z0": 1.14, "z1": 1.02, "p0": Vector2(0.5, 0.0), "p1": Vector2(-0.4, 0.2)},
	{"path": "res://assets/branding/loading/shot_3_temple.jpg", "caption": "loading.film.3", "z0": 1.16, "z1": 1.04, "p0": Vector2(0.0, -0.6), "p1": Vector2(0.0, 0.3)},
	{"path": "res://assets/branding/loading/shot_4_central.jpg", "caption": "loading.film.4", "z0": 1.04, "z1": 1.16, "p0": Vector2(-0.3, -0.4), "p1": Vector2(0.2, 0.0)},
	{"path": "res://assets/branding/loading/shot_5_night.jpg", "caption": "loading.film.5", "z0": 1.12, "z1": 1.0, "p0": Vector2(-0.4, -0.3), "p1": Vector2(0.4, 0.2)},
]
const MARK := "res://assets/branding/icon_192.png"
## Seconds per shot (the cross-fade into it included) and of the cross-fade.
const SHOT_TIME := 7.0
const FADE_TIME := 1.4
## The title card over the first shot: in, hold, out (seconds from the film's start).
const CARD_IN := Vector2(0.3, 1.3)
const CARD_OUT := Vector2(4.8, 5.8)
## The longest frame the film advances by: a slow frame slows the film, it never jumps.
const MAX_STEP := 1.0 / 15.0
## Letterbox: the top bar's height; the bottom bar is as tall as the progress it carries.
const BAR_TOP := 30.0
const PAPER := Color("#f4efe6")
const MUTED := Color("#b8bcc2")
const AMBER := Color("#ffb400")
const BLACK := Color("#07090c")

# The same answer as `TitleMenu.platform_reduces_motion()`, asked directly: naming TitleMenu here made
# the first scene compile 228 scripts (5.5 s) before its first frame (13 Dec 2026).
## The platform's reduced-motion flag (read when the screen is made); tests may set it first.
var reduced_motion: bool = UiPrefs.shared().reduces_motion()

var _rows: Array[Dictionary] = []  # {seg: ColorRect, name: String, state: StringName}
var _step_label: Label
var _tip: Label
var _slow: Label
var _note: Label
var _segments: HBoxContainer
var _error_box: PanelContainer
var _error_label: Label
var _retry: Button
var _film: Control
var _shade: TextureRect
var _bottom: VBoxContainer
var _card: VBoxContainer
var _card_tamil: Label
var _card_tag: Label
var _rule_top: ColorRect
var _rule_bottom: ColorRect
var _letters: Array[Dictionary] = []
var _reveal_played: bool = false
## A soft dark oval behind the title card, shown with it: the card stays readable over a bright still.
var _scrim: TextureRect
var _caption: Label
var _names: PackedStringArray = PackedStringArray()
var _done: int = 0
var _current: int = -1
var _failed: bool = false
## Stills that have arrived, in film order: {tex: Texture2D, shot: int}.
var _reel: Array[Dictionary] = []
var _pending: Array[int] = []
var _reel_queue: Array[int] = []
var _t: float = 0.0
## Reduced motion: the still shown (changes when a step begins).
var _still: int = 0

@onready var _root: Control = $Root


func _ready() -> void:
	layer = 10
	_root.theme = UiTheme.get_theme()
	# The bars are this black behind the film.
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = BLACK
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)
	_film = Control.new()
	_film.name = "Film"
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_film.offset_top = BAR_TOP
	_film.draw.connect(_draw_film)
	_root.add_child(_film)
	_shade = TextureRect.new()
	_shade.name = "Shade"
	_shade.texture = _shade_texture()
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.offset_top = BAR_TOP
	_root.add_child(_shade)
	var margin := SafeAreaMargin.new()
	margin.gutter = 0
	_root.add_child(margin)
	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.add_theme_constant_override("margin_left", 22)
	inset.add_theme_constant_override("margin_right", 22)
	margin.add_child(inset)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	inset.add_child(column)
	_build_top(column)
	_build_middle(column)
	_build_bottom(column)
	_bottom.resized.connect(_fit_film)
	# A taller or shorter window moves the bottom bar without resizing it.
	_root.resized.connect(_fit_film)
	visibility_changed.connect(_update_running)
	_load_reel()
	if not _names.is_empty():
		set_steps(_names)
	_update_running()


# --- Layout ----------------------------------------------------------------------------------

## The top bar: the small mark and wordmark.
func _build_top(column: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.custom_minimum_size = Vector2(0, BAR_TOP)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	if ResourceLoader.exists(MARK):
		var mark := TextureRect.new()
		mark.name = "Mark"
		mark.texture = load(MARK) as Texture2D
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.custom_minimum_size = Vector2(18, 18)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(mark)
	var word := UiTheme.label(Tr.raw("brand.name", "en") + " " + Tr.raw("brand.clock", "en"), 13, AMBER)
	word.name = "Wordmark"
	word.add_theme_font_override("font", TitleFonts.display(true, 3.0))
	word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(word)


## The film's middle: the title card in the centre, the caption bottom left, the failure.
func _build_middle(column: VBoxContainer) -> void:
	var middle := Control.new()
	middle.name = "Middle"
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(middle)
	_scrim = TextureRect.new()
	_scrim.name = "CardScrim"
	_scrim.texture = _scrim_texture()
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.modulate.a = 0.0
	middle.add_child(_scrim)
	_card = VBoxContainer.new()
	_card.name = "Card"
	_card.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_constant_override("separation", 4)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.add_child(_card)
	_card_tamil = UiTheme.label(Tr.raw("brand.name", "ta") + " " + Tr.raw("brand.clock", "ta"), 22, AMBER)
	_card_tamil.name = "CardTamil"
	_card_tamil.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_tamil.add_theme_font_override("font", TitleFonts.tamil())
	_shadow(_card_tamil)
	_card.add_child(_card_tamil)
	_rule_top = _card_rule("CardRuleTop")
	_card.add_child(_rule_top)
	var name_row := HBoxContainer.new()
	name_row.name = "CardName"
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_theme_constant_override("separation", 14)
	_card.add_child(name_row)
	var big := _build_reveal_word(Tr.raw("brand.name", "en"), "CardMadras", false, 0)
	name_row.add_child(big)
	var clock := _build_reveal_word(Tr.raw("brand.clock", "en"), "CardClock", true, _letters.size())
	name_row.add_child(clock)
	_rule_bottom = _card_rule("CardRuleBottom")
	_card.add_child(_rule_bottom)
	_card_tag = UiTheme.label("", 13, PAPER)
	_card_tag.name = "CardTagline"
	Tr.bind(_card_tag, "brand.tagline", null, true)
	_card_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_tag.add_theme_font_override("font", TitleFonts.display(false, 5.0))
	_shadow(_card_tag)
	_card.add_child(_card_tag)
	_caption = UiTheme.label("", 13, PAPER)
	_caption.name = "Caption"
	_caption.uppercase = true
	_caption.add_theme_font_override("font", TitleFonts.display(false, 2.5))
	_shadow(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 0)
	_caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption.offset_bottom = -10.0
	_caption.offset_top = -10.0
	_caption.modulate.a = 0.0
	middle.add_child(_caption)
	_error_box = PanelContainer.new()
	_error_box.name = "Error"
	_error_box.visible = false
	_error_box.add_theme_stylebox_override("panel", _plate())
	_error_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_error_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_error_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	middle.add_child(_error_box)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_error_box.add_child(box)
	_error_label = UiTheme.label("", UiTheme.BODY_SIZE, UiTheme.DANGER)
	_error_label.name = "ErrorText"
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.custom_minimum_size = Vector2(420, 0)
	box.add_child(_error_label)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 12)
	buttons.add_theme_constant_override("v_separation", 8)
	box.add_child(buttons)
	_retry = _plate_button("loading.retry", PlateStyle.Tone.GO)
	_retry.name = "Retry"
	UiTheme.wire_button_sounds(_retry)
	_retry.pressed.connect(func() -> void: retry_requested.emit())
	buttons.add_child(_retry)
	var close := _plate_button("loading.close", PlateStyle.Tone.STOP)
	close.name = "Close"
	UiTheme.wire_button_sounds(close, true)
	close.pressed.connect(func() -> void: close_requested.emit())
	buttons.add_child(close)


func _card_rule(node_name: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.color = Color(AMBER, 0.82)
	r.custom_minimum_size = Vector2(340.0, 2.0)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build_reveal_word(word: String, node_name: String, is_clock: bool, start_idx: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 2 if not is_clock else 1)
	var face := TitleFonts.display(true, 1.0)
	for i in word.length():
		var ch := word.substr(i, 1)
		var l := UiTheme.label(ch, 64, AMBER if is_clock else PAPER)
		l.add_theme_font_override("font", face)
		_shadow(l)
		row.add_child(l)
		_letters.append({"label": l, "clock": is_clock, "idx": start_idx + i})
	return row


## The bottom bar: one segment per step, the step's name (and the slow line) left, the tip right.
func _build_bottom(column: VBoxContainer) -> void:
	_bottom = VBoxContainer.new()
	_bottom.name = "BottomBar"
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_theme_constant_override("separation", 7)
	column.add_child(_bottom)
	_segments = HBoxContainer.new()
	_segments.name = "Bar"
	_segments.custom_minimum_size = Vector2(0, 4)
	_segments.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_segments.add_theme_constant_override("separation", 4)
	_bottom.add_child(_segments)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 24)
	_bottom.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.1
	left.add_theme_constant_override("separation", 2)
	row.add_child(left)
	_step_label = UiTheme.label("", UiTheme.BODY_SIZE, PAPER)
	_step_label.name = "Step"
	_step_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_step_label)
	_slow = UiTheme.label("", 12, MUTED)
	_slow.name = "Slow"
	_slow.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_slow.visible = false
	left.add_child(_slow)
	# Why this start is different (a safe start, the OpenGL fallback, G-1021, G-1022): set by `Main`.
	_note = UiTheme.label("", 12, AMBER)
	_note.name = "Note"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	left.add_child(_note)
	_tip = UiTheme.label("", 12, MUTED)
	_tip.name = "Tip"
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_tip)
	var foot := Control.new()
	foot.custom_minimum_size = Vector2(0, 6)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(foot)


## The film sits between the bars; the bottom bar grows with its text (Tamil, the slow line).
func _fit_film() -> void:
	var bottom := _root.size.y - _bottom.get_global_rect().position.y + _root.get_global_rect().position.y + 8.0
	_film.offset_bottom = -bottom
	_shade.offset_bottom = -bottom


## TRY AGAIN and CLOSE as the owner's dashboard plates (`PlateStyle`, G-575): a dark plate with a
## raised edge, an amber rim for "go", coral for "stop". The plate is a child drawn behind the
## button's text; the focused button gets an amber ring so a gamepad sees where it is.
func _plate_button(key: String, tone: int) -> Button:
	var b := UiTheme.button("")
	Tr.bind(b, key)
	b.custom_minimum_size = Vector2(160, UiTheme.MIN_TARGET)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(colour, PAPER)
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	b.add_theme_constant_override("outline_size", 2)
	var plate := Control.new()
	plate.name = "Plate"
	plate.show_behind_parent = true
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.draw.connect(func() -> void:
		var rect := Rect2(Vector2(3, 3), plate.size - Vector2(6, 6))
		var radii := Vector4.ONE * minf(rect.size.y * 0.5, PlateStyle.EM)
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		PlateStyle.draw_plate(plate, rect, radii, tone, down)
		if b.has_focus():
			var ring := PlateStyle.outline(rect.grow(2.0), radii + Vector4.ONE * 2.0)
			ring.append(ring[0])
			plate.draw_polyline(ring, AMBER, 2.0, true))
	b.add_child(plate)
	for sig: Signal in [b.button_down, b.button_up, b.focus_entered, b.focus_exited, b.mouse_exited]:
		sig.connect(plate.queue_redraw)
	return b


static func _shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_offset_x", 0)


static func _plate() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.05, 0.07, 0.88)
	box.border_color = Color(1, 1, 1, 0.18)
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	box.content_margin_left = 20
	box.content_margin_right = 20
	box.content_margin_top = 16
	box.content_margin_bottom = 16
	return box


## The title card's backing: black at the centre fading to clear at the oval's edge (one quad).
static func _scrim_texture() -> ImageTexture:
	var w := 64
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := (float(x) + 0.5) / float(w) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(h) * 2.0 - 1.0
			var r := clampf(Vector2(u / 0.62, v / 0.75).length(), 0.0, 1.0)
			var fall := 1.0 - r * r
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.62 * fall * fall))
	return ImageTexture.create_from_image(img)


## One small texture over the film: darker edges (a vignette) and a darker foot that carries the
## caption, drawn as a single quad.
static func _shade_texture() -> ImageTexture:
	var w := 64
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := float(x) / float(w - 1) * 2.0 - 1.0
			var v := float(y) / float(h - 1) * 2.0 - 1.0
			var edge := clampf((Vector2(u, v * 0.8).length() - 0.75) / 0.6, 0.0, 1.0)
			var foot := clampf((v - 0.35) / 0.65, 0.0, 1.0)
			var a := maxf(edge * edge * 0.55, foot * foot * 0.55)
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	return ImageTexture.create_from_image(img)


# --- The film --------------------------------------------------------------------------------

const REEL_IN_FLIGHT := 2


## Queues the reel stills so only `REEL_IN_FLIGHT` decode on worker threads at once.
func _load_reel() -> void:
	_reel_queue.clear()
	for i in SHOTS.size():
		var path: String = SHOTS[i]["path"]
		if ResourceLoader.exists(path) and not _pending.has(i) and not _in_reel(i):
			_reel_queue.append(i)
	_pump_reel()
	_collect()


func _pump_reel() -> void:
	while not _reel_queue.is_empty() and _pending.size() < REEL_IN_FLIGHT:
		var i: int = _reel_queue.pop_front()
		var path: String = SHOTS[i]["path"]
		if DisplayServer.get_name() == "headless":
			var tex := ResourceLoader.load(path, "Texture2D") as Texture2D
			if tex != null:
				var at := 0
				while at < _reel.size() and int(_reel[at]["shot"]) < i:
					at += 1
				_reel.insert(at, {"tex": tex, "shot": i})
				_film.queue_redraw()
			continue
		if ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
			_pending.append(i)


## Moves the stills that finished loading into the reel, in film order. Returns true if one came.
func _collect() -> bool:
	var came := false
	for i: int in _pending.duplicate():
		var path: String = SHOTS[i]["path"]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pending.erase(i)
		# Always hand the request back (a failed one too), so the loader forgets it.
		var tex := ResourceLoader.load_threaded_get(path) as Texture2D
		if tex == null:
			continue
		var at := 0
		while at < _reel.size() and int(_reel[at]["shot"]) < i:
			at += 1
		_reel.insert(at, {"tex": tex, "shot": i})
		came = true
	_pump_reel()
	if came:
		_film.queue_redraw()
	return came


func _in_reel(shot: int) -> bool:
	for r in _reel:
		if int(r["shot"]) == shot:
			return true
	return false


## Moved to another parent (the first scene hands this screen to Main): the stills that `_exit_tree`
## gave back are queued again; the ones already in the reel stay.
func _enter_tree() -> void:
	if _film != null:
		_load_reel()


func _exit_tree() -> void:
	_reel_queue.clear()
	# Hand back any still the loader is still decoding (a request left behind leaks).
	for i in _pending:
		ResourceLoader.load_threaded_get(str(SHOTS[i]["path"]))
	_pending.clear()


## The film runs only while the screen is shown, the motion is not reduced and nothing failed.
func _update_running() -> void:
	set_process(visible and not reduced_motion and not _failed)
	_apply_overlays()


func _process(delta: float) -> void:
	if not _pending.is_empty():
		_collect()
	if _reel.is_empty():
		return
	_t += minf(delta, MAX_STEP)
	_apply_overlays()
	_film.queue_redraw()


## Seconds since the film began (tests and screenshots set it).
func film_time() -> float:
	return _t


func set_film_time(t: float) -> void:
	_t = maxf(t, 0.0)
	_apply_overlays()
	_film.queue_redraw()


## True while the film moves on its own (false with reduced motion, hidden or failed).
func film_running() -> bool:
	return is_processing()


## How many stills have arrived.
func reel_size() -> int:
	return _reel.size()


## The title card's and the caption's opacity, and the caption's text, for the film's time.
func _apply_overlays() -> void:
	if _card == null:
		return
	if reduced_motion:
		_card.modulate.a = 1.0 if _failed == false else 0.0
		_scrim.modulate.a = _card.modulate.a
		_scrim.visible = _scrim.modulate.a > 0.0
		_caption.modulate.a = 0.0
		_set_card_resting()
		return
	var card := _ramp(_t, 0.02, 0.28) * (1.0 - _ramp(_t, CARD_OUT.x, CARD_OUT.y))
	_card.modulate.a = 0.0 if _failed else card
	_scrim.modulate.a = _card.modulate.a
	_scrim.visible = _scrim.modulate.a > 0.0
	if not _failed:
		_animate_title_reveal()
		if not _reveal_played and visible and _t >= 0.12:
			_reveal_played = true
			_play_cue("reveal")
	var n := _reel.size()
	if n == 0 or _failed:
		_caption.modulate.a = 0.0
		return
	var k := floori(_t / SHOT_TIME)
	var local := _t - float(k) * SHOT_TIME
	var shot := int(_reel[k % n]["shot"])
	var key: String = SHOTS[shot]["caption"]
	if _caption.get_meta(&"key", "") != key:
		_caption.set_meta(&"key", key)
		Tr.bind(_caption, key, null, true)
	var caption := _ramp(local, FADE_TIME, FADE_TIME + 0.8) * (1.0 - _ramp(local, SHOT_TIME - 1.0, SHOT_TIME - 0.2))
	# The first shot carries the title card instead.
	_caption.modulate.a = caption if k > 0 else 0.0


func _set_card_resting() -> void:
	_card_tamil.modulate.a = 1.0
	_card_tag.modulate.a = 1.0
	for rule: ColorRect in [_rule_top, _rule_bottom]:
		rule.pivot_offset = rule.size * 0.5
		rule.scale = Vector2.ONE
		rule.modulate.a = 1.0
	for item in _letters:
		var l: Label = item["label"]
		var base := AMBER if bool(item["clock"]) else PAPER
		l.modulate = Color.WHITE
		l.add_theme_color_override("font_color", base)
		l.scale = Vector2.ONE


## Signboard light-up + golden rule sweep across the title reveal (G-577 / Title Reveal T1+T2).
func _animate_title_reveal() -> void:
	var rule_u := _ease(_ramp(_t, 0.08, 0.78))
	for rule: ColorRect in [_rule_top, _rule_bottom]:
		rule.pivot_offset = rule.size * 0.5
		rule.scale = Vector2(maxf(0.01, rule_u), 1.0)
		rule.modulate.a = rule_u
	_card_tamil.modulate.a = _ease(_ramp(_t, 0.45, 0.95))
	_card_tag.modulate.a = _ease(_ramp(_t, 0.65, 1.15))
	var unlit := Color(0.45, 0.35, 0.20, 0.85)
	var glow := Color(1.0, 0.92, 0.62, 1.0)
	for item in _letters:
		var l: Label = item["label"]
		var idx := int(item["idx"])
		var target := AMBER if bool(item["clock"]) else PAPER
		var t_on := 0.12 + float(idx) * 0.055
		l.pivot_offset = l.size * 0.5
		if _t < t_on:
			l.add_theme_color_override("font_color", unlit)
			l.scale = Vector2(1.06, 1.06)
		elif _t < t_on + 0.10:
			var u := (_t - t_on) / 0.10
			# Brief sodium-tube ballast flicker on ignition.
			var flicker := 0.45 if (u > 0.28 and u < 0.48) else 1.0
			l.add_theme_color_override("font_color", unlit.lerp(glow, flicker))
			var s := lerpf(1.06, 1.0, _ease(u))
			l.scale = Vector2(s, s)
		elif _t < t_on + 0.32:
			var u := (_t - (t_on + 0.10)) / 0.22
			l.add_theme_color_override("font_color", glow.lerp(target, _ease(u)))
			l.scale = Vector2.ONE
		else:
			l.add_theme_color_override("font_color", target)
			l.scale = Vector2.ONE


func _play_cue(cue_name: String) -> void:
	if not is_inside_tree():
		return
	var root := get_tree().root
	if root == null:
		return
	var sound := root.get_node_or_null(^"Sound")
	if sound != null:
		sound.call(&"cue", cue_name)


static func _ramp(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func _ease(x: float) -> float:
	return 0.5 - 0.5 * cos(PI * clampf(x, 0.0, 1.0))


## Draws the film: the current still with its Ken Burns move, the next one fading in over it.
func _draw_film() -> void:
	var area := Rect2(Vector2.ZERO, _film.size)
	if _reel.is_empty():
		_film.draw_rect(area, BLACK)
		return
	var n := _reel.size()
	if reduced_motion:
		var still := _reel[_still % n]
		_draw_shot(still, area, 0.5, 1.0)
		return
	var k := floori(_t / SHOT_TIME)
	var local := _t - float(k) * SHOT_TIME
	var fade := _ramp(local, 0.0, FADE_TIME)
	if k == 0:
		# The film opens from black.
		_film.draw_rect(area, BLACK)
	elif fade < 1.0:
		_draw_shot(_reel[(k - 1) % n], area, (local + SHOT_TIME) / (SHOT_TIME + FADE_TIME), 1.0)
	_draw_shot(_reel[k % n], area, local / (SHOT_TIME + FADE_TIME), fade)


## One still covering `area` (cropped to its shape), at `progress` 0..1 of its move.
func _draw_shot(item: Dictionary, area: Rect2, progress: float, alpha: float) -> void:
	var tex: Texture2D = item["tex"]
	var spec: Dictionary = SHOTS[int(item["shot"])]
	var tsize := Vector2(tex.get_width(), tex.get_height())
	if area.size.x <= 0.0 or area.size.y <= 0.0 or tsize.x <= 0.0:
		return
	# The largest region of the still with the area's shape.
	var aspect := area.size.x / area.size.y
	var base := Vector2(tsize.x, tsize.x / aspect)
	if base.y > tsize.y:
		base = Vector2(tsize.y * aspect, tsize.y)
	var e := _ease(progress)
	var zoom := lerpf(float(spec["z0"]), float(spec["z1"]), e)
	var src_size := base / maxf(zoom, 1.0)
	var pan: Vector2 = (spec["p0"] as Vector2).lerp(spec["p1"] as Vector2, e)
	var room := (tsize - src_size) * 0.5
	var centre := tsize * 0.5 + Vector2(pan.x * room.x, pan.y * room.y)
	var src := Rect2(centre - src_size * 0.5, src_size)
	_film.draw_texture_rect_region(tex, area, src, Color(1, 1, 1, alpha))


# --- Steps -----------------------------------------------------------------------------------

## Names of the steps, in order. Resets the segments, the bar and the tip.
func set_steps(names: PackedStringArray) -> void:
	_names = names
	_done = 0
	_current = -1
	_failed = false
	_reveal_played = false
	if _step_label == null:
		return
	for r in _rows:
		(r["seg"] as Node).queue_free()
	_rows.clear()
	for step_name in names:
		var seg := ColorRect.new()
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_segments.add_child(seg)
		_rows.append({"seg": seg, "name": step_name})
	for i in names.size():
		_paint(i, &"waiting")
	_error_box.visible = false
	_slow.visible = false
	_step_label.text = ""
	_set_tip(0)
	_update_running()


func _paint(i: int, state: StringName) -> void:
	var r := _rows[i]
	var seg: ColorRect = r["seg"]
	match state:
		&"done":
			seg.color = AMBER
		&"current":
			seg.color = Color(AMBER, 0.45)
		&"failed":
			seg.color = UiTheme.DANGER
		_:
			seg.color = Color(1, 1, 1, 0.16)
	r["state"] = state


## Before the first step (the first scene, while the game's scripts compile on a worker thread): no
## segment is lit or current, the status line says the game is starting.
func show_starting() -> void:
	Tr.bind(_step_label, "loading.dots", [&"loading.starting"])
	_slow.visible = false


## Step `i` started: its segment is current, its name shows in the status line and the tip
## changes (the only time it does; with reduced motion the still changes with it).
func begin_step(i: int) -> void:
	_current = i
	_paint(i, &"current")
	Tr.bind(_step_label, "loading.dots", [_step_arg(i)])
	_set_tip(i)
	_slow.visible = false
	if reduced_motion:
		_collect()
		_still = i
		_film.queue_redraw()


## Step `i` finished: its segment is lit and the bar moves by one real step.
func finish_step(i: int) -> void:
	_paint(i, &"done")
	_done += 1


## A step that is taking long: one dim line, set by `Main` from its heartbeat (not by a timer here).
## `last`: the last stage the boot log names (G-1020), shown so a stuck start says where it is.
func show_slow(step: int, seconds: int, last: String = "") -> void:
	var what: Variant = _step_arg(step) if step >= 0 and step < _names.size() else &"loading.slow_default"
	if last != "":
		Tr.bind(_slow, "loading.slow_last", [what, seconds, last])
	else:
		Tr.bind(_slow, "loading.slow", [what, seconds])
	_slow.visible = true


## One amber line under the step that stays until `clear_note` (G-1021): why this start is a safe one
## or runs on OpenGL. `key` and `args` as for `Tr.bind`.
func show_note(key: String, args: Array = []) -> void:
	Tr.bind(_note, key, args)
	_note.visible = true


func clear_note() -> void:
	_note.visible = false


func note_text() -> String:
	return _note.text if _note.visible else ""


## Shows what failed with TRY AGAIN and CLOSE; TRY AGAIN takes the focus and the film stops.
func fail(step: int, message: String) -> void:
	if step >= 0 and step < _names.size():
		Tr.bind(_step_label, "loading.fail_step", [_step_arg(step)])
		_paint(step, &"failed")
	else:
		Tr.bind(_step_label, "loading.fail")
	_failed = true
	_slow.visible = false
	_error_label.text = message
	_error_label.custom_minimum_size.x = clampf(_root.size.x - 120.0, 240.0, 520.0)
	_error_box.visible = true
	_update_running()
	_retry.grab_focus()


func step_text() -> String:
	return _step_label.text


func tip_text() -> String:
	return _tip.text


func slow_text() -> String:
	return _slow.text if _slow.visible else ""


## Steps finished (the bar's lit segments).
func lit_segments() -> int:
	return _done


## "waiting", "current", "done" or "failed" for step `i`.
func state_of(i: int) -> StringName:
	return _rows[i]["state"]


## The lit share of the bar: finished steps over all steps.
func bar_fraction() -> float:
	return float(_done) / float(maxi(_names.size(), 1)) if not _names.is_empty() else 0.0


## Step `i`'s name in Tamil, "" where the step has none.
func tamil_text(i: int) -> String:
	var key: String = STEP_KEYS.get(_names[i], "")
	return Tr.raw(key, "ta") if key != "" else ""


## The tip for step `i`, in the chosen language (it changes only when a step begins).
func _set_tip(i: int) -> void:
	Tr.bind(_tip, TIP_KEYS[i % TIP_KEYS.size()])


## A step's name as a translation argument: its key when it has one, else its text.
func _step_arg(i: int) -> Variant:
	var key: String = STEP_KEYS.get(_names[i], "")
	return StringName(key) if key != "" else _names[i]
