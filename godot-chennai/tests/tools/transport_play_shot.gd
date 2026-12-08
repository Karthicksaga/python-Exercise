extends SceneTree
## Screenshots and costs of the transport models in the real game (wave 5, G-685…G-689): starts
## `main.tscn` as `play_shot.gd` does, then for each view moves the player there, waits for the
## streets, freezes the tree (so traffic and people are the same in both) and draws the view
## without ("before": built track, scripted coach, no scenery) and with ("after") the real
## models, printing draw calls, triangles and frame time of each. Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/transport_play_shot.gd \
##       -- --out=D:/tmp-build/transport/shots [--views=yard,airport]


func _initialize() -> void:
	_start.call_deferred()


## The runner is loaded once the autoloads exist (its script names them).
func _start() -> void:
	await process_frame
	var script := load("res://tests/tools/transport_play_shot_runner.gd") as GDScript
	var runner := script.new() as Node
	root.add_child(runner)
