extends RefCounted
## What an export of export_presets.cfg carries (G-600): a file ships when no folder above it holds a
## `.gdignore` (Godot never sees it, so even include_filter cannot add it), no exclude_filter pattern
## matches it, and it is a resource (with export_filter="all_resources", JSON files are) or an
## include_filter pattern matches it. Shared by test_export_data and test_asset_budget.

const PRESETS := "res://export_presets.cfg"

static var _cache: Array[Dictionary] = []


## One entry per preset: {"name", "include": PackedStringArray, "exclude": PackedStringArray}.
static func presets() -> Array[Dictionary]:
	if not _cache.is_empty():
		return _cache
	var cfg := ConfigFile.new()
	var out: Array[Dictionary] = []
	if cfg.load(PRESETS) != OK:
		return out
	for section in cfg.get_sections():
		if section.contains(".options") or not section.begins_with("preset."):
			continue
		out.append({
			"name": String(cfg.get_value(section, "name", section)),
			"include": _split(String(cfg.get_value(section, "include_filter", ""))),
			"exclude": _split(String(cfg.get_value(section, "exclude_filter", ""))),
		})
	_cache = out
	return out


static func _split(raw: String) -> PackedStringArray:
	var pats := PackedStringArray()
	for p in raw.split(","):
		if p.strip_edges() != "":
			pats.append(p.strip_edges())
	return pats


## True when a pattern of the list matches the project-relative path (as test_export_size reads them).
static func matches(rel: String, patterns: PackedStringArray) -> bool:
	for p in patterns:
		if rel.matchn(p) or ("res://" + rel).matchn(p) or ("res://" + rel).matchn("res://" + p):
			return true
	return false


## The folder (project-relative, ending in "/") whose `.gdignore` hides this path, or "" when none does.
static func ignored_by(rel: String) -> String:
	var parts := rel.split("/")
	var dir := ""
	for i in parts.size() - 1:
		dir += parts[i] + "/"
		if FileAccess.file_exists("res://" + dir + ".gdignore"):
			return dir
	return ""


## Imported files (a `.import` beside them: textures, models, sounds) and files a resource loader
## reads (JSON, scenes, scripts) count as resources for export_filter="all_resources".
static func is_resource(rel: String) -> bool:
	if FileAccess.file_exists("res://" + rel + ".import"):
		return true
	return ResourceLoader.get_recognized_extensions_for_type("Resource").has(rel.get_extension().to_lower())


## Why this preset leaves the file out, or "" when it ships.
static func why_left_out(rel: String, preset: Dictionary) -> String:
	var hidden := ignored_by(rel)
	if hidden != "":
		return "%s.gdignore hides it" % hidden
	if matches(rel, preset["exclude"]):
		return "exclude_filter matches it"
	if not is_resource(rel) and not matches(rel, preset["include"]):
		return "it is no resource and include_filter does not list it"
	return ""


## True when every preset ships the file.
static func ships_everywhere(rel: String) -> bool:
	for p in presets():
		if why_left_out(rel, p) != "":
			return false
	return true


## True when no preset ships the file (review-only material).
static func ships_nowhere(rel: String) -> bool:
	for p in presets():
		if why_left_out(rel, p) == "":
			return false
	return true


## Every file under a folder (project-relative), skipping .godot and .git.
static func files_under(dir_rel: String) -> Array[String]:
	var out: Array[String] = []
	_walk("res://" + dir_rel.trim_suffix("/") if dir_rel != "" else "res://", out)
	var rel: Array[String] = []
	for p in out:
		rel.append(p.trim_prefix("res://").trim_prefix("/"))
	return rel


static func _walk(dir: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	da.include_hidden = false
	for f in da.get_files():
		out.append(dir.path_join(f))
	for d in da.get_directories():
		if d == ".godot" or d == ".git" or d == "build":
			continue
		_walk(dir.path_join(d), out)
