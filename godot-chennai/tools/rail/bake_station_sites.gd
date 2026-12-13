extends SceneTree
## Where the stations' invented parts stand clear (G-1976): writes `data/places/station_sites.json`
## (`StationSites`). The layout knows only the main tracks by the platform's middle; here the whole
## map is at hand (every siding and yard track, every carriageway), so for each drawn platform:
## - `width`: a side platform whose deck lies over a neighbouring track or deck is made narrower;
## - `from`/`to`: the footbridge reaches this much further before its ground stair comes down, so the
##   stair stands on no track and in no carriageway; -1: no clear place within reach, so no stair there;
## - `office`: the booking office this much further out, -1: none;
## - `option`/`reach`: the viaduct stair's place and how far its landing reaches over the street.
## Run from godot-chennai/ after the rail or road data changes:
##     godot --headless --path . --script res://tools/rail/bake_station_sites.gd



func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var work: GDScript = load("res://tools/rail/bake_station_sites_run.gd")
	if work == null or not work.can_instantiate():
		quit(1)
		return
	(work.new() as RefCounted).call(&"run")
	quit()
