extends SceneTree
## A vehicle's fire and blast, picture by picture, in the yard (G-1320…G-1324): a hatchback smoking,
## just alight, the fire grown before the blast, the flash and fireball, the debris flying, the
## smoke rising, the scorch and debris after. Needs a display (Compatibility renderer):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/blast_shots.gd -- --out=C:/scratch/blast [--preset=low] [--night]
##
## Writes `<out>/blast_<preset>_<nn>_<name>.png`. The work is in `blast_shots_run.gd`, loaded once
## the autoloads exist. Waits in game time.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/blast_shots_run.gd") as GDScript).new()
	root.add_child(runner)
