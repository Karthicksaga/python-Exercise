extends SceneTree
## Scratch probe (water work, 18 Dec): the real game at a river, swimming, and who is in the water.
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 1280x720 --script res://tests/tools/_water_play.gd -- --start-at=6045,1010 --out=<prefix>

func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var node := Node.new()
	node.set_script(load("res://tests/tools/_water_play_run.gd"))
	root.add_child(node)
