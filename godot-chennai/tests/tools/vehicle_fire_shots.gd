extends SceneTree
## Screenshots of vehicle damage in the yard (G-990, G-991): `fire` (a hatchback hit seven times:
## flames from the bonnet, the HUD health bar and the "get out" toast), `burned` (its charred wreck
## after the explosion), `pole` (a hatchback through a lamp pole at 45 km/h, a moment later: the
## pole falling, sparks; `--after=<physics steps>` after the knock, default 90). Needs a display (Compatibility renderer):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/vehicle_fire_shots.gd -- --shot=fire --out=D:/tmp/fire.png
##
## The work is in `vehicle_fire_shots_run.gd`, loaded once the autoloads exist. Waits in game time.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/vehicle_fire_shots_run.gd") as GDScript).new()
	root.add_child(runner)
