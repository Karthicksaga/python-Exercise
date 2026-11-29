extends SceneTree
## Screenshots and costs of the green models in the real game (wave 5, G-670…G-672): starts
## `main.tscn` as `play_shot.gd` does, then for each view moves the player there, waits for the
## streets, freezes the tree and draws the view, printing draw calls, triangles and frame time.
## Run first with the models (it writes `<out>/cameras.json`), then with `--no-green` for the
## same cameras on the scripted game. Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/green_play_shot.gd \
##       -- --out=D:/tmp-build/green/shots [--no-green] [--views=coconut,park]


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/green_play_shot_run.gd") as GDScript).new()
	root.add_child(runner)
