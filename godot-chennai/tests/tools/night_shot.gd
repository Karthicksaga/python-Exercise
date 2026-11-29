extends SceneTree
## Night review of the real game (`main.tscn`): at each spot the player stands on the street, a fixed
## camera looks along it, the clock is stopped at --hour (default 21) with steady rain (--dry for
## none), and the tool saves a screenshot and measures the frame time there. Not a test (numbers
## depend on the PC; the Adreno 613 is the target). Needs a display:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/night_shot.gd -- \
##       --out=D:/tmp-build/night/before --preset=high --frames=600
##
## --spots   comma list of spot ids (default: arterial,lane,narrow,shop); --preset low|medium|high
## (held, not saved); --frames measured per spot (default 600, after a settle of --settle physics
## steps, default 240); --tonemap aces|agx overrides the night's tone mapper.
## Prints one "NIGHT_SHOT {json}" line per spot: frame ms (mean, p95), GPU and render-CPU ms, draw
## calls and primitives of the last frame, lamps given to the street lights, real lights lit.
## Waits in game time; vsync is off and the frame cap lifted while measuring.



func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/night_shot_run.gd") as GDScript).new()
	root.add_child(runner)
