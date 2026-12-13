extends SceneTree
## Pictures of fixed places where things stood in one another or were walked into (11 Dec 2026), in the
## real game. Needs a display; not a test. `--before`: the stations' parts and the buildings on the
## chunk edges as they were (`StationSites`, `EdgeDrops` off).
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 1280x576 --script res://tests/tools/collision_shots.gd -- --out=<folder>/after [--before]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/collision_shots_run.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
