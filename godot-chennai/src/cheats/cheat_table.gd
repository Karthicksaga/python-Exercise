class_name CheatTable
extends RefCounted
## The cheat list, read from `assets/cheats/cheats.json` (data-driven: a new cheat is a row there
## plus a handler in `CheatsWiring`). Pure data; `problems()` is what the data test checks.

const PATH := "res://assets/cheats/cheats.json"

var entries: Array[CheatEntry] = []
## Category ids in display order, with the key of their name.
var categories: Array[String] = []
var category_keys: Dictionary[String, String] = {}
var error: String = ""
var _by_code: Dictionary[String, CheatEntry] = {}
var _by_id: Dictionary[String, CheatEntry] = {}
## Dialled digits (the number's, or the word's on the keypad) to the cheat.
var _by_digits: Dictionary[String, CheatEntry] = {}


static func load_file(path: String = PATH) -> CheatTable:
	var t := CheatTable.new()
	if not FileAccess.file_exists(path):
		t.error = "missing %s" % path
		return t
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		t.error = "%s is not a JSON object" % path
		return t
	return from_dict(parsed as Dictionary)


static func from_dict(d: Dictionary) -> CheatTable:
	var t := CheatTable.new()
	for c: Variant in d.get("categories", []) as Array:
		if c is Dictionary:
			var cd: Dictionary = c
			var cid := str(cd.get("id", ""))
			t.categories.append(cid)
			t.category_keys[cid] = str(cd.get("name", ""))
	for item: Variant in d.get("cheats", []) as Array:
		if not (item is Dictionary):
			continue
		var e := CheatEntry.from_dict(item as Dictionary)
		t.entries.append(e)
		# The first entry of a code or id wins; `problems()` reports the repeat.
		if not t._by_code.has(e.code):
			t._by_code[e.code] = e
		if not t._by_id.has(e.id):
			t._by_id[e.id] = e
		for digits in e.dial_digits():
			if digits != "" and not t._by_digits.has(digits):
				t._by_digits[digits] = e
	return t


## The cheat typed as `text` (any case, spaces and punctuation ignored), or null.
func find(text: String) -> CheatEntry:
	return _by_code.get(CheatMatcher.normalize(text))


## The cheat a dialled number reaches: the digits of its number (with or without the leading 1) or
## of its word on the keypad. Null: the number is not in service.
func find_dialed(text: String) -> CheatEntry:
	return _by_digits.get(CheatMatcher.digits_of(text))


func entry(id: String) -> CheatEntry:
	return _by_id.get(id)


func in_category(category: String) -> Array[CheatEntry]:
	var out: Array[CheatEntry] = []
	for e in entries:
		if e.category == category:
			out.append(e)
	return out


## Everything wrong with the data: empty or repeated ids and codes, a code that is a prefix-clash
## is allowed (GTA style: the longest exact code wins, there is no partial match), an unknown
## category, a missing key. `has_key` says whether a translation key exists.
func problems(has_key: Callable) -> PackedStringArray:
	var out := PackedStringArray()
	if error != "":
		out.append(error)
	var ids: Dictionary[String, bool] = {}
	var codes: Dictionary[String, bool] = {}
	for e in entries:
		if e.id == "" or e.code == "":
			out.append("an entry has no id or code (%s / %s)" % [e.id, e.code])
		if ids.has(e.id):
			out.append("id %s is used twice" % e.id)
		ids[e.id] = true
		if codes.has(e.code):
			out.append("code %s is used twice" % e.code)
		codes[e.code] = true
		if e.code != CheatMatcher.normalize(e.code) or e.code.length() < 3:
			out.append("code %s must be 3 or more capitals and digits" % e.code)
		for digits in e.dial_digits():
			if _by_digits.get(digits) != e:
				out.append("%s: the dialled digits %s belong to another cheat" % [e.id, digits])
		if CheatMatcher.digits_of(e.number).length() != 8 or not e.number.begins_with("1-555-"):
			out.append("%s: the number %s must look like 1-555-0123" % [e.id, e.number])
		if not categories.has(e.category):
			out.append("%s has the unknown category %s" % [e.id, e.category])
		for key: String in [e.name_key, e.desc_key]:
			if not bool(has_key.call(key)):
				out.append("%s: translation key %s is missing" % [e.id, key])
	for c in categories:
		if not bool(has_key.call(category_keys[c])):
			out.append("category %s: translation key %s is missing" % [c, category_keys[c]])
	return out
