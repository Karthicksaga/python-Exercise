class_name SavesScreen
extends CanvasLayer
## SAVES (decision G-1163, the owner's approved prototype "Play", Saves screen): the rolling
## AUTOSAVE and slots 1-3 as four cards, each with its thumbnail, the place, the stage and money, the
## time played and when it was saved. On a card: LOAD across the whole width, then OVERWRITE and
## DELETE side by side, half each (the earlier static mock clipped three buttons per card); DELETE asks
## once more ("SURE?") before it deletes. An empty slot offers NEW GAME from the title and SAVE HERE
## from the pause menu; OVERWRITE is offered only from the pause menu (`open(MODE_PAUSE)`).
##
## The cards are a grid of as many columns (4 or fewer) as keep a card at least `CARD_MIN_W` wide, in
## a thumb's scroll (`TouchScroll`), so nothing is clipped at 640x320. Keyboard, D-pad and pad focus
## work (the grid's buttons); Back closes (`go_back`: an armed DELETE first). Short toasts in the
## header say what happened. Colours and the display face come from `UiTheme` (Kerb Stripe, G-1200).
##
## It works on a `SaveSlots` (`slots`; the game's default paths unless set): LOAD writes the slot
## into the live save and emits `game_loaded(slot)`, and the composition root reloads the game from
## it; NEW GAME emits `new_game_requested(slot)`. Runs while the tree is paused.

## Closed with BACK, Back or Escape.
signal closed
## LOAD succeeded: the live save now holds `slot`'s game (0 is the autosave). The game must reload.
signal game_loaded(slot: int)
## NEW GAME on an empty slot (from the title).
signal new_game_requested(slot: int)
## A save from the pause menu finished (`error` OK or the failure).
signal saved(slot: int, error: int)

const MODE_TITLE := &"title"
const MODE_PAUSE := &"pause"
const CARD_MIN_W := 196.0
const CARD_MAX_W := 340.0
const GAP := 10
const PAD := 10
const TOAST_SECONDS := 2.6

var slots: SaveSlots = null
var mode: StringName = MODE_TITLE
## Unix time "when" is measured from (-1: the clock). Tests set it.
var now_unix: float = -1.0

var _root: Control
var _column: VBoxContainer
var _title: Label
var _note: Label
var _toast: Label
var _toast_box: PanelContainer
var _toast_timer: Timer
var _back: Button
var _scroll: TouchScroll
var _grid: GridContainer
var _cards: Dictionary[int, Card] = {}
var _infos: Dictionary[int, Dictionary] = {}
var _armed: int = -1
var _world_3d_was_off: bool = false
var _waiting: Dictionary[int, bool] = {}


## One slot's card: its controls.
class Card:
	extends RefCounted
	var slot: int
	var panel: PanelContainer
	var thumb: TextureRect
	var thumb_back: ColorRect
	var tag: Label
	var place: Label
	var line1: Label
	var line2: Label
	var primary: Button
	var row: HBoxContainer
	var row_pad: MarginContainer
	var overwrite: Button
	var delete: Button


func _init() -> void:
	name = "SavesScreen"
	layer = 9  # over the title and the pause menu (8), like CHARACTER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	var back := ColorRect.new()
	back.name = "Backdrop"
	back.color = colour(&"ink")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(back)
	var margin := SafeAreaMargin.new()
	margin.name = "Safe"
	margin.gutter = 12
	_root.add_child(margin)
	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.add_theme_constant_override("separation", 8)
	margin.add_child(_column)
	_build_header()
	_scroll = UiTheme.touch_scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column.add_child(_scroll)
	var centre := CenterContainer.new()
	centre.name = "Centre"
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.use_top_left = false
	_scroll.add_child(centre)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	centre.add_child(_grid)
	for s in SaveSlots.ALL:
		_cards[s] = _build_card(s)
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.process_callback = Timer.TIMER_PROCESS_IDLE
	_toast_timer.timeout.connect(_hide_toast)
	add_child(_toast_timer)


func _ready() -> void:
	Tr.bus.changed.connect(_on_language)
	get_viewport().size_changed.connect(_fit)
	_scroll.resized.connect(_fit)
	SaveSlots.bus().written.connect(_on_written)
	_fit()


func _exit_tree() -> void:
	_restore_world()


# --- Colours and styles ---------------------------------------------------------------------------

## A Kerb Stripe colour by role, from the theme's palette (`UiTheme.palette()`, G-1200).
static func colour(role: StringName) -> Color:
	var p := UiTheme.palette()
	match role:
		&"ink":
			return p.ink
		&"panel":
			return p.night
		&"amber":
			return p.amber
		&"teal":
			return p.teal
		&"chilli":
			return p.chilli
		&"dim":
			return p.sandstone
	return p.jasmine


static func _flat(fill: Color, border: Color, width: int, radius: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	box.anti_aliasing = true
	return box


## `kind`: &"primary" (amber fill), &"plain" (outlined), &"danger" (chilli fill: DELETE armed).
static func style_button(b: Button, kind: StringName) -> void:
	UiTheme.wire_button_sounds(b)
	var ink := colour(&"ink")
	var text := colour(&"text")
	var fill := Color.TRANSPARENT
	var border := Color(text, 0.55)
	var font := text
	if kind == &"primary":
		fill = colour(&"amber")
		border = fill
		font = ink
	elif kind == &"danger":
		fill = colour(&"chilli")
		border = fill
		font = text
	var hover_fill := fill.lightened(0.12) if fill.a > 0.0 else Color(text, 0.1)
	b.add_theme_stylebox_override("normal", _flat(fill, border, 2))
	b.add_theme_stylebox_override("hover", _flat(hover_fill, border, 2))
	b.add_theme_stylebox_override("pressed", _flat(fill.darkened(0.15) if fill.a > 0.0 else Color(text, 0.18), border, 2))
	b.add_theme_stylebox_override("hover_pressed", _flat(hover_fill, border, 2))
	b.add_theme_stylebox_override("disabled", _flat(Color(text, 0.04), Color(text, 0.15), 2))
	# Focus: the amber ring just outside the button (G-1201: an amber ring is focus, a fill is "on").
	var ring := _flat(Color.TRANSPARENT, colour(&"amber"), UiTheme.FOCUS_WIDTH)
	ring.set_expand_margin_all(3)
	b.add_theme_stylebox_override("focus", ring)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, font)
	b.add_theme_color_override("font_disabled_color", Color(text, 0.4))


# --- Build ----------------------------------------------------------------------------------------

func _build_header() -> void:
	var head := HBoxContainer.new()
	head.name = "Header"
	head.add_theme_constant_override("separation", 10)
	_column.add_child(head)
	_title = UiTheme.label("", UiTheme.TITLE_SIZE, colour(&"amber"))
	_title.name = "Title"
	_title.add_theme_font_override("font", UiTheme.display_font())
	_title.add_theme_color_override("font_outline_color", colour(&"ink"))
	_title.add_theme_constant_override("outline_size", 4)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Tr.bind(_title, "saves.title")
	head.add_child(_title)
	var mid := Control.new()
	mid.name = "Middle"
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.custom_minimum_size.y = UiTheme.MIN_TARGET
	head.add_child(mid)
	_note = UiTheme.label("", 12, colour(&"dim"))
	_note.name = "Note"
	_note.set_anchors_preset(Control.PRESET_FULL_RECT)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.clip_text = true
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Tr.bind(_note, "saves.autosave_note")
	mid.add_child(_note)
	_toast_box = PanelContainer.new()
	_toast_box.name = "Toast"
	_toast_box.add_theme_stylebox_override("panel", _flat(colour(&"amber"), colour(&"ink"), 2, 10))
	_toast_box.set_anchors_preset(Control.PRESET_CENTER)
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.visible = false
	mid.add_child(_toast_box)
	_toast = UiTheme.label("", 13, colour(&"ink"))
	_toast.name = "ToastText"
	_toast.add_theme_font_override("font", UiTheme.font(true))
	_toast_box.add_child(_toast)
	_back = Button.new()
	_back.name = "Back"
	_back.custom_minimum_size = Vector2(96, UiTheme.MIN_TARGET)
	_back.focus_mode = Control.FOCUS_ALL
	Tr.bind(_back, "saves.back")
	style_button(_back, &"primary")
	UiTheme.wire_button_sounds(_back, true)
	_back.pressed.connect(close)
	head.add_child(_back)


func _build_card(slot: int) -> Card:
	var c := Card.new()
	c.slot = slot
	c.panel = PanelContainer.new()
	c.panel.name = "Card%d" % slot
	var box := _flat(colour(&"panel"), Color(colour(&"text"), 0.14), 2, 12)
	box.content_margin_left = 0
	box.content_margin_right = 0
	box.content_margin_top = 0
	box.content_margin_bottom = PAD
	c.panel.add_theme_stylebox_override("panel", box)
	_grid.add_child(c.panel)
	var v := VBoxContainer.new()
	v.name = "Body"
	v.add_theme_constant_override("separation", 6)
	c.panel.add_child(v)
	var frame := Control.new()
	frame.name = "ThumbFrame"
	frame.clip_contents = true
	frame.custom_minimum_size.y = 64
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(frame)
	c.thumb_back = ColorRect.new()
	c.thumb_back.name = "ThumbBack"
	c.thumb_back.color = colour(&"ink")
	c.thumb_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.thumb_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(c.thumb_back)
	c.thumb = TextureRect.new()
	c.thumb.name = "Thumb"
	c.thumb.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c.thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	c.thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(c.thumb)
	c.tag = UiTheme.label("", 20, colour(&"text"))
	c.tag.name = "Tag"
	c.tag.add_theme_font_override("font", UiTheme.display_font())
	c.tag.add_theme_color_override("font_outline_color", colour(&"ink"))
	c.tag.add_theme_constant_override("outline_size", 5)
	c.tag.position = Vector2(10, 4)
	frame.add_child(c.tag)
	var info := VBoxContainer.new()
	info.name = "Info"
	info.add_theme_constant_override("separation", 1)
	v.add_child(info)
	c.place = _info_label(info, "Place", 15, colour(&"text"), true, 1)
	c.line1 = _info_label(info, "Line1", 13, colour(&"dim"), false, 2)
	c.line2 = _info_label(info, "Line2", 12, colour(&"dim"), false, 3)
	var buttons := VBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation", 6)
	buttons.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# From the top: every card's main button at the same height (the info above is the same size).
	buttons.alignment = BoxContainer.ALIGNMENT_BEGIN
	v.add_child(buttons)
	c.primary = _card_button(buttons, "Load%d" % slot, &"primary", 16)
	c.primary.pressed.connect(_on_primary.bind(slot))
	c.row_pad = MarginContainer.new()
	c.row_pad.name = "RowPad"
	c.row_pad.add_theme_constant_override("margin_left", PAD)
	c.row_pad.add_theme_constant_override("margin_right", PAD)
	buttons.add_child(c.row_pad)
	c.row = HBoxContainer.new()
	c.row.name = "Row"
	c.row.add_theme_constant_override("separation", 6)
	c.row_pad.add_child(c.row)
	c.overwrite = _card_button(c.row, "Overwrite%d" % slot, &"plain", 14)
	c.overwrite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.overwrite.pressed.connect(_on_overwrite.bind(slot))
	c.delete = _card_button(c.row, "Delete%d" % slot, &"plain", 14)
	c.delete.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.delete.pressed.connect(_on_delete.bind(slot))
	c.delete.focus_exited.connect(func() -> void:
		if _armed == slot:
			_disarm())
	return c


## A line of a card. `lines` > 1: it wraps onto that many lines (Tamil runs longer) before the
## ellipsis, so the money and the time are never cut off on a narrow card.
func _info_label(parent: Control, n: String, px: int, col: Color, bold: bool, lines: int) -> Label:
	var l := UiTheme.label("", px, col)
	l.name = n
	if bold:
		l.add_theme_font_override("font", UiTheme.font(true))
	if lines > 1:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = lines
	else:
		l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var holder := MarginContainer.new()
	holder.name = n + "Pad"
	holder.add_theme_constant_override("margin_left", PAD + 2)
	holder.add_theme_constant_override("margin_right", PAD + 2)
	holder.add_child(l)
	parent.add_child(holder)
	return l


func _card_button(parent: Control, n: String, kind: StringName, px: int) -> Button:
	var b := Button.new()
	b.name = n
	b.custom_minimum_size = Vector2(0, UiTheme.MIN_TARGET)
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = false
	b.add_theme_font_size_override("font_size", px)
	style_button(b, kind)
	var holder := parent
	if parent is VBoxContainer:
		var m := MarginContainer.new()
		m.name = n + "Pad"
		m.add_theme_constant_override("margin_left", PAD)
		m.add_theme_constant_override("margin_right", PAD)
		parent.add_child(m)
		holder = m
	holder.add_child(b)
	return b


# --- Open, close ----------------------------------------------------------------------------------

## Shows the slots. `how`: MODE_TITLE (load and new game) or MODE_PAUSE (save and overwrite too).
func open(how: StringName = MODE_TITLE) -> void:
	mode = how if how == MODE_PAUSE else MODE_TITLE
	if slots == null:
		slots = SaveSlots.new()
	_armed = -1
	visible = true
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null and not _world_3d_was_off:
		# Nothing of the city shows behind the opaque screen: one 3D view at a time on a phone.
		_world_3d_was_off = true
		vp.set_meta(&"saves_3d_before", vp.disable_3d)
		vp.disable_3d = true
	_hide_toast()
	refresh()
	_fit()
	_focus_first.call_deferred()


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	_armed = -1
	_restore_world()
	closed.emit()


## Android Back / Escape / pad B: an armed DELETE is disarmed first, then the screen closes. False
## when it was not open.
func go_back() -> bool:
	if not visible:
		return false
	if _armed >= 0:
		_disarm()
		return true
	close()
	return true


func _restore_world() -> void:
	if not _world_3d_was_off:
		return
	_world_3d_was_off = false
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null:
		vp.disable_3d = bool(vp.get_meta(&"saves_3d_before", false))


## The first card's main button that can be pressed: the current slot's, else the first used one.
func _focus_first() -> void:
	if not visible:
		return
	var order: Array[int] = []
	var cur := slots.current()
	if cur > 0:
		order.append(cur)
	for s in SaveSlots.ALL:
		if not order.has(s):
			order.append(s)
	for s in order:
		var b := _cards[s].primary
		if b.is_visible_in_tree() and not b.disabled and str((_infos.get(s, {}) as Dictionary).get("state", "")) == "ok":
			b.grab_focus()
			return
	for s in SaveSlots.ALL:
		for b: Button in [_cards[s].primary, _cards[s].overwrite, _cards[s].delete]:
			if b.is_visible_in_tree() and not b.disabled:
				b.grab_focus()
				return
	_back.grab_focus()


# --- Content --------------------------------------------------------------------------------------

## Read the slots again and redraw every card.
func refresh() -> void:
	if slots == null:
		slots = SaveSlots.new()
	for s in SaveSlots.ALL:
		_infos[s] = slots.info(s)
		_draw_card(_cards[s], _infos[s])


func _draw_card(c: Card, info: Dictionary) -> void:
	var state := str(info.get("state", "empty"))
	var meta: Dictionary = info.get("meta", {})
	var auto := c.slot == SaveSlots.AUTOSAVE
	var pause := mode == MODE_PAUSE
	c.tag.text = Tr.line("saves.autosave") if auto else Tr.line("saves.slot", [c.slot])
	c.thumb.texture = null
	if state == "ok" and str(meta.get("thumb", "")) != "":
		var img := slots.thumbnail(c.slot)
		if img != null:
			c.thumb.texture = ImageTexture.create_from_image(img)
	c.thumb_back.color = colour(&"ink") if state == "ok" else Color(colour(&"panel"), 1.0).darkened(0.25)
	c.primary.visible = false
	c.primary.disabled = false
	c.overwrite.visible = false
	c.delete.visible = false
	style_button(c.delete, &"plain")
	c.delete.text = Tr.line("saves.delete")
	c.overwrite.text = Tr.line("saves.overwrite")
	match state:
		"ok":
			var place := str(meta.get("place", ""))
			c.place.text = place if place != "" else Tr.line("saves.no_place")
			c.line1.text = stage_line(meta)
			c.line2.text = Tr.line("saves.played_line", [play_text(float(meta.get("play_seconds", 0.0))), when_text(float(meta.get("saved_at", 0.0)), _now())])
			c.primary.text = Tr.line("saves.load")
			c.primary.visible = true
			if not auto:
				c.overwrite.visible = pause
				c.delete.visible = true
		"damaged", "too_new":
			c.place.text = Tr.line("saves.damaged") if state == "damaged" else Tr.line("saves.too_new")
			c.line1.text = Tr.line("saves.damaged_detail") if state == "damaged" else Tr.line("saves.too_new_detail")
			c.line2.text = ""
			if not auto:
				c.overwrite.visible = pause
			c.delete.visible = true
		_:
			c.place.text = Tr.line("saves.empty")
			c.line2.text = ""
			if auto:
				c.line1.text = Tr.line("saves.empty_auto")
			else:
				c.line1.text = Tr.line("saves.empty_pause") if pause else Tr.line("saves.empty_title")
				c.primary.text = Tr.line("saves.save_here") if pause else Tr.line("saves.new_game")
				c.primary.visible = true
	c.row.visible = c.overwrite.visible or c.delete.visible
	c.row_pad.visible = c.row.visible
	if _armed == c.slot and c.delete.visible:
		c.delete.text = Tr.line("saves.sure")
		style_button(c.delete, &"danger")
	if _waiting.has(c.slot):
		c.primary.disabled = true
		c.overwrite.disabled = true
	else:
		c.overwrite.disabled = false


## "Stage 4 · ₹12,450" (or free roam).
static func stage_line(meta: Dictionary) -> String:
	var stage := int(meta.get("stage", 0))
	var where: Variant = Tr.ref("title.stage", [stage]) if stage > 0 else Tr.ref("title.free_roam")
	return Tr.line("saves.stage_line", [where, MissionSession.rupees(int(meta.get("money", 0)))])


## "3 h 12 min".
static func play_text(seconds: float) -> String:
	var minutes := floori(maxf(0.0, seconds) / 60.0)
	return Tr.line("saves.hours_minutes", [minutes / 60, "%02d" % (minutes % 60)])


## "Just now", "5 min ago", "3 h ago", "Yesterday", "4 days ago".
static func when_text(saved_at: float, now: float) -> String:
	var ago := maxf(0.0, now - saved_at)
	if ago < 60.0:
		return Tr.line("saves.just_now")
	if ago < 3600.0:
		return Tr.line("saves.minutes_ago", [floori(ago / 60.0)])
	if ago < 86400.0:
		return Tr.line("saves.hours_ago", [floori(ago / 3600.0)])
	if ago < 2.0 * 86400.0:
		return Tr.line("saves.yesterday")
	return Tr.line("saves.days_ago", [floori(ago / 86400.0)])


func _now() -> float:
	return now_unix if now_unix >= 0.0 else Time.get_unix_time_from_system()


func card_primary(slot: int) -> Button:
	return _cards[slot].primary


func card_overwrite(slot: int) -> Button:
	return _cards[slot].overwrite


func card_delete(slot: int) -> Button:
	return _cards[slot].delete


func card_text(slot: int) -> String:
	var c := _cards[slot]
	return "%s|%s|%s|%s" % [c.tag.text, c.place.text, c.line1.text, c.line2.text]


func toast_text() -> String:
	return _toast.text if _toast_box.visible else ""


# --- Actions --------------------------------------------------------------------------------------

func _on_primary(slot: int) -> void:
	_disarm()
	var state := str((_infos.get(slot, {}) as Dictionary).get("state", "empty"))
	if state == "ok":
		var e := slots.load_into_live(slot)
		if e != OK:
			toast(Tr.line("saves.toast_load_failed"))
			return
		toast(Tr.line("saves.toast_loaded_auto") if slot == SaveSlots.AUTOSAVE else Tr.line("saves.toast_loaded", [slot]))
		game_loaded.emit(slot)
		return
	if slot == SaveSlots.AUTOSAVE:
		return
	if mode == MODE_PAUSE:
		_save(slot)
	else:
		toast(Tr.line("saves.toast_new", [slot]))
		new_game_requested.emit(slot)


func _on_overwrite(slot: int) -> void:
	_disarm()
	if mode == MODE_PAUSE and slot != SaveSlots.AUTOSAVE:
		_save(slot)


func _save(slot: int) -> void:
	_waiting[slot] = true
	toast(Tr.line("saves.toast_saving"))
	if not SaveSlots.write_async(slot, "manual", slots.live_path, slots.backend.root):
		_waiting.erase(slot)
		toast(Tr.line("saves.toast_failed"))
	_draw_card(_cards[slot], _infos[slot])


func _on_written(slot: int, error: int) -> void:
	if not _waiting.has(slot):
		if visible:
			refresh()  # an autosave landed while the screen was open
		return
	_waiting.erase(slot)
	refresh()
	toast(Tr.line("saves.toast_saved", [slot]) if error == OK else Tr.line("saves.toast_failed"))
	saved.emit(slot, error)
	if _cards[slot].overwrite.is_visible_in_tree():
		_cards[slot].overwrite.grab_focus()


func _on_delete(slot: int) -> void:
	if _armed != slot:
		_disarm()
		_armed = slot
		_draw_card(_cards[slot], _infos[slot])
		return
	_armed = -1
	var e := slots.delete(slot)
	refresh()
	toast(Tr.line("saves.toast_deleted", [slot]) if e == OK else Tr.line("saves.toast_failed"))
	var b := _cards[slot].primary
	if b.is_visible_in_tree():
		b.grab_focus()
	else:
		_focus_first()


func _disarm() -> void:
	if _armed < 0:
		return
	var was := _armed
	_armed = -1
	_draw_card(_cards[was], _infos.get(was, {}) as Dictionary)


## A short message in the header for a few seconds.
func toast(text: String) -> void:
	_toast.text = text
	_toast_box.visible = true
	_note.visible = false
	_toast_box.reset_size()
	_toast_timer.start(TOAST_SECONDS)


func _hide_toast() -> void:
	_toast_box.visible = false
	_note.visible = true


func _on_language() -> void:
	if visible:
		refresh()
		_fit()


# --- Layout ---------------------------------------------------------------------------------------

## Columns and card sizes for the space there is: 4 columns when each card can be at least
## CARD_MIN_W wide, else fewer (the grid scrolls); thumbnails 20:9 of the card's width.
func _fit() -> void:
	if not is_inside_tree():
		return
	var area := _scroll.size.x
	if area <= 0.0:
		area = get_viewport().get_visible_rect().size.x - 24.0
	var n := SaveSlots.ALL.size()
	var cols := clampi(floori((area + GAP) / (CARD_MIN_W + GAP)), 1, n)
	var rows := ceili(float(n) / float(cols))
	if rows > 1:
		area -= float(TouchScroll.BAR_WIDTH) + 4.0  # the bar shows when it scrolls
		cols = clampi(floori((area + GAP) / (CARD_MIN_W + GAP)), 1, n)
	_grid.columns = cols
	var w := floorf(minf(CARD_MAX_W, (area - GAP * (cols - 1)) / cols))
	var thumb_h := clampf(roundf(w * float(SaveSlots.THUMB_SIZE.y) / float(SaveSlots.THUMB_SIZE.x)), 56.0, 140.0)
	# Short screens: a thinner picture so a row of cards still fits without scrolling.
	var screen_h := get_viewport().get_visible_rect().size.y
	if rows == 1:
		thumb_h = minf(thumb_h, maxf(48.0, screen_h - 12.0 * 2.0 - UiTheme.MIN_TARGET - 8.0 - 210.0))
	for s in SaveSlots.ALL:
		var c := _cards[s]
		c.panel.custom_minimum_size.x = w
		(c.thumb.get_parent() as Control).custom_minimum_size.y = thumb_h
