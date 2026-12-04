extends SceneTree
## Screenshots of the guns in play (G-1031) for the review in `chennai-game-design` §7: the player
## holding a pistol lowered, aiming over the shoulder with the crosshair, the shot's flash and
## tracer from the muzzle to a thief, the shotgun shouldered and the bat on the shoulder. Through
## the game's own follow camera, on the fight's flat ground. Compatibility renderer; write them to
## a scratch folder, never the repository:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/gun_shots.gd -- --out=<dir>
##
## The work is in `gun_shots_body.gd`, loaded once the autoloads exist.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := (load("res://tests/tools/gun_shots_body.gd") as GDScript).new() as Node
	root.add_child(body)
