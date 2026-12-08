extends TestCase
## The traffic-signal heads (G-123, G-701) and the artist-model switch (G-770): the box heads stay
## the default; with `SignalHeads.model_id` set, every approach gets one pole instance and one lens
## instance (three draw calls in all), the lit aspect follows the signal, the pole stands off every
## carriageway and faces the traffic, and a mast arm reaches over the road.
const WIDTH := 14.0


static func _road(id: int, points: Array[Vector2]) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = &"primary"
	r.width = WIDTH
	r.lanes = -1
	r.points = PackedVector2Array(points)
	return r


func _crossing() -> TrafficSignals:
	var roads: Array[Road] = []
	var ends: Array[Vector2] = [Vector2(300, 0), Vector2(-300, 0), Vector2(0, 300), Vector2(0, -300)]
	for i in ends.size():
		roads.append(_road(i + 1, [Vector2.ZERO, ends[i]] as Array[Vector2]))
	return TrafficSignals.build(RoadGraph.build(roads, AiArea.vehicle_road))
## True on a carriageway of the crossing (either road, 7 m each side of its centre line).


static func _on_road(p: Vector2) -> bool:
	return absf(p.y) < WIDTH / 2.0 or absf(p.x) < WIDTH / 2.0


func _mm(heads: SignalHeads, i: int) -> MultiMesh:
	return (heads.get_child(i) as MultiMeshInstance3D).multimesh


func _with_model(id: String) -> SignalHeads:
	# The review-only candidates are not in the shipped list: registered for the build only.
	SignalHeads.review_models = REVIEW
	SignalHeads.model_id = id
	var heads := SignalHeads.new()
	SignalHeads.model_id = SignalHeads.RECOMMENDED_MODEL
	SignalHeads.review_models = {}
	root.add_child(heads)
	return heads


func test_the_recommended_model_is_the_default_and_the_box_heads_the_fallback() -> bool:
	assert_eq(SignalHeads.model_id, SignalHeads.RECOMMENDED_MODEL, "the artist model ships by default")
	assert_true(SignalHeads.MODELS.has(SignalHeads.RECOMMENDED_MODEL), "the recommended pick is a known model")
	assert_true(SignalHeads.MODELS[SignalHeads.RECOMMENDED_MODEL].begins_with("res://assets/vehicles/"), "and its file ships (not under the export-excluded assets/real)")
	assert_true(ResourceLoader.exists(SignalHeads.MODELS[SignalHeads.RECOMMENDED_MODEL]), "the shipped model file exists")
	var shipped := SignalHeads.new()
	root.add_child(shipped)
	assert_true(shipped._model == SignalHeads.RECOMMENDED_MODEL, "a default node draws the model")
	var signals := _crossing()
	var heads := _with_model("")
	root.add_child(heads)
	heads.use(signals)
	heads.refresh(Vector2.ZERO)
	var n := _mm(heads, 0).instance_count
	assert_true(n >= 4, "the crossing's approaches get poles (%d)" % n)
	assert_eq(_mm(heads, 1).instance_count, n * 3, "three lamps per pole")
	assert_eq(_mm(heads, 2).instance_count, n, "one stop line per approach")
	return true


## The review-only candidates (not exported), registered for the model test below.
const REVIEW: Dictionary[String, String] = {
	"kerb_ferreira": "res://assets/real/signals/sig2_kerb_ferreira.glb",
	"mast_kunkun": "res://assets/real/signals/sig1_mast_kunkun.glb",
}


func test_an_artist_model_draws_one_pole_and_one_lens_per_approach() -> bool:
	var ids: Array[String] = []
	ids.append_array(SignalHeads.MODELS.keys())
	ids.append_array(REVIEW.keys())
	for id: String in ids:
		var signals := _crossing()
		var heads := _with_model(id)
		heads.blocked = func(p: Vector2) -> bool: return _on_road(p)
		heads.use(signals)
		heads.refresh(Vector2.ZERO)
		var n := _mm(heads, 0).instance_count
		assert_true(n >= 4, "%s: approaches drawn (%d)" % [id, n])
		assert_eq(_mm(heads, 1).instance_count, n, "%s: one lens instance per pole (three draw calls in all)" % id)
		assert_eq(_mm(heads, 2).instance_count, n, "%s: one stop line per approach" % id)
		var body := _mm(heads, 0).mesh
		assert_true(body.get_surface_count() <= 2, "%s: the body is %d surfaces" % [id, body.get_surface_count()])
		var lens := _mm(heads, 1).mesh as ArrayMesh
		assert_eq(lens.get_surface_count(), 1, "%s: the three aspects are one lens surface" % id)
		var aspects: Dictionary[int, bool] = {}
		var aspect_uv: PackedVector2Array = lens.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		for c: Vector2 in aspect_uv:
			aspects[roundi(c.x)] = true
		assert_eq(aspects.size(), 3, "%s: red, amber and green lens vertices (UV.x)" % id)
		for i in n:
			var a := signals.approaches_near(Vector2.ZERO, SignalHeads.REACH)[i]
			var t := heads.placed[i]
			var foot := SignalHeads.foot_of(a, heads.blocked)
			assert_true(foot.x < INF and not _on_road(foot), "%s: pole %d stands off the carriageways" % [id, i])
			assert_true(t.origin.distance_to(WorldOrigin.to_scene(foot, 0.0)) < 0.01, "%s: pole %d at its kerb foot (%s vs %s, dir %s)" % [id, i, t.origin, WorldOrigin.to_scene(foot, 0.0), a.dir])
			var toward := Vector3(-a.dir.x, 0.0, -a.dir.y)
			assert_true((t.basis * Vector3.BACK).normalized().dot(toward) > 0.99, "%s: head %d faces the oncoming traffic (%s vs %s)" % [id, i, t.basis * Vector3.BACK, toward])
	return true


func test_the_lit_aspect_follows_the_signal_on_the_right_lens() -> bool:
	var signals := _crossing()
	var heads := _with_model("kerb_sinowatcher")
	heads.use(signals)
	heads.refresh(Vector2.ZERO)
	var seen: Dictionary[int, bool] = {}
	var steps := int(ceil(signals.cycle * 60.0)) + 60
	for s in steps:
		signals.update(1.0 / 60.0, PackedVector2Array())
		heads.refresh(Vector2.ZERO)
		var shown := signals.approaches_near(Vector2.ZERO, SignalHeads.REACH)
		for i in shown.size():
			var state := signals.light_for(shown[i])
			var lit := heads.lit[i]
			if lit != SignalHeads.LIT_INDEX[state]:
				return assert_true(false, "lens %d lit %d but the signal shows %d at step %d" % [i, lit, state, s])
			seen[state] = true
	assert_eq(seen.size(), 3, "a whole cycle shows red, amber and green on the lenses")
	return true


func test_a_mast_arm_reaches_over_the_road_from_the_kerb_pole() -> bool:
	var signals := _crossing()
	var heads := _with_model("mast_kunkun")
	heads.blocked = func(p: Vector2) -> bool: return _on_road(p)
	heads.use(signals)
	heads.refresh(Vector2.ZERO)
	var shown := signals.approaches_near(Vector2.ZERO, SignalHeads.REACH)
	for i in shown.size():
		var a := shown[i]
		var t := heads.placed[i]
		var tip := t * Vector3(6.0, 5.0, 0.0)
		var foot2 := Vector2(t.origin.x, t.origin.z)
		var tip2 := Vector2(tip.x, tip.z)
		var centre := a.point
		var side_before := (foot2 - centre).dot(Vector2(a.dir.y, -a.dir.x))
		var side_after := (tip2 - centre).dot(Vector2(a.dir.y, -a.dir.x))
		assert_true(absf(side_after) < absf(side_before), "arm %d reaches toward the road's centre line (%.1f m to %.1f m)" % [i, side_before, side_after])
	return true


func test_a_pole_with_no_free_kerb_is_not_drawn() -> bool:
	var signals := _crossing()
	var heads := _with_model("kerb_ferreira")
	heads.blocked = func(_p: Vector2) -> bool: return true
	heads.use(signals)
	heads.refresh(Vector2.ZERO)
	var n := _mm(heads, 0).instance_count
	for i in n:
		assert_true(heads.placed[i].basis.get_scale().length() < 0.001, "pole %d has no kerb, so no pole" % i)
	return true


## The shipped signal head is CC BY 4.0 (`docs/handover-2026-11-29/signals_licences.md`): the ABOUT
## page credits it by its title and artist, from its manifest, as it does the transport models.
func test_the_signal_head_model_is_credited_in_the_game() -> bool:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/signals/sig5_kerb_sinowatcher.json"))
	if not assert_true(manifest is Dictionary and (manifest as Dictionary).has("credit"), "the signal head has a manifest with its credit"):
		return true
	var credit: Dictionary = (manifest as Dictionary)["credit"]
	assert_eq(str(credit["artist"]), "Signalrenders", "the artist")
	assert_true(SignalHeads.MODELS.values().has("res://assets/vehicles/signals/" + str((manifest as Dictionary)["model"])), "the manifest names the shipped model")
	var text := ModelCredits.text()
	assert_true(text.contains("\"%s\" (%s), CC BY 4.0" % [str(credit["name"]), str(credit["artist"])]), "the ABOUT text credits it")
	assert_true(text.begins_with(Tr.t("about.models")), "under the models heading")
	return true


func test_each_head_gets_a_countdown_a_lamp_glow_and_pole_bands() -> bool:
	# G-1441: three more instances per head (countdown box, glow, bands); the countdown shows the
	# seconds the light has left (blank on amber), the glow sits on the lit lens.
	var signals := _crossing()
	var heads := _with_model("kerb_sinowatcher")
	heads.use(signals)
	heads.refresh(Vector2.ZERO)
	var n := _mm(heads, 0).instance_count
	assert_true(n >= 4, "the crossing has heads (%d)" % n)
	assert_eq(heads.get_child_count(), 6, "poles, lenses, stop lines, countdowns, glows, bands")
	for i in range(3, 6):
		assert_eq(_mm(heads, i).instance_count, n, "one instance per head in layer %d" % i)
	var seen_blank := false
	var seen_numbers: Dictionary[int, bool] = {}
	for s in int(ceil(signals.cycle * 10.0)):
		signals.update(0.1, PackedVector2Array())
		heads.refresh(Vector2.ZERO)
		var shown := signals.approaches_near(Vector2.ZERO, SignalHeads.REACH)
		for i in shown.size():
			var light := signals.light_for(shown[i])
			var want := SignalHeads.count_for(light, signals.remaining(shown[i].junction, shown[i].group))
			if heads.counted[i] != want:
				return assert_true(false, "countdown %d shows %d, expected %d" % [i, heads.counted[i], want])
			if want < 0:
				seen_blank = true
			else:
				assert_true(want >= 1 and want <= SignalHeads.COUNT_MAX, "two digits at most (%d)" % want)
				seen_numbers[want] = true
	assert_true(seen_blank, "the countdown goes blank on amber")
	assert_true(seen_numbers.has(1) and seen_numbers.size() > 10, "it counts down to 1 through many numbers (%d)" % seen_numbers.size())
	assert_eq(SignalHeads.count_for(TrafficSignals.GREEN, 7.2), 8, "7.2 s left shows 8")
	assert_eq(SignalHeads.count_for(TrafficSignals.RED, 250.0), SignalHeads.COUNT_MAX, "capped at two digits")
	# The glow sits on the lit lens, in front of the pole's head.
	for i in n:
		var head := heads.placed[i]
		var glow_at := heads.glows[i]
		var lens := head * heads._lens_at[heads.lit[i]]
		assert_true(glow_at.distance_to(lens) < 0.2, "glow %d on the lit lens (%.2f m off)" % [i, glow_at.distance_to(lens)])
	return true
