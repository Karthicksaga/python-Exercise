extends TestCase
## The opening film in the real game (G-985), forced on in this headless run: it is the loading
## screen (the real steps lit as they finish, the loading screen itself hidden behind it), the
## picture comes up in the streets round the player's start once they exist, the title menu
## arrives over the film's own camera (no faraway tour), and CONTINUE / NEW GAME settles the camera
## behind the player: the player gets control on exactly the frame the follow camera takes over.
## Skipping works in the settle, Back never quits from inside it, and the Settings row is there.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 180

var _hour: float


func before_each() -> void:
	_hour = GameLoop.clock.hour
	IntroWiring.forced = 1


func _restore() -> void:
	IntroWiring.forced = -1
	GameLoop.clock.hour = _hour


func _boot() -> Main:
	var main: Main = MAIN.instantiate()
	main.title_seed = 3
	root.add_child(main)
	return main


func test_the_film_is_the_loading_screen_and_ends_at_the_hand_over() -> bool:
	var main := _boot()
	var intro := main.intro
	assert_true(intro != null and intro.enabled and intro.running(), "the film runs")
	assert_false(main.title_tour, "the title stays at the start while the film runs")
	assert_true(main.title.setting_button(&"Opening") != null, "Settings has the opening film's row")
	# While loading: the film's bar mirrors the real steps; the loading screen is hidden behind it.
	# Lambdas capture locals by value: the flags live in an array they share.
	var seen := [false, false]
	var waited := await wait_until(func() -> bool:
		if main.state == &"loading" and intro.overlay.lit_segments() == main.loading.lit_segments() and main.loading.lit_segments() > 0:
			seen[0] = true
		if main.state == &"loading" and not main.loading.visible:
			seen[1] = true
		return main.state == &"title" or main.state == &"failed", LOAD_FRAMES)
	assert_true(waited, "loading finished")
	assert_eq(main.state, &"title", "the title shows")
	assert_true(bool(seen[0]), "the film's bar lit the same steps as the loading screen")
	assert_true(bool(seen[1]), "the loading screen stayed hidden behind the film")
	assert_true(intro.director.phase == IntroTimeline.Phase.GLIDE or intro.director.phase == IntroTimeline.Phase.HOLD, "the picture is up (%s)" % intro.director.phase_name())
	assert_true(intro.director.camera.current, "the film's camera draws the title")
	assert_true(main.title_wiring.hold_camera, "the title's own camera stays out of it")
	assert_true(GameLoop.clock.hour >= IntroTimeline.DAWN_START - 0.01 and GameLoop.clock.hour <= IntroTimeline.DAWN_LIMIT + 0.01, "dawn (%.2f)" % GameLoop.clock.hour)
	var spawn: Vector2 = main.world.spawn["point"]
	var eye := WorldOrigin.to_world(intro.director.camera.global_position)
	assert_true(eye.distance_to(spawn) <= intro.timeline.reach() + 1.0, "the camera is in the streets round the start (%.0f m)" % eye.distance_to(spawn))
	assert_false(main.rig.controls.visible, "no control yet")
	# CONTINUE / NEW GAME: the settle, then control on the hand-over frame.
	var at_handover: Array = []
	intro.director.handed_off.connect(func() -> void:
		at_handover.append(main.rig.camera.camera.current)
		at_handover.append(main.state), CONNECT_ONE_SHOT)
	var frames_state: Array = [-1]
	var frames := [0]
	main.state_changed.connect(func(s: StringName) -> void:
		if s == &"play":
			frames_state[0] = int(frames[0]), CONNECT_ONE_SHOT)
	main.play()
	assert_true(intro.director.is_settling(), "the camera settles first")
	assert_eq(main.state, &"title", "play has not begun during the settle")
	assert_false(main.rig.controls.visible, "and the player has no control yet")
	var settled := await wait_until(func() -> bool:
		frames[0] = int(frames[0]) + 1
		return main.state == &"play", 60 * 20)
	assert_true(settled, "play begins")
	assert_true(intro.director.is_done(), "the film is over")
	assert_eq(at_handover.size(), 2, "the hand-over happened once")
	assert_true(bool(at_handover[0]), "the follow camera had taken over on that frame")
	assert_true(main.rig.camera.camera.current, "the follow camera draws play")
	assert_true(main.rig.controls.visible, "the player has control")
	assert_false(main.title_wiring.hold_camera, "the title has its camera back for a later QUIT TO TITLE")
	assert_false(intro.overlay.visible, "nothing of the film is left on screen")
	assert_true(int(intro.director.stats["steps"]) > 10, "the director ran (%d frames)" % int(intro.director.stats["steps"]))
	var average := float(intro.director.stats["total_usec"]) / float(intro.director.stats["steps"])
	assert_true(average < 500.0, "a film frame costs well under 1 ms of script on average (%.0f µs)" % average)
	main.queue_free()
	await wait_frames(2)
	_restore()
	return true


func test_skip_and_back_in_the_settle() -> bool:
	var main := _boot()
	var intro := main.intro
	await wait_until(func() -> bool: return main.state == &"title" or main.state == &"failed", LOAD_FRAMES)
	assert_eq(main.state, &"title", "the title shows")
	main.play()
	assert_true(intro.director.is_settling(), "settling")
	# Back inside the settle ends it; it never quits the game.
	main.go_back()
	assert_true(intro.director.is_done(), "Back ended the settle")
	await wait_frames(1)
	assert_eq(main.state, &"play", "and play began")
	assert_true(main.rig.camera.camera.current and main.rig.controls.visible, "with the follow camera and control")
	main.queue_free()
	await wait_frames(2)
	_restore()
	return true


func test_off_in_headless_runs_unless_forced() -> bool:
	IntroWiring.forced = -1
	assert_false(IntroWiring.should_run(), "headless runs and tool scripts play no film")
	IntroWiring.forced = 0
	assert_false(IntroWiring.should_run(), "forced off")
	IntroWiring.forced = 1
	assert_true(IntroWiring.should_run(), "forced on")
	_restore()
	return true
