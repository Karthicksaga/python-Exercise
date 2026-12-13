class_name ArmRoom
extends RefCounted
## How far out each person holds their arms, beyond the recording's (below 0: closer), so the hands hang
## beside the body, neither in it nor out in the air: a narrow man's recorded arms go into a wide hip, a saree or a belly. The degrees per
## person and gait are measured on the model's own mesh by `tests/tools/arm_audit.gd --write`.

const PATH := "res://assets/people/arm_room.json"

## Nobody's arms are held further out (measuring the recordings themselves).
static var off: bool = false
static var _rooms: Dictionary = {}
static var _read := false


## {gait: degrees} for the model file at `path`.
static func of(path: String) -> Dictionary:
	if off:
		return {}
	if not _read:
		_read = true
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if data is Dictionary:
			_rooms = data
	var room: Variant = _rooms.get(path.get_file().get_basename())
	return room as Dictionary if room is Dictionary else {}


## How far out for `gait` (the sprint as the run), the left arm and the right.
static func degrees(room: Dictionary, gait: String) -> Vector2:
	return pair(room.get(gait, room.get("run", 0.0) if gait == "sprint" else 0.0))


## One entry of the file: the same for both arms, or [left, right].
static func pair(value: Variant) -> Vector2:
	if value is Array:
		var both: Array = value
		return Vector2(float(both[0]), float(both[1]))
	return Vector2.ONE * float(value)


## Turns the upper arms of `clip` (recorded on `rig`) `by` degrees (left, right) out to the sides.
static func widen(clip: Animation, rig: RigData, by: Vector2) -> void:
	# About the body's fore-and-aft axis (the model faces +Z, its left is +X).
	_turn(clip, rig, "LeftArm", Vector3.BACK, by.x)
	_turn(clip, rig, "RightArm", Vector3.BACK, -by.y)


## Standing and walking, each elbow bent this much more than the recording's (degrees, the hand forwards):
## the hand hangs in front of the thigh's widest part, so it clears the hips and the clothes with the
## upper arm close to the body, not swung out into an "A" (owner, 12 Dec 2026). Off for now: 12 and 10
## degrees put the walking wrist 0.35 m ahead of the hips (test_human_figure allows 0.30) and turned the
## idle hand 12 degrees off the clip's (13 Dec 2026).
const ELBOW_BEND: Dictionary[String, float] = {"idle": 0.0, "walk": 0.0, "talk": 0.0}
## Per person, standing and walking: the file's "bend idle" and "bend walk" (degrees) bend the elbows that
## much more, only for a body too wide at the hips for hands that hang close (`tests/tools/arm_audit.gd
## --refine` measures it: the arms come in to `A_HANG`, then the elbows bend until the hands clear the
## hips; 13 Dec 2026). Nobody's more than BEND_MOST.
const BEND_MOST := 20.0
const BEND_GAITS: PackedStringArray = ["idle", "walk"]


## The elbow bend for `gait` of a person with `room` (`of`): ELBOW_BEND and their own.
static func bend_degrees(room: Dictionary, gait: String) -> float:
	return float(ELBOW_BEND.get(gait, 0.0)) + clampf(float(room.get("bend " + gait, 0.0)), 0.0, BEND_MOST)


## Standing and walking, the recordings' hands hang angled in, the fingertips 5-7 cm nearer the middle
## than the wrist: on a wide hip or thigh the fingers go into it however close the arm hangs (measured 13
## Dec 2026, `tests/out` probe: homemaker and elderly-woman, 2.5-3.9 cm deep at the fingertips). The file's
## "hand idle" and "hand walk" ([left, right] degrees, `arm_audit --refine`) turn each hand that much out
## about the body's fore-and-aft axis, the fingers nearer straight down. Nobody's more than HAND_MOST.
const HAND_MOST := 25.0


## How far out each hand is turned for `gait` (left, right), degrees.
static func hand_degrees(room: Dictionary, gait: String) -> Vector2:
	var d := pair(room.get("hand " + gait, 0.0))
	return Vector2(clampf(d.x, 0.0, HAND_MOST), clampf(d.y, 0.0, HAND_MOST))


## Turns the hands of `clip` (recorded on `rig`) `by` degrees (left, right) out, fingers away from the body.
static func turn_hands(clip: Animation, rig: RigData, by: Vector2) -> void:
	if off:
		return
	_turn(clip, rig, "LeftHand", Vector3.BACK, by.x)
	_turn(clip, rig, "RightHand", Vector3.BACK, -by.y)


## Bends both elbows of `clip` (recorded on `rig`) `degrees` more, the hands forwards (ELBOW_BEND).
static func bend(clip: Animation, rig: RigData, degrees: float) -> void:
	if off:
		return
	_turn(clip, rig, "LeftForeArm", Vector3.LEFT, degrees)
	_turn(clip, rig, "RightForeArm", Vector3.LEFT, degrees)


## Raises `bone` (an upper arm) of `clip` forwards and up by `degrees`.
static func raise_arm(clip: Animation, rig: RigData, bone: String, degrees: float) -> void:
	_turn(clip, rig, bone, Vector3.LEFT, degrees)


## A copy of `clip` with the arms of `other` (two gaits of one cycle on `rig`), in step: the same foot
## leads in both.
static func with_arms_of(clip: Animation, other: Animation, rig: RigData) -> Animation:
	const FRAMES := 32
	var out := clip.duplicate(true) as Animation
	var shift := _left_leads(other, rig) - _left_leads(clip, rig)
	for bone: String in ["LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand"]:
		var to := _track(out, bone)
		var from := _track(other, bone)
		if to < 0 or from < 0:
			continue
		for k in range(out.track_get_key_count(to) - 1, -1, -1):
			out.track_remove_key(to, k)
		for k in FRAMES + 1:
			var part := float(k) / FRAMES
			var q := other.rotation_track_interpolate(from, fposmod(part + shift, 1.0) * other.length)
			out.rotation_track_insert_key(to, part * out.length, q)
	return out


## The part of the loop of `clip` at which the left foot is furthest ahead of the right.
static func _left_leads(clip: Animation, rig: RigData) -> float:
	const FRAMES := 64
	var left := rig.find("LeftFoot")
	var right := rig.find("RightFoot")
	var tracks := PackedInt32Array()
	for i in rig.count():
		tracks.append(_track(clip, rig.names[i]))
	var best := -INF
	var at := 0.0
	var locals: Array[Quaternion] = []
	locals.resize(rig.count())
	for k in FRAMES:
		var time := clip.length * float(k) / FRAMES
		for i in rig.count():
			locals[i] = clip.rotation_track_interpolate(tracks[i], time) if tracks[i] >= 0 else rig.rest_local[i].basis.get_rotation_quaternion()
		var poses := rig.pose_model(locals, {})
		var ahead := poses[left].origin.z - poses[right].origin.z
		if ahead > best:
			best = ahead
			at = float(k) / FRAMES
	return at


## The turning track of `bone` in `clip`, -1 when it has none.
static func _track(clip: Animation, bone: String) -> int:
	for t in clip.get_track_count():
		var path := clip.track_get_path(t)
		# (a skeleton's bone, or a joint node of the clip rig)
		var name: String = path.get_concatenated_subnames() if path.get_subname_count() > 0 else String(path.get_name(path.get_name_count() - 1))
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D and BoneNames.plain(name) == bone:
			return t
	return -1


## Stands the trunk of `clip` (retargeted from `source` to `rig`) up by what the body's own rest leans
## back of the recording's (MakeHuman's women stand 2-3 degrees further back), the head kept level.
static func stand_up(clip: Animation, source: RigData, rig: RigData) -> void:
	if off:
		return
	var lean := _rest_lean(source) - _rest_lean(rig)
	if absf(lean) > 0.5:
		_turn(clip, rig, "Spine", Vector3.RIGHT, lean)
		_turn(clip, rig, "Neck", Vector3.RIGHT, -lean)


## How far forward the hips-to-neck line leans at rest, degrees.
static func _rest_lean(rig: RigData) -> float:
	var rest := rig.rest_model()
	var up := rest[rig.find("Neck")].origin - rest[rig.find("Hips")].origin
	return rad_to_deg(atan2(up.z, up.y))


## Turns `bone` (and all it carries) `degrees` about `axis` of the model, in every key of `clip`.
static func _turn(clip: Animation, rig: RigData, bone: String, axis: Vector3, degrees: float) -> void:
	if is_zero_approx(degrees):
		return
	var track_of := PackedInt32Array()
	track_of.resize(rig.count())
	track_of.fill(-1)
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var b := rig.find(BoneNames.plain(clip.track_get_path(t).get_concatenated_subnames()))
			if b >= 0:
				track_of[b] = t
	var at := rig.find(bone)
	if at < 0 or track_of[at] < 0:
		return
	var out := Quaternion(axis, deg_to_rad(degrees))
	var t := track_of[at]
	for k in clip.track_get_key_count(t):
		var time := clip.track_get_key_time(t, k)
		var above := Quaternion.IDENTITY
		var p := rig.parents[at]
		while p >= 0:
			var local := clip.rotation_track_interpolate(track_of[p], time) if track_of[p] >= 0 else rig.rest_local[p].basis.get_rotation_quaternion()
			above = local * above
			p = rig.parents[p]
		above = rig.to_model.basis.get_rotation_quaternion() * above
		var q: Quaternion = clip.track_get_key_value(t, k)
		clip.track_set_key_value(t, k, (above.inverse() * out * above * q).normalized())
