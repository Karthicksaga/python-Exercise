class_name IntroTimeline
extends RefCounted
## The opening film as data (decision G-985): ONE continuous camera move in the real streets round
## the player's start, from the dark title to the moment the player gets control. Pure logic, no
## nodes, so it is tested without a world.
##
## Phases, in order, each starting where the one before ended:
## - DARK: the logo over black while the first loading steps run. Open-ended: it lasts at least
##   `dark_min` seconds and until the streets, the player and the traffic round the start exist
##   (the "gate", a real loading step).
## - GLIDE: the picture comes up from black (`rise` seconds; a cut on Low, chennai-game-design §4)
##   and the camera cranes down along the street towards the player (`glide` seconds; none in the
##   short opening).
## - HOLD: a slow drift round the end of the glide, open-ended: the rest of loading and then the
##   title menu happen here (the menu is drawn over this shot, the player is in it, right of
##   centre, clear of the menu's column on the left).
## - SETTLE: on CONTINUE or NEW GAME the camera eases from wherever it is to the follow camera
##   behind the player (`settle` seconds), then DONE: control is handed over on that frame.
##
## Positions are in the start's own frame, metres: `back` behind the player along the street
## (the start road's heading), `side` to the player's right, `up` above the player's feet; the look
## point is `look_ahead` in front, `look_side` to the right, `look_up` high. `world_point` turns
## them into world metres (TD-2: +X east, -Z north).

enum Phase { DARK, GLIDE, HOLD, SETTLE, DONE }

const PHASE_NAMES: Array[StringName] = [&"dark", &"glide", &"hold", &"settle", &"done"]

## The crane on Medium and High: from high above the street behind the player down to the hold.
const KEYS_FULL: Array[Dictionary] = [
	{"u": 0.0, "back": 150.0, "side": -6.0, "up": 46.0, "look_ahead": 30.0, "look_side": 0.0, "look_up": 0.0},
	{"u": 0.35, "back": 100.0, "side": -4.0, "up": 26.0, "look_ahead": 24.0, "look_side": 0.0, "look_up": 1.0},
	{"u": 0.7, "back": 48.0, "side": 2.0, "up": 10.0, "look_ahead": 15.0, "look_side": -2.5, "look_up": 1.5},
	{"u": 1.0, "back": 16.0, "side": 4.0, "up": 4.5, "look_ahead": 6.0, "look_side": -5.0, "look_up": 1.4},
]
## On Low: a shorter crane that starts closer (Low streams 200 m round the player, fogs at 240 m).
const KEYS_LOW: Array[Dictionary] = [
	{"u": 0.0, "back": 100.0, "side": -4.0, "up": 30.0, "look_ahead": 24.0, "look_side": 0.0, "look_up": 0.5},
	{"u": 0.4, "back": 62.0, "side": -2.0, "up": 15.0, "look_ahead": 18.0, "look_side": -1.0, "look_up": 1.2},
	{"u": 0.75, "back": 32.0, "side": 2.5, "up": 7.0, "look_ahead": 10.0, "look_side": -3.5, "look_up": 1.4},
	{"u": 1.0, "back": 16.0, "side": 4.0, "up": 4.5, "look_ahead": 6.0, "look_side": -5.0, "look_up": 1.4},
]
## The hold's slow drift round the last key: {field: [amplitude m, period s, phase rad]}. Every
## term is a sine, 0 at the start of the hold, so the hold begins exactly where the glide ended.
const DRIFT: Dictionary = {
	"side": [2.4, 36.0, 0.0],
	"up": [0.5, 23.0, 0.0],
	"back": [1.8, 47.0, 0.0],
}
## Seconds (Medium and High / Low / short opening).
const DARK_MIN := 3.6
const DARK_MIN_SHORT := 1.0
const RISE := 2.2
const RISE_SHORT := 0.8
const GLIDE_FULL := 14.0
const GLIDE_LOW := 9.0
const SETTLE_FULL := 3.2
const SETTLE_LOW := 2.6
const SETTLE_SHORT := 1.2
## Field of view (degrees) on the crane and at the hold; the settle ends at the follow camera's.
const FOV_GLIDE := 50.0
const FOV_HOLD := 46.0
## The time of day the film shows: dawn when the picture comes up, a little later at the hold.
const DAWN_START := 6.3
const DAWN_HOLD := 6.55
## Game hours per second during the hold (the light keeps rising slowly while the menu is up).
const HOLD_HOURS_PER_SECOND := 0.0015
const DAWN_LIMIT := 6.9

var full: bool = true
var preset: int = QualitySettings.HIGH
var reduced_motion: bool = false
var dark_min: float = DARK_MIN
var rise: float = RISE
var glide: float = GLIDE_FULL
var settle: float = SETTLE_FULL
var keys: Array[Dictionary] = []
## Extra height (metres) added along the glide so the camera clears roofs: `lifts[i]` at u = i / (n-1).
var lifts: PackedFloat32Array = PackedFloat32Array()


## The film for a launch: `full` (the player did not ask for the short opening), the quality
## preset (`QualitySettings.LOW` …), reduced motion (no crane, no drift, a cut at the end).
static func make(is_full: bool, quality: int, reduced: bool) -> IntroTimeline:
	var t := IntroTimeline.new()
	t.full = is_full and not reduced
	t.preset = quality
	t.reduced_motion = reduced
	var low := quality <= QualitySettings.LOW
	t.keys = KEYS_LOW.duplicate(true) if low else KEYS_FULL.duplicate(true)
	t.dark_min = DARK_MIN if t.full else DARK_MIN_SHORT
	# chennai-game-design §4: no full-screen fade over the first game frames on a weak phone.
	t.rise = 0.0 if low or reduced else (RISE if t.full else RISE_SHORT)
	t.glide = (GLIDE_LOW if low else GLIDE_FULL) if t.full else 0.0
	if reduced:
		t.settle = 0.0
	elif not t.full:
		t.settle = SETTLE_SHORT
	else:
		t.settle = SETTLE_LOW if low else SETTLE_FULL
	return t


## The phases with their lengths in order: {phase, seconds}; -1 for an open-ended one (DARK and
## HOLD wait for loading and for the player). DONE has none.
func phases() -> Array[Dictionary]:
	return [
		{"phase": Phase.DARK, "seconds": -1.0, "at_least": dark_min},
		{"phase": Phase.GLIDE, "seconds": glide},
		{"phase": Phase.HOLD, "seconds": -1.0},
		{"phase": Phase.SETTLE, "seconds": settle},
		{"phase": Phase.DONE, "seconds": 0.0},
	]


## The camera on the glide at `u` 0..1, in the start's frame: {back, side, up, look_ahead,
## look_side, look_up}. Catmull-Rom through the keys, eased at both ends.
func glide_pose(u: float) -> Dictionary:
	var e := _smooth(clampf(u, 0.0, 1.0))
	var n := keys.size()
	if n == 1:
		return keys[0].duplicate()
	var i := 0
	while i < n - 2 and e > float(keys[i + 1]["u"]):
		i += 1
	var a := float(keys[i]["u"])
	var b := float(keys[i + 1]["u"])
	var s := clampf((e - a) / maxf(0.0001, b - a), 0.0, 1.0)
	var out := {}
	for field: String in ["back", "side", "up", "look_ahead", "look_side", "look_up"]:
		var p1 := float(keys[i][field])
		var p2 := float(keys[i + 1][field])
		var p0 := float(keys[i - 1][field]) if i > 0 else p1 - (p2 - p1)
		var p3 := float(keys[i + 2][field]) if i + 2 < n else p2 + (p2 - p1)
		out[field] = _catmull(p0, p1, p2, p3, s)
	# Lifts are stored by the glide's progress (as `glide_samples` takes them), not the eased one.
	out["up"] = float(out["up"]) + lift_at(clampf(u, 0.0, 1.0))
	return out


## The hold `t` seconds after it began (no drift with reduced motion).
func hold_pose(t: float) -> Dictionary:
	var out := keys[keys.size() - 1].duplicate()
	out.erase("u")
	out["up"] = float(out["up"]) + lift_at(1.0)
	if reduced_motion:
		return out
	for field: String in DRIFT:
		var d: Array = DRIFT[field]
		out[field] = float(out[field]) + float(d[0]) * sin(TAU * t / float(d[1]) + float(d[2]))
	return out


## The lift (roof clearance) at `u`, linear between the samples.
func lift_at(u: float) -> float:
	var n := lifts.size()
	if n == 0:
		return 0.0
	if n == 1:
		return lifts[0]
	var x := clampf(u, 0.0, 1.0) * float(n - 1)
	var i := mini(floori(x), n - 2)
	return lerpf(lifts[i], lifts[i + 1], x - float(i))


## Samples of the glide's camera points (without lift), for the clearance check and the tests.
func glide_samples(count: int) -> Array[Dictionary]:
	var saved := lifts
	lifts = PackedFloat32Array()
	var out: Array[Dictionary] = []
	for i in count:
		out.append(glide_pose(float(i) / float(maxi(count - 1, 1))))
	lifts = saved
	return out


## Sets the lifts from roof heights under the glide's samples: `roofs[i]` is the highest surface
## (metres above the player's feet) under sample i of `glide_samples(roofs.size())`. The camera
## keeps `clearance` metres above it; each lift is spread to its neighbours so the camera rises
## before the roof, never snaps.
func fit_lifts(roofs: PackedFloat32Array, clearance: float = 2.5) -> void:
	var samples := glide_samples(roofs.size())
	var need := PackedFloat32Array()
	need.resize(roofs.size())
	for i in roofs.size():
		need[i] = maxf(0.0, roofs[i] + clearance - float(samples[i]["up"]))
	var spread := PackedFloat32Array()
	spread.resize(need.size())
	for i in need.size():
		var best := 0.0
		for j in range(maxi(0, i - 3), mini(need.size(), i + 4)):
			best = maxf(best, need[j] * (1.0 - 0.2 * absf(float(i - j))))
		spread[i] = best
	lifts = spread


## The longest horizontal distance of the camera from the player's start over the glide and the
## hold (metres): the streets the film shows must be loaded within it.
func reach() -> float:
	var far := 0.0
	for p in glide_samples(48):
		far = maxf(far, Vector2(float(p["back"]), float(p["side"])).length())
	for i in 60:
		var h := hold_pose(float(i) * 2.0)
		far = maxf(far, Vector2(float(h["back"]), float(h["side"])).length())
	return far


## Field of view on the glide (u) or the hold (u = 1).
func fov_at(u: float) -> float:
	return lerpf(FOV_GLIDE, FOV_HOLD, _smooth(clampf(u, 0.0, 1.0)))


## The hour the film shows: `u` the glide's progress, `hold_t` seconds into the hold.
func hour_at(u: float, hold_t: float) -> float:
	return minf(DAWN_LIMIT, lerpf(DAWN_START, DAWN_HOLD, _smooth(clampf(u, 0.0, 1.0))) + HOLD_HOURS_PER_SECOND * maxf(hold_t, 0.0))


## Handheld shake (radians, yaw and pitch) at `t`: a few slow sines, `amount` 0..1. None with
## reduced motion. Deterministic, so a test can replay it.
func shake(t: float, amount: float) -> Vector2:
	if reduced_motion or amount <= 0.0:
		return Vector2.ZERO
	var yaw := 0.6 * sin(1.3 * t) + 0.3 * sin(2.9 * t + 1.0) + 0.1 * sin(5.3 * t + 2.0)
	var pitch := 0.6 * sin(1.7 * t + 0.5) + 0.3 * sin(3.4 * t + 2.2) + 0.1 * sin(6.1 * t + 1.1)
	return Vector2(yaw, pitch) * 0.0045 * amount


## World metres of a point in the start's frame: Vector3(x, height above the feet, z).
static func world_point(anchor: Vector2, heading: float, back: float, side: float, up: float) -> Vector3:
	var forward := Vector2(-sin(heading), -cos(heading))
	var right := Vector2(-forward.y, forward.x)
	var p := anchor - forward * back + right * side
	return Vector3(p.x, up, p.y)


## The camera's eye and look points in world metres for a pose: [eye, look].
static func world_pose(anchor: Vector2, heading: float, pose: Dictionary) -> Array[Vector3]:
	var eye := world_point(anchor, heading, float(pose["back"]), float(pose["side"]), float(pose["up"]))
	var look := world_point(anchor, heading, -float(pose["look_ahead"]), float(pose["look_side"]), float(pose["look_up"]))
	return [eye, look]


static func _catmull(p0: float, p1: float, p2: float, p3: float, s: float) -> float:
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * s + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * s * s + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * s * s * s)


static func _smooth(x: float) -> float:
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## Smootherstep, for the settle.
static func ease(x: float) -> float:
	return _smooth(clampf(x, 0.0, 1.0))
