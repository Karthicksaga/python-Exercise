extends SceneTree
## The whole map's collision audit (owner, 11 Dec 2026). See `world_collision_audit_run.gd`.
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/world_collision_audit.gd \
##       -- --mode=plan|bridges|edges [--tiles=3_5,3_6] [--out=file.json]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/world_collision_audit_run.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
