extends TestCase
## The first scene (13 Dec 2026): the loading screen shows before the game's scripts are loaded, the
## main scene loads on a worker thread, and Main takes over that same loading screen and loads to the
## title as before. Waits in game time.

const BOOT := "res://src/app/boot/boot_scene.tscn"
const LOAD_FRAMES := 60 * 240


func _main_under_root() -> Main:
	# The first scene puts Main under the tree's root, as at a launch (not under the test's holder).
	for n in tree.root.get_children():
		if n is Main:
			return n as Main
	return null


func test_first_scene_shows_the_loading_screen_then_main_takes_it_over() -> bool:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), BOOT, "the game launches into the first scene")
	var boot := (load(BOOT) as PackedScene).instantiate()
	root.add_child(boot)
	var screen := boot.get(&"screen") as LoadingScreen
	assert_true(screen != null and screen.visible, "the loading screen shows at once")
	assert_eq(screen.lit_segments(), 0, "no step is lit before any has finished (honest progress)")
	assert_contains(screen.step_text(), Tr.t("loading.starting"), "it says the game is starting")
	var handed := await wait_until(func() -> bool: return _main_under_root() != null, LOAD_FRAMES)
	assert_true(handed, "Main replaced the first scene")
	var main := _main_under_root()
	if main == null:
		return true
	assert_true(main.loading == screen, "Main took over the same loading screen (the film is not shown twice)")
	assert_eq(main.get_children().filter(func(n: Node) -> bool: return n is LoadingScreen).size(), 1, "and has only that one")
	assert_true(tree.current_scene == main, "Main is the current scene (LOAD reloads it)")
	assert_true(ResourceLoader.has_cached("res://src/app/main.tscn"), "main.tscn is in the loader's cache (one load, nothing compiled twice)")
	await wait_frames(2)
	assert_false(is_instance_valid(boot), "the first scene is gone")
	assert_eq(screen.retry_requested.get_connections().size(), 1, "only Main answers the screen's retry")
	assert_eq(screen.close_requested.get_connections().size(), 1, "and its close")
	var reached := await wait_until(func() -> bool: return main.state != &"loading", LOAD_FRAMES)
	assert_true(reached and main.state == &"title", "and loading reaches the title (state %s)" % main.state)
	assert_true(main.loading_done and not screen.visible, "the loading screen is put away at the end, as before")
	var log_text := "\n".join(BootLog.lines())
	assert_contains(log_text, "first scene: the loading screen shows", "the boot log keeps the first scene's lines")
	assert_contains(log_text, "first scene: the game's scripts compiled", "with the time the scripts were ready")
	tree.current_scene = null
	main.queue_free()
	await wait_frames(2)
	return true
