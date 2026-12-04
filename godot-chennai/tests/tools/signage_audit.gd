extends SceneTree
## Counts bus stops in the world data against the shelters, stop poles and stop boards the chunk
## build really draws, and the street signage it places (hoardings, rooftop boards, flyover
## banners, wall paintings, shop name boards, junction gantries, street name signs), with the
## game's own `ChunkBuilder.build` and kit (`CityWorld.setup`):
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/signage_audit.gd \
##       -- [--tiles=3_5,3_6] [--sample=1] [--max=400] [--all]
##
## By default only chunks that hold a mapped bus stop are built (every one of them, unless --max);
## --all builds every chunk of the listed tiles (sampled with --sample=N). Per tile: stops in the
## tile's index, shelters the tile's layout placed, shelters drawn after the building and clearway
## checks, stops whose chunk drew none. Then the summed `detail` counts of the signage keys.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var body: Object = (load("res://tests/tools/signage_audit_run.gd") as GDScript).new()
	await body.call("run", self)
