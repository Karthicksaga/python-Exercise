extends SceneTree
## Plays every mission, story and city job end to end with `MissionBot` and writes a report: see
## `mission_bot_all.gd` (loaded at run time, after the autoloads exist). Headless, one Godot only:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/mission_bot_run.gd -- \
##       --out=D:/tmp-build/mission_bot_report.md [--only=cab-ride,auto-shift] [--no-failures] [--audit]
##
## --only: these ids; --no-failures: skip the failure-path runs; --audit: also measure every marker
## against the real roads and buildings (reads the regional world, slower).

const RUN := "res://tests/tools/mission_bot_all.gd"
const NEEDS: PackedStringArray = ["res://tests/tools/mission_bot.gd", "res://tests/tools/mission_marker_audit.gd", RUN]


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	for path in NEEDS:
		var needed := load(path) as Script
		if needed == null or not needed.can_instantiate():
			push_error("mission_bot_run: %s does not compile" % path)
			quit(1)
			return
	var script := load(RUN) as Script
	if script == null or not script.can_instantiate():
		push_error("mission_bot_run: %s does not load" % RUN)
		quit(1)
		return
	var node := Node.new()
	node.name = "MissionBotAll"
	node.set_script(script)
	root.add_child(node)
