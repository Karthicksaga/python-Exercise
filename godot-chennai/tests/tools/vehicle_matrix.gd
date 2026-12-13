extends SceneTree
## Every vehicle checked step by step, as a table (`VehicleChecks`): get in, seated, steering, cameras,
## get out, theft, looks. One JSON per vehicle plus `matrix.md` and `matrix.json` of every vehicle found
## in the folder, so a run may be split:
##
##     godot --headless --path . --fixed-fps 60 --script res://tests/tools/vehicle_matrix.gd -- \
##       --out=<scratch folder> [--only=hatchback,bus]
##
## With a renderer (as `driver_view_shots.gd`) and `--shots`, the pictures of each step too:
## `<id>_<moment>.png` (the door open, seated, steered, every camera, the theft).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/vehicle_matrix_runner.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call("run")
