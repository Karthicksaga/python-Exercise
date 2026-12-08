class_name ModelCredits
extends RefCounted
## The credits of the 3D models that need them (CC BY), for the ABOUT page: every shipped
## manifest in `DIRS` (the transport models) and `OTHER_DIRS` (the traffic signal head, G-770; the
## police station building, guard booth and check post, G-919) with a "credit" block, one line per
## model, in the artist's own words.

const DIRS: PackedStringArray = ["res://assets/transport"]
const OTHER_DIRS: PackedStringArray = ["res://assets/vehicles/signals", "res://assets/buildings/police"]


static func lines(dirs: PackedStringArray = DIRS) -> PackedStringArray:
	var out := PackedStringArray()
	for dir in dirs:
		var files := DirAccess.get_files_at(dir)
		for file in files:
			if not file.ends_with(".json"):
				continue
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file)))
			if not parsed is Dictionary or not (parsed as Dictionary).has("credit"):
				continue
			var credit: Dictionary = (parsed as Dictionary)["credit"]
			var line := "\"%s\" (%s), CC BY 4.0, Sketchfab" % [str(credit.get("name", "")), str(credit.get("artist", ""))]
			if not out.has(line):
				out.append(line)
	out.sort()
	return out


static func text() -> String:
	var found := lines(DIRS + OTHER_DIRS)
	return "" if found.is_empty() else Tr.t("about.models") + "\n" + "\n".join(found)
