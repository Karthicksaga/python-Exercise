extends SceneTree
## The whole-map sweep (owner, 11 Dec 2026). See `world_sweep_run.gd`.
##
##     godot --headless --fixed-fps 60 --audio-driver Dummy --path . --script res://tests/tools/world_sweep.gd \
##       -- --tile=2_6 --out=file.json [--every=1] [--max=100000]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/world_sweep_run.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
