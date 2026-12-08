extends SceneTree
## Screenshots of the Controller screen (G-1234), Compatibility renderer:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/controller_shots.gd -- --shot=foot --out=<scratch>/foot.png
##
## Shots: `foot` and `foot2` (BUTTONS, On foot, pages 1 and 2), `drive` (Driving, PlayStation
## hints), `train` (Train cab, keyboard hints), `capture` (a row listening), `sticks` (STICKS, the
## tester pushed), `setup` (PRESETS, PlayStation pad), `precision` (the Precision preset's curve),
## `touch` and `driving` (the walking and driving controls' drawn badges with the pad used last).
## A profile of its own; nothing is saved over the player's.

func _initialize() -> void:
	_run.call_deferred()


## The work is `controller_shots_runner.gd`, loaded once the autoloads exist (a SceneTree script is
## compiled before them, and the input code reaches `WorldOrigin` through `Driving`).
func _run() -> void:
	await process_frame
	var runner := (load("res://tests/tools/controller_shots_runner.gd") as GDScript).new() as Node
	root.add_child(runner)
	await runner.call(&"run")
	quit(0)
