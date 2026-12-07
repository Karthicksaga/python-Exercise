extends TestCase
## Run-time data ships (G-600). A `.gdignore` on all of data/ once kept every res://data file out of
## the APK and the Windows build (homes, places, area names, metro, Tamil road names) although
## include_filter listed them. These tests fail if a res://data path that code or data names would
## be left out of any preset, or if raw source data would start to ship.

const Filters := preload("res://tests/support/export_filters.gd")
## Text files that may name a run-time path.
const TEXT_EXTENSIONS: Array[String] = ["gd", "tscn", "tres", "json", "cfg", "godot"]
## Folders whose files never ship (a path named only there is no run-time load).
const NOT_SHIPPED: Array[String] = ["tests/", "tools/", "docs/", "reports/", "suggestions/"]
## data/ files that ship although no code loads them, with the reason.
const DATA_KEPT_WITHOUT_LOADER: Dictionary[String, String] = {
	"data/MANIFEST.json": "the provenance record that data/areas/areas.json cites (5.7 KB)",
}
## Measured 28 Nov 2026: the eleven run-time files plus MANIFEST.json are 651 KB. Measured 8 Dec 2026, when
## Kurinji Hill was merged: 966 KB, of which the hill's layout `data/hill/kurinji_hill.json` (G-890) is 333 KB
## (a run-time file its wiring loads on a worker after start, not raw data); the budget keeps about the
## old headroom over the files that ship (149 KB then, 134 KB now). A new data file still needs its own reason here.
const MAX_SHIPPED_DATA_BYTES: int = 1100 * 1024
## No single source file this big may ship from data/ (raw OSM extracts and candidate lists).
const MAX_SHIPPED_DATA_FILE: int = 400 * 1024


## Every literal res://data path in project text outside tests and tools: path -> first file naming it.
func _named_data_paths() -> Dictionary[String, String]:
	var re := RegEx.create_from_string("res://data/[A-Za-z0-9_./-]+")
	var out: Dictionary[String, String] = {}
	for rel in Filters.files_under(""):
		if not TEXT_EXTENSIONS.has(rel.get_extension()) or _never_ships(rel):
			continue
		if Filters.ignored_by(rel) != "":
			continue
		var text := FileAccess.get_file_as_string("res://" + rel)
		if not text.contains("res://data/"):
			continue
		for m in re.search_all(text):
			var p := m.get_string().trim_suffix(".").trim_suffix("/")
			if not out.has(p):
				out[p] = rel
	return out


func _never_ships(rel: String) -> bool:
	for n in NOT_SHIPPED:
		if rel.begins_with(n):
			return true
	return false


func test_every_data_path_the_game_names_ships_in_every_preset() -> bool:
	var presets := Filters.presets()
	check(presets.size() >= 3, "export_presets.cfg has the Android, smoke and Windows presets (%d)" % presets.size())
	var named := _named_data_paths()
	# The loaders known on 28 Nov 2026: areas, palettes, metro, Tamil road names, homes (4), places (3).
	check(named.size() >= 11, "the res://data paths of the loaders were found (%d)" % named.size())
	for path: String in named:
		var rel := path.trim_prefix("res://")
		var where := named[path]
		if rel.contains("*"):
			continue
		if not check(FileAccess.file_exists(path), "%s names %s, which does not exist" % [where, path]):
			continue
		for p in presets:
			var why := Filters.why_left_out(rel, p)
			check(why == "", "%s loads %s, but the %s export leaves it out: %s" % [where, path, p["name"], why])
	return true


func test_the_known_run_time_data_ships() -> bool:
	# Named one by one so a renamed constant cannot silently drop a loader from the scan above.
	for path: String in [ChennaiGeoIndex.AREAS_JSON, ChennaiGeoIndex.METRO_JSON, ChennaiGeoIndex.ROAD_TAGS_JSON,
			AreaPalettes.PATH, RoadNamesTa.PATH, HomeCatalog.PATH, HomeListings.PATH, HomePrices.PATH,
			PropCatalog.PATH, PlaceCatalog.KINDS_PATH, PlaceCatalog.SITES_PATH, PlaceCatalog.NAMES_PATH]:
		check(Filters.ships_everywhere(path.trim_prefix("res://")), "%s ships in every preset" % path)
	return true


func test_only_run_time_data_ships_from_data() -> bool:
	var named := _named_data_paths()
	var total := 0
	var shipped := 0
	for rel in Filters.files_under("data"):
		if Filters.ships_nowhere(rel):
			continue
		shipped += 1
		var size := FileAccess.get_file_as_bytes("res://" + rel).size()
		total += size
		check(size <= MAX_SHIPPED_DATA_FILE, "%s (%d KB) would ship: raw or source data belongs under a .gdignore folder or in exclude_filter" % [rel, size / 1024])
		check(named.has("res://" + rel) or DATA_KEPT_WITHOUT_LOADER.has(rel), "%s would ship but nothing loads it: add it to exclude_filter (or to DATA_KEPT_WITHOUT_LOADER with the reason)" % rel)
	check(shipped >= 11, "the run-time data files ship (%d)" % shipped)
	check(total <= MAX_SHIPPED_DATA_BYTES, "data/ adds %d KB to every build (budget %d KB)" % [total / 1024, MAX_SHIPPED_DATA_BYTES / 1024])
	return true


func test_raw_sources_stay_invisible_to_godot() -> bool:
	# Multi-gigabyte OSM extracts land in data/raw (git-ignored); the landmark candidates, the rail
	# extract and the boundary are tool inputs. Godot must not scan or export them.
	for dir: String in ["data/raw/", "data/landmarks/", "data/rail/", "data/boundary/"]:
		check(FileAccess.file_exists("res://" + dir + ".gdignore"), "%s carries a .gdignore" % dir)
	check(not FileAccess.file_exists("res://data/.gdignore"), "data/ itself has no .gdignore (it would hide the run-time JSON from every export)")
	# The building mapper writes ~391k-building JSON/GeoJSON outputs; outside data/raw/ the editor
	# would scan them now that data/ itself is visible (G-603).
	var stray := RegEx.create_from_string("data/(?!raw/)[A-Za-z0-9_./]*(chennai_building_mapping|building_replacement_manifest)")
	for script: String in ["res://tools/buildings/map_buildings.py", "res://tools/buildings/compile_runtime_lookup.py"]:
		var text: String = FileAccess.get_file_as_string(script)
		check(not text.is_empty(), "%s is readable" % script)
		var hit: RegExMatch = stray.search(text)
		check(hit == null, "%s keeps its big outputs under data/raw/ (found %s)" % [script, hit.get_string() if hit != null else ""])
	return true
