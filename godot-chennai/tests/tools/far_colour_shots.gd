extends SceneTree
## A car close up and far away, as traffic draws it (bug 7, "cars changing colour"): each listed
## look in a traffic paint seen from 7 m and from 60 m with the lens narrowed so it fills the same part
## of the picture; the game's own visibility ranges pick the near or the far model. Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/far_colour_shots.gd -- --out=C:/scratch/far [--only=hatch_b,sedan_b] [--variation=0.8]
##
## Writes `<out>/<look>_<paint>_near.png` and `_far.png`. The work is in `far_colour_shots_run.gd`,
## loaded once the autoloads exist. Waits in game time.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/far_colour_shots_run.gd") as GDScript).new()
	root.add_child(runner)
