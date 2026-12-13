extends SceneTree
## Everyone of the cast and the hero through every action of `ClothFit.ACTIONS`: skin and inner cloth out of
## the clothes, stretched and torn cloth, holes, per person and action (`ClothFit`). Headless:
##
##   godot --headless --audio-driver Dummy --path . --script res://tests/tools/cloth_fit.gd -- \
##     --out=D:/tmp/cloth [--ids=a,b] [--actions=walk,run] [--far]
##
## Writes `<out>.json` (added to when it is there: run it in parts) and `<out>.md`.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner := (load("res://tests/tools/cloth_fit_runner.gd") as GDScript).new() as Node
	root.add_child(runner)
	await runner.call("run")
	quit(0)
