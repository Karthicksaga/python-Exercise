extends SceneTree
## Night review of lamps and vehicles in the real game (`main.tscn`, G-1800 on): vehicles parked
## under and in front of street lamps, and the player's car, bike and auto with their headlights,
## seen from behind (the chase view) and from the front. Not a test. Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/night_vehicle_shot.gd -- \
##       --out=D:/tmp-build/nightlamps/after --preset=low
##
## --shots   comma list (default all): parked,car,bike,auto,front,rain,brake,lamp,lampfront
## --focus   world x,z of another place, with --yaw its heading


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/night_vehicle_shot_run.gd") as GDScript).new()
	root.add_child(runner)
