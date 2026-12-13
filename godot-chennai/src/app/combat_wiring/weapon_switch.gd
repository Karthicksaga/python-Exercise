class_name WeaponSwitch
extends Node
## Switching weapons the GTA way (13 Dec 2026, the owner: "holding and switching guns similar to the
## GTA style"). The input side of `WeaponWheel` (rules) and `WeaponWheelView` (picture):
##
## - **Desktop:** the mouse wheel steps through the weapons on foot (Ctrl + wheel still zooms the
##   camera); number keys 0-6 pick a slot (0 hands free; again steps within the slot); Tab held
##   opens the wheel, the mouse points at a sector and letting go takes it out; Q taps to the next
##   (held, it opens the wheel too); L reloads.
## - **Phone:** a tap on the weapon pill steps to the next weapon; held `WeaponWheel.HOLD_TIME` it
##   opens the wheel and the finger, still down, slides onto a sector; lifting it takes that one.
## - **Pad:** Y taps to the next; held, the wheel, the right stick points, letting go takes it.
## While the wheel is open the game runs at `WeaponWheel.TIME_SCALE` (real time counts the hold);
## the scale found is put back unless someone else changed it meanwhile (as `HitStop` does).

## What the wheel opened from: nothing, the touch pill, a key (Tab or Q) or the pad's Y.
enum Source { NONE, TOUCH, KEY, PAD }

var arms: ArmsWiring
var controls: TouchControls
var view: WeaponWheelView
## (id: String) -> void: takes `id` out ("" hands free) with its sound and note (`CombatWiring`).
var draw_to: Callable = Callable()
## Desktop only (the mouse wheel and the keys); tests may turn it on.
var desktop: bool = OS.has_feature("pc")
## On foot in play now (the wiring sets it each step).
var on_foot: bool = false

var source: Source = Source.NONE
var _tap := false
var _by_tab := false
## () -> bool: a list, the phone or a dialog has the mouse wheel now.
var blocked: Callable = Callable()
var _q_down_ms := -1
var _q_pad := false
var _base_scale := 1.0
var _set_scale := 1.0
## Opened (tests and the screenshot tool).
var opened_count: int = 0


static func make(a: ArmsWiring, touch: TouchControls, wheel: WeaponWheelView, draw: Callable) -> WeaponSwitch:
	var s := WeaponSwitch.new()
	s.name = "WeaponSwitch"
	s.arms = a
	s.controls = touch
	s.view = wheel
	s.draw_to = draw
	s.process_mode = Node.PROCESS_MODE_ALWAYS
	return s


func is_open() -> bool:
	return source != Source.NONE


## A tap of Q or the pad's Y let go before the wheel opened: the next weapon (once).
func consume_tap() -> bool:
	var out := _tap
	_tap = false
	return out


## One step of play (`CombatWiring`, before the weapon button is read). `reads`: the keyboard and
## pad are read this step.
func step(foot: bool, reads: bool) -> void:
	on_foot = foot
	if not foot or arms.drawable().is_empty():
		_q_down_ms = -1
		if is_open():
			close(false)
		return
	var now := Time.get_ticks_msec()
	if reads:
		for slot in WeaponWheel.SLOT_COUNT:
			if Input.is_action_just_pressed(StringName("weapon_slot_%d" % slot)):
				_take(arms.draw_slot_peek(slot))
		if Input.is_action_just_pressed(&"weapon_reload"):
			arms.combat.arsenal.reload()
		if Input.is_action_just_pressed(&"player_weapon"):
			_q_down_ms = now
			_q_pad = _pad_pressed()
		if _q_down_ms >= 0 and not Input.is_action_pressed(&"player_weapon"):
			if source == Source.KEY or source == Source.PAD:
				close(true)
			else:
				_tap = true
			_q_down_ms = -1
		elif _q_down_ms >= 0 and not is_open() and float(now - _q_down_ms) / 1000.0 >= WeaponWheel.HOLD_TIME:
			open(Source.PAD if _q_pad else Source.KEY)
		if Input.is_action_just_pressed(&"weapon_wheel") and not is_open():
			open(Source.KEY)
			_by_tab = true
		elif _by_tab and source == Source.KEY and not Input.is_action_pressed(&"weapon_wheel"):
			close(true)
	if controls != null:
		if not is_open() and controls.weapon_held_for() >= WeaponWheel.HOLD_TIME:
			open(Source.TOUCH)
		if controls.consume_wheel_release() and source == Source.TOUCH:
			close(true)
	if is_open():
		_point()


func _pad_pressed() -> bool:
	for e: InputEvent in InputMap.action_get_events(&"player_weapon"):
		if e is InputEventJoypadButton and Input.is_joy_button_pressed(0, (e as InputEventJoypadButton).button_index):
			return true
	return false


## Opens the wheel on what is out now and slows the game.
func open(from: Source) -> void:
	if is_open():
		return
	source = from
	opened_count += 1
	if controls != null:
		controls.weapon_wheel_on = from == Source.TOUCH
	var list := arms.wheel_entries()
	view.open(list, list.find(arms.drawn))
	_light(list.find(arms.drawn))
	if Engine.time_scale > 0.0:
		_base_scale = Engine.time_scale
		_set_scale = _base_scale * WeaponWheel.TIME_SCALE
		Engine.time_scale = _set_scale


## Closes the wheel; `take`: the lit sector comes out.
func close(take: bool) -> void:
	if not is_open():
		return
	var pick := view.lit
	var list := view.entries
	source = Source.NONE
	_by_tab = false
	if controls != null:
		controls.weapon_wheel_on = false
	view.close()
	if is_equal_approx(Engine.time_scale, _set_scale):
		Engine.time_scale = _base_scale
	if take and pick >= 0 and pick < list.size() and list[pick] != arms.drawn:
		_take(list[pick])


## The sector under the pointer: the finger, the right stick or the mouse.
func _point() -> void:
	var centre := view.centre()
	var at := Vector2.INF
	match source:
		Source.TOUCH:
			at = controls.weapon_point
		Source.PAD:
			var stick := ControlActions.pad_look()
			if stick.length() > 0.5:
				at = centre + stick.normalized() * view.radius()
		Source.KEY:
			at = get_viewport().get_mouse_position() if get_viewport() != null else Vector2.INF
	if at == Vector2.INF:
		return
	var i := WeaponWheel.sector_at(at - centre, view.radius(), view.entries.size())
	if i >= 0:
		_light(i)


## Points the wheel at sector `i` (tests, the pointer).
func point_at(i: int) -> void:
	_light(i)


func _light(i: int) -> void:
	if i < 0 or i >= view.entries.size():
		view.set_lit(-1, "", "")
		return
	var id := view.entries[i]
	var a := arms.combat.arsenal
	var detail := Tr.t("toast.drawn_rounds", [a.ammo_of(id)]) if Weapons.is_gun(id) else (Tr.t("wheel.hands_free") if id == "" else Tr.t("toast.drawn_melee"))
	view.set_lit(i, ArmsWiring.label(id), detail)


func _take(id: String) -> void:
	if draw_to.is_valid():
		draw_to.call(id)
	else:
		arms.draw_to(id)


## The mouse wheel on foot steps through the weapons (Ctrl + wheel is left for the camera's zoom).
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or not desktop or not on_foot or mb.ctrl_pressed or get_tree().paused:
		return
	if blocked.is_valid() and bool(blocked.call()):
		return
	if mb.button_index != MOUSE_BUTTON_WHEEL_UP and mb.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return
	if arms.drawable().is_empty():
		return
	var list: Array[String] = [""]
	list.append_array(arms.drawable())
	if is_open():
		var i := WeaponWheel.step(view.entries, view.entries[maxi(0, view.lit)], 1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		_light(view.entries.find(i))
	else:
		_take(WeaponWheel.step(list, arms.drawn, 1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	close(false)
