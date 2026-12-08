extends SceneTree
## Screenshots of a platform passenger struck by the player in the real game (G-884): the player
## walks up to a waiting passenger at Chennai Egmore and presses HIT (a flinch), then catches them
## and hits again (knocked down); a shot at the flinch, one while they lie on the platform and one
## as they get up. Needs a display (the Compatibility renderer on a desktop; xvfb in CI):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/station_hit_shot.gd \
##       -- --out=<scratch folder>/station_hit
##
## Saves <out>_before.png, <out>_flinch.png, <out>_down.png and <out>_rising.png. Waits in game time.

const RUNNER := "res://tests/tools/station_hit_shot_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://station_hit"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run", out)
