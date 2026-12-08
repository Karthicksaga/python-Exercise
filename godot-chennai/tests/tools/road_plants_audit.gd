extends SceneTree
## City-wide audit of plants in the road (G-791, the owner's complaint of 29 Nov: "in some places the
## trees are in the road"). Builds every chunk of the map with the game's own `ChunkBuilder.build` and
## counts each planted trunk (`ChunkBuilder.Build.spots`: trees, palms, shrubs, grass; each with
## its source `TreeSpot.origin`) standing inside a DRAWN carriageway: the road mesh is a ribbon of
## `Road.width`, so the test is the exact half width, margin 0 (trunk radius ignored), on every
## road that is not a footway, not in a tunnel and not a raised deck above the plant. The railway
## corridor is not this tool's (see `obstruction_props_audit.gd`).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/road_plants_audit.gd \
##       -- --out=file.json [--net=0|1] [--sample=N] [--tiles=3_5,3_6] [--max=400] [--cells=x_z,x_z]
##
## --net=0 builds without the clearway net (`Kit.clearway = null`): the sources' own rules alone.
## --sample=N: about one chunk in N. Output: counts per origin and in total, and every case with
## its coordinates (world metres) and the nearest road's id, kind and width.

const RUN := "res://tests/tools/road_plants_audit_run.gd"


func _initialize() -> void:
	_start.call_deferred()


## The audit needs the autoloads (WorldOrigin and others), which a `--script` SceneTree only has
## once it runs; so its body is a node loaded now.
func _start() -> void:
	var script := load(RUN) as Script
	if script == null or not script.can_instantiate():
		push_error("road_plants_audit: %s does not load" % RUN)
		quit(1)
		return
	var node := Node.new()
	node.set_script(script)
	root.add_child(node)
