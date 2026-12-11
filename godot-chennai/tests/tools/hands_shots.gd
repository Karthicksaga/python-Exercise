extends SceneTree
## Close-ups of the cast's hands (G-1965): every person of `--ids` in `--clips`, the near model
## and the far one, right and left hand, in one picture a person. Needs a display:
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 1280x720 --script res://tests/tools/hands_shots.gd -- --out=D:/tmp/hands [--ids=a,b]

const RUNNER := "res://tests/tools/hands_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run", OS.get_cmdline_user_args())
	quit(0)
