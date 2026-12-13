class_name GaitStyle
extends RefCounted
## How a person of the street walks (decision G-962): one of a few gait personalities laid over the
## same walk clip by `GaitSwing.apply_styled`, so pedestrians and station crowds do not all walk
## alike. Pure data and a pick, no nodes; `PeoplePool.take` gives each view its style when it is
## bound to someone, from the cast entry (age, roles) and the person's key, so the same walker
## keeps the same walk.
##
## A style changes the posture (stoop, lean, head), the arms (swing, elbows) and the stride: a
## shorter stride (`stride` < 1) plays the clip faster for the same speed with the thighs' swing
## scaled down by the same share, so the feet still keep up with the ground (an old person's quick
## short steps). Numbers are game-design estimates judged by eye.

const RELAXED := &"relaxed"
const BRISK := &"brisk"
const SLOW := &"slow"
const ELDERLY := &"elderly"
const HURRIED := &"hurried"
const ALL: Array[StringName] = [RELAXED, BRISK, SLOW, ELDERLY, HURRIED]


## One style's numbers. `relaxed` is the walk as it was before G-962 (every factor neutral).
class Profile:
	var name: StringName = &"relaxed"
	## Multiplies the arm swing, the shoulders' turn and the footfall nod.
	var arm_gain: float = 1.0
	var torso_gain: float = 1.0
	var nod_gain: float = 1.0
	## Added to the elbows' bend, radians.
	var elbow: float = 0.0
	## Added forward lean low in the spine while walking, radians.
	var lean: float = 0.0
	## Stoop of the upper back and the head held down, radians (standing and walking).
	var stoop: float = 0.0
	var head_down: float = 0.0
	## Stride length share: < 1 shorter, quicker steps for the same speed.
	var stride: float = 1.0

	func _init(n: StringName, arms: float, torso: float, nod: float, elbow_add: float, lean_add: float, stoop_add: float, head: float, stride_share: float) -> void:
		name = n
		arm_gain = arms
		torso_gain = torso
		nod_gain = nod
		elbow = elbow_add
		lean = lean_add
		stoop = stoop_add
		head_down = head
		stride = stride_share


static var _profiles: Dictionary[StringName, Profile] = {}


## The numbers of style `name` (relaxed for an unknown name). Made once, shared (no allocation per frame).
static func profile(name: StringName) -> Profile:
	if _profiles.is_empty():
		_profiles[RELAXED] = Profile.new(RELAXED, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)
		_profiles[BRISK] = Profile.new(BRISK, 1.25, 1.15, 0.9, 0.25, 0.03, 0.0, -0.02, 1.05)
		_profiles[SLOW] = Profile.new(SLOW, 0.6, 0.7, 0.8, -0.05, -0.01, 0.04, 0.05, 0.9)
		_profiles[ELDERLY] = Profile.new(ELDERLY, 0.45, 0.5, 0.6, 0.15, 0.04, 0.2, 0.08, 0.78)
		_profiles[HURRIED] = Profile.new(HURRIED, 1.45, 1.3, 1.2, 0.4, 0.08, 0.02, 0.06, 1.08)
	return _profiles.get(name, _profiles[RELAXED])


## Style `name` in a saree, a veshti or a lungi: steps short enough for the cloth, so the legs stay in it.
const LONG_SKIRT_STRIDE := 0.8
const LONG_SKIRTS: Array[String] = ["saree", "veshti", "lungi"]


static func in_long_skirt(name: StringName) -> Profile:
	var key := StringName("%s in a long skirt" % name)
	if not _profiles.has(key):
		var p := profile(name)
		_profiles[key] = Profile.new(p.name, p.arm_gain, p.torso_gain, p.nod_gain, p.elbow, p.lean, p.stoop, p.head_down, p.stride * LONG_SKIRT_STRIDE)
	return _profiles[key]


## True for a cast `entry` dressed in one.
static func wears_long_skirt(entry: Dictionary) -> bool:
	var clothing: Array = entry.get("clothing", [])
	return LONG_SKIRTS.any(func(c: String) -> bool: return clothing.has(c))


## The style for a cast `entry` (people.json: age, roles) seen as `key` (the view's pool key):
## elderly people walk as the elderly; children and teens briskly; delivery and drivers' trades
## hurried more often; office and college people briskly more often; the rest mostly relaxed, some
## slow, some brisk, a few hurried, chosen by the key so it never changes for the same person.
static func pick(entry: Dictionary, key: int) -> StringName:
	var age := str(entry.get("age", ""))
	if age == "elderly":
		return ELDERLY
	var roll := posmod(key * 2654435761 + 12345, 100)
	if age == "child" or age == "teen":
		return BRISK if roll < 70 else RELAXED
	var roles: Array = entry.get("roles", [])
	if roles.has("delivery") or roles.has("auto-driver") or roles.has("cab-driver") or roles.has("bus-conductor"):
		return HURRIED if roll < 45 else BRISK
	if roles.has("office") or roles.has("college") or roles.has("healthcare") or roles.has("school"):
		return BRISK if roll < 55 else (HURRIED if roll < 70 else RELAXED)
	if roll < 50:
		return RELAXED
	if roll < 70:
		return SLOW
	if roll < 92:
		return BRISK
	return HURRIED
