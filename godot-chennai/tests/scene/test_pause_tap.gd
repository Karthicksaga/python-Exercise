extends TestCase
## The owner's bug of 7 Dec 2026 (phone, new build): "the PAUSE button does not work". PAUSE takes
## a finger in the real game (`main.tscn`) through the phone's input path (`Input.parse_input_event`
## with `InputEventScreenTouch` in window pixels, so the engine emulates the mouse as on Android):
## on foot and driving, right- and left-handed, at 915x412, 1830x824, 640x320 and the owner's
## 2460x1080, with and without a notch. Before the tap: PAUSE is inside the safe area, at least 48,
## in its corner (G-1270), and it is the control the pointer finds at its centre (no other
## control that stops the pointer lies over it). The pad's Start and Android's Back pause too.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 180
## Window size and UI size (content scale size; the project's base is 915x412).
const SETUPS: Array[Array] = [
	[Vector2i(915, 412), Vector2i(915, 412)],
	[Vector2i(1830, 824), Vector2i(915, 412)],
	[Vector2i(640, 320), Vector2i(915, 412)],
	[Vector2i(2460, 1080), Vector2i(915, 412)],
]
## A notch on the right of a landscape phone (UI units, left/top/right/bottom), and none.
const NOTCHES: Array[Array] = [[0, 0, 0, 0], [0, 0, 36, 0], [36, 0, 0, 0]]
const SAVE := "user://test-pause-tap.json"

var _old_size: Vector2i
var _old_content: Vector2i
var _old_path: String
var _what: String = ""


func before_each() -> void:
	_old_size = tree.root.size
	_old_content = tree.root.content_scale_size
	_old_path = ControlSettings.shared().path
	ControlSettings.shared().path = SAVE


func _restore() -> void:
	SafeAreaMargin.test_insets = []
	tree.root.size = _old_size
	tree.root.content_scale_size = _old_content
	tree.paused = false
	ControlSettings.shared().set_left_handed(false)
	ControlSettings.shared().path = _old_path
	Sound.suspend()


func _play() -> Main:
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	var loaded := await wait_until(func() -> bool: return main.state in [&"title", &"failed"], LOAD_FRAMES)
	if not assert_true(loaded and main.state == &"title", "the game loaded (state %s)" % main.state):
		return null
	main.play()
	check(await wait_until(func() -> bool: return main.state == &"play", 60 * 20), "the game is in play (%s)" % main.state)
	return main


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _px(ui: Vector2) -> Vector2:
	return tree.root.get_final_transform() * ui


## The window and the notch; every safe-area margin and the HUD lay out again.
func _use(setup: Array, notch: Array) -> void:
	var insets: Array[int] = []
	for v: int in notch:
		insets.append(v)
	SafeAreaMargin.test_insets = insets
	tree.root.size = setup[0] as Vector2i
	tree.root.content_scale_size = setup[1] as Vector2i
	await wait_frames(2)
	tree.root.size_changed.emit()
	await wait_frames(4)
	var ui := tree.root.get_visible_rect().size
	_what = "%s window, UI %dx%d, notch %s, %s-handed" % [setup[0], roundi(ui.x), roundi(ui.y), notch, "left" if ControlSettings.shared().left_handed else "right"]


## Every visible control that stops the pointer at `at` (UI units), drawn over or level with PAUSE.
func _blockers(main: Main, at: Vector2) -> Array[String]:
	var out: Array[String] = []
	var pause := main.pause_menu.pause_button
	for n: Node in main.find_children("*", "Control", true, false):
		var c := n as Control
		if c == pause or not c.is_visible_in_tree() or c.mouse_filter != Control.MOUSE_FILTER_STOP:
			continue
		if not c.get_global_rect().has_point(at):
			continue
		var layer := 0
		var p := c.get_parent()
		while p != null and not (p is CanvasLayer):
			p = p.get_parent()
		if p != null:
			layer = (p as CanvasLayer).layer
		if layer >= main.pause_menu.layer:
			out.append("%s (layer %d)" % [c.get_path(), layer])
	return out


## PAUSE where it belongs, nothing over it, and a finger tap pauses; RESUME for the next check.
func _check_pause(main: Main, mode: String) -> void:
	var what := "%s, %s" % [_what, mode]
	var b := main.pause_menu.pause_button
	check(b.is_visible_in_tree(), "%s: PAUSE shows" % what)
	var r := b.get_global_rect()
	var ui := tree.root.get_visible_rect().size
	var ins := SafeAreaMargin.test_insets
	var safe := Rect2(Vector2(ins[0], ins[1]), ui - Vector2(ins[0] + ins[2], ins[1] + ins[3]))
	check(safe.encloses(r), "%s: PAUSE inside the safe area (%s in %s)" % [what, r, safe])
	check(r.size.x >= 48.0 and r.size.y >= 48.0, "%s: PAUSE at least 48 (%s)" % [what, r.size])
	check(absf(r.end.x - (safe.end.x - ControlsLayout.HUD_GUTTER)) < 0.6 and absf(r.position.y - (safe.position.y + ControlsLayout.HUD_GUTTER)) < 0.6, "%s: PAUSE in the top-right corner (%s)" % [what, r])
	var centre := r.get_center()
	var blockers := _blockers(main, centre)
	check(blockers.is_empty(), "%s: nothing that takes the pointer lies over PAUSE: %s" % [what, blockers])
	var move := InputEventMouseMotion.new()
	move.position = _px(centre)
	_send(move)
	await wait_frames(1)
	var hovered := tree.root.gui_get_hovered_control()
	check(hovered == b, "%s: the pointer at PAUSE's centre finds PAUSE (found %s)" % [what, str(hovered.get_path()) if hovered != null else "nothing"])
	# The finger: down, a few pixels of roll, up.
	var down := InputEventScreenTouch.new()
	down.position = _px(centre)
	down.pressed = true
	_send(down)
	await wait_frames(1)
	var drag := InputEventScreenDrag.new()
	drag.position = _px(centre + Vector2(3, -2))
	drag.relative = drag.position - down.position
	_send(drag)
	await wait_frames(1)
	var up := InputEventScreenTouch.new()
	up.position = drag.position
	up.pressed = false
	_send(up)
	await wait_frames(3)
	check(main.state == &"paused" and main.pause_menu.is_open(), "%s: a finger tap on PAUSE pauses (state %s)" % [what, main.state])
	main.resume()
	await wait_frames(3)
	check(main.state == &"play", "%s: resumed" % what)


func _all_setups(main: Main, mode: String) -> void:
	for left: bool in [false, true]:
		ControlSettings.shared().set_left_handed(left)
		for notch in NOTCHES:
			for setup in SETUPS:
				await _use(setup, notch)
				await _check_pause(main, mode)


func test_a_finger_on_pause_pauses_on_foot_and_driving_on_every_screen() -> bool:
	var main := await _play()
	if main == null:
		_restore()
		return true
	await _all_setups(main, "on foot")
	var p := main.play_wiring
	var d := p.driving
	var v := p.parked.at_spot(&"car-start")
	if check(v != null, "the start's car is parked"):
		d.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.6, 0.0)), v.yaw())
		await wait_physics_frames(1)
		check(d.enter(v), "getting in")
		if check(await wait_until(func() -> bool: return d.mode() == &"driving", 60 * 8), "driving"):
			await _all_setups(main, "driving")
	_restore()
	return true


func test_pad_start_and_android_back_pause_too() -> bool:
	var main := await _play()
	if main == null:
		_restore()
		return true
	await _use(SETUPS[3], NOTCHES[0])
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	_send(start)
	await wait_frames(2)
	var start_up := InputEventJoypadButton.new()
	start_up.button_index = JOY_BUTTON_START
	start_up.pressed = false
	_send(start_up)
	await wait_frames(2)
	check(main.state == &"paused", "the pad's Start pauses (state %s)" % main.state)
	main.resume()
	await wait_frames(3)
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await wait_frames(2)
	check(main.state == &"paused" and main.pause_menu.is_open(), "Android Back pauses (state %s)" % main.state)
	main.resume()
	await wait_frames(2)
	_restore()
	return true
