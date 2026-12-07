extends SceneTree
## Phone check of Kurinji Hill in the real game (G-899): boots `main.tscn`, presses PLAY, measures a
## city street for reference, then moves the player to the hill's foot, a bend, the falls and the
## view point and measures each the same way. Not a test (milliseconds depend on the machine); the
## counts (draw calls, primitives, objects, nodes, video memory) are exact. Prints one line
## "HILL_PHONE {json}" per spot and saves a screenshot of each.
##
##     xvfb-run -a -s "-screen 0 915x412x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/hill_phone_check.gd -- --quality=low --out=/tmp/hill_phone
##
## --quality=low|medium|high pins the preset (xvfb would auto-detect Low). --frames (default 180).

const RUN := "res://tests/tools/hill_phone_check_run.gd"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var script := load(RUN) as Script
	if script == null or not script.can_instantiate():
		push_error("hill_phone_check: %s does not load" % RUN)
		quit(1)
		return
	var node := Node.new()
	node.set_script(script)
	root.add_child(node)
