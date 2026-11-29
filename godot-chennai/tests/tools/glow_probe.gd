extends SceneTree
## A quick look at the street glow alone (G-761): a grey ground, a row of lamps and two shop fronts at
## night, wet or dry, from a street-level camera. Not a test; a picture for tuning. Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 915x412 --script res://tests/tools/glow_probe.gd -- --out=D:/tmp-build/glow.png [--wet]


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	root.add_child((load("res://tests/tools/glow_probe_run.gd") as GDScript).new() as Node)
