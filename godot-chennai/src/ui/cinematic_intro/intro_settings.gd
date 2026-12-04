class_name IntroSettings
extends RefCounted
## The opening film's one option (decision G-985): the full opening, or the short one (the player
## chose to skip it next time). The short opening is still the loading screen (the logo and the
## real loading steps) and still ends behind the player; it leaves out the crane down the street
## and settles in a second. Saved on a change in its own file, like `MapSettings`.

signal changed

const PATH := "user://intro_settings.cfg"

static var _shared: IntroSettings = null

## True: the full opening. False: the short one.
var full: bool = true
var _path: String


func _init(path: String = PATH) -> void:
	_path = path
	_load()


static func shared() -> IntroSettings:
	if _shared == null:
		_shared = IntroSettings.new()
	return _shared


## Tests give one with their own file (and put the shared one back with `null`).
static func use_shared(s: IntroSettings) -> void:
	_shared = s


func set_full(on: bool) -> void:
	if on == full:
		return
	full = on
	_save()
	changed.emit()


func toggle() -> void:
	set_full(not full)


## The Settings row: "Opening film: Full" / "Opening film: Short".
func label() -> String:
	return Tr.t("set.opening", [&"set.opening.full" if full else &"set.opening.short"])


func _load() -> void:
	var f := ConfigFile.new()
	if f.load(_path) == OK:
		full = bool(f.get_value("intro", "full", true))


func _save() -> void:
	var f := ConfigFile.new()
	f.set_value("intro", "full", full)
	f.save(_path)
