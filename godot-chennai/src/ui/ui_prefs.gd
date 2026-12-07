class_name UiPrefs
extends RefCounted
## The screen's own choices (G-1208; the Kerb Stripe settings): the HUD scale (the whole interface,
## `Window.content_scale_factor`), reduced motion (Auto follows the platform's flag), and on a
## desktop the window mode and VSync. Saved in the save file's section `chennai-ui-v1`; `apply`
## puts them on the running window (the composition root calls it once at start).

signal changed

const SECTION := "chennai-ui-v1"
const VERSION := 1
const SCALE_MIN := 0.8
const SCALE_MAX := 1.1
## Reduced motion: Auto (the platform's flag), Off, On.
const MOTION_AUTO := 0
const MOTION_OFF := 1
const MOTION_ON := 2
## Window modes, in the order of the Display row: Windowed, Borderless (fullscreen), Fullscreen
## (exclusive).
const WINDOW_MODES: Array[int] = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

var hud_scale: float = 1.0
var motion: int = MOTION_AUTO
## Index in `WINDOW_MODES`; -1: leave the window as the project starts it.
var window_mode: int = -1
var vsync: bool = true
var path: String = SaveStore.DEFAULT_PATH

static var _shared: UiPrefs = null


static func shared() -> UiPrefs:
	if _shared == null:
		_shared = UiPrefs.new()
		_shared.load_saved()
	return _shared


static func use_shared(p: UiPrefs) -> void:
	_shared = p


## Whether motion is reduced: the player's choice, or the platform's flag on Auto (Godot answers 1,
## 0 or -1 when it cannot say; only 1 turns the motion off).
func reduces_motion() -> bool:
	if motion == MOTION_ON:
		return true
	if motion == MOTION_OFF:
		return false
	return DisplayServer.accessibility_should_reduce_animation() == 1


## A desktop window (not a phone, not the web, not a headless run): the Display and VSync rows.
static func is_desktop() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web") and DisplayServer.get_name() != "headless"


static func is_phone() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")


func set_hud_scale(v: float) -> void:
	hud_scale = clampf(v, SCALE_MIN, SCALE_MAX)
	_commit()


func set_motion(m: int) -> void:
	motion = clampi(m, MOTION_AUTO, MOTION_ON)
	_commit()


func set_window_mode(i: int) -> void:
	window_mode = clampi(i, 0, WINDOW_MODES.size() - 1)
	_commit()


func set_vsync(on: bool) -> void:
	vsync = on
	_commit()


## The window mode in use, as an index of `WINDOW_MODES` (windowed when it is none of them).
func current_window_mode() -> int:
	if window_mode >= 0:
		return window_mode
	var i := WINDOW_MODES.find(DisplayServer.window_get_mode()) if is_desktop() else 0
	return maxi(0, i)


## Puts the choices on `window` (the root): the scale always, the window mode and VSync on a desktop.
func apply(window: Window) -> void:
	if window != null:
		var applied_scale := hud_scale
		if is_phone():
			var base_w := window.get_visible_rect().size.x * maxf(window.content_scale_factor, 0.5)
			if base_w > 1.0:
				var max_safe := base_w / (ControlsLayout.COLUMN_ROOM + 260.0)
				applied_scale = clampf(minf(hud_scale, max_safe), SCALE_MIN, SCALE_MAX)
		window.content_scale_factor = applied_scale
	if not is_desktop():
		return
	if window_mode >= 0 and DisplayServer.window_get_mode() != WINDOW_MODES[window_mode]:
		DisplayServer.window_set_mode(WINDOW_MODES[window_mode])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


func to_dict() -> Dictionary:
	return {"version": VERSION, "hud_scale": hud_scale, "motion": motion, "window_mode": window_mode, "vsync": vsync}


func from_dict(d: Dictionary) -> void:
	var s: Variant = d.get("hud_scale", 1.0)
	hud_scale = clampf(float(s) if (s is float or s is int) else 1.0, SCALE_MIN, SCALE_MAX)
	var m: Variant = d.get("motion", MOTION_AUTO)
	motion = clampi(int(m) if (m is float or m is int) else MOTION_AUTO, MOTION_AUTO, MOTION_ON)
	var w: Variant = d.get("window_mode", -1)
	window_mode = clampi(int(w) if (w is float or w is int) else -1, -1, WINDOW_MODES.size() - 1)
	var v: Variant = d.get("vsync", true)
	vsync = v if v is bool else true


func load_saved() -> void:
	var v: Variant = SaveStore.new(path).read().section(SECTION)
	if v is Dictionary:
		from_dict(v as Dictionary)


func save() -> void:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, to_dict())
	store.write()


func _commit() -> void:
	save()
	changed.emit()
