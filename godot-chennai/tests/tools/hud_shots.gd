extends SceneTree
## Screenshots of the whole glass HUD (G-290, G-291): the mission column, PAUSE, the touch or
## driving controls and the map credit over the vehicle yard, the pause menu, and the
## performance overlay when asked. Compatibility renderer under xvfb:
##
##     xvfb-run -a -s "-screen 0 1830x824x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/hud_shots.gd -- --shot=foot --out=/tmp/shots/foot.png
##
## Shots: `foot`, `near` (ACTION reads GET IN), `driving`, `pause` (the menu open). `--overlay`
## turns the performance overlay on, `--left` the left-handed layout, `--notch=L,T,R,B` stands in
## for a phone's cut-out (UI units), `--route` shows the minimap's turn strip. Uses a throwaway
## save file.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var body := (load("res://tests/tools/hud_shots_body.gd") as GDScript).new() as Node
	root.add_child(body)
	body.call("run")
