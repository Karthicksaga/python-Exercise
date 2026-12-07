class_name ControlsGuide
extends RefCounted
## The one data source for "what do the controls do": rows of [control, what it does] for the
## active scheme and device (decision G-179). The pause menu and the title's CONTROLS page both
## read it, so they cannot disagree with the game. Pad and keyboard rows are built from the player's
## live layout (`InputRemap`, G-1232) in the hint family in use (G-1233). Pure data.
##
##     for row in ControlsGuide.rows(ControlsGuide.ON_FOOT, DeviceTracker.Device.PAD):
##         label.text = "%s: %s" % [row[0], row[1]]

const ON_FOOT := &"foot"
const DRIVING := &"driving"
const TRAIN := &"train"

## [layout row, what it does on a pad, what it does on the keyboard] per mode, in the order shown.
const PAD_ROWS := {
	&"foot": [
		[&"foot_move", "guide.foot.walk_run", "guide.walk"], [&"foot_look", "guide.look", "guide.look"],
		[&"foot_action", "guide.action_pad", "guide.action_pad"], [&"foot_jump", "guide.jump", "guide.jump"],
		[&"foot_hit", "guide.hit", "guide.hit"], [&"foot_fire", "guide.fire", "guide.fire"],
		[&"foot_weapon", "guide.weapon", "guide.weapon"], [&"foot_run", "guide.run_toggle", "guide.run"],
		[&"foot_kick", "remap.kick", "remap.kick"], [&"foot_block", "remap.block", "remap.block"],
		[&"foot_dodge", "remap.dodge", "remap.dodge"], [&"foot_crouch", "remap.crouch", "remap.crouch"],
		[&"foot_lock", "remap.lock", "remap.lock"], [&"foot_map", "guide.map", "guide.map"],
		[&"foot_jobs", "guide.jobs_board", "guide.jobs_board"], [&"foot_phone", "guide.phone", "guide.phone"],
	],
	&"driving": [
		[&"drive_steer", "guide.steer", "guide.steer"], [&"drive_gas", "guide.gas", "guide.gas"],
		[&"drive_brake", "guide.brake_reverse", "guide.brake_reverse"], [&"drive_horn", "guide.horn_pad", "guide.horn"],
		[&"drive_exit", "guide.get_out", "guide.get_out"], [&"drive_handbrake", "guide.handbrake", "guide.handbrake"],
		[&"drive_camera", "guide.camera", "guide.camera"], [&"drive_look_back", "guide.look_back", "guide.look_back"],
		[&"drive_doors", "guide.doors", "guide.doors"], [&"drive_view", "remap.driver_view", "remap.driver_view"],
	],
	&"train": [
		[&"train_notch_up", "remap.notch_up", "remap.notch_up"], [&"train_notch_down", "remap.notch_down", "remap.notch_down"],
		[&"train_horn", "remap.horn", "remap.horn"], [&"train_handle", "remap.handle", "remap.handle"],
		[&"train_emergency", "remap.emergency", "remap.emergency"], [&"train_leave", "remap.leave", "remap.leave"],
	],
}
## D-pad arrows for the guide's "D-pad ↑".
const DPAD_ARROWS := {"pad:up": "↑", "pad:down": "↓", "pad:left": "←", "pad:right": "→"}
## PlayStation-style face buttons and the two small buttons, by name (G-1233).
const PAD_NAMES := {"pad:a": "guide.pad.cross", "pad:b": "guide.pad.circle", "pad:x": "guide.pad.square", "pad:y": "guide.pad.triangle"}


## Rows (Array of two-String Arrays) for `mode` (ON_FOOT or DRIVING) on `device`.
static func rows(mode: StringName, device: DeviceTracker.Device = DeviceTracker.Device.TOUCH, settings: ControlSettings = null) -> Array[PackedStringArray]:
	var s := settings if settings != null else ControlSettings.shared()
	var left: StringName = &"guide.side.right" if s.left_handed else &"guide.side.left"
	var right: StringName = &"guide.side.left" if s.left_handed else &"guide.side.right"
	var out: Array[PackedStringArray] = []
	if mode == TRAIN:
		return live_rows(mode, device) if device != DeviceTracker.Device.TOUCH else out
	if mode == ON_FOOT:
		match device:
			DeviceTracker.Device.PAD, DeviceTracker.Device.KEYBOARD:
				return live_rows(mode, device)
			_:
				out.append(PackedStringArray([Tr.t("guide.touch_side", [left]), Tr.t("guide.stick_appears" if not s.run_toggle else "guide.stick_appears_toggle")]))
				out.append(PackedStringArray([Tr.t("guide.drag_side", [right]), Tr.t("guide.look")]))
				out.append(PackedStringArray([Tr.t("guide.big_button"), Tr.t("guide.action_touch")]))
				out.append(PackedStringArray([Tr.t("guide.small_button"), Tr.t("guide.jump")]))
	else:
		match device:
			DeviceTracker.Device.PAD, DeviceTracker.Device.KEYBOARD:
				return live_rows(mode, device)
			_:
				out.append(PackedStringArray([Tr.t("guide.slide_side", [left]), Tr.t("guide.steer_touch")]))
				out.append(PackedStringArray([Tr.t("ctl.gas"), Tr.t("guide.accelerate")]))
				out.append(PackedStringArray([Tr.t("ctl.brake"), Tr.t("guide.brake_reverse")]))
				out.append(PackedStringArray([Tr.t("ctl.horn"), Tr.t("guide.horn_touch")]))
				out.append(PackedStringArray([Tr.t("ctl.exit"), Tr.t("guide.exit_stopped")]))
	return out

## Pad or keyboard rows for `mode` from the live layout, in the family in use: each bound row,
## then pause. Rows with nothing bound (kick on a pad by default) are left out.
static func live_rows(mode: StringName, device: DeviceTracker.Device, remap: InputRemap = null) -> Array[PackedStringArray]:
	var r := remap if remap != null else InputRemap.shared()
	var fam := DeviceTracker.shared().family(device)
	var keyboard := fam == InputIds.Family.KEYBOARD
	var out: Array[PackedStringArray] = []
	for entry: Array in PAD_ROWS.get(mode, []):
		var id := entry[0] as StringName
		var what := Tr.t(String(entry[2] if keyboard else entry[1]))
		var control := key_label(r, id) if keyboard else pad_label(r.pad_of(id), fam)
		if control != "":
			out.append(PackedStringArray([control, what]))
	if mode != TRAIN:
		out.append(PackedStringArray([key_label_of(InputIds.key_id(KEY_ESCAPE)) if keyboard else pad_label("pad:start", fam), Tr.t("guide.pause")]))
	return out


## A pad input as the guide names it: "A", "RB", "Left stick", "D-pad ↑", "Start" (Xbox-style), or
## "Cross", "R1" (PlayStation-style).
static func pad_label(id: String, fam: InputIds.Family) -> String:
	match id:
		"":
			return ""
		"pad:ls":
			return Tr.t("guide.stick.left")
		"pad:rs":
			return Tr.t("guide.stick.right")
		"pad:start":
			return Tr.t("guide.pad.start")
		"pad:view":
			return Tr.t("guide.pad.select" if fam == InputIds.Family.PLAYSTATION else "guide.pad.view")
	if DPAD_ARROWS.has(id):
		return Tr.t("guide.dpad", [String(DPAD_ARROWS[id])])
	if fam == InputIds.Family.PLAYSTATION and PAD_NAMES.has(id):
		return Tr.t(String(PAD_NAMES[id]))
	if fam == InputIds.Family.KEYBOARD:
		return InputIds.text(id, InputIds.Family.XBOX)
	return InputIds.text(id, fam)


## A row's keys as the guide names them: the fixed walking or steering keys, the mouse, or the
## bound key with one more ("S or Space"; arrow keys and Enter are not listed).
static func key_label(r: InputRemap, id: StringName) -> String:
	if InputRemap.FIXED_KEYS.has(id):
		var names: PackedStringArray = []
		for k: Key in InputRemap.FIXED_KEYS[id]:
			names.append(InputIds.key_name(k))
		return " ".join(names)
	if id == &"foot_look":
		return Tr.t("guide.mouse_drag")
	var own := r.key_of(id)
	if own == "":
		return ""
	var alts := r.alternatives(id, false)
	if own == InputIds.key_id(KEY_S) and alts.has(InputIds.key_id(KEY_SPACE)):
		return Tr.t("guide.brake_or_space")  # the default brake keys, as the guide always named them
	for alt in alts:
		var code := InputIds.keycode(alt)
		if not [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER].has(code):
			return Tr.t("guide.or", [key_label_of(own), key_label_of(alt)])
	return key_label_of(own)


static func key_label_of(id: String) -> String:
	return InputIds.key_name(InputIds.keycode(id))


## Groups for the title's CONTROLS page (G-163): `{"title": String, "rows": Array of [control, what it does]}`
## for ON FOOT, DRIVING and what applies anywhere, for `device` (touch by default).
static func groups(device: DeviceTracker.Device = DeviceTracker.Device.TOUCH, settings: ControlSettings = null) -> Array[Dictionary]:
	var foot: Array = []
	for r: PackedStringArray in rows(ON_FOOT, device, settings):
		foot.append([r[0], r[1]])
	var drive: Array = []
	for r: PackedStringArray in rows(DRIVING, device, settings):
		drive.append([r[0], r[1]])
	var anywhere: Array = [
		[Tr.t("hud.pause"), Tr.t("guide.pause_menu")],
		[Tr.t("hud.jobs"), Tr.t("guide.jobs")],
	]
	var out: Array[Dictionary] = [
		{"title": Tr.t("guide.group.foot"), "rows": foot},
		{"title": Tr.t("guide.group.driving"), "rows": drive},
	]
	# The train cab's pad and keys (G-1232); on touch the cab has its own buttons on screen.
	if device != DeviceTracker.Device.TOUCH:
		var cab: Array = []
		for r: PackedStringArray in rows(TRAIN, device, settings):
			cab.append([r[0], r[1]])
		out.append({"title": Tr.t("guide.group.train"), "rows": cab})
	out.append({"title": Tr.t("guide.group.anywhere"), "rows": anywhere})
	return out
