extends SceneTree
## Sheets for the clothes review (`ClothFit`): each person standing, at the walk's and the run's longest step,
## from the front, the left side and the back; `--zoom` shows hips to knees large. Needs a display:
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 320x180 --script res://tests/tools/cloth_shots.gd -- --out=D:/tmp/clothes --ids=a,b [--zoom] [--tag=after]

const RUNNER := "res://tests/tools/cloth_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run_sheets", OS.get_cmdline_user_args())
	quit(0)
