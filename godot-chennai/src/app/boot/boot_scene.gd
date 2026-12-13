extends Node
## The first scene (13 Dec 2026). Compiling the game's scripts (about 600, 12-14 s on one core of the
## development PC, 78 s seen on a busy day) used to happen before any frame, behind a dead window. This
## scene needs only the loading screen's few scripts: it shows the real loading screen (no step lit,
## "Starting the game") within a few seconds and keeps the window drawing and answering while
## `main.tscn` and every script it uses compile and load on a worker thread. Then Main is made, takes
## this very loading screen over (the film keeps running, nothing is shown twice) and loads as before.
##
## The load goes through `ThreadedLoads` (G-1153): one load in flight, never a direct request.
## Nothing compiles twice: the worker's load fills the resource cache, and `ThreadedLoads.take` hands
## over that same scene; `reload_current_scene` (LOAD a save) reloads `main.tscn` from the cache.
## Tests and tools instance `main.tscn` themselves and never come through here; the launch options
## (`-- --start=play` and the others) are read by Main as before.
##
## On purpose no `Main` in this script's types: naming it would compile the whole game here, on the
## main thread, before the first frame.

const MAIN_SCENE := "res://src/app/main.tscn"
const SCREEN := preload("res://src/ui/loading_screen/loading_screen.tscn")
## Main's loading screen node (replaced by this scene's).
const SCREEN_NODE := "LoadingScreen"

var screen: LoadingScreen = null


func _ready() -> void:
	BootLog.early("first scene: the loading screen shows; the game's scripts compile on a worker")
	screen = SCREEN.instantiate() as LoadingScreen
	add_child(screen)
	# The saved language first (G-441), as Main does: a Tamil player reads "Starting the game" in Tamil.
	LanguageSettings.shared().apply()
	# The real steps, none lit or current yet (Main sets them again and begins step 1).
	var steps := PackedStringArray()
	for step: String in LoadingScreen.STEP_KEYS.keys():
		steps.append(step)
	screen.set_steps(steps)
	screen.show_starting()
	screen.close_requested.connect(func() -> void: get_tree().quit())
	screen.retry_requested.connect(func() -> void: get_tree().reload_current_scene())
	if ThreadedLoads.request(MAIN_SCENE, "PackedScene") != OK:
		_failed()
		return
	set_process(true)


func _process(_delta: float) -> void:
	if ThreadedLoads.status(MAIN_SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	var packed := ThreadedLoads.take(MAIN_SCENE) as PackedScene
	if packed == null:
		_failed()
		return
	BootLog.early("first scene: the game's scripts compiled and the main scene loaded")
	_hand_over(packed)


## Main replaces this scene and keeps its loading screen (same node, same film, same place).
func _hand_over(packed: PackedScene) -> void:
	var main := packed.instantiate()
	var old := main.get_node_or_null(SCREEN_NODE)
	var at := 0
	if old != null:
		at = old.get_index()
		main.remove_child(old)
		old.free()
	remove_child(screen)
	screen.name = SCREEN_NODE
	main.add_child(screen)
	main.move_child(screen, at)
	var tree := get_tree()
	tree.root.add_child(main)
	tree.current_scene = main
	queue_free()


func _failed() -> void:
	screen.fail(-1, Tr.t("err.load", [MAIN_SCENE]))
