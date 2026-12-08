extends TestCase
## G-1154: on a phone the title comes after the streets, the player and the people; parking, combat,
## transit, places, works, stations, the trains and the shader warm-up finish behind it. PLAY pressed
## before they are done shows the loading screen with their segments, then play begins with every
## system in place.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 120


func test_title_early_then_play_waits_for_the_rest() -> bool:
	var main: Main = MAIN.instantiate()
	main.background_steps = true
	root.add_child(main)
	var titled := await wait_until(func() -> bool: return main.state == &"title" or main.state == &"failed", LOAD_FRAMES)
	assert_true(titled and main.state == &"title", "the title comes up")
	assert_true(main.loading.lit_segments() >= Main.FIRST_BACKGROUND_STEP, "after the first %d steps" % Main.FIRST_BACKGROUND_STEP)
	assert_true(main.world != null and main.rig != null and main.life != null, "the streets, the player and the people are in")
	var early := not main.loading_done
	main.play()
	await wait_frames(1)
	if early:
		assert_true(main.loading.visible, "PLAY before the rest is done shows the loading screen")
		assert_eq(main.state, &"title", "and play waits")
	var playing := await wait_until(func() -> bool: return main.state == &"play" or main.state == &"failed", LOAD_FRAMES)
	assert_true(playing and main.state == &"play", "then play begins")
	assert_true(main.loading_done, "with every step done")
	assert_false(main.loading.visible, "the loading screen is gone")
	assert_true(main.play_wiring != null and main.combat != null and main.places != null and main.railway != null, "parking, combat, places and the trains are in place")
	assert_true(main.hud.visible, "the HUD shows")
	return true
