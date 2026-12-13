extends SceneTree
## Every person of the cast and the hero x every action, PASS or FAIL with the reason (`CharacterChecks`),
## and the holes in their near and far meshes. Headless:
##
##   godot --headless --audio-driver Dummy --path . --script res://tests/tools/character_matrix.gd -- \
##     --out=D:/tmp/matrix [--ids=a,b] [--actions=walk,idle] [--from=0 --to=20] [--gaits=old.glb]
##
## Writes `<out>.json` (added to when it is there: run it in parts) and `<out>.md`.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Loaded once the autoloads are there.
	var runner := (load("res://tests/tools/character_matrix_runner.gd") as GDScript).new() as Node
	root.add_child(runner)
	await runner.call("run")
	quit(0)
