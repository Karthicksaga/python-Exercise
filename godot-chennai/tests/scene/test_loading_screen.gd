extends TestCase
## The loading screen (G-166, the film of G-577): the real steps in order with a state each, a bar
## that moves only when a real step finishes, a tip that changes only between steps, Tamil only where
## translated, the slow-load line, the failure with TRY AGAIN and CLOSE. The film of game stills is
## the only thing that moves on its own; it stops on failure, and with reduced motion nothing runs.

const LOADING := preload("res://src/ui/loading_screen/loading_screen.tscn")


func _make(reduced: bool = false) -> LoadingScreen:
	var vp := SubViewport.new()
	vp.size = Vector2i(915, 412)
	root.add_child(vp)
	var l: LoadingScreen = LOADING.instantiate()
	l.reduced_motion = reduced
	vp.add_child(l)
	l.set_steps(Main.STEPS)
	return l


func test_steps_have_a_state_and_the_bar_moves_only_on_real_completion() -> bool:
	var l := _make()
	await wait_frames(2)
	for i in Main.STEPS.size():
		assert_eq(l.state_of(i), &"waiting", "step %d waits" % i)
	assert_eq(l.bar_fraction(), 0.0, "an empty bar at the start")
	l.begin_step(0)
	assert_eq(l.state_of(0), &"current", "the first step is current")
	assert_eq(l.bar_fraction(), 0.0, "starting a step does not move the bar")
	await wait_frames(30)
	assert_eq(l.bar_fraction(), 0.0, "and neither does time")
	l.finish_step(0)
	assert_eq(l.state_of(0), &"done", "finished")
	assert_near(l.bar_fraction(), 1.0 / Main.STEPS.size(), 0.0001, "one step, one share of the bar")
	# Every other step (Main has five since the railway's "Running the trains", G-333).
	for i in range(1, Main.STEPS.size()):
		l.begin_step(i)
		l.finish_step(i)
	assert_eq(l.bar_fraction(), 1.0, "all steps: a full bar")
	assert_eq(l.lit_segments(), Main.STEPS.size(), "every step counted")
	return true


func test_tip_changes_only_between_steps() -> bool:
	var l := _make()
	l.begin_step(0)
	var first := l.tip_text()
	await wait_frames(60)
	assert_eq(l.tip_text(), first, "no change while the step runs")
	l.finish_step(0)
	assert_eq(l.tip_text(), first, "none on finishing either")
	l.begin_step(1)
	assert_true(l.tip_text() != first and l.tip_text() != "", "a new step, a new tip")
	assert_false(l.is_physics_processing(), "no physics step")
	return true


## Changed on purpose with G-577: the static screen became a film. Only the film moves; the bar and
## the tip still change only with real steps (above), the film stops on failure, and with reduced
## motion nothing runs on its own (as the whole screen did before).
func test_the_film_plays_and_nothing_else_moves_by_itself() -> bool:
	var l := _make()
	l.begin_step(0)
	var arrived := await wait_until(func() -> bool:
		l._collect()
		return l.reel_size() == LoadingScreen.SHOTS.size(), 600)
	assert_true(arrived, "every still arrives from the loader's threads (%d of %d)" % [l.reel_size(), LoadingScreen.SHOTS.size()])
	assert_true(l.film_running(), "the film runs while the screen is shown")
	var t0 := l.film_time()
	await wait_frames(20)
	assert_true(l.film_time() > t0, "and its time moves")
	assert_true(l.film_time() - t0 <= 20.0 * LoadingScreen.MAX_STEP + 0.001, "never faster than the cap per frame")
	assert_eq(l.bar_fraction(), 0.0, "the bar does not move with the film")
	l.visible = false
	assert_false(l.film_running(), "hidden: the film stops")
	l.visible = true
	assert_true(l.film_running(), "shown again: it goes on")
	l.fail(0, "x")
	assert_false(l.film_running(), "a failure stops the film")
	var calm := _make(true)
	calm.begin_step(0)
	await wait_frames(10)
	assert_false(calm.is_processing() or calm.is_physics_processing(), "reduced motion: nothing runs on its own")
	assert_eq(calm.film_time(), 0.0, "and the film does not advance")
	return true


func test_tamil_only_where_translated() -> bool:
	var l := _make()
	for i in Main.STEPS.size():
		assert_eq(l.tamil_text(i), Tr.raw(String(LoadingScreen.STEP_KEYS[Main.STEPS[i]]), "ta"), "step %d" % i)
		assert_true(l.tamil_text(i) != "", "step %d has Tamil" % i)
	l.set_steps(PackedStringArray(["Some step without Tamil"]))
	assert_eq(l.tamil_text(0), "", "no key: English alone")
	var font := TitleFonts.tamil()
	for key: String in LoadingScreen.STEP_KEYS.values():
		for c in Tr.raw(key, "ta"):
			assert_true(c == " " or font.has_char(c.unicode_at(0)), "Tamil glyph U+%04X is in the font" % c.unicode_at(0))
	return true


func test_slow_line_and_failure() -> bool:
	var l := _make()
	l.begin_step(2)
	assert_eq(l.slow_text(), "", "nothing slow at first")
	l.show_slow(2, 15)
	assert_contains(l.slow_text(), "Building the streets around you", "the slow line names the step")
	assert_contains(l.slow_text(), "15 s", "and how long")
	l.fail(2, "The ground's collider did not appear.")
	assert_eq(l.state_of(2), &"failed", "the failed row is marked")
	assert_eq(l.slow_text(), "", "the slow line gives way to the failure")
	assert_contains(l.step_text(), "Could not finish: Building the streets around you", "what failed")
	await wait_frames(2)
	assert_true(l.get_viewport().gui_get_focus_owner() == l.find_child("Retry", true, false), "TRY AGAIN has the focus")
	assert_eq(l.lit_segments(), 0, "a failed step is not counted as done")
	return true


## G-1020, G-1021: a slow step names the last stage the boot log reached, and a safe start says why
## in one amber line that stays inside the screen at the smallest phone size.
func test_slow_line_names_the_last_stage_and_the_note_fits() -> bool:
	var l := _make()
	l.begin_step(2)
	l.show_slow(2, 25, "city set up, streets round the start building")
	assert_contains(l.slow_text(), "city set up, streets round the start building", "the slow line names the last stage")
	assert_contains(l.slow_text(), "25 s", "and how long")
	assert_eq(l.note_text(), "", "no note on a normal start")
	l.show_note("loading.safe_start", ["step 3/5 begins: Building the streets around you"])
	assert_contains(l.note_text(), "Safe start", "the safe start's note")
	l.begin_step(3)
	assert_contains(l.note_text(), "Building the streets around you", "the note stays across steps")
	await wait_frames(3)
	var note := l.find_child("Note", true, false) as Label
	var screen := Rect2(Vector2.ZERO, Vector2(915, 412))
	assert_true(screen.encloses(note.get_global_rect()), "the note is inside the screen: %s" % note.get_global_rect())
	l.clear_note()
	assert_eq(l.note_text(), "", "and goes when cleared")
	return true
