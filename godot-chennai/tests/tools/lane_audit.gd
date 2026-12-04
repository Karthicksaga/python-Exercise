extends SceneTree
## Measures how tidy the road paint and the flat ground layers are, from the meshes the chunk
## builder actually makes (`GroundMeshes`), at several places across the regional world:
##
## - paint per road (each span's `add_stripes` built on its own, so every stripe knows its road):
##   metres of lane paint lying on ANOTHER road's carriageway (through a junction box or across an
##   overlapping road), metres off the tarmac (over dust, earth or footway), metres buried under a
##   kerb or footpath, and dashes that leave their line on a bend (> 10 cm off the offset line);
## - layer separation: square metres where two flat triangles of different ground layers overlap,
##   binned by their vertical gap, and the distance from which each gap starts to shimmer for a
##   given depth buffer and eye height (`zfight_distance`).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/lane_audit.gd \
##       -- [--places=start,t_nagar,...] [--radius=1]
##
## Prints `lane_audit …` lines. Not a test: the thresholds live in tests/unit/test_lane_paint.gd.

const PLACES: Dictionary[String, Vector2] = {
	"start": Vector2(12.65, 54.5),
	"t_nagar": Vector2(2543.0, 5160.0),
	"divided_road": Vector2(2709.0, 5624.0),
	"anna_salai": Vector2(4940.0, 2915.0),
	"marina": Vector2(7991.7, 3422.5),
	"anna_flyover": Vector2(4311.0, 3910.0),
	"kathipara": Vector2(-655.0, 8037.0),
}

func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	await process_frame
	var kit := CityTestKit.regional_kit()
	var names := _arg("places", ",".join(PLACES.keys())).split(",")
	var radius := int(_arg("radius", "1"))
	LaneProbe.verbose = _arg("verbose", "0") == "1"
	seed(7)
	var totals := {}
	for place in names:
		if not PLACES.has(place):
			printerr("unknown place %s" % place)
			continue
		var r := LaneProbe.audit_place(kit, PLACES[place], radius)
		LaneProbe.print_place(place, r)
		for k: String in r:
			if r[k] is float or r[k] is int:
				totals[k] = float(totals.get(k, 0.0)) + float(r[k])
	LaneProbe.print_place("ALL", totals)
	for eye: float in [1.7, 3.6, 12.0, 150.0]:
		var line := PackedStringArray()
		for gap: float in [0.0003, 0.001, 0.002, 0.016, 0.038]:
			line.append("%.1fmm: d24=%.0fm d16=%.0fm" % [gap * 1000.0, LaneProbe.zfight_distance(gap, eye, 24), LaneProbe.zfight_distance(gap, eye, 16)])
		print("lane_audit zfight eye=%.1fm near=0.35  %s" % [eye, " | ".join(line)])
	quit(0)


