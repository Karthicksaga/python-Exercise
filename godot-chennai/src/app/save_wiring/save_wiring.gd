class_name SaveWiring
extends Node
## Save slots in the running game (G-1163): gives `SaveSlots` what it needs from the game and
## starts the autosaves. Added by the missions layer in the game only (tests and tools that build a
## layer without the composition root get no autosaves).
##
## - `SaveSlots.live_state`: the session composed into its store (no file write) and the place name
##   where the player stands (`TitlePlace`, names from the world's data only).
## - `SaveSlots.capture`: the last game frame (`SaveThumbnail`); while the game is paused, the frame
##   kept when the pause began (so SAVE from the pause menu does not photograph the menu).
## - Autosave after every job (and story or stage result), on leaving a vehicle (at most once per
##   `VEHICLE_GAP` game seconds), and when UI-4's respawn calls `SaveStore.autosave("respawn")`.
## - The old single save is copied into slot 1 once (`SaveSlots.migrate`).

## Least game time between two autosaves for leaving a vehicle (hopping on and off a bike is common).
const VEHICLE_GAP := 30.0

var layer: MissionsLayer
var _driving: Driving = null
var _last_mode: StringName = &"foot"
var _last_vehicle_save := -INF
var _paused_frame: Variant = null
var _state: StringName = &""
var _look := 0.0


static func attach(missions: MissionsLayer) -> SaveWiring:
	var w := SaveWiring.new()
	w.name = "SaveWiring"
	w.layer = missions
	missions.add_child(w)
	return w


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	SaveSlots.live_state = _live_state
	SaveSlots.capture = _capture
	SaveSlots.new().migrate()
	if layer.session != null:
		layer.session.result.connect(func(_t: String, _m: String, _b: bool) -> void: SaveStore.autosave("job"))
		layer.session.stage_result.connect(func(_t: String, _md: String, _g: Array, _p: int, _r: bool) -> void: SaveStore.autosave("mission"))
	var main := layer.get_parent()
	if main != null and main.has_signal(&"state_changed"):
		main.connect(&"state_changed", _on_state)


func _exit_tree() -> void:
	SaveSlots.wait_idle()
	if SaveSlots.live_state == Callable(self, &"_live_state"):
		SaveSlots.live_state = Callable()
	if SaveSlots.capture == Callable(self, &"_capture"):
		SaveSlots.capture = Callable()


func _process(dt: float) -> void:
	# `Driving` may join after the layer (Integration adds it); look for it now and then.
	if _driving == null or not is_instance_valid(_driving):
		_look += dt
		if _look >= 1.0 and layer.driving != null:
			_look = 0.0
			_driving = layer.driving
			_driving.mode_changed.connect(_on_mode)
			_last_mode = _driving.mode()


func _on_mode(mode: StringName) -> void:
	var was := _last_mode
	_last_mode = mode
	if mode != &"foot" or was == &"foot":
		return
	var now := GameLoop.game_seconds
	if now - _last_vehicle_save < VEHICLE_GAP:
		return
	_last_vehicle_save = now
	SaveStore.autosave("vehicle")


func _on_state(s: StringName) -> void:
	var was := _state
	_state = s
	if s == &"paused" and was != &"paused":
		# The frame drawn before the pause menu opened (G-1163): SAVE from the menu uses it.
		_paused_frame = null
		var keep := func(frame: Variant) -> void:
			if _state == &"paused":
				_paused_frame = frame
		# Calm: the game is paused, a synchronous read may wait for the GPU here.
		SaveThumbnail.capture(get_viewport(), keep, true)
	elif s != &"paused":
		_paused_frame = null


func _live_state() -> Dictionary:
	var out := {"own": {}, "place": ""}
	if layer.session == null:
		return out
	layer.session.compose(GameLoop.clock.hour)
	out["own"] = layer.session.store.own_sections()
	out["place"] = _place()
	return out


func _place() -> String:
	if layer.world == null or layer.world.source == null or layer.rig == null:
		return ""
	var st := layer.status()
	return TitlePlace.name_at(layer.world.source, Vector2(st.x, st.z))


func _capture(done: Callable) -> void:
	if _state == &"paused" and _paused_frame != null:
		done.call(_paused_frame)
		return
	SaveThumbnail.capture(get_viewport(), done)
