extends SceneTree
## Screenshots of Kurinji Hill (G-890) in the streamed city with its traffic. Needs a display: run
## under xvfb with the Compatibility renderer:
##
##     xvfb-run -a -s "-screen 0 1830x824x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/hill_shot.gd -- --view=aerial --out=/tmp/shots/hill.png
##
## Views: aerial (the whole south face), bends (the stacked hairpins from above), road (on a
## straight behind a climbing bus), foot (from the mapped road at the junction), top (from the view
## point down over the upper bends), upper (close over an upper hairpin), falls (from the bench by
## Thendral Falls' pool), falls_bay (driving into the falls' bay). `--hour=21` shoots at that hour.

const RUN := "res://tests/tools/hill_shot_run.gd"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var script := load(RUN) as Script
	if script == null or not script.can_instantiate():
		push_error("hill_shot: %s does not load" % RUN)
		quit(1)
		return
	var node := Node.new()
	node.set_script(script)
	root.add_child(node)
