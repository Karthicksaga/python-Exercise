class_name CharacterScreen
extends CanvasLayer
## CHARACTER (decision G-1083): who the player is. A turning 3D preview of the character picked on
## the left with their name, role and age and a line about them, the outfit colours under it; on the
## right a grid of every character the player can be (cards at least 48 tall, a thumb's scroll),
## BACK at the top, the confirm button (START from NEW GAME, CHOOSE in play) bottom right.
##
## It knows no game system (AGENTS.md: `ui` gets its data from `app`): `setup` gives it the
## characters (ids and translation keys), and the composition root puts the preview model into
## `turntable` when `selected` fires (`show_model`), loads it on demand and frees it on close. The
## screen draws an opaque backdrop and turns the main viewport's 3D off while open, so the city is
## not drawn behind it (one 3D view at a time on a phone). Runs while the tree is paused.
##
## Keyboard and D-pad focus work (the cards are a grid of buttons); Back closes it (`go_back`).
## With reduced motion the preview stands still (it still turns under a drag).

## The confirm button was pressed with the character and colour picked.
signal chosen(id: String, tint: int)
## Closed without choosing (BACK, Back, Escape).
signal closed
## A character was picked in the grid: the preview should show it.
signal selected(id: String)
## An outfit colour was picked.
signal tint_changed(tint: int)

const CARD_MIN_W := 150.0
const CARD_H := 56.0
const GAP := 8
const SWATCH := 48.0
## Turntable speed, rad/s, and the drag's turn per UI unit.
const TURN_RATE := 0.45
const DRAG_TURN := 0.012
const AMBER := Color("#ffb400")

var reduced_motion: bool = TitleMenu.platform_reduces_motion()
## The node the preview model goes in (faces the camera when its own +Z faces it); it stands still,
## the camera turns round it.
var turntable: Node3D
var preview_viewport: SubViewport

var _items: Array[Dictionary] = []
var _cards: Dictionary[String, Button] = {}
var _group := ButtonGroup.new()
var _id: String = ""
var _tint: int = 0
var _tints: int = 1
var _swatches: Array[Button] = []
var _root: Control
var _columns: HBoxContainer
var _stage: VBoxContainer
var _right: VBoxContainer
var _grid: GridContainer
var _scroll: TouchScroll
var _name: Label
var _role: Label
var _desc: Label
var _note: Label
var _loading: Label
var _confirm: Button
var _back: Button
var _swatch_box: HFlowContainer
var _tint_label: Label
var _preview: SubViewportContainer
var _orbit: Node3D
var _confirm_key: String = "char.choose"
var _lock_key: String = ""
var _busy: bool = false
var _turn: float = 0.0
var _turn_target: float = 0.0
var _turn_vel: float = TURN_RATE
var _pitch: float = 0.0
var _pitch_target: float = 0.0
var _dragging: bool = false
var _world_3d_was_off: bool = false


func _init() -> void:
	name = "CharacterScreen"
	layer = 9  # over the title and the pause menu (8)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	var back := ColorRect.new()
	back.name = "Backdrop"
	back.color = UiTheme.BACKDROP
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(back)
	var margin := SafeAreaMargin.new()
	margin.name = "Safe"
	margin.gutter = 12
	_root.add_child(margin)
	_columns = HBoxContainer.new()
	_columns.name = "Columns"
	_columns.add_theme_constant_override("separation", 14)
	margin.add_child(_columns)
	_build_stage()
	_build_right()


func _ready() -> void:
	Tr.bus.changed.connect(_on_language)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _exit_tree() -> void:
	_restore_world()


# --- Build ------------------------------------------------------------------------------------

func _build_stage() -> void:
	_stage = VBoxContainer.new()
	_stage.name = "Stage"
	_stage.size_flags_horizontal = Control.SIZE_FILL
	_stage.add_theme_constant_override("separation", 4)
	_columns.add_child(_stage)
	_preview = SubViewportContainer.new()
	_preview.name = "Preview"
	_preview.stretch = true
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview.gui_input.connect(_on_preview_input)
	var box := Control.new()
	box.name = "PreviewBox"
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(120, 90)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(box)
	box.add_child(_preview)
	preview_viewport = SubViewport.new()
	preview_viewport.name = "View"
	preview_viewport.own_world_3d = true
	preview_viewport.transparent_bg = true
	preview_viewport.msaa_3d = Viewport.MSAA_DISABLED
	preview_viewport.positional_shadow_atlas_size = 0
	preview_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_preview.add_child(preview_viewport)
	var world := Node3D.new()
	world.name = "World"
	preview_viewport.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.86, 0.82, 0.76)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	world.add_child(env)
	# The camera and its lights turn round the model (the model stands still: a turning figure would
	# shuffle its feet as if turning on the spot).
	_orbit = Node3D.new()
	_orbit.name = "Orbit"
	_orbit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(_orbit)
	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.light_color = Color(1.0, 0.94, 0.84)
	key.light_energy = 1.25
	key.rotation = Vector3(deg_to_rad(-28.0), deg_to_rad(28.0), 0.0)
	_orbit.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.name = "Rim"
	rim.light_color = Color(0.7, 0.8, 1.0)
	rim.light_energy = 0.45
	rim.rotation = Vector3(deg_to_rad(-15.0), deg_to_rad(200.0), 0.0)
	_orbit.add_child(rim)
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 34.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.position = Vector3(0.0, 1.0, 3.55)
	cam.rotation.x = deg_to_rad(-2.0)
	cam.current = true
	_orbit.add_child(cam)
	turntable = Node3D.new()
	turntable.name = "Turntable"
	world.add_child(turntable)
	_loading = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	_loading.name = "Loading"
	Tr.bind(_loading, "char.loading")
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_loading.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.visible = false
	box.add_child(_loading)
	_name = UiTheme.label("", 22, AMBER)
	_name.name = "Name"
	_name.add_theme_font_override("font", TitleFonts.display(true, 1.0))
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stage.add_child(_name)
	_role = UiTheme.label("", 14, UiTheme.TEXT)
	_role.name = "Role"
	_role.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stage.add_child(_role)
	_desc = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	_desc.name = "Desc"
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.max_lines_visible = 2
	_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stage.add_child(_desc)
	_swatch_box = HFlowContainer.new()
	_swatch_box.name = "Tints"
	_swatch_box.add_theme_constant_override("h_separation", GAP)
	_swatch_box.add_theme_constant_override("v_separation", GAP)
	_stage.add_child(_swatch_box)
	_tint_label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	_tint_label.name = "TintLabel"
	Tr.bind(_tint_label, "char.colours")
	_tint_label.custom_minimum_size.y = SWATCH
	_tint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_swatch_box.add_child(_tint_label)


func _build_right() -> void:
	_right = VBoxContainer.new()
	_right.name = "Pick"
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.add_theme_constant_override("separation", GAP)
	_columns.add_child(_right)
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", GAP)
	_right.add_child(head)
	var title := UiTheme.label("", 26, AMBER)
	title.name = "Title"
	Tr.bind(title, "char.title")
	title.add_theme_font_override("font", TitleFonts.display(true, 3.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	_back = UiTheme.button("")
	_back.name = "Back"
	Tr.bind(_back, "char.back")
	_back.custom_minimum_size = Vector2(104, UiTheme.MIN_TARGET)
	UiTheme.style_glass(_back, false, 0.0, 22)
	UiTheme.wire_button_sounds(_back, true)
	_back.pressed.connect(close)
	head.add_child(_back)
	_scroll = UiTheme.touch_scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", GAP)
	_right.add_child(foot)
	_note = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	_note.name = "Note"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_note)
	_confirm = UiTheme.button("")
	_confirm.name = "Confirm"
	_confirm.custom_minimum_size = Vector2(150, UiTheme.MIN_TARGET)
	UiTheme.style_glass(_confirm, true, 0.0, 22)
	UiTheme.wire_button_sounds(_confirm)
	_confirm.pressed.connect(confirm)
	foot.add_child(_confirm)


## The characters: one Dictionary each {id, name_key, role_key, desc_key, years}; `tints` outfit
## colours (1: none to offer).
func setup(items: Array[Dictionary], tints: int) -> void:
	_items = items
	_tints = maxi(1, tints)
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_cards.clear()
	_group = ButtonGroup.new()
	for item in _items:
		var card := _card(item)
		_grid.add_child(card)
		_cards[str(item["id"])] = card
	for s in _swatches:
		s.queue_free()
	_swatches.clear()
	for i in _tints:
		var b := Button.new()
		b.name = "Tint%d" % i
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(SWATCH, SWATCH)
		b.tooltip_text = _tint_name(i)
		UiTheme.style_glass(b, false, 0.0, 24)
		b.add_theme_font_size_override("font_size", 15)
		b.text = "%d" % (i + 1) if i > 0 else "•"
		b.pressed.connect(set_tint.bind(i, true))
		_swatch_box.add_child(b)
		_swatches.append(b)
	_swatch_box.visible = _tints > 1
	_relabel()
	_fit()


func _card(item: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Card_" + str(item["id"])
	b.toggle_mode = true
	b.button_group = _group
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(CARD_MIN_W, CARD_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	UiTheme.style_glass(b, false, 0.0, 12)
	UiTheme.wire_button_sounds(b)
	var box := VBoxContainer.new()
	box.name = "Text"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 12
	box.offset_right = -8
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	b.add_child(box)
	var n := UiTheme.label("", 15, UiTheme.TEXT)
	n.name = "Name"
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(n)
	var r := UiTheme.label("", 12, UiTheme.TEXT_DIM)
	r.name = "Role"
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(r)
	var id := str(item["id"])
	b.pressed.connect(func() -> void: pick(id))
	return b


# --- Open, pick, confirm -------------------------------------------------------------------------

## Shows the screen on `id` with outfit colour `tint`. `confirm_key`: the confirm button's text
## (`char.start` from NEW GAME, `char.choose` in play). `lock_key` (not ""): why choosing is not
## possible now (in a vehicle); browsing still works and the confirm button is off.
func open(id: String, tint: int, confirm_key: String = "char.choose", lock_key: String = "") -> void:
	_confirm_key = confirm_key
	_lock_key = lock_key
	_busy = false
	_dragging = false
	_turn = 0.0
	_turn_target = 0.0
	_turn_vel = 0.0 if reduced_motion else TURN_RATE
	_pitch = 0.0
	_pitch_target = 0.0
	visible = true
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null and not _world_3d_was_off:
		_world_3d_was_off = true
		vp.set_meta(&"char_3d_before", vp.disable_3d)
		vp.disable_3d = true
	_relabel()
	pick(id if _cards.has(id) else (str(_items[0]["id"]) if not _items.is_empty() else ""), false)
	set_tint(tint, false)
	_fit()
	_focus_current.call_deferred()
	selected.emit(_id)


func _focus_current() -> void:
	if visible and _cards.has(_id) and _cards[_id].is_inside_tree():
		_cards[_id].grab_focus()
		_scroll.ensure_control_visible(_cards[_id])


func is_open() -> bool:
	return visible


## BACK: closes without choosing.
func close() -> void:
	if not visible:
		return
	visible = false
	_restore_world()
	closed.emit()


## Hides the screen after a choice (no `closed`).
func hide_screen() -> void:
	visible = false
	_restore_world()


func _restore_world() -> void:
	if not _world_3d_was_off:
		return
	_world_3d_was_off = false
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null:
		vp.disable_3d = bool(vp.get_meta(&"char_3d_before", false))


## Android Back / Escape: closes the screen. False when it was not open.
func go_back() -> bool:
	if not visible:
		return false
	close()
	return true


## Picks character `id` (the preview follows through `selected` when `announce`).
func pick(id: String, announce: bool = true) -> void:
	if not _cards.has(id):
		return
	var changed := id != _id
	_id = id
	_cards[id].set_pressed_no_signal(true)
	# The focus frame follows a pick made without touching the card (LOOK, a test): two lit cards
	# read as two choices (seen in the 640x320 shots).
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var held: Control = vp.gui_get_focus_owner() if vp != null else null
	if held is Button and held != _cards[id] and _cards.values().has(held) and _cards[id].is_visible_in_tree():
		_cards[id].grab_focus()
	# The picked card is on screen (opened on a character far down the list, picked by LOOK).
	if _cards[id].is_visible_in_tree():
		_scroll.ensure_control_visible.call_deferred(_cards[id])
	_show_text()
	if changed and announce:
		_turn = 0.0
		selected.emit(id)


func set_tint(tint: int, announce: bool = true) -> void:
	_tint = clampi(tint, 0, _tints - 1)
	for i in _swatches.size():
		_swatches[i].set_pressed_no_signal(i == _tint)
	if announce:
		tint_changed.emit(_tint)


func current_id() -> String:
	return _id


func current_tint() -> int:
	return _tint


## The confirm button (also D-pad A on it).
func confirm() -> void:
	if _busy or _lock_key != "" or _id == "":
		return
	chosen.emit(_id, _tint)


## While the choice is being applied (the model loads): the confirm button says so and waits.
func set_busy(on: bool) -> void:
	_busy = on
	_relabel()


## The preview model (null: none). The old one is freed.
func show_model(model: Node3D) -> void:
	for c in turntable.get_children():
		turntable.remove_child(c)
		c.queue_free()
	if model != null:
		turntable.add_child(model)
	_loading.visible = false


func set_loading(on: bool) -> void:
	_loading.visible = on


func preview_model() -> Node3D:
	return turntable.get_child(0) as Node3D if turntable.get_child_count() > 0 else null


func card(id: String) -> Button:
	return _cards.get(id) as Button


func confirm_button() -> Button:
	return _confirm


# --- Text and layout --------------------------------------------------------------------------

func _item(id: String) -> Dictionary:
	for item in _items:
		if str(item["id"]) == id:
			return item
	return {}


func _role_line(item: Dictionary) -> String:
	return Tr.t("char.role_age", [Tr.ref(str(item["role_key"])), int(item.get("years", 0))])


func _show_text() -> void:
	var item := _item(_id)
	if item.is_empty():
		return
	_name.text = Tr.t(str(item["name_key"]))
	_role.text = _role_line(item)
	_desc.text = Tr.t(str(item["desc_key"]))


func _tint_name(i: int) -> String:
	return Tr.t("char.tint.original") if i == 0 else Tr.t("char.tint.shade", [i])


func _relabel() -> void:
	for item in _items:
		var b: Button = _cards.get(str(item["id"]))
		if b == null:
			continue
		(b.find_child("Name", true, false) as Label).text = Tr.t(str(item["name_key"]))
		(b.find_child("Role", true, false) as Label).text = _role_line(item)
	for i in _swatches.size():
		_swatches[i].tooltip_text = _tint_name(i)
	_show_text()
	_confirm.text = Tr.t("char.loading") if _busy else Tr.t(_confirm_key)
	_confirm.disabled = _lock_key != "" or _busy
	_note.text = Tr.t(_lock_key) if _lock_key != "" else ""
	_note.visible = _lock_key != ""


func _on_language() -> void:
	_relabel()
	_fit.call_deferred()


## The stage gets about 40 % of the width, the grid as many columns as fit cards CARD_MIN_W wide.
func _fit() -> void:
	if not is_inside_tree():
		return
	var screen := _root.get_viewport_rect().size
	var small := screen.y < 380.0
	_name.add_theme_font_size_override("font_size", 18 if small else 22)
	_desc.max_lines_visible = 1 if small else 2
	var inner := screen.x - 24.0 - 14.0
	var stage_w := clampf(inner * 0.4, 150.0, 520.0)
	_stage.custom_minimum_size.x = stage_w
	var grid_w := inner - stage_w - 14.0
	var cols := clampi(int((grid_w + GAP) / (CARD_MIN_W + GAP)), 1, 4)
	_grid.columns = cols


# --- Preview ----------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not visible or turntable == null:
		return
	var step_dt := minf(dt, 0.05)
	if not _dragging:
		var idle_vel := 0.0 if reduced_motion else TURN_RATE
		_turn_vel = lerpf(_turn_vel, idle_vel, 1.0 - exp(-4.5 * step_dt))
		_turn_target += _turn_vel * step_dt
		_pitch_target = lerpf(_pitch_target, 0.0, 1.0 - exp(-3.5 * step_dt))
	else:
		_turn_vel *= exp(-8.0 * step_dt)
	var damp := 1.0 - exp(-16.0 * step_dt)
	_turn = lerpf(_turn, _turn_target, damp)
	_pitch = lerpf(_pitch, _pitch_target, damp)
	_orbit.rotation = Vector3(_pitch, -(0.35 + _turn), 0.0)


func _apply_preview_drag(rel: Vector2) -> void:
	_dragging = true
	var d_yaw := rel.x * DRAG_TURN
	_turn_target += d_yaw
	var dt := maxf(get_process_delta_time(), 0.008)
	_turn_vel = clampf(lerpf(_turn_vel, d_yaw / dt, 0.5), -10.0, 10.0)
	_pitch_target = clampf(_pitch_target - rel.y * DRAG_TURN * 0.5, -0.32, 0.32)


func _on_preview_input(event: InputEvent) -> void:
	var drag := event as InputEventScreenDrag
	if drag != null:
		_apply_preview_drag(drag.relative)
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		_dragging = touch.pressed
		return
	var motion := event as InputEventMouseMotion
	if motion != null and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_apply_preview_drag(motion.relative)
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed
