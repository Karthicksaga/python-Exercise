class_name GamepadWiring
extends Node
## The whole game on a gamepad (the owner, 28 Nov 2026: "I have a gaming controller … I need to
## test end to end"; decisions G-721…G-727). Walking and driving already read the pad through the
## same code as touch (G-178, `PlayerRig`, `DriveInput`); this node adds what was missing, without
## changing the touch or keyboard paths:
##
## - Menus: A accepts and B goes back (`ControlActions.UI_BUTTONS`; `Main.cancel_kind` keeps B from
##   pausing or quitting in play). B first closes what is open over the game: the full map, the
##   phone, a job dialog, the heritage journal, the transit job card, the rail timetable sheet.
## - Focus: with the pad used last, a screen that opened without a focused control gets its first
##   one (phone tabs, the transit card's START, the rail buttons while riding); in play nothing keeps
##   the focus, so A stays ACTION.
## - A pad press a menu took does not also act in the game the same frame (`release_play_actions`).
## - Play: D-pad up the full map, down the job board, right the phone; RB the bus job's DOORS;
##   LB or R3 held looks back while driving.
## - Full map: left stick pans (the stick does not also move the focus), RB/LB zoom, X picks the
##   place under the crosshair and focuses SET ROUTE, Y recentres, D-pad and A for its buttons.
## - Train cab: D-pad up/down or RT/LT the lever notch, Y horn, A held the vigilance handle, X EMG,
##   B leave the cab, View the view.
## - Hot-plug: the last pad unplugged in play pauses the game and hands the hints to the keyboard.
## Pure glue (the composition root's): the rules stay in their modules.

## Stick travel ignored when panning the map (drift): the player's left dead zone plus the drift
## margin (`StickResponse.left_gate`, G-1231; 0.2 by default, the old fixed number).
static func stick_dead() -> float:
	return InputRemap.shared().stick.left_gate()


## Map pan speed: screen heights per second at full stick.
const MAP_PAN := 0.6
## Actions that do something in the game; a pad press a menu took releases them.
const PLAY_ACTIONS: Array[StringName] = [&"player_action", &"player_jump", &"player_hit", &"player_fire", &"player_weapon", &"player_run_toggle", &"drive_exit", &"drive_horn", &"drive_handbrake", &"camera_view", &"driver_view", &"drive_doors", &"look_back"]

var game: Main = null
var tracker: DeviceTracker = DeviceTracker.shared()
var _cross: Control = null
var _hint: Label = null


static func make(main: Main) -> GamepadWiring:
	var g := GamepadWiring.new()
	g.name = "GamepadWiring"
	g.game = main
	return g


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ControlActions.register()
	if not Input.joy_connection_changed.is_connected(_on_joy):
		Input.joy_connection_changed.connect(_on_joy)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy):
		Input.joy_connection_changed.disconnect(_on_joy)


# --- Where things are ---------------------------------------------------------------------------

func _layer() -> MissionsLayer:
	return game.find_child("MissionsLayer", false, false) as MissionsLayer if game != null else null


## The full map when it is open, else null.
func open_map() -> FullMap:
	var layer := _layer()
	if layer != null and layer.full_map != null and layer.full_map.is_open():
		return layer.full_map
	return null


## The rail HUD when it shows, else null.
func rail_hud() -> RailHud:
	if game == null or game.railway == null or game.railway.hud == null or not game.railway.hud.visible:
		return null
	return game.railway.hud


func _transit_card() -> PanelContainer:
	if game == null or game.transit_jobs == null or game.transit_jobs.card == null or not game.transit_jobs.card.is_visible_in_tree():
		return null
	return game.transit_jobs.card


func _playing() -> bool:
	return game != null and game.state == &"play" and not get_tree().paused


## Something sits over the game that the pad's buttons work instead of play.
func overlay_open() -> bool:
	var layer := _layer()
	if open_map() != null or _transit_card() != null:
		return true
	if layer != null and ((layer.phone != null and layer.phone.is_open()) or (layer.hud != null and layer.hud.dialog_open())):
		return true
	var rail := rail_hud()
	return rail != null and rail.sheet.visible


# --- Buttons ------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	tracker.observe(event)
	if game == null:
		return
	var motion := event as InputEventJoypadMotion
	if motion != null:
		# On the map the left stick pans; it must not also hop the focus between the map's buttons.
		if open_map() != null and (motion.axis == JOY_AXIS_LEFT_X or motion.axis == JOY_AXIS_LEFT_Y):
			get_viewport().set_input_as_handled()
		return
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	if not _playing() or overlay_open():
		release_play_actions(event)
	if handle_button(event):
		get_viewport().set_input_as_handled()


## What a pad button does here; true when it was used. Public for tests.
func handle_button(event: InputEvent) -> bool:
	if event is InputEventJoypadButton and event.is_action_pressed(&"ui_cancel") and close_overlay():
		release_play_actions(event)
		return true
	var map := open_map()
	if map != null:
		return map_button(event, map)
	var rail := rail_hud()
	if rail != null and event.is_action_pressed(&"camera_view") and rail.view.is_visible_in_tree():
		rail.view_pressed.emit()
		return true
	if not _playing() or overlay_open():
		return false
	if rail != null and rail.mode == RailHud.CAB:
		return cab_button(event, rail)
	if rail != null and rail.mode == RailHud.RIDE:
		return false  # the D-pad moves the focus between the rail buttons; A presses
	var layer := _layer()
	if layer == null:
		return false
	if event.is_action_pressed(&"pad_map"):
		layer.open_map()
		return true
	if event.is_action_pressed(&"pad_jobs"):
		if layer.hud != null and layer.hud.jobs_button.is_visible_in_tree():
			layer.hud.jobs_button.pressed.emit()
		return true
	if event.is_action_pressed(&"pad_phone"):
		layer.open_phone()
		return true
	if event.is_action_pressed(&"drive_doors") and _doors_shown():
		game.transit_jobs.doors_button.pressed.emit()
		return true
	return false


func _doors_shown() -> bool:
	return game.transit_jobs != null and game.transit_jobs.doors_button != null and game.transit_jobs.doors_button.is_visible_in_tree()


## B: closes the top thing open over the game; false when nothing was (the pause menu and the
## title are `Main.go_back`'s).
func close_overlay() -> bool:
	var layer := _layer()
	if layer != null:
		if layer.close_map():
			return true
		if layer.phone != null and layer.phone.is_open():
			layer.phone.close()
			return true
		if layer.hud != null and layer.hud.dialog_open():
			layer.close_dialog()
			return true
	if game.culture != null and game.culture.close_journal():
		return true
	if _transit_card() != null:
		game.transit_jobs.close_card()
		return true
	var rail := rail_hud()
	if rail != null and rail.sheet.visible:
		rail.sheet.visible = false
		return true
	return false


## The full map's pad buttons (G-724); true when used.
static func map_button(event: InputEvent, map: FullMap) -> bool:
	if event.is_action_pressed(&"map_zoom_in"):
		map.set_zoom(map.zoom - 1)
		return true
	if event.is_action_pressed(&"map_zoom_out"):
		map.set_zoom(map.zoom + 1)
		return true
	if event.is_action_pressed(&"map_pick"):
		map.pick_centre()
		if map.set_route_button.is_visible_in_tree():
			map.set_route_button.grab_focus()
		return true
	if event.is_action_pressed(&"map_recentre"):
		map.recentre()
		return true
	return false


## The train cab's pad buttons (G-726); true when used.
static func cab_button(event: InputEvent, rail: RailHud) -> bool:
	if event.is_action_pressed(&"cab_emergency"):
		rail.emergency_pressed.emit()
		return true
	if event.is_action_pressed(&"cab_leave"):
		if rail.leave.is_visible_in_tree():
			rail.leave_cab_pressed.emit()
		return true
	# The lever, horn and handle are read every frame (`cab_step`): a trigger is no button event.
	return event.is_action_pressed(&"cab_notch_up") or event.is_action_pressed(&"cab_notch_down") or event.is_action_pressed(&"cab_horn") or event.is_action_pressed(&"cab_handle")


## A menu took this press: the game's own reading of the same button must not see it.
static func release_play_actions(event: InputEvent) -> void:
	for a: StringName in PLAY_ACTIONS:
		if InputMap.has_action(a) and event.is_action(a):
			Input.action_release(a)


# --- Every frame --------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if game == null:
		return
	var map := open_map()
	if map != null:
		var s := ControlActions.pad_move()
		if s.length() > stick_dead():
			map.pad_pan(Vector2(s.x, -s.y), dt, MAP_PAN)
	_show_map_aids(map)
	var rail := rail_hud()
	if rail != null and rail.mode == RailHud.CAB and _playing():
		cab_step(rail)
	_focus_step()


func _physics_process(_dt: float) -> void:
	if game == null or game.rig == null:
		return
	var driving := game.play_wiring.driving if game.play_wiring != null else null
	if not (_playing() and driving != null and driving.mode() == &"driving"):
		game.rig.camera.look_back = false
		return
	# The keyboard (V) and pad (LB/R3) held `look_back`, or the touch controls' LOOK button held
	# (the owner's bug report, 1 Dec 2026: there was no touch way to glance back at all).
	var touch_controls := game.play_wiring.controls if game.play_wiring != null else null
	var touch_look := touch_controls != null and touch_controls.look_held()
	game.rig.camera.look_back = Input.is_action_pressed(&"look_back") or touch_look


## The cab's held and trigger controls, read every frame (G-726).
static func cab_step(rail: RailHud) -> void:
	if Input.is_action_just_pressed(&"cab_notch_up"):
		rail.lever.set_notch(rail.lever.notch + 1, true)
	if Input.is_action_just_pressed(&"cab_notch_down"):
		rail.lever.set_notch(rail.lever.notch - 1, true)
	if Input.is_action_just_pressed(&"cab_horn"):
		rail.horn_changed.emit(true)
	if Input.is_action_just_released(&"cab_horn"):
		rail.horn_changed.emit(false)
	if Input.is_action_just_pressed(&"cab_handle"):
		rail.handle.set_held(true)
	if Input.is_action_just_released(&"cab_handle"):
		rail.handle.set_held(false)


## With the pad used last: a screen with nothing focused gets its first control; in play nothing
## keeps the focus (A is ACTION there, not a press of the last button clicked).
func _focus_step() -> void:
	if tracker.current != DeviceTracker.Device.PAD:
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null:
		var target := focus_target()
		if target != null:
			target.grab_focus()
		return
	var rail := rail_hud()
	var riding := rail != null and rail.mode == RailHud.RIDE and rail.is_ancestor_of(owner)
	if _playing() and not overlay_open() and not riding:
		owner.release_focus()


## The control a pad user should be on now, or null.
func focus_target() -> Control:
	var layer := _layer()
	if layer != null and layer.phone != null and layer.phone.is_open():
		return layer.phone.tab_buttons.get(layer.phone.tab, layer.phone.close_button) as Control
	var card := _transit_card()
	if card != null:
		var buttons := _focusable(card)
		return buttons[buttons.size() - 1] if not buttons.is_empty() else null
	var map := open_map()
	if map != null:
		return map.recentre_button
	var rail := rail_hud()
	if rail != null and rail.sheet.visible:
		return rail.close_sheet
	if rail != null and rail.mode == RailHud.RIDE and _playing():
		for b: Button in [rail.drive, rail.step_off, rail.seat, rail.leave, rail.view, rail.timetable]:
			if b.is_visible_in_tree():
				return b
	if game.state == &"paused" and game.pause_menu.is_open() and not overlay_open():
		var items := _focusable(game.pause_menu)
		return items[0] if not items.is_empty() else null
	if game.state == &"title" and game.title.visible:
		var rows := _focusable(game.title)
		return rows[0] if not rows.is_empty() else null
	return null


static func _focusable(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled):
			out.append(c)
	return out


# --- The map's crosshair and hint ----------------------------------------------------------------

func _show_map_aids(map: FullMap) -> void:
	var on := map != null and tracker.current == DeviceTracker.Device.PAD
	if not on:
		if _cross != null:
			_cross.visible = false
			_hint.visible = false
		return
	if _cross == null or _cross.get_parent() != map:
		_make_map_aids(map)
	var r := map.view_rect()
	_cross.visible = true
	_hint.visible = true
	_cross.global_position = r.get_center() - _cross.size * 0.5
	_hint.global_position = Vector2(r.get_center().x - _hint.size.x * 0.5, r.end.y - _hint.size.y - 64.0)


func _make_map_aids(map: FullMap) -> void:
	if _cross != null and is_instance_valid(_cross):
		_cross.queue_free()
		_hint.queue_free()
	_cross = Control.new()
	_cross.name = "PadCrosshair"
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.size = Vector2(36, 36)
	_cross.draw.connect(func() -> void:
		var c := _cross.size * 0.5
		var ink := Color(0.04, 0.05, 0.09, 0.85)
		var amber := Color(1.0, 0.706, 0.0)
		for w: Array in [[ink, 5.0], [amber, 2.5]]:
			_cross.draw_arc(c, 9.0, 0.0, TAU, 24, w[0] as Color, float(w[1]))
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_cross.draw_line(c + d * 12.0, c + d * 17.0, w[0] as Color, float(w[1]))
	)
	map.add_child(_cross)
	_hint = UiTheme.label("", 13, UiTheme.TEXT)
	_hint.name = "PadMapHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.09, 0.9))
	_hint.add_theme_constant_override("outline_size", 6)
	Tr.bind(_hint, "pad.map_hint")
	map.add_child(_hint)


# --- Hot-plug -----------------------------------------------------------------------------------

func _on_joy(_device: int, connected: bool) -> void:
	if connected or not Input.get_connected_joypads().is_empty():
		return
	if tracker.current == DeviceTracker.Device.PAD:
		tracker.use(DeviceTracker.Device.KEYBOARD)
	if game != null and game.state == &"play":
		game.pause()
