extends SceneTree
## Review pictures of the animals at the places (G-676) without the city: one place view on flat
## ground, seen from given points.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 1000x600 --script res://tests/tools/place_animals_shot.gd -- \
##     --kind=marina_fish_stalls "--shots=7,-5,3:7,3,0.4" --out=res://tests/out/animals/fish
##
## --shots is eye:look pairs separated by ";", each point as footprint x,deep,height.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Loaded now: it names classes that use the autoloads, unknown while this script compiles.
	var stage := (load("res://tests/tools/place_animals_stage.gd") as GDScript).new() as Node
	root.add_child(stage)
	await stage.call("shoot")
	quit(0)
