extends SceneTree
## Evidence shots for G-1450 (street props that had no collider). Not a test. In the vehicle yard a
## hatchback is driven at a row of street dressing (cone, bin, water drum, crowd rail) at 30 km/h,
## then at a bench at 20 km/h. Frames are saved before the hit, just after it and a second later.
## Compatibility renderer; write to a scratch folder:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/prop_hit_shots.gd -- --out=<scratch>

const RUNNER := "res://tests/tools/prop_hit_shots_run.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit(0)
