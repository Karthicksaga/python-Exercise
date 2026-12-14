class_name WorkPoses
extends RefCounted
## What the people at a road works site do with their bodies (G-638), on a figure's `PoseRig` after
## its clip, with the two-bone arm solver (as `PlacePoses`): digging with a shovel, carrying an iron
## basin on the head, waving a flag at the traffic. Each returns where its tool goes (figure frame),
## or null. Every target is a point of the figure's frame, and the spine bend is applied only on a
## freshly played clip (the caller poses figures that are seen and near, which are advanced every
## frame), so the pose never accumulates.

## Seconds of one shovelful and one wave.
const DIG := 2.6
const WAVE := 1.4


## 0 to 1 over a dig: the blade pushed in (0 to 0.35), lifted and tipped (to 0.75), back down.
static func _dig_phase(t: float) -> float:
	return fposmod(t, DIG) / DIG


static func hips(r: PoseRig) -> Vector3:
	return (r.at(PoseRig.UPLEG[0]) + r.at(PoseRig.UPLEG[1])) * 0.5


## Digging: bent forward, the right hand low on the handle, the left at its top, the blade going
## into the ground in front and coming up with a load. Returns the shovel's transform.
static func dig(r: PoseRig, t: float) -> Transform3D:
	var u := _dig_phase(t)
	var lift := 0.0
	if u > 0.35:
		lift = sin((u - 0.35) / 0.65 * PI)
	var lean := 0.42 + 0.12 * (1.0 - lift)
	r.bend(PoseRig.SPINE, Vector3.RIGHT, -lean * 0.5)
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, -lean * 0.5)
	var h := hips(r)
	var tip := Vector3(h.x + 0.08, 0.02 + lift * 0.38, h.z - 0.78 + lift * 0.12)
	if u < 0.35:
		tip.y = 0.02 - 0.08 * sin(u / 0.35 * PI)
	var dir := Vector3(-0.08, 0.86 - lift * 0.25, 0.5 + lift * 0.2).normalized()
	var low := tip + dir * 0.52
	var top := tip + dir * 1.02
	HandReach.place_palm(r, 1, low, h + Vector3(0.7, 0.1, 0.3), Vector3(-0.3, -0.4, -0.85))
	HandReach.place_palm(r, 0, top, h + Vector3(-0.7, 0.3, 0.4), Vector3(0.6, 0.1, -0.75))
	r.curl_fingers(0, 0.9)
	r.curl_fingers(1, 0.9)
	var x := Vector3.RIGHT
	var z := x.cross(dir).normalized()
	x = dir.cross(z).normalized()
	return Transform3D(Basis(x, dir, z), tip)


## Carrying an iron basin on the head, both hands up at its rim. Returns the basin's transform.
static func carry(r: PoseRig, t: float) -> Transform3D:
	var head := r.at(PoseRig.HEAD)
	var sway := sin(t * 1.7) * 0.01
	var foot := head + Vector3(sway, 0.13, 0.02)
	HandReach.place_palm(r, 0, foot + Vector3(-0.24, 0.07, 0.0), head + Vector3(-0.7, -0.2, 0.1), Vector3(0.3, 0.9, 0.0))
	HandReach.place_palm(r, 1, foot + Vector3(0.24, 0.07, 0.0), head + Vector3(0.7, -0.2, 0.1), Vector3(-0.3, 0.9, 0.0))
	r.curl_fingers(0, 0.6)
	r.curl_fingers(1, 0.6)
	return Transform3D(Basis.IDENTITY, foot)


## Waving traffic past with a flag in the right hand, held out and swung. Returns the flag's
## transform (its grip).
static func flag(r: PoseRig, t: float) -> Transform3D:
	var shoulder := r.at(PoseRig.ARM[1])
	var swing := sin(t / WAVE * TAU)
	var grip := shoulder + Vector3(0.42 + 0.06 * swing, 0.18 + 0.12 * swing, -0.2)
	HandReach.place_palm(r, 1, grip, shoulder + Vector3(0.5, -0.6, 0.3), Vector3(0.2, 0.3, -0.9))
	r.curl_fingers(1, 0.9)
	var tilt := Basis(Vector3(0, 0, 1), -0.35 * swing - 0.2)
	return Transform3D(tilt, grip)
