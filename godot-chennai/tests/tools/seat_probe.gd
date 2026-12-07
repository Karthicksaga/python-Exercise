extends SceneTree
## Scratch probe (7 Dec 2026 seating audit): prints the seat, grip and foot data of chosen variants
## against their drawn triangles. Headless:
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/seat_probe.gd -- --only=auto_chennai,formula


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/seat_probe_runner.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call("run")
