extends TestCase
## The start-up log (G-1020) and the unfinished-start guard with its renderer fallback (G-1021, G-1022).
## Every file lives under its own user:// names, so the game's own files are never touched.

const STATE := "user://test-boot-state.cfg"
const RENDERER := "user://test-renderer.cfg"
const LOG := "user://test-boot.log"
const PREV := "user://test-boot.prev.log"


func before_each() -> void:
	super.before_each()
	for p: String in [STATE, RENDERER, LOG, PREV]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _open(renderer: String = "mobile", switchable: bool = true, previous_line: String = "") -> BootGuard:
	return BootGuard.open(renderer, switchable, previous_line, STATE, RENDERER)


func test_a_finished_start_leaves_the_next_one_normal() -> bool:
	var g := _open()
	assert_eq(g.unfinished, 0, "first start ever: nothing unfinished")
	assert_false(g.safe_start(), "and not safe")
	assert_false(FileAccess.file_exists(RENDERER), "no renderer file")
	g.reached(&"title")
	var next := _open()
	assert_eq(next.unfinished, 0, "the start before reached the title")
	assert_false(next.safe_start(), "so this one is normal")
	return true


func test_an_unfinished_start_makes_the_next_safe_and_names_where_it_stopped() -> bool:
	_open()  # never reaches the title: killed while loading
	var g := _open("mobile", true, "+31.200 s | avail 900 MB | game 400 MB | vram 300 MB | step 3/5 begins: Building the streets around you")
	assert_eq(g.unfinished, 1, "one unfinished start")
	assert_true(g.safe_start(), "this start is safe")
	assert_eq(g.previous_stage, "step 3/5 begins: Building the streets around you", "the previous start's last stage, without time and memory")
	return true


func test_the_shown_failure_screen_counts_as_finished() -> bool:
	_open().reached(&"failed")
	assert_false(_open().safe_start(), "a failure the player saw is not a crash or a hang")
	return true


func test_opengl_only_after_two_unfinished_starts_on_vulkan() -> bool:
	_open("mobile")  # start 1 dies
	var second := _open("mobile")  # start 2: safe, arms the fallback for start 3
	assert_true(second.armed, "the fallback is armed")
	assert_true(second.gl_chosen(), "the renderer file asks for OpenGL")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(RENDERER), OK, "the file is a valid settings override")
	assert_eq(String(cfg.get_value("rendering", "renderer/rendering_method", "")), BootGuard.GL, "base key")
	assert_eq(String(cfg.get_value("rendering", "renderer/rendering_method.mobile", "")), BootGuard.GL, "and the phone's feature key, which wins there")
	# Start 2 dies too: start 3 runs on OpenGL (the engine reads the file) and says why.
	var third := _open(BootGuard.GL)
	assert_eq(third.unfinished, 2, "two unfinished starts in a row")
	assert_true(third.fell_back(), "OpenGL because of the fallback")
	third.reached(&"title")
	assert_true(_open(BootGuard.GL).gl_chosen(), "a renderer that works stays")
	return true


func test_a_safe_start_that_finishes_keeps_vulkan() -> bool:
	_open("mobile")
	var second := _open("mobile")
	assert_true(second.armed, "armed while safe")
	second.reached(&"play")
	assert_false(FileAccess.file_exists(RENDERER), "the safe start reached play: the file is gone, Vulkan stays")
	var third := _open("mobile")
	assert_false(third.safe_start() or third.armed, "and the next start is a normal one")
	return true


func test_no_fallback_where_the_renderer_cannot_change() -> bool:
	_open("mobile", false)
	var g := _open("mobile", false)
	assert_true(g.safe_start(), "safe start anyway")
	assert_false(g.armed or FileAccess.file_exists(RENDERER), "but no renderer file on a desktop")
	return true


func test_the_player_picks_the_renderer() -> bool:
	var g := _open()
	g.choose_gl(true)
	assert_true(g.gl_chosen(), "OpenGL chosen")
	g.reached(&"title")
	assert_true(g.gl_chosen(), "a chosen renderer is never removed by a finished start")
	var next := _open(BootGuard.GL)
	assert_false(next.fell_back(), "chosen, not a fallback: no note")
	next.choose_gl(false)
	assert_false(FileAccess.file_exists(RENDERER), "back to the project's renderer")
	return true


func test_the_boot_log_keeps_every_line_and_the_previous_start() -> bool:
	BootLog.begin(LOG, PREV)
	BootLog.mark("first stage")
	var line := BootLog.mark("watchdog line", false)
	assert_eq(BootLog.last_stage, "first stage", "a non-stage line leaves the stage")
	assert_contains(line, "avail ", "free memory in the line")
	assert_contains(line, "vram ", "video memory on the main thread")
	assert_eq(BootLog.last_line_of(LOG), line, "flushed to the file as it is written")
	BootLog.begin(LOG, PREV)
	assert_eq(BootLog.last_line_of(PREV), line, "the next start keeps it as the previous log")
	assert_eq(BootLog.lines().size(), 0, "and starts its own")
	assert_eq(BootLog.stage_of(line), "watchdog line", "the stage part of a line")
	BootLog.close()
	return true


func test_the_project_reads_the_renderer_file() -> bool:
	assert_eq(String(ProjectSettings.get_setting("application/config/project_settings_override", "")), BootGuard.RENDERER_PATH,
		"project.godot names the file the guard writes")
	assert_true(bool(ProjectSettings.get_setting("rendering/rendering_device/fallback_to_opengl3", false)),
		"and Godot's own switch to OpenGL for phones without Vulkan is on")
	return true
