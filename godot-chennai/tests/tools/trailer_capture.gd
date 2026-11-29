extends SceneTree
## Trailer footage from the real game (`main.tscn`): the streamed city, its traffic, people, clock
## and weather, filmed by scripted cinematic cameras and saved frame by frame. Not a test. Shots
## come from a JSON file so they can be changed without touching this script:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 1920x1080 --fixed-fps 30 \
##       --script res://tests/tools/trailer_capture.gd -- \
##       --shots=D:/tmp-build/trailer/shots.json --out=D:/tmp-build/trailer/frames [--only=a,b]
##
## `--fixed-fps 30` makes every saved frame exactly 1/30 s of game time however slow the machine
## is, so the footage is smooth. Each shot is written to <out>/<name>/f00000.jpg ...
##
## A shot (all positions in world metres: [x, height, z], +X east, -Z north):
##   {"name": "central_dusk", "focus": [x, z], "secs": 6, "warm": 4, "hour": 18.2, "hour_end": 18.6,
##    "rain": false, "fov": 50,
##    "cam": {"type": "path", "keys": [{"t": 0, "pos": [x, y, z], "look": [x, y, z]}, ...]}}
## Camera types: "path" (keys eased with a Catmull-Rom spline), "orbit" ({"centre": [x, z],
## "look_h", "radius", "radius_end", "height", "height_end", "yaw0", "yaw1"} in degrees, 0 looks
## north), "track" (follows a real traffic vehicle near the focus: {"back", "up", "side", "ahead",
## "prefer": "bus" or ""}).
## `focus` is where the streaming and the city life centre; the shot waits until the ground there
## is loaded, then runs `warm` seconds unrecorded so the streets fill.

const RUN := "res://tests/tools/trailer_capture_run.gd"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var node := Node.new()
	node.set_script(load(RUN))
	root.add_child(node)
