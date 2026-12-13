class_name PullOut
extends RefCounted
## A driver dragged out of the seat and thrown down in a carjack, on the owner's motion-capture clip
## (`car_pulled_r`/`_l` in `mixamo_moves.glb`, Mixamo "pulled from seat", decision G-1460): the clip's
## window and beats as plain numbers, and the clip's own hips path so the body travels the way the
## recording did (the retarget carries rotations only, G-61, and plants the soles, which a body in the
## air or lying with its legs up cannot use).
##
## The path was measured from the raw clip (`D:/tmp-build/mixamo-moves-analyse.log`, 30 fps, hips every
## 0.1 s) and divided by the raw rig's standing hips height (2.05 units), so it scales with the figure:
## multiply by `PoseRig.hip_height`. Axes are the seated person's: x to his right, y up, z backwards
## (the raw `car_pulled_l` leaves by a door on his LEFT, out over -x; the `_r` clip is the raw mirrored,
## so its x is negated). He sits still to 1.1 s, struggles (legs, arms) to 2.0 s, is lifted off the
## seat and out of the door by 2.6 s, thrown down backwards and lands on his back at 3.35 s, his legs
## come down by 4.2 s and he lies still to the end (4.67 s): about 1.1 m out to the side and 1.6 m back.

## Seconds of clip: playing starts here (a moment of the seated driver before the grab), the struggle
## starts, his hips clear the door sill, he lands on his back, he lies still, the clip ends.
const START := 0.9
const GRAB_AT := 1.1
const OUT_AT := 2.55
const LANDED_AT := 3.35
const STILL_AT := 4.2
const END := 4.65
## The clip's pace (a little quicker than the recording: the owner's carjacks are quick and rough).
const RATE := 1.2
## A rider astride (a two-wheeler) is pulled off from the moment the clip lifts the body (his own
## straddling pose blends into the clip's over BLEND_IN game seconds); the seated car part before
## would put his legs through the tank.
const ASTRIDE_FROM := 1.95
const BLEND_IN := 0.25
## The hips leave the seat height for the clip's own height above the ground over this window.
const LIFT := Vector2(1.9, 2.6)
## The carjacker's hands on him (clip seconds): they close on his arm over GRIP_IN from the grab,
## hold while he is dragged out, and let go over GRIP_OUT from the throw (THROW_AT).
const GRIP_IN := 0.25
const THROW_AT := 2.85
const GRIP_OUT := 0.3
## The backwards travel waits for the sideways one: none until this share of the way out (x), all of
## it from the second.
const OUT_FIRST := Vector2(0.35, 0.75)
## Lowest any main joint may come to the ground once he is down, metres (as `Knockdown`).
const JOINT_CLEARANCE := 0.06

## (clip seconds, x, z, height) of the raw clip's hips: x and z from the seated start, height above
## the ground, all in standing-hip heights.
const PATH: Array[Vector4] = [
	Vector4(0.0, 0.0, 0.0, 0.590), Vector4(1.0, 0.0, 0.005, 0.590), Vector4(1.1, 0.005, 0.005, 0.590),
	Vector4(1.2, 0.015, 0.005, 0.590), Vector4(1.3, 0.029, 0.005, 0.590), Vector4(1.4, 0.044, 0.010, 0.595),
	Vector4(1.5, 0.039, 0.010, 0.595), Vector4(1.6, 0.024, 0.005, 0.595), Vector4(1.7, 0.005, 0.0, 0.595),
	Vector4(1.8, -0.005, -0.005, 0.600), Vector4(1.9, -0.010, -0.015, 0.615), Vector4(2.0, -0.029, -0.029, 0.639),
	Vector4(2.1, -0.063, -0.059, 0.678), Vector4(2.2, -0.127, -0.054, 0.727), Vector4(2.3, -0.229, 0.005, 0.761),
	Vector4(2.4, -0.351, 0.107, 0.805), Vector4(2.5, -0.459, 0.239, 0.849), Vector4(2.6, -0.537, 0.341, 0.820),
	Vector4(2.7, -0.629, 0.488, 0.737), Vector4(2.8, -0.722, 0.644, 0.654), Vector4(2.9, -0.824, 0.868, 0.576),
	Vector4(3.0, -0.937, 1.122, 0.512), Vector4(3.1, -1.029, 1.322, 0.400), Vector4(3.2, -1.098, 1.473, 0.259),
	Vector4(3.3, -1.161, 1.615, 0.054), Vector4(3.4, -1.180, 1.678, 0.039), Vector4(3.5, -1.180, 1.693, 0.039),
	Vector4(3.6, -1.176, 1.683, 0.044), Vector4(3.7, -1.171, 1.663, 0.024), Vector4(3.8, -1.166, 1.649, 0.015),
	Vector4(3.9, -1.161, 1.644, 0.010), Vector4(4.0, -1.161, 1.654, 0.029), Vector4(4.1, -1.156, 1.649, 0.054),
	Vector4(4.2, -1.156, 1.649, 0.063), Vector4(4.66, -1.156, 1.644, 0.059),
]


## The clip for a door (or open side) on the vehicle's `side` (+1 its right, the Indian driver's door;
## -1 its left).
static func clip_name(side: int) -> StringName:
	return &"car_pulled_r" if side >= 0 else &"car_pulled_l"


## The pair authored in Blender on the cast rig with both bodies together (owner review of 12 Dec,
## `tools/blender/author_carjack.py`): the driver's clip for a car, a bus's door at the top of its steps,
## or a two-wheeler, on the vehicle's `side`; same beats as `car_pulled`. Its layout (the carjacker's
## clip, where he stands, which way he faces, the driver's hips path) is in LAYOUT.
static func pair_name(side: int, bus: bool, astride: bool) -> StringName:
	var base := "bike_pulled" if astride else ("driver_pulled_bus" if bus else "driver_pulled")
	return StringName("%s_%s" % [base, "r" if side >= 0 else "l"])


const LAYOUT_PATH := "res://assets/animations/pull_paths.json"
static var _layout: Dictionary = {}


## The authored layout of a pair (`pair_name`): "carjacker" (his clip), "stand" (his root in the
## driver's seated frame, in the rig's hip heights from the seated hips over the ground), "yaw" (degrees
## from facing the vehicle's front, + to his left), "hips" (rows [t, x, z, height], x signed for the
## side). Empty when the pair is unknown. "hip_height" (metres) is the rig's.
static func layout(pair: StringName) -> Dictionary:
	if _layout.is_empty():
		var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_layout = parsed if parsed is Dictionary else {"pulls": {}}
	var pulls: Dictionary = _layout.get("pulls", {})
	if not pulls.has(String(pair)):
		return {}
	var out: Dictionary = (pulls[String(pair)] as Dictionary).duplicate()
	out["hip_height"] = float(_layout.get("hip_height", 0.984))
	return out


## A pair's hips path sampled at clip time `t`: (x, z, height) in hip heights, x already signed.
static func path_at(rows: Array, t: float) -> Vector3:
	var first: Array = rows[0]
	if t <= float(first[0]):
		return Vector3(float(first[1]), float(first[2]), float(first[3]))
	for i in range(1, rows.size()):
		var b: Array = rows[i]
		if t <= float(b[0]):
			var a: Array = rows[i - 1]
			var u := (t - float(a[0])) / maxf(1e-4, float(b[0]) - float(a[0]))
			return Vector3(lerpf(float(a[1]), float(b[1]), u), lerpf(float(a[2]), float(b[2]), u), lerpf(float(a[3]), float(b[3]), u))
	var last: Array = rows[rows.size() - 1]
	return Vector3(float(last[1]), float(last[2]), float(last[3]))


## `hips_at` on a pair's own path (`rows`): already out of the door before going back, so no wait.
static func hips_on(rows: Array, t: float, seat_hips: Vector3, ground_y: float, hip_height: float, reach: float = 1.0, from: float = START) -> Vector3:
	var p := path_at(rows, t)
	var p0 := path_at(rows, from)
	var own := ground_y + p.z * hip_height
	var seated := seat_hips.y + (p.z - p0.z) * hip_height
	return Vector3(seat_hips.x + (p.x - p0.x) * hip_height * reach, lerpf(seated, own, lift(t)), seat_hips.z + (p.y - p0.y) * hip_height * reach)


## Where the clip starts for a rider astride (`true`: a two-wheeler) or seated (a car, an auto).
static func start_for(astride: bool) -> float:
	return ASTRIDE_FROM if astride else START


## Game seconds from clip time `a` to `b` at RATE.
static func seconds(a: float, b: float) -> float:
	return maxf(0.0, b - a) / RATE


## The raw path at clip time `t`: (x, z, height) in standing-hip heights, x for a door on the LEFT.
static func raw_at(t: float) -> Vector3:
	if t <= PATH[0].x:
		return Vector3(PATH[0].y, PATH[0].z, PATH[0].w)
	for i in range(1, PATH.size()):
		var b := PATH[i]
		if t <= b.x:
			var a := PATH[i - 1]
			var u := (t - a.x) / maxf(1e-4, b.x - a.x)
			return Vector3(lerpf(a.y, b.y, u), lerpf(a.z, b.z, u), lerpf(a.w, b.w, u))
	var last := PATH[PATH.size() - 1]
	return Vector3(last.y, last.z, last.w)


## Share of the way from the seat's height to the clip's own height above the ground (0 seated, 1
## once lifted out), eased.
static func lift(t: float) -> float:
	return smoothstep(LIFT.x, LIFT.y, t)


## How far the carjacker's hands are on him at clip time `t`, 0..1 (0 before the grab and after the
## throw).
static func grip(t: float) -> float:
	return smoothstep(GRAB_AT, GRAB_AT + GRIP_IN, t) * (1.0 - smoothstep(THROW_AT, THROW_AT + GRIP_OUT, t))


## The hips (the middle of the hip joints) at clip time `t`, in the seated figure's frame (x right,
## y up, z back; the frame the figure sat in, facing -Z): `seat_hips` where they were seated, `ground_y`
## the ground under the door in that frame, `hip_height` the figure's standing hip height, `side` the
## door's side (+1 right), `reach` a scale on the sideways and backwards travel (1: the recording;
## less where something solid is in the way, `room_scale`), `from` the clip time the pull started at
## (the seated hips are there).
static func hips_at(t: float, seat_hips: Vector3, ground_y: float, hip_height: float, side: int, reach: float = 1.0, from: float = START) -> Vector3:
	var p := raw_at(t)
	var p0 := raw_at(from)
	var mirror := -1.0 if side >= 0 else 1.0
	var dx := (p.x - p0.x) * mirror * hip_height * reach
	# Out of the door before back along the car (the recording's car had its door further back: played
	# as recorded he went out through the bodywork behind a front door, the review shots of 8 Dec).
	var out := absf(p.x - p0.x) / absf(PATH[PATH.size() - 1].y)
	var dz := (p.y - p0.y) * hip_height * reach * smoothstep(OUT_FIRST.x, OUT_FIRST.y, out)
	# The clip's height above its own ground; while still on the seat, the seat's height instead
	# (a car's is not an auto's or a bike's), handed over as he is lifted out.
	var own := ground_y + p.z * hip_height
	var seated := seat_hips.y + (p.z - p0.z) * hip_height
	return Vector3(seat_hips.x + dx, lerpf(seated, own, lift(t)), seat_hips.z + dz)


## Where he lands (hips once still), in the seated frame, at full reach.
static func landing(seat_hips: Vector3, ground_y: float, hip_height: float, side: int) -> Vector3:
	return hips_at(END, seat_hips, ground_y, hip_height, side)


## The scale on the travel that keeps the landing short of something solid `clear` metres from the
## seat along the throw (the throw needs `needed` metres), never below `minimum`.
static func room_scale(clear: float, needed: float, minimum: float = 0.45) -> float:
	if clear < 0.0 or needed <= 0.0:
		return 1.0
	return clampf((clear - 0.35) / needed, minimum, 1.0)
