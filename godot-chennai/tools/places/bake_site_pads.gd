extends SceneTree
## The ground of every placed thing (G-1977): writes `data/places/site_pads.json`, which `Clearway` keeps
## clear of buildings, trees, poles and street props in every chunk build, whatever map data is on
## disk: the places of the street, the petrol bunks, the stations'
## street stairs and booking offices, and the solid parts of the landmarks. Run from godot-chennai/ after any of them moves:
##     godot --headless --path . --script res://tools/places/bake_site_pads.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var pads: Array[PackedVector2Array] = (load("res://tools/places/site_pads.gd") as GDScript).call(&"collect")
	var f := FileAccess.open("res://data/places/site_pads.json", FileAccess.WRITE)
	f.store_string(Clearway.pack_pads(pads))
	f.close()
	print("[pads] %d" % pads.size())
	quit()
