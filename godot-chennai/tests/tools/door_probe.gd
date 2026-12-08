extends SceneTree
## Which drivable variants can swing a driver's door (G-1460 investigation, 8 Dec 2026): for every
## variant in `vehicle_types.json` and every traffic look, builds the model the carjack swap builds
## (`VehicleModel.build`) and prints its entry style, its doors (listed in the manifest, found in the
## LOD0 scene), whether leaf 0 (the driver's) moves, and whether the model is a stand-in.
##   godot --headless --audio-driver Dummy --path . --script res://tests/tools/door_probe.gd


func _initialize() -> void:
	var seen: Dictionary = {}
	var traffic: Array[StringName] = []
	for k in AgentPresets.chennai_mix():
		traffic.append(k.name)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VehicleCatalog.TYPES_PATH))
	var ids: Array[StringName] = []
	for id: String in (data["variants"] as Dictionary):
		ids.append(StringName(id))
	for id in ids:
		if seen.has(id):
			continue
		seen[id] = true
		var v := VehicleCatalog.variant(id)
		if v == null:
			continue
		var t := v.type
		var m := VehicleModel.build(t, v)
		var manifest := VehicleCatalog.manifest_for(t)
		var listed := manifest.doors().size() if manifest != null else 0
		var before := 0.0
		var after := 0.0
		var node: Node3D = null
		if m.has_doors():
			for d: Dictionary in manifest.doors():
				if int(d["leaf"]) == 0:
					node = m.find_child(String(d["node"]), true, false) as Node3D
					break
		if node != null:
			before = node.basis.get_euler().y
			m.set_door(0, 1.0)
			after = node.basis.get_euler().y
		print("DOORS %-16s kind=%-8s entry=%-7s model=%-14s stand_in=%s listed=%d found=%s driver_door_moves=%s (%.0f deg) traffic=%s" % [
			id, t.kind, t.entry.door, t.model, m.stand_in, listed, m.has_doors(), node != null and absf(after - before) > 0.1,
			rad_to_deg(after - before), traffic.has(id)])
		m.free()
	quit()
