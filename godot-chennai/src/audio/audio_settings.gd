class_name AudioSettings
extends RefCounted
## The volume sliders (G-1205; the Kerb Stripe settings' Audio tab): master, music, effects,
## voices and crowd, city ambience and menu sounds, each 0..100 % of the game's own mix. The bus
## layout (`default_bus_layout.tres`) is that mix: Vehicles, World, Ambience and UI, each at the
## level it was tuned to. This adds a Music bus (the loading and opening music, which played on
## UI) and a Voices bus (people's voices, which played on World), each at the level of the bus it
## came from, so the default sounds exactly as before. A slider at 100 % leaves a bus at its tuned
## level; lower is `linear_to_db` below it; 0 is silent (-80 dB). "Sound: Off" (`Sound.enabled`)
## still mutes Master on its own, so the two never fight.
##
## Saved in the save file's own section `chennai-audio-v1` (like `ControlSettings`).

signal changed

const SECTION := "chennai-audio-v1"
const VERSION := 1
## Slider id -> the buses it moves.
const SLIDERS: Dictionary[StringName, Array] = {
	&"master": [&"Master"],
	&"music": [&"Music"],
	&"effects": [&"Vehicles", &"World"],
	&"voices": [&"Voices"],
	&"ambience": [&"Ambience"],
	&"ui": [&"UI"],
}
const ORDER: Array[StringName] = [&"master", &"music", &"effects", &"voices", &"ambience", &"ui"]
## The buses this adds, and the bus whose tuned level each starts from.
const ADDED: Dictionary[StringName, StringName] = {&"Music": &"UI", &"Voices": &"World"}
const SILENT_DB := -80.0

## Slider id -> 0..1.
var levels: Dictionary[StringName, float] = {}
var path: String = SaveStore.DEFAULT_PATH
## Each bus's tuned level (dB), read once from the layout before any slider moved it.
static var _base: Dictionary[StringName, float] = {}
static var _shared: AudioSettings = null


static func shared() -> AudioSettings:
	if _shared == null:
		_shared = AudioSettings.new()
		_shared.load_saved()
	return _shared


static func use_shared(s: AudioSettings) -> void:
	_shared = s


func _init() -> void:
	for id in ORDER:
		levels[id] = 1.0


## Adds Music and Voices when the layout has no such bus, and remembers every bus's tuned level.
static func ensure_buses() -> void:
	for added: StringName in ADDED:
		if AudioServer.get_bus_index(added) < 0:
			var at := AudioServer.bus_count
			AudioServer.add_bus(at)
			AudioServer.set_bus_name(at, added)
			AudioServer.set_bus_send(at, &"Master")
			var from := AudioServer.get_bus_index(ADDED[added])
			AudioServer.set_bus_volume_db(at, AudioServer.get_bus_volume_db(from) if from >= 0 else 0.0)
	for i in AudioServer.bus_count:
		var bus := AudioServer.get_bus_name(i)
		if not _base.has(bus):
			_base[bus] = AudioServer.get_bus_volume_db(i)


func level(id: StringName) -> float:
	return levels.get(id, 1.0)


## 0..100 for the slider.
func percent(id: StringName) -> float:
	return roundf(level(id) * 100.0)


func set_percent(id: StringName, p: float) -> void:
	set_level(id, p / 100.0)


func set_level(id: StringName, v: float) -> void:
	if not SLIDERS.has(id):
		return
	levels[id] = clampf(v, 0.0, 1.0)
	apply()
	save()
	changed.emit()


## The dB a bus is set to for `v` of its tuned level `base`.
static func db_for(base: float, v: float) -> float:
	return SILENT_DB if v <= 0.001 else base + linear_to_db(v)


## Sets every bus from the sliders.
func apply() -> void:
	ensure_buses()
	for id: StringName in SLIDERS:
		for bus: StringName in SLIDERS[id]:
			var i := AudioServer.get_bus_index(bus)
			if i >= 0:
				AudioServer.set_bus_volume_db(i, db_for(float(_base.get(bus, 0.0)), level(id)))


func to_dict() -> Dictionary:
	var d := {"version": VERSION}
	for id in ORDER:
		d[String(id)] = level(id)
	return d


func from_dict(d: Dictionary) -> void:
	for id in ORDER:
		var v: Variant = d.get(String(id), 1.0)
		levels[id] = clampf(float(v) if (v is float or v is int) else 1.0, 0.0, 1.0)


func load_saved() -> void:
	var v: Variant = SaveStore.new(path).read().section(SECTION)
	if v is Dictionary:
		from_dict(v as Dictionary)


func save() -> void:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, to_dict())
	store.write()
