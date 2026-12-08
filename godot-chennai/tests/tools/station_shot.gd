extends SceneTree
## A police station kit and the street dressing in the streamed city (G-915 to G-918): screenshots
## and render numbers with and without the two layers. Needs a display (Compatibility renderer):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 915x412 --script res://tests/tools/station_shot.gd -- --station=0 --out=shot.png
##
## --station=N: the Nth station point nearest the spawn (default 0); --at=x,z: the station nearest a
## point; --view=back,height (default 18,5); --street=x,z,heading: look along a street instead (the
## dressing). Prints "station_shot ..." with draw calls and primitives, the layers' stats, and the same
## frame with both layers hidden.



func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/station_shot_run.gd") as GDScript).new()
	root.add_child(runner)
