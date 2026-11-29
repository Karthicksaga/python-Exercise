extends SceneTree
## Screenshots and costs of the approved home, food, culture and game models in the real game
## (wave 5, G-680…G-684): starts `main.tscn` as `play_shot.gd` does, then for each view moves the
## player there, waits for the streets and the place, freezes the tree and draws the view twice,
## with the models and with their holders hidden, printing frame time, draw calls and primitives.
## Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/home_play_shot.gd \
##       -- --out=D:/tmp-build/home/wave5 [--views=shrine,kadai]


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/home_play_shot_run.gd") as GDScript).new()
	root.add_child(runner)
