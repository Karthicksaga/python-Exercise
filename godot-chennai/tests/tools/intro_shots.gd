extends SceneTree
## Key frames of the opening film (G-985) from the real game, for the screenshot review. Not a test.
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 1830x824 --script res://tests/tools/intro_shots.gd -- \
##       --out=D:/tmp/intro [--preset=low] [--short]
##
## Saves dark_logo, picture_up, glide_stamp, glide_late, title_hold, settle_mid and play_first as
## PNGs, and prints the film's timings and frame times.

const RUN := "res://tests/tools/intro_shots_run.gd"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var node := Node.new()
	node.set_script(load(RUN))
	root.add_child(node)
