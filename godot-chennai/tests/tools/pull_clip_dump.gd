extends SceneTree
## The theft pull as the vehicle matrix judges it, frame by frame, for the pull clips' Blender check
## (`tools/blender/pull_game_replay.py`): every step `VehicleChecks._look` measures (both figures'
## joints in the vehicle model's frame, the clip time, the grip), the drawn bodywork and the door leaves.
## Only the theft (part f) runs; the matrix's own rows are written as well.
##
##     godot --headless --path . --fixed-fps 60 --script res://tests/tools/pull_clip_dump.gd -- \
##       --out=<scratch folder> --only=hatchback,bus


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# (loaded once the autoloads exist, as `vehicle_matrix.gd` does)
	var runner: Node = (load("res://tests/tools/pull_clip_dump_runner.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call("run")
	quit()
