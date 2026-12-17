extends SceneTree
## Pictures of the cast for a review: whole people, close to the hands, stride by stride, the frames
## of a walk, and everyone standing, walking, running, sitting and punching (`moves`). Needs a display (see `hands_shots.gd` for the flags):
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 320x180 --script res://tests/tools/cast_show.gd -- --job=sheet|strip|hands|walk|moves --out=D:/tmp/cast [--ids=a,b] [--far]

const RUNNER := "res://tests/tools/cast_show_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run", OS.get_cmdline_user_args())
	quit(0)
