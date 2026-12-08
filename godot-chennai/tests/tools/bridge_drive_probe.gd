extends SceneTree
## Drives vehicles over the city's flyovers and bridges: see `bridge_drive_run.gd` (loaded at run
## time, after the autoloads exist). Headless:
##
##     godot --headless --fixed-fps 60 --audio-driver Dummy --path . ##       --script res://tests/tools/bridge_drive_probe.gd -- --mode=list|stream|game [--kinds=car,bus] [--bridges=0,3|all]

const RUN := "res://tests/tools/bridge_drive_run.gd"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var script := load(RUN) as Script
	if script == null or not script.can_instantiate():
		push_error("bridge_probe: %s does not load" % RUN)
		quit(1)
		return
	var node := Node.new()
	node.set_script(script)
	root.add_child(node)
