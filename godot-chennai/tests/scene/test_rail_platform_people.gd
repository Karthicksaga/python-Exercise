extends TestCase
## Platform people posed on the real cast models (G-564): a passenger seated on a platform bench
## with the cast's `sit` clip and the railway's `SeatPose.passenger` rests on the seat (the lowest
## skin of hips and thighs over the seat within 3 cm of its top) with the soles on the deck (within
## 2 cm); a talking passenger plays the `talk` clip. Measured on the skinned vertices themselves.

## How many people of the platform crowd are measured (adults of the crowd cast).
const PEOPLE := 4
const SEAT_TOLERANCE := 0.03
const SOLE_TOLERANCE := 0.02


## World positions of a figure's skinned vertices whose main bone is one of `bones` (plain names).
func _skinned(view: PersonView, bones: PackedStringArray) -> PackedVector3Array:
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
		for b in skin.get_bind_count():
			var bone := skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(String(skin.get_bind_name(b)))
			bind_bone.append(bone)
			wanted.append(1 if bone >= 0 and bones.has(BoneNames.plain(sk.get_bone_name(bone))) else 0)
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
					at += (sk.get_bone_global_pose(bind_bone[bind]) * skin.get_bind_pose(bind) * verts[v]) * w
					total += w
				if total > 0.0:
					out.append(sk.global_transform * (at / total))
	return out


func test_a_seated_passenger_rests_on_the_bench_with_feet_on_the_deck() -> bool:
	var entries: Array[Dictionary] = []
	entries.assign(PeopleManifest.open(PeoplePool.MANIFEST).entries)
	var cast := CastPicker.create(entries)
	var ids := PackedStringArray()
	for k in PEOPLE:
		var id := cast.crowd_person(k * 7, false, false)
		if id != "" and not ids.has(id):
			ids.append(id)
	var pool := PeoplePool.new()
	root.add_child(pool)
	if not assert_eq(await pool.prepare(ids), "", "the cast loads"):
		return true
	# The deck at y = 0; a bench seat whose top is BENCH_TOP up, its front edge HIP_BEHIND_FRONT in
	# front (-Z) of the hip joints and its back BENCH_DEPTH behind that; the figure faces -Z.
	var seat_top := StationLayout.BENCH_TOP
	var front_z := -StationLayout.HIP_BEHIND_FRONT
	var back_z := front_z + StationLayout.BENCH_DEPTH
	# The railway's own fitting (as `RailwayWiring` does while loading), then a fresh figure seated
	# with the result exactly as `Railway.crowd_people` places it, measured here on its own.
	var sitters := BenchSitters.new()
	sitters.fit_all(pool, ids, root)
	await wait_frames(1)
	for id in ids:
		var fit := sitters.get_fit(id)
		if not assert_true(fit != null, "%s: fitted" % id):
			continue
		var hip := Vector3(0, seat_top + fit.hip_above_seat, 0)
		var v := pool.make_view(id)
		root.add_child(v)
		v.global_transform = Transform3D(Basis.IDENTITY, hip - Vector3(0, CityLife.SEAT_HIP, 0))
		v.set_seat(fit.pose)
		for i in 6:
			v.advance(1.0 / 60.0, 3.0)
		await wait_frames(1)
		assert_eq(v.clip, &"sit", "%s: the cast's sit clip" % id)
		var seat_skin := _skinned(v, PackedStringArray(["Hips", "LeftUpLeg", "RightUpLeg"]))
		var lowest_on_seat := INF
		for q in seat_skin:
			# Under and behind the hip joints (the buttocks), over the seat.
			if q.z > -0.06 and q.z < back_z and absf(q.x) < 0.2:
				lowest_on_seat = minf(lowest_on_seat, q.y)
		var soles := _skinned(v, PackedStringArray(["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase", "LeftToe_End", "RightToe_End"]))
		var lowest_sole := INF
		for q in soles:
			lowest_sole = minf(lowest_sole, q.y)
		var hips := v.to_global((v.poser.at(PoseRig.UPLEG[0]) + v.poser.at(PoseRig.UPLEG[1])) * 0.5)
		print("    %s: seat skin %.3f m (bench top %.2f), soles %.3f m, hip joints %.3f m (%.3f above the seat)" % [id, lowest_on_seat, seat_top, lowest_sole, hips.y, fit.hip_above_seat])
		assert_true(absf(hips.y - hip.y) < 0.02, "%s: hip joints where the fit put them" % id)
		assert_true(absf(lowest_on_seat - seat_top) <= SEAT_TOLERANCE, "%s: hips on the bench top (%.3f m off)" % [id, lowest_on_seat - seat_top])
		assert_true(absf(lowest_sole) <= SOLE_TOLERANCE, "%s: soles on the deck (%.3f m off)" % [id, lowest_sole])
		assert_true(v.to_global(v.poser.at(PoseRig.HEAD)).y > hips.y + 0.45, "%s: sitting upright" % id)
		v.queue_free()
	pool.queue_free()
	return true


func test_platform_people_are_adults_and_talkers_play_the_talk_clip() -> bool:
	var entries: Array[Dictionary] = []
	entries.assign(PeopleManifest.open(PeoplePool.MANIFEST).entries)
	var cast := CastPicker.create(entries)
	# Every look the railway can hand out (StationCrowd's 0..7) is an adult of the crowd cast.
	for look in 8:
		var id := cast.crowd_person(look, false, false)
		assert_false(CastPicker.is_minor(cast.entry(id)), "look %d (%s) is an adult" % [look, id])
	var id := cast.crowd_person(3, false, false)
	var pool := PeoplePool.new()
	root.add_child(pool)
	if not assert_eq(await pool.prepare(PackedStringArray([id])), "", "the cast loads"):
		return true
	var v := pool.make_view(id)
	root.add_child(v)
	v.play(&"talk")
	v.advance(1.0 / 60.0, 3.0)
	assert_eq(v.clip, &"talk", "talk clip")
	assert_true(v.player != null and v.player.has_animation(&"talk"), "the cast has a talk clip")
	v.queue_free()
	pool.queue_free()
	return true
