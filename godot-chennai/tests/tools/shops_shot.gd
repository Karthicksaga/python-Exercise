extends SceneTree
## Pictures and costs of the open shops and petrol bunks (G-1700, G-1711) in the real game: starts
## `main.tscn` straight into play, walks the player to the start-street shops of
## `data/shops/start_shops.json` and photographs them from the footpath (the player's own camera,
## with the HUD and the ACTION button), opens a shop's panel, then goes to the nearest bunk. For each
## picture it prints the draw calls and triangles of the frame with the shops drawn and with the
## shop layer switched off, and the layer's counts. Needs a display (Compatibility renderer); not a
## test; output is not committed.
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 915x412 --script res://tests/tools/shops_shot.gd -- --out=<folder>/shops \
##       [--kinds=fruit,tea,juice] [--hour=11] [--quality=0]


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Node = (load("res://tests/tools/shops_shot_run.gd") as GDScript).new()
	root.add_child(runner)
