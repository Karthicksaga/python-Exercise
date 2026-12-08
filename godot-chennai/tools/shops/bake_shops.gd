extends SceneTree
## Writes the shop data the game reads (G-1700, G-1711):
## - `data/shops/start_shops.json`: the open shop bays on the streets round the start given a kind,
##   so the player meets every first kind of shop (fruit, juice, vegetables, fish, snacks, tea,
##   grocery, medical, mobile, carrom) within a short walk, then the second kinds;
## - `data/shops/petrol_bunks.json`: a forecourt beside its road for each OpenStreetMap fuel station
##   that has room (no building or carriageway on it), plus one on the start streets when none is
##   near.
## Builds the start chunks with the game's own `ChunkBuilder.build` (the same shop bays the game
## opens) and reads the roads and buildings for the bunks from the world data. Headless:
##
##     godot --headless --audio-driver Dummy --path . --script res://tools/shops/bake_shops.gd \
##       [-- --radius=260] [--only=shops|bunks]

const RUN := "res://tools/shops/bake_shops_run.gd"


func _initialize() -> void:
	_start.call_deferred()


## The body needs the autoloads (WorldOrigin and others), which a `--script` SceneTree only has once
## it runs; so it is a node loaded now.
func _start() -> void:
	var script := load(RUN) as Script
	if script == null or not script.can_instantiate():
		push_error("bake_shops: %s does not load" % RUN)
		quit(1)
		return
	var node := Node.new()
	node.set_script(script)
	root.add_child(node)
