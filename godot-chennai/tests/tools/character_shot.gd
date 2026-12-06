extends SceneTree
## Pictures of CHARACTER (G-1083) with the real preview: the screen opened as from NEW GAME, each
## character of `--picks` chosen in turn in colour set `--tint`, saved once its model has loaded and
## played a moment of its idle. Needs a display (Compatibility renderer); the window size is the
## phone's (the project's stretch makes 1830x824 and 640x320 look as on those screens):
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 915x412 --script res://tests/tools/character_shot.gd -- --out=D:/tmp-build/char \
##     [--picks=hero,homemaker,auto-driver] [--tint=0] [--lang=ta] [--lock] [--name=915]
##
## The work is in `character_shot_stage.gd`, loaded at run time (this script compiles before the
## autoloads, and the stage names game classes).

const STAGE := "res://tests/tools/character_shot_stage.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var stage: Node = (load(STAGE) as GDScript).new()
	root.add_child(stage)
	await stage.call(&"run", OS.get_cmdline_user_args())
	quit(0)
