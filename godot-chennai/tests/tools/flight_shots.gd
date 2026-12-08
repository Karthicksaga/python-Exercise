extends SceneTree
## Screenshots and frame costs of the helicopters and police bikes in the real city (G-1500 to
## G-1502), for the `chennai-game-design` §7 review and the phone budget. Needs a display; write to a
## scratch folder, never the repository:
##
##     godot --path . --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/flight_shots.gd -- --out=C:/scratch/flight/f915 [--preset=low] [--only=ui|police]
##
## Prints per stage: draw calls, primitives and the mean and worst frame (ms, wall clock: this is a
## measurement tool, not a test) over 240 frames: on foot, on the pad, hovering at 60 m, flying at
## full speed, at the ceiling, five stars with the police helicopter, three stars with bikes; and
## the units' main-thread step (µs). `--only=ui` stops after the landing (the controls' shots);
## `--only=police` skips the flying.

const RUNNER := "res://tests/tools/flight_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run")
