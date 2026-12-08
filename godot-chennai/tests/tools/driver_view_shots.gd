extends SceneTree
## Screenshots of the driver's view (G-1100..G-1103) for the review in `chennai-game-design` §7
## (Compatibility renderer; write them to a scratch folder, never the repository):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/driver_view_shots.gd -- --out=<scratch>/driver
##
## Writes `driver_<variant>.png` (the driver's view, wheel turned a little), `driver_<variant>_left.png`
## (the head turned left by the look stick) for a few, `bike_parked.png` / `bike_ridden.png` /
## `bike_stopped.png` (the motorbike from the side: on its stand, banking with the stand up, a foot
## down), `traffic_bike.png` (a traffic bike banking) and `cab.png` (the train cab's driver's view).
## Also `driver_<variant>_moving.png` (two seconds of full gas) and, with `hands` (or `hands_<variant>`),
## close-ups of both hands on the turned wheel or bars, `hands_<variant>_left/right.png` (G-1145).
## Optional `--only=<variant>,...,hands,bike,cab`. Everything waits in game time.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/driver_view_shots_runner.gd") as GDScript).new()
	root.add_child(runner)
	await runner.call("run")
