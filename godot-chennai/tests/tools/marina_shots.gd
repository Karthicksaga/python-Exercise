extends SceneTree
## Screenshots of the Marina controls prototype's leftovers (G-605…G-608), Compatibility renderer
## (a display is needed; on Windows it renders directly, elsewhere under xvfb):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/marina_shots.gd -- --out=/tmp/shots/m915
##
## Writes <out>_<shot>.png for each shot: `drive` (the CAMERA button, the minimap up in the top
## row with its turn strip), `bonnet` and `top` (the camera views; helmet is in the tests), `arrows` and `wheel`
## (the two new steering schemes), `pause` (the plates), `game`, `graphics` and `controls` (the
## settings tabs), `map` (the full map: search bar, chips, N, a place card with SET ROUTE).
## `--shots=a,b` picks some. Uses a throwaway settings file. The work is in `marina_shots_run.gd`,
## loaded at run time after the autoloads exist (as `transit_shots.gd` does).

const RUN := "res://tests/tools/marina_shots_run.gd"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var node := Node.new()
	node.set_script(load(RUN))
	root.add_child(node)
