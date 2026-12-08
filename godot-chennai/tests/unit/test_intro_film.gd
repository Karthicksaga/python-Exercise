extends TestCase
## The opening film (G-985): one continuous timeline from the dark title to the hand-over, every
## camera point inside the streets that are loaded round the start (on Low too), a camera that never
## jumps, the short opening and reduced motion, the phone (Low) path, the skip, the setting that is
## remembered, and a frame that costs next to nothing on the main thread.

const SETTINGS_PATH := "user://test_intro_settings.cfg"
## Low streams this far round the player (QualitySettings TABLE[LOW]); the film keeps a margin.
const MARGIN := 30.0

var source: RegionalWorldSource


func before_each() -> void:
	source = RegionalWorldSource.new()
	source.open_index()


func _films() -> Array[IntroTimeline]:
	var out: Array[IntroTimeline] = []
	for preset: int in [QualitySettings.LOW, QualitySettings.MEDIUM, QualitySettings.HIGH]:
		for full: bool in [true, false]:
			out.append(IntroTimeline.make(full, preset, false))
	out.append(IntroTimeline.make(true, QualitySettings.HIGH, true))
	return out


func test_one_continuous_timeline_that_ends_at_the_hand_over() -> bool:
	for film in _films():
		var phases := film.phases()
		var order: Array[int] = []
		for p in phases:
			order.append(int(p["phase"]))
		assert_eq(order, [IntroTimeline.Phase.DARK, IntroTimeline.Phase.GLIDE, IntroTimeline.Phase.HOLD, IntroTimeline.Phase.SETTLE, IntroTimeline.Phase.DONE], "one sequence, in order, no montage")
		assert_eq(float(phases[0]["seconds"]), -1.0, "the dark waits for loading")
		assert_eq(float(phases[2]["seconds"]), -1.0, "the hold waits for the player")
		assert_true(float(phases[1]["seconds"]) >= 0.0 and float(phases[3]["seconds"]) >= 0.0, "the crane and the settle have lengths")
		assert_eq(int(phases[phases.size() - 1]["phase"]), IntroTimeline.Phase.DONE, "it ends at the hand-over")
		# The crane ends exactly where the hold begins.
		var end := film.glide_pose(1.0)
		var hold := film.hold_pose(0.0)
		for field: String in ["back", "side", "up", "look_ahead", "look_side", "look_up"]:
			assert_near(float(end[field]), float(hold[field]), 0.001, "crane → hold is continuous (%s)" % field)
	return true


func test_the_camera_never_jumps_and_stays_above_the_street() -> bool:
	for film in _films():
		var last: Array[Vector3] = []
		var fastest := 0.0
		var lowest := INF
		var n := 2400
		for i in n + 1:
			var u := float(i) / float(n)
			var pts := IntroTimeline.world_pose(Vector2.ZERO, 0.3, film.glide_pose(u))
			lowest = minf(lowest, pts[0].y)
			if not last.is_empty() and film.glide > 0.0:
				fastest = maxf(fastest, pts[0].distance_to(last[0]) / (film.glide / float(n)))
			last = pts
		for i in 1200:
			var pts := IntroTimeline.world_pose(Vector2.ZERO, 0.3, film.hold_pose(float(i) * 0.1))
			lowest = minf(lowest, pts[0].y)
		assert_true(fastest < 26.0, "the crane moves under 26 m/s (%.1f)" % fastest)
		assert_true(lowest >= 3.5, "the camera stays at least 3.5 m up until the settle (%.1f)" % lowest)
	return true


func test_every_camera_point_is_inside_the_loaded_world() -> bool:
	var low_reach := float(QualitySettings.values(QualitySettings.LOW)["load_distance"]) - MARGIN
	var bounds := source.get_bounds()
	var size := source.get_chunk_size()
	for film in _films():
		assert_true(film.reach() <= low_reach, "the film stays within %.0f m of the start (%.0f)" % [low_reach, film.reach()])
		# Round the game's start (the road nearest SPAWN_NEAR), whichever way the street runs.
		for k in 8:
			var yaw := float(k) * TAU / 8.0
			var start := CityWorld.SPAWN_NEAR
			var samples := film.glide_samples(16)
			samples.append(film.hold_pose(0.0))
			for s in samples:
				var eye := IntroTimeline.world_pose(start, yaw, s)[0]
				var at := Vector2(eye.x, eye.z)
				assert_true(bounds.has_point(at), "camera point %s is inside the world's bounds" % at)
				assert_false(source.chunks_near(at, size).is_empty(), "the ground under %s is in the world's chunks" % at)
	return true


func test_phone_short_and_reduced_motion_paths() -> bool:
	var low := IntroTimeline.make(true, QualitySettings.LOW, false)
	var high := IntroTimeline.make(true, QualitySettings.HIGH, false)
	assert_true(low.glide < high.glide, "Low: a shorter crane (%.0f s, High %.0f s)" % [low.glide, high.glide])
	assert_eq(low.rise, 0.0, "Low: the picture cuts in (no full-screen fade on a weak phone)")
	assert_true(low.reach() < high.reach(), "Low: the crane starts closer (%.0f m)" % low.reach())
	var short := IntroTimeline.make(false, QualitySettings.HIGH, false)
	assert_eq(short.glide, 0.0, "short opening: no crane")
	assert_true(short.dark_min < high.dark_min and short.settle < high.settle, "short opening: a shorter logo and settle")
	var calm := IntroTimeline.make(true, QualitySettings.HIGH, true)
	assert_false(calm.full, "reduced motion plays the short opening")
	assert_eq(calm.settle, 0.0, "reduced motion: a cut at the end, no move")
	assert_eq(calm.shake(3.0, 1.0), Vector2.ZERO, "reduced motion: no wobble")
	assert_eq(calm.hold_pose(0.0), calm.hold_pose(17.0), "reduced motion: the hold holds still")
	var wobble := high.shake(2.0, 1.0)
	assert_true(wobble.length() > 0.0 and wobble.length() < 0.01, "the handheld wobble is small (%.4f rad)" % wobble.length())
	return true


func test_roofs_lift_the_crane_smoothly() -> bool:
	var film := IntroTimeline.make(true, QualitySettings.HIGH, false)
	var roofs := PackedFloat32Array()
	roofs.resize(24)
	roofs.fill(0.0)
	roofs[16] = 30.0
	film.fit_lifts(roofs)
	var at := film.glide_samples(24)[16]
	var lifted := film.glide_pose(16.0 / 23.0)
	assert_true(float(lifted["up"]) >= 30.0 + 2.5 - 0.01, "the camera clears the 30 m roof (%.1f m)" % float(lifted["up"]))
	assert_true(film.lifts[13] > 0.0 and film.lifts[19] > 0.0, "it rises before the roof and comes down after it")
	assert_eq(film.lifts[0], 0.0, "far from the roof nothing changes")
	assert_true(float(at["up"]) < 30.0, "the test roof really was in the way")
	return true


func test_the_setting_is_remembered() -> bool:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	var s := IntroSettings.new(SETTINGS_PATH)
	assert_true(s.full, "the full opening by default")
	assert_contains(s.label(), "Full", "the row says Full")
	s.toggle()
	assert_false(s.full, "skip next time")
	var again := IntroSettings.new(SETTINGS_PATH)
	assert_false(again.full, "the next launch remembers the short opening")
	assert_contains(again.label(), "Short", "the row says Short")
	again.set_full(true)
	assert_true(IntroSettings.new(SETTINGS_PATH).full, "and back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	return true


func test_any_press_skips_but_not_moves_or_releases() -> bool:
	var key := InputEventKey.new()
	key.pressed = true
	assert_true(IntroOverlay.is_skip_press(key), "a key")
	key.echo = true
	assert_false(IntroOverlay.is_skip_press(key), "not a key repeat")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	assert_true(IntroOverlay.is_skip_press(tap), "a tap")
	tap.pressed = false
	assert_false(IntroOverlay.is_skip_press(tap), "not a release")
	var pad := InputEventJoypadButton.new()
	pad.pressed = true
	assert_true(IntroOverlay.is_skip_press(pad), "a pad button")
	assert_false(IntroOverlay.is_skip_press(InputEventMouseMotion.new()), "not a mouse move")
	return true


## The director on its own: the crane, a skip that cuts to the hold through black, and a settle that
## ends exactly on the follow camera, which takes over on that frame; each frame is cheap.
func test_director_skip_settle_and_hand_over() -> bool:
	var scene := Node3D.new()
	root.add_child(scene)
	var follow := Camera3D.new()
	scene.add_child(follow)
	follow.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.3, -1)), Vector3(1.0, 1.8, 5.6))
	follow.fov = 60.0
	var film := IntroTimeline.make(true, QualitySettings.MEDIUM, false)
	var d := IntroDirector.make(film)
	scene.add_child(d)
	d.set_process(false)
	d.begin_glide(Vector2(10.0, 20.0), 0.4, 0.0)
	assert_eq(d.phase, IntroTimeline.Phase.GLIDE, "the crane runs")
	assert_true(d.camera.current, "the film's camera draws")
	var start := d.camera.global_position
	# The crane eases in (smootherstep): after 3 s of 14 it has left the start.
	for i in 180:
		d.step(1.0 / 60.0)
	assert_true(d.camera.global_position.distance_to(start) > 1.0, "the crane moves (%.1f m)" % d.camera.global_position.distance_to(start))
	assert_true(d.skip(), "the crane can be skipped")
	var darkest := 0.0
	for i in 40:
		d.step(1.0 / 60.0)
		darkest = maxf(darkest, d.dip)
	assert_eq(d.phase, IntroTimeline.Phase.HOLD, "a skip cuts to the hold")
	assert_true(darkest > 0.95 and d.dip == 0.0, "through a short dip to black (%.2f), then clear" % darkest)
	var handed := [0]
	d.handed_off.connect(func() -> void: handed[0] = int(handed[0]) + 1)
	d.begin_settle(follow)
	var frames := 0
	while not d.is_done() and frames < 1000:
		d.step(1.0 / 60.0)
		frames += 1
	assert_eq(int(handed[0]), 1, "handed over once")
	assert_near(float(frames), film.settle * 60.0, 1.5, "the settle lasts its length (%d frames)" % frames)
	assert_true(follow.current and not d.camera.current, "the follow camera takes over on the last frame")
	assert_true(d.camera.global_transform.is_equal_approx(follow.global_transform), "the film's last frame is exactly the follow camera's view")
	assert_near(d.camera.fov, 60.0, 0.001, "and its field of view")
	assert_false(d.skip(), "nothing left to skip")
	# Wall-clock timing on a shared machine: the average is the claim; a single slow frame (the first
	# call, or the OS taking the thread) is allowed, a pattern of them is not.
	var average := float(d.stats["total_usec"]) / float(d.stats["steps"])
	assert_true(average < 500.0, "a film frame costs well under 1 ms of script on average (%.0f µs)" % average)
	assert_true(int(d.stats.get("over_2ms", 0)) <= 2, "at most two frames over 2 ms in %d (%d; worst %d µs)" % [int(d.stats["steps"]), int(d.stats.get("over_2ms", 0)), int(d.stats["max_usec"])])
	scene.queue_free()
	return true


func test_skip_in_the_settle_hands_over_at_once() -> bool:
	var scene := Node3D.new()
	root.add_child(scene)
	var follow := Camera3D.new()
	scene.add_child(follow)
	var d := IntroDirector.make(IntroTimeline.make(true, QualitySettings.HIGH, false))
	scene.add_child(d)
	d.set_process(false)
	d.begin_glide(Vector2.ZERO, 0.0, 0.0)
	d.step(0.5)
	d.begin_settle(follow)
	d.step(1.0 / 60.0)
	assert_true(d.is_settling(), "settling")
	assert_true(d.skip(), "skip")
	assert_true(d.is_done() and follow.current, "handed over on the same frame")
	scene.queue_free()
	return true


func test_overlay_mirrors_the_real_steps_and_fits_a_small_phone() -> bool:
	var o := IntroOverlay.new()
	o.reduced_motion = true
	root.add_child(o)
	o.set_progress(2, 5, "Building the streets around you…", "")
	assert_eq(o.lit_segments(), 2, "one lit segment per finished step")
	assert_eq(o.progress_text(), "Building the streets around you…", "the real step's name")
	o.set_progress(5, 5, "", "")
	assert_eq(o.lit_segments(), 5, "all lit when loading is done")
	o.set_bars(1.0)
	var view := o.get_viewport().get_visible_rect().size
	var bar := o.bar_height()
	assert_true(bar >= IntroOverlay.BAR_MIN and bar <= view.y * 0.13, "bars take a small share of the screen (%.0f px of %.0f)" % [bar, view.y])
	o.set_logo(10.0, 1.0)
	o.set_bars(0.0)
	assert_eq(o.bars(), 0.0, "bars can leave")
	o.queue_free()
	return true
