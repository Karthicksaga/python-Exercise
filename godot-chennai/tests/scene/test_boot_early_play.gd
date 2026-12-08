extends TestCase
## G-1483: on a phone PLAY pressed behind the title waits only for the essentials (parking, driving,
## combat, transit); places, road works, stations, the trains and the warm-up finish during play and
## come up in the play state.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 120


func test_play_after_the_essentials_then_the_rest_joins_in_play() -> bool:
	var main: Main = MAIN.instantiate()
	main.background_steps = true
	main.early_play = true
	root.add_child(main)
	var titled := await wait_until(func() -> bool: return main.state == &"title" or main.state == &"failed", LOAD_FRAMES)
	assert_true(titled and main.state == &"title", "the title comes up")
	main.play()
	var playing := await wait_until(func() -> bool: return main.state == &"play" or main.state == &"failed", LOAD_FRAMES)
	assert_true(playing and main.state == &"play", "play begins")
	assert_true(main.essentials_done, "after the essentials")
	assert_true(main.play_wiring != null and main.combat != null and main.transit != null, "parking, driving, combat and transit are in place")
	assert_false(main.loading.visible, "no loading screen over play")
	assert_true(main.hud.visible, "the HUD shows")
	var done := await wait_until(func() -> bool: return main.loading_done or main.state == &"failed", LOAD_FRAMES)
	assert_true(done and main.loading_done, "the rest of loading finishes")
	assert_eq(main.state, &"play", "still playing")
	assert_true(main.places != null and main.railway != null and main.works != null and main.stations != null, "places, works, stations and the trains came in during play")
	assert_true(main.places.active, "the places made during play are active")
	assert_false(main.loading.visible, "the loading screen never came back")
	return true
