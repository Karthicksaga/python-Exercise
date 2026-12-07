extends SceneTree
## Scratch evidence tool (7 Dec 2026, enter/exit proposal): contact sheets of getting in and out
## today, head-vs-roof numbers per closed vehicle and character, and palm-to-mesh numbers on the
## two-wheelers. Not a test. Compatibility renderer; write to a scratch folder:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/enter_exit_shots.gd -- --out=<scratch> [--only=seq,head,hands]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/enter_exit_shots_runner.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call("run")
