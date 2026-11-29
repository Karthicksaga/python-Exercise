class_name BenchSitters
extends RefCounted
## Each platform person's seat on a bench, fitted to their own body (G-564). One shared
## `SeatPose.passenger` left the cast's bodies 0.4 to 7.7 cm into or above the seat and some soles
## 3 cm in the air (measured: the cast differs in how far their hip joints sit above the skin under
## them, and saris and veshtis hang lower than trousers). So, once per person while the game loads,
## the figure is sat on a bench with the cast's `sit` clip and the passenger pose, the lowest skin
## of the hips and thighs over the seat and the lowest sole are read from the skinned vertices, and
## the hip height and the feet are corrected (twice) until both rest where they should.

const SEAT_BONES: PackedStringArray = ["Hips", "LeftUpLeg", "RightUpLeg"]
const SOLE_BONES: PackedStringArray = ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase", "LeftToe_End", "RightToe_End"]
## What rests on the seat: the skin under the hip joints and behind them (the buttocks), from UNDER
## metres ahead of the hip joints to the seat's back, within HALF_WIDTH to either side. The thighs
## further forwards slope down to the knees, and a sari or veshti hangs below them in front of the
## seat, so they do not count (measured: counting them sank the fit by up to 37 cm).
const UNDER := 0.06
const HALF_WIDTH := 0.2


## A person's fitted seat: the pose, and their hip joints' height above the seat's top.
class Fit:
	extends RefCounted
	var pose: SeatPose
	var hip_above_seat: float = StationLayout.HIP_ABOVE_SEAT
	## What the last measurement left: lowest seat skin minus the seat top, lowest sole minus the deck.
	var seat_miss: float = 0.0
	var sole_miss: float = 0.0


var fits: Dictionary[String, Fit] = {}


## Fits everyone in `ids` from `pool` (main thread; the views are made under `parent` and freed).
func fit_all(pool: PeoplePool, ids: PackedStringArray, parent: Node) -> void:
	for id in ids:
		if fits.has(id) or not pool.has_person(id):
			continue
		var v := pool.make_view(id)
		if v == null:
			continue
		parent.add_child(v)
		fits[id] = fit(v)
		v.queue_free()


## The fit for a person, or null (then the shared default pose is used).
func get_fit(id: String) -> Fit:
	return fits.get(id, null)


## Sits `view` on a bench at the origin (deck y = 0 under its own origin's x/z) and fits the pose.
static func fit(view: PersonView) -> Fit:
	var f := Fit.new()
	var seat_top := StationLayout.BENCH_TOP
	var hip_above := StationLayout.HIP_ABOVE_SEAT
	var foot_lift := 0.0
	for pass_i in 3:
		var pose := SeatPose.passenger(CityLife.SEAT_HIP, seat_top + hip_above)
		pose.foot.y -= foot_lift
		var base := view.global_transform.origin
		view.global_transform = Transform3D(Basis.IDENTITY, Vector3(base.x, seat_top + hip_above - CityLife.SEAT_HIP, base.z))
		view.set_seat(pose)
		view.advance(1.0 / 60.0, 3.0)
		var m := measure(view, seat_top + hip_above)
		f.pose = pose
		f.hip_above_seat = hip_above
		f.seat_miss = m.x - seat_top
		f.sole_miss = m.y
		if pass_i == 2 or (absf(f.seat_miss) < 0.005 and absf(f.sole_miss) < 0.005):
			break
		# Raise (or lower) the hips by what the seat skin missed; move the ankles by what the soles did.
		hip_above -= f.seat_miss
		foot_lift += f.sole_miss
	return f


## (lowest skin of hips and thighs over the seat, lowest sole) in world height, for a figure seated
## with its hip joints at `hip_y`, facing -Z, the seat's front HIP_BEHIND_FRONT ahead of the hips.
static func measure(view: PersonView, hip_y: float) -> Vector2:
	var o := view.global_transform.origin
	var back_z := o.z - StationLayout.HIP_BEHIND_FRONT + StationLayout.BENCH_DEPTH
	var seat := INF
	for q in skinned(view, SEAT_BONES):
		if q.z > o.z - UNDER and q.z < back_z and absf(q.x - o.x) < HALF_WIDTH:
			seat = minf(seat, q.y)
	var sole := INF
	for q in skinned(view, SOLE_BONES):
		sole = minf(sole, q.y)
	if is_inf(seat):
		seat = hip_y - StationLayout.HIP_ABOVE_SEAT
	return Vector2(seat, 0.0 if is_inf(sole) else sole)


## World positions of the near body's skinned vertices whose strongest bone is one of `bones`.
static func skinned(view: PersonView, bones: PackedStringArray) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in view.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).ends_with("_LOD1") or mi.skin == null or mi.mesh == null:
			continue
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk == null:
			continue
		var skin := mi.skin
		var bind_bone := PackedInt32Array()
		var wanted := PackedByteArray()
		var bind_xf: Array[Transform3D] = []
		for b in skin.get_bind_count():
			var bone := skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(String(skin.get_bind_name(b)))
			bind_bone.append(bone)
			wanted.append(1 if bone >= 0 and bones.has(BoneNames.plain(sk.get_bone_name(bone))) else 0)
			bind_xf.append(sk.get_bone_global_pose(bone) * skin.get_bind_pose(b) if bone >= 0 else Transform3D.IDENTITY)
		var to_world := sk.global_transform
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var vb: Variant = arrays[Mesh.ARRAY_BONES]
			var vw: Variant = arrays[Mesh.ARRAY_WEIGHTS]
			if vb == null or vw == null:
				continue
			var vbones: PackedInt32Array = vb
			var vweights: PackedFloat32Array = vw
			var per := vbones.size() / maxi(1, verts.size())
			for v in verts.size():
				var best := 0
				for k in per:
					if vweights[v * per + k] > vweights[v * per + best]:
						best = k
				if wanted[vbones[v * per + best]] == 0:
					continue
				var at := Vector3.ZERO
				var total := 0.0
				for k in per:
					var w := vweights[v * per + k]
					var bind := vbones[v * per + k]
					if w <= 0.0 or bind_bone[bind] < 0:
						continue
					at += (bind_xf[bind] * verts[v]) * w
					total += w
				if total > 0.0:
					out.append(to_world * (at / total))
	return out
