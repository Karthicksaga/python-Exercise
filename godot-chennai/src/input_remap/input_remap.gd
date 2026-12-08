class_name InputRemap
extends RefCounted
## The player's button layout (decision G-1232): one table of rows per mode (on foot, driving,
## train cab), each row a thing to do with a pad input and a key. Rebinding swaps with the row that
## had the input (the prototype's conflict swap), presets (Default, Southpaw, Racer, Precision) set
## a whole layout, and `apply()` writes the layout into the InputMap for the keyboard and the pad.
## Touch never goes through the InputMap (`TouchControls` tracks fingers itself), so it is never
## affected. The defaults are read from what `ControlActions` and `DriveInput` registered before
## remapping existed, so a fresh profile is exactly the old layout.
##
## Saved in the save file's own section `chennai-input-remap-v1` (like `ControlSettings`), with the
## stick tuning (`StickResponse`) and the button-hint family.
##
## What cannot be rebound, and why (listed in docs/controls.md):
## - Pause (Start, Esc): always there, so a player can never lock themselves out of the menus.
## - Menu accept and back (A/Enter, B/Esc) and the full map's own buttons: menus need fixed keys.
## - Walking keys (W A S D, arrows), steering keys (A D, arrows) and mouse look: one press cannot
##   capture four directions; the sticks themselves can be swapped (Southpaw).
## - The job board key: the game has no keyboard action for it yet (the pad's D-pad down works).

signal changed

const SECTION := "chennai-input-remap-v1"
const VERSION := 1

const FOOT := &"foot"
const DRIVE := &"drive"
const TRAIN := &"train"
const MODES: Array[StringName] = [&"foot", &"drive", &"train"]

const PRESET_DEFAULT := &"default"
const PRESET_SOUTHPAW := &"southpaw"
const PRESET_RACER := &"racer"
const PRESET_PRECISION := &"precision"
const PRESET_CUSTOM := &"custom"
const PRESETS: Array[StringName] = [&"default", &"southpaw", &"racer", &"precision"]

## Button-hint families: follow the pad (Auto) or always one.
const HINTS_AUTO := &"auto"
const HINTS: Array[StringName] = [&"auto", &"xbox", &"playstation", &"keyboard"]

## Stick groups: the InputMap actions a stick row writes.
const STICK_MOVE := &"pad_move"
const STICK_LOOK := &"pad_look"
const STICK_STEER := &"pad_steer"
## Actions read as an analogue amount (a trigger's pull is gas or brake, not a press).
const ANALOG: Array[StringName] = [&"drive_gas", &"drive_brake"]

## Every row: id, mode (its list), label (i18n key), pad and key actions (&"" for none), whether
## the pad side is a stick, and the modes in which its actions are read (conflicts are checked
## there). Map, jobs and phone are listed on foot but work while driving too.
const ROWS := [
	{"id": &"foot_move", "mode": &"foot", "label": "remap.move", "pad": &"pad_move", "key": &"", "stick": true, "live": [&"foot"]},
	{"id": &"foot_look", "mode": &"foot", "label": "remap.look", "pad": &"pad_look", "key": &"", "stick": true, "live": [&"foot"]},
	{"id": &"foot_action", "mode": &"foot", "label": "remap.action", "pad": &"player_action", "key": &"player_action", "stick": false, "live": [&"foot"]},
	{"id": &"foot_jump", "mode": &"foot", "label": "remap.jump", "pad": &"player_jump", "key": &"player_jump", "stick": false, "live": [&"foot"]},
	{"id": &"foot_hit", "mode": &"foot", "label": "remap.hit", "pad": &"player_hit", "key": &"player_hit", "stick": false, "live": [&"foot"]},
	{"id": &"foot_fire", "mode": &"foot", "label": "remap.fire", "pad": &"player_fire", "key": &"player_fire", "stick": false, "live": [&"foot"]},
	{"id": &"foot_weapon", "mode": &"foot", "label": "remap.weapon", "pad": &"player_weapon", "key": &"player_weapon", "stick": false, "live": [&"foot"]},
	{"id": &"foot_run", "mode": &"foot", "label": "remap.run", "pad": &"player_run_toggle", "key": &"player_run", "stick": false, "live": [&"foot"]},
	{"id": &"foot_kick", "mode": &"foot", "label": "remap.kick", "pad": &"player_kick", "key": &"player_kick", "stick": false, "live": [&"foot"]},
	{"id": &"foot_block", "mode": &"foot", "label": "remap.block", "pad": &"player_block", "key": &"player_block", "stick": false, "live": [&"foot"]},
	{"id": &"foot_dodge", "mode": &"foot", "label": "remap.dodge", "pad": &"player_dodge", "key": &"player_dodge", "stick": false, "live": [&"foot"]},
	{"id": &"foot_crouch", "mode": &"foot", "label": "remap.crouch", "pad": &"player_crouch", "key": &"player_crouch", "stick": false, "live": [&"foot"]},
	{"id": &"foot_lock", "mode": &"foot", "label": "remap.lock", "pad": &"player_lock_switch", "key": &"player_lock_switch", "stick": false, "live": [&"foot"]},
	{"id": &"foot_map", "mode": &"foot", "label": "remap.map", "pad": &"pad_map", "key": &"open_map", "stick": false, "live": [&"foot", &"drive"]},
	{"id": &"foot_jobs", "mode": &"foot", "label": "remap.jobs", "pad": &"pad_jobs", "key": &"", "stick": false, "live": [&"foot", &"drive"]},
	{"id": &"foot_phone", "mode": &"foot", "label": "remap.phone", "pad": &"pad_phone", "key": &"open_phone", "stick": false, "live": [&"foot", &"drive"]},
	{"id": &"drive_steer", "mode": &"drive", "label": "remap.steer", "pad": &"pad_steer", "key": &"", "stick": true, "live": [&"drive"]},
	{"id": &"drive_gas", "mode": &"drive", "label": "remap.gas", "pad": &"drive_gas", "key": &"drive_gas", "stick": false, "live": [&"drive"]},
	{"id": &"drive_brake", "mode": &"drive", "label": "remap.brake", "pad": &"drive_brake", "key": &"drive_brake", "stick": false, "live": [&"drive"]},
	{"id": &"drive_handbrake", "mode": &"drive", "label": "remap.handbrake", "pad": &"drive_handbrake", "key": &"drive_handbrake", "stick": false, "live": [&"drive"]},
	{"id": &"drive_horn", "mode": &"drive", "label": "remap.horn", "pad": &"drive_horn", "key": &"drive_horn", "stick": false, "live": [&"drive"]},
	{"id": &"drive_exit", "mode": &"drive", "label": "remap.exit", "pad": &"drive_exit", "key": &"drive_exit", "stick": false, "live": [&"drive"]},
	{"id": &"drive_camera", "mode": &"drive", "label": "remap.camera", "pad": &"camera_view", "key": &"camera_view", "stick": false, "live": [&"drive", &"train"]},
	{"id": &"drive_look_back", "mode": &"drive", "label": "remap.look_back", "pad": &"look_back", "key": &"look_back", "stick": false, "live": [&"drive"]},
	{"id": &"drive_doors", "mode": &"drive", "label": "remap.doors", "pad": &"drive_doors", "key": &"drive_doors", "stick": false, "live": [&"drive"]},
	{"id": &"drive_view", "mode": &"drive", "label": "remap.driver_view", "pad": &"driver_view", "key": &"driver_view", "stick": false, "live": [&"drive"]},
	{"id": &"train_notch_up", "mode": &"train", "label": "remap.notch_up", "pad": &"cab_notch_up", "key": &"cab_notch_up", "stick": false, "live": [&"train"]},
	{"id": &"train_notch_down", "mode": &"train", "label": "remap.notch_down", "pad": &"cab_notch_down", "key": &"cab_notch_down", "stick": false, "live": [&"train"]},
	{"id": &"train_horn", "mode": &"train", "label": "remap.horn", "pad": &"cab_horn", "key": &"cab_horn", "stick": false, "live": [&"train"]},
	{"id": &"train_handle", "mode": &"train", "label": "remap.handle", "pad": &"cab_handle", "key": &"cab_handle", "stick": false, "live": [&"train"]},
	{"id": &"train_emergency", "mode": &"train", "label": "remap.emergency", "pad": &"cab_emergency", "key": &"cab_emergency", "stick": false, "live": [&"train"]},
	{"id": &"train_leave", "mode": &"train", "label": "remap.leave", "pad": &"cab_leave", "key": &"cab_leave", "stick": false, "live": [&"train"]},
]
## Keys no row may take, by mode (Esc pauses; the walking and steering keys), and the pad's Start.
const RESERVED_KEYS := {
	&"foot": [KEY_ESCAPE, KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT],
	&"drive": [KEY_ESCAPE, KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT],
	&"train": [KEY_ESCAPE],
}
const RESERVED_PAD: Array[String] = ["pad:start"]
## The fixed keys a stick row shows (walking and steering; looking is the mouse).
const FIXED_KEYS := {&"foot_move": [KEY_W, KEY_A, KEY_S, KEY_D], &"drive_steer": [KEY_A, KEY_D]}
## The stick each stick row starts on.
const DEFAULT_STICKS := {&"foot_move": "pad:ls", &"foot_look": "pad:rs", &"drive_steer": "pad:ls"}

## Row id -> primary pad id ("" when none).
var pad: Dictionary[StringName, String] = {}
## Row id -> primary key id ("" when none).
var keys: Dictionary[StringName, String] = {}
var stick: StickResponse = StickResponse.new()
var preset: StringName = PRESET_DEFAULT
var hints: StringName = HINTS_AUTO
## Where it is saved; tests give their own.
var path: String = SaveStore.DEFAULT_PATH

static var _shared: InputRemap = null
static var _rows_by_id: Dictionary = {}


func _init() -> void:
	reset_bindings()


## The one profile the game uses, loaded from the save file on first use.
static func shared() -> InputRemap:
	if _shared == null:
		_shared = InputRemap.new()
		_shared.load_saved()
	return _shared


## Forgets the shared profile (tests).
static func reset_shared() -> void:
	_shared = null


# --- The table ---------------------------------------------------------------------------------

static func row(id: StringName) -> Dictionary:
	if _rows_by_id.is_empty():
		for r: Dictionary in ROWS:
			_rows_by_id[r["id"]] = r
	return _rows_by_id.get(id, {}) as Dictionary


static func rows_of(mode: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for r: Dictionary in ROWS:
		if r["mode"] == mode:
			out.append(r["id"] as StringName)
	return out


static func all_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for r: Dictionary in ROWS:
		out.append(r["id"] as StringName)
	return out


static func is_stick_row(id: StringName) -> bool:
	return bool(row(id).get("stick", false))


## The row's key side can be rebound (it has a key action and is not a stick).
static func key_rebindable(id: StringName) -> bool:
	return not is_stick_row(id) and StringName(row(id).get("key", &"")) != &""


static func pad_action(id: StringName) -> StringName:
	return StringName(row(id).get("pad", &""))


static func key_action(id: StringName) -> StringName:
	return StringName(row(id).get("key", &""))


static func live_modes(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for m: StringName in row(id).get("live", []):
		out.append(m)
	return out


## The defaults: [primary, alternatives...] read from what the game registered before remapping.
static func default_pad(id: StringName) -> Array[String]:
	var out: Array[String] = []
	if is_stick_row(id):
		out.append(String(DEFAULT_STICKS.get(id, "")))
		return out
	var action := pad_action(id)
	for table: Dictionary in [ControlActions.BUTTONS, DriveInput.BUTTONS]:
		for b: JoyButton in table.get(action, []):
			out.append(InputIds.pad_button_id(b))
	for table: Dictionary in [ControlActions.TRIGGERS, DriveInput.TRIGGERS]:
		if table.has(action):
			out.append(InputIds.trigger_id(table[action] as JoyAxis))
	return out


static func default_keys(id: StringName) -> Array[String]:
	var out: Array[String] = []
	if not key_rebindable(id):
		return out
	var action := key_action(id)
	for table: Dictionary in [ControlActions.KEYS, DriveInput.KEYS]:
		for k: Key in table.get(action, []):
			out.append(InputIds.key_id(k))
	return out


# --- Bindings ----------------------------------------------------------------------------------

func reset_bindings() -> void:
	pad.clear()
	keys.clear()
	for id in all_ids():
		var p := default_pad(id)
		pad[id] = p[0] if not p.is_empty() else ""
		var k := default_keys(id)
		keys[id] = k[0] if not k.is_empty() else ""


func pad_of(id: StringName) -> String:
	return pad.get(id, "")


func key_of(id: StringName) -> String:
	return keys.get(id, "")


## The default alternatives still free: an alternative stays only while no row read in the same
## mode has it as its own input (LB stays LOOK BACK's with R3 too, until R3 is given to something).
func alternatives(id: StringName, on_pad: bool) -> Array[String]:
	var defaults := default_pad(id) if on_pad else default_keys(id)
	var out: Array[String] = []
	for i in range(1, defaults.size()):
		var alt := defaults[i]
		if alt == (pad_of(id) if on_pad else key_of(id)):
			continue
		if holder(alt, id) == &"" and not reserved(alt, id):
			out.append(alt)
	return out


## Every input a row has now: its own and its free alternatives.
func inputs(id: StringName, on_pad: bool) -> Array[String]:
	var out: Array[String] = []
	var own := pad_of(id) if on_pad else key_of(id)
	if own != "":
		out.append(own)
	out.append_array(alternatives(id, on_pad))
	return out


static func _share_mode(a: StringName, b: StringName) -> bool:
	for m in live_modes(a):
		if live_modes(b).has(m):
			return true
	return false


## The row (other than `id`) read in the same mode that has `input` as its own, or &"".
func holder(input: String, id: StringName) -> StringName:
	if input == "":
		return &""
	var on_pad := InputIds.is_pad(input)
	for other in all_ids():
		if other == id or not _share_mode(id, other):
			continue
		if (pad_of(other) if on_pad else key_of(other)) == input:
			return other
	return &""


## `input` is kept for pause or walking in a mode where `id` is read.
static func reserved(input: String, id: StringName) -> bool:
	if RESERVED_PAD.has(input):
		return true
	if not InputIds.is_key(input):
		return false
	var code := InputIds.keycode(input)
	for m in live_modes(id):
		for k: Key in RESERVED_KEYS.get(m, []):
			if k == code:
				return true
	return false


## Gives `input` to row `id`. The row that had it takes the row's old input (swap); if that
## would clash again, it is left without one. Returns {ok, reason, swapped, cleared}; reasons:
## "unknown", "fixed" (a side that cannot be rebound), "kind" (a stick for a button or the other
## way round), "reserved" (pause or walking keys).
func assign(id: StringName, input: String) -> Dictionary:
	var result := {"ok": false, "reason": "", "swapped": &"", "cleared": &""}
	if row(id).is_empty() or not InputIds.valid(input):
		result["reason"] = "unknown"
		return result
	var on_pad := InputIds.is_pad(input)
	if not on_pad and not key_rebindable(id):
		result["reason"] = "fixed"
		return result
	if on_pad and InputIds.is_stick(input) != is_stick_row(id):
		result["reason"] = "kind"
		return result
	if reserved(input, id):
		result["reason"] = "reserved"
		return result
	var table := pad if on_pad else keys
	var old: String = table.get(id, "")
	if old != input:
		var other := holder(input, id)
		table[id] = input
		if other != &"":
			table[other] = old
			result["swapped"] = other
			if old != "" and (holder(old, other) != &"" or reserved(old, other)):
				table[other] = ""
				result["cleared"] = other
		preset = PRESET_CUSTOM
		changed.emit()
	result["ok"] = true
	return result


## A whole layout: the bindings and the stick tuning of a preset (the trigger, the rumble and the
## hint family are the player's and stay).
func apply_preset(which: StringName) -> void:
	reset_bindings()
	var trigger := stick.trigger_threshold
	var rumble := stick.rumble
	stick.reset()
	stick.trigger_threshold = trigger
	stick.rumble = rumble
	match which:
		PRESET_SOUTHPAW:
			pad[&"foot_move"] = "pad:rs"
			pad[&"foot_look"] = "pad:ls"
			pad[&"drive_steer"] = "pad:rs"
		PRESET_RACER:
			pad[&"drive_handbrake"] = "pad:b"
			pad[&"drive_exit"] = "pad:y"
			pad[&"drive_horn"] = "pad:x"
			stick.curve = StickResponse.CurveKind.DYNAMIC
		PRESET_PRECISION:
			stick.left_dead = 0.08
			stick.right_dead = 0.06
			stick.look_h = 0.6
			stick.look_v = 0.55
			stick.curve = StickResponse.CurveKind.PRECISE
	preset = which if PRESETS.has(which) else PRESET_DEFAULT
	changed.emit()


## A tuning value changed by the player: no preset matches any more.
func tuned() -> void:
	preset = PRESET_CUSTOM
	changed.emit()


func set_hints(h: StringName) -> void:
	hints = h if HINTS.has(h) else HINTS_AUTO
	changed.emit()


## Rows read in the same mode that share an input (none after `assign`; tests and loading check).
func conflicts() -> Array[String]:
	var out: Array[String] = []
	var ids := all_ids()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if not _share_mode(ids[i], ids[j]):
				continue
			for on_pad: bool in [true, false]:
				var a := pad_of(ids[i]) if on_pad else key_of(ids[i])
				if a != "" and a == (pad_of(ids[j]) if on_pad else key_of(ids[j])):
					out.append("%s/%s: %s" % [ids[i], ids[j], a])
	return out


# --- The InputMap ------------------------------------------------------------------------------

## Writes every row into the InputMap: each row's pad events (buttons, triggers, stick axes) and
## key events replace the ones it had; other events (menus, touch emulation) are left alone.
func apply() -> void:
	for id in all_ids():
		if is_stick_row(id):
			_apply_stick(pad_action(id), pad_of(id))
			continue
		var pa := pad_action(id)
		if pa != &"":
			_ensure(pa)
			_erase(pa, true)
			var has_trigger := false
			for input in inputs(id, true):
				has_trigger = has_trigger or InputIds.is_trigger(input)
				for e in InputIds.events(input):
					InputMap.action_add_event(pa, e)
			if has_trigger:
				InputMap.action_set_deadzone(pa, stick.trigger_threshold if ANALOG.has(pa) else stick.trigger_press())
		var ka := key_action(id)
		if key_rebindable(id):
			_ensure(ka)
			_erase(ka, false)
			for input in inputs(id, false):
				for e in InputIds.events(input):
					InputMap.action_add_event(ka, e)


static func _ensure(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


## Removes the action's pad events (`on_pad`) or its key events.
static func _erase(action: StringName, on_pad: bool) -> void:
	for e in InputMap.action_get_events(action):
		var is_pad_event := e is InputEventJoypadButton or e is InputEventJoypadMotion
		if (on_pad and is_pad_event) or (not on_pad and e is InputEventKey):
			InputMap.action_erase_event(action, e)


## The four (or two) actions of a stick group on the axes of `stick_id`.
static func _apply_stick(group: StringName, stick_id: String) -> void:
	var axes: Array = InputIds.PAD_STICKS.get(stick_id, InputIds.PAD_STICKS["pad:ls"]) as Array
	var x := axes[0] as JoyAxis
	var y := axes[1] as JoyAxis
	var parts: Array = []
	match group:
		STICK_MOVE:
			parts = [[&"pad_move_left", x, -1.0], [&"pad_move_right", x, 1.0], [&"pad_move_forward", y, -1.0], [&"pad_move_back", y, 1.0]]
		STICK_LOOK:
			parts = [[&"pad_look_left", x, -1.0], [&"pad_look_right", x, 1.0], [&"pad_look_up", y, -1.0], [&"pad_look_down", y, 1.0]]
		STICK_STEER:
			parts = [[&"pad_steer_left", x, -1.0], [&"pad_steer_right", x, 1.0]]
	for part: Array in parts:
		var action := part[0] as StringName
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.0)
		_erase(action, true)
		var m := InputEventJoypadMotion.new()
		m.axis = part[1] as JoyAxis
		m.axis_value = float(part[2])
		InputMap.action_add_event(action, m)


# --- Saving ------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var p := {}
	var k := {}
	for id in all_ids():
		p[String(id)] = pad_of(id)
		k[String(id)] = key_of(id)
	return {"version": VERSION, "preset": String(preset), "pad": p, "keys": k, "tuning": stick.to_dict(), "hints": String(hints)}


## Reads a saved profile: unknown rows and inputs are skipped, a row not saved keeps its default,
## and any clash left (a newer default meeting an old save) is resolved by clearing the later row.
func from_dict(d: Dictionary) -> void:
	reset_bindings()
	for side: String in ["pad", "keys"]:
		var saved: Variant = d.get(side, {})
		if not (saved is Dictionary):
			continue
		var table := pad if side == "pad" else keys
		for k: Variant in saved as Dictionary:
			var id := StringName(str(k))
			var v: Variant = (saved as Dictionary)[k]
			if row(id).is_empty() or not (v is String):
				continue
			var input := String(v)
			if input == "":
				if side == "pad" or key_rebindable(id):
					table[id] = ""
				continue
			if not InputIds.valid(input) or InputIds.is_pad(input) != (side == "pad"):
				continue
			if side == "keys" and not key_rebindable(id):
				continue
			if side == "pad" and InputIds.is_stick(input) != is_stick_row(id):
				continue
			if reserved(input, id):
				continue
			table[id] = input
	for c in conflicts():
		var later := StringName(c.split(":")[0].split("/")[1])
		var input := c.split(": ")[1]
		if pad_of(later) == input:
			pad[later] = ""
		elif key_of(later) == input:
			keys[later] = ""
	var t: Variant = d.get("tuning", {})
	stick.from_dict(t as Dictionary if t is Dictionary else {})
	var pr := StringName(str(d.get("preset", "default")))
	preset = pr if (PRESETS.has(pr) or pr == PRESET_CUSTOM) else PRESET_DEFAULT
	var h := StringName(str(d.get("hints", "auto")))
	hints = h if HINTS.has(h) else HINTS_AUTO
	changed.emit()


func load_saved() -> void:
	var v: Variant = SaveStore.new(path).read().section(SECTION)
	if v is Dictionary:
		from_dict(v as Dictionary)


func save() -> void:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, to_dict())
	store.write()
