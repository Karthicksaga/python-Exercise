class_name MissionGraph
extends RefCounted
## The open-world order of the missions (G-590, `suggestions/2026-11-27-godot-mission-redesign.md`):
## strands, each with a contact at a real place and its own fixed order, open side by side. Read
## from the Godot-only overlay `content/world_missions.json`, which names the baked missions,
## extras and stories by id (the baked `content.json` is never edited, G-41).
##
## Pure logic (AGENTS.md: `missions`): every question takes plain values from the caller (the done
## ids, the choice flags, the hour, the day) and answers with ids. Nothing here knows the runner.
##
## An entry is available when it is not done, its strand is open (the strand's `opens`: all of
## `after`, or all of one list in `any_of`) and every id in its own `after` is done. `hours` and
## the season are a window on top (`in_window`): outside it the entry is available but waits.

const DEFAULT_PATH := "res://src/missions/content/world_missions.json"
const FORMAT := "madras-world-missions"
const VERSION := 1
const MISSION := "mission"
const STORY := "story"


## Someone who gives a strand's missions, standing at a real place.
class Contact:
	var id := ""
	var name := ""
	var role := ""
	var icon := ""
	var colour := Color.WHITE
	var x := 0.0
	var z := 0.0
	var radius := 4.0
	var where := ""


## A condition: all of `after`, and (when `any_of` is set) all of at least one of its lists.
class Gate:
	var after: Array[String] = []
	var any_of: Array = []

	static func from_dict(d: Variant) -> Gate:
		var g := Gate.new()
		if d is Dictionary:
			for id: Variant in (d as Dictionary).get("after", []):
				g.after.append(str(id))
			for alt: Variant in (d as Dictionary).get("any_of", []):
				var list: Array[String] = []
				if alt is Array:
					for id: Variant in alt:
						list.append(str(id))
				g.any_of.append(list)
		return g

	func met(done: Dictionary) -> bool:
		for id in after:
			if not done.has(id):
				return false
		if any_of.is_empty():
			return true
		for alt: Array[String] in any_of:
			if alt.all(func(id: String) -> bool: return done.has(id)):
				return true
		return false

	## Every id this gate can ever name.
	func ids() -> Array[String]:
		var out: Array[String] = after.duplicate()
		for alt: Array[String] in any_of:
			out.append_array(alt)
		return out


## One mission (or story) in a strand.
class Entry:
	var id := ""
	var kind := MISSION
	var strand := ""
	## 1-based place in its strand.
	var index := 0
	var after: Array[String] = []
	## {from, to} game hours (a window may wrap past midnight), or {} for any hour.
	var hours: Dictionary = {}
	var season := ""
	var message := ""


class Strand:
	var id := ""
	var title := ""
	var contact := ""
	var adult := false
	var skippable := false
	## The prologue: its missions start by themselves, no contact.
	var auto := false
	var character := false
	var opens := Gate.new()
	var entries: Array[Entry] = []


var contacts: Array[Contact] = []
## The story strands, then each character's chain as a strand of its own (`character` true).
var strands: Array[Strand] = []
var completion: Dictionary = {}
var calendar: Dictionary = {}
var error := ""
var _entries: Dictionary[String, Entry] = {}


static func load_file(path: String = DEFAULT_PATH) -> MissionGraph:
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		var g := MissionGraph.new()
		g.error = "cannot read %s" % path
		return g
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary):
		var bad := MissionGraph.new()
		bad.error = "%s is not a JSON object" % path
		return bad
	return parse(data)


static func parse(d: Dictionary) -> MissionGraph:
	var g := MissionGraph.new()
	if str(d.get("format", "")) != FORMAT or int(d.get("version", 0)) != VERSION:
		g.error = "unknown world missions format %s v%s" % [d.get("format"), d.get("version")]
		return g
	for c: Dictionary in d.get("contacts", []):
		var place: Dictionary = c.get("place", {})
		var contact := Contact.new()
		contact.id = str(c.get("id", ""))
		contact.name = str(c.get("name", ""))
		contact.role = str(c.get("role", ""))
		contact.icon = str(c.get("icon", "?"))
		contact.colour = Color(str(c.get("colour", "#ffffff")))
		contact.x = float(place.get("x", 0.0))
		contact.z = float(place.get("z", 0.0))
		contact.radius = float(place.get("radius", 4.0))
		contact.where = str(c.get("where", ""))
		g.contacts.append(contact)
	for s: Dictionary in d.get("strands", []):
		g._add_strand(s, false)
	for ch: Dictionary in d.get("characters", []):
		# A character's chain is a strand of its own; the character stands at its own place.
		var place: Dictionary = ch.get("place", {})
		var who := Contact.new()
		who.id = str(ch.get("id", ""))
		who.name = str(ch.get("name", ""))
		who.icon = "?"
		who.colour = Color("#ffffff")
		who.x = float(place.get("x", 0.0))
		who.z = float(place.get("z", 0.0))
		who.radius = float(place.get("radius", 4.0))
		g.contacts.append(who)
		var as_strand := {"id": "char:%s" % who.id, "title": who.name, "contact": who.id, "opens": ch.get("appears", {}), "missions": ch.get("missions", [])}
		g._add_strand(as_strand, true)
	var comp: Variant = d.get("completion", {})
	g.completion = comp if comp is Dictionary else {}
	var cal: Variant = d.get("calendar", {})
	g.calendar = cal if cal is Dictionary else {}
	return g


func _add_strand(s: Dictionary, is_character: bool) -> void:
	var strand := Strand.new()
	strand.id = str(s.get("id", ""))
	strand.title = str(s.get("title", ""))
	strand.contact = str(s.get("contact", ""))
	strand.adult = bool(s.get("adult", false))
	strand.skippable = bool(s.get("skippable", false))
	strand.auto = bool(s.get("auto", false))
	strand.character = is_character
	strand.opens = Gate.from_dict(s.get("opens", {}))
	var i := 0
	for m: Dictionary in s.get("missions", []):
		i += 1
		var e := Entry.new()
		e.id = str(m.get("id", ""))
		e.kind = str(m.get("kind", MISSION))
		e.strand = strand.id
		e.index = i
		for a: Variant in m.get("after", []):
			e.after.append(str(a))
		var h: Variant = m.get("hours", {})
		e.hours = h if h is Dictionary else {}
		e.season = str(m.get("season", ""))
		e.message = str(m.get("message", ""))
		strand.entries.append(e)
		if _entries.has(e.id):
			error = "%s appears twice" % e.id
		_entries[e.id] = e
	strands.append(strand)


func ok() -> bool:
	return error == ""


# --- Lookups ---------------------------------------------------------------------------------

func entry(id: String) -> Entry:
	return _entries.get(id, null)


func strand(id: String) -> Strand:
	for s in strands:
		if s.id == id:
			return s
	return null


func strand_of(id: String) -> Strand:
	var e := entry(id)
	return strand(e.strand) if e != null else null


func contact(id: String) -> Contact:
	for c in contacts:
		if c.id == id:
			return c
	return null


## Every entry id, strand by strand, in order.
func ids() -> Array[String]:
	var out: Array[String] = []
	for s in strands:
		for e in s.entries:
			out.append(e.id)
	return out


## Every entry id as listed (with repeats, if the data has any): for the "exactly once" test.
func listed_ids() -> Array[String]:
	return ids()


func is_auto(id: String) -> bool:
	var s := strand_of(id)
	return s != null and s.auto


# --- Questions about progress ----------------------------------------------------------------

func strand_open(s: Strand, done: Dictionary) -> bool:
	return s.opens.met(done)


## Not done, its strand open and its own `after` done. `flags` is for gates on choices (none in the
## data yet; kept in the signature so callers already pass them).
func is_available(id: String, done: Dictionary, _flags: Dictionary = {}) -> bool:
	var e := entry(id)
	if e == null or done.has(id):
		return false
	if not strand_open(strand(e.strand), done):
		return false
	for a in e.after:
		if not done.has(a):
			return false
	return true


## The available entries, strand by strand.
func available(done: Dictionary, flags: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	for id in ids():
		if is_available(id, done, flags):
			out.append(id)
	return out


## The strand's first entry not done yet ("" when the strand is finished).
func next_in(strand_id: String, done: Dictionary) -> String:
	var s := strand(strand_id)
	if s == null:
		return ""
	for e in s.entries:
		if not done.has(e.id):
			return e.id
	return ""


## Why an entry cannot be played: {reason: "" | "done" | "strand" | "after" | "unknown", needs: [ids]}.
func why_locked(id: String, done: Dictionary) -> Dictionary:
	var e := entry(id)
	if e == null:
		return {"reason": "unknown", "needs": []}
	if done.has(id):
		return {"reason": "done", "needs": []}
	var s := strand(e.strand)
	if not strand_open(s, done):
		return {"reason": "strand", "needs": _missing_gate(s.opens, done)}
	var needs: Array[String] = []
	for a in e.after:
		if not done.has(a):
			needs.append(a)
	return {"reason": "after" if not needs.is_empty() else "", "needs": needs}


## What a gate still needs. `deep`: an `any_of` branch is chosen by everything it would take
## (followed back), not only by its own missing ids.
func _missing_gate(g: Gate, done: Dictionary, deep: bool = false) -> Array[String]:
	var out: Array[String] = []
	for id in g.after:
		if not done.has(id):
			out.append(id)
	if not g.any_of.is_empty() and not g.met(done):
		var best: Array[String] = []
		var best_cost := 0
		var first := true
		for alt: Array[String] in g.any_of:
			var missing: Array[String] = []
			var cost := 0
			for id in alt:
				if not done.has(id):
					missing.append(id)
					cost += 1 + (requires(id, done).size() if deep else 0)
			if first or cost < best_cost:
				best = missing
				best_cost = cost
				first = false
		for id in best:
			if not out.has(id):
				out.append(id)
	return out


## The ids that must be done, on top of `done`, before `id` is available: its strand's gate and
## its own `after`, followed back to the prologue (the cheapest `any_of` branch). Tests and tools
## use it to jump to a mission honestly.
func requires(id: String, done: Dictionary = {}) -> Array[String]:
	var have := done.duplicate()
	var out: Array[String] = []
	_require(id, have, out, {})
	return out


func _require(id: String, have: Dictionary, out: Array[String], visiting: Dictionary) -> void:
	var e := entry(id)
	if e == null or visiting.has(id):
		return
	visiting[id] = true
	var s := strand(e.strand)
	var needs: Array[String] = _missing_gate(s.opens, have, true)
	for a in e.after:
		if not have.has(a) and not needs.has(a):
			needs.append(a)
	for n in needs:
		if have.has(n):
			continue
		_require(n, have, out, visiting)
		if not have.has(n):
			have[n] = true
			out.append(n)


## Position in its strand for the HUD: {strand, title, index, count}, or {} for an id not in it.
func label_of(id: String) -> Dictionary:
	var e := entry(id)
	if e == null:
		return {}
	var s := strand(e.strand)
	return {"strand": s.id, "title": s.title, "index": e.index, "count": s.entries.size()}


## Every id the player can reach from a new game without ever playing the strands in `skip`
## (repeatedly doing everything available). The whole list: nothing is unreachable.
func reachable_without(skip: Array[String] = []) -> Array[String]:
	var done: Dictionary = {}
	var order: Array[String] = []
	var moved := true
	while moved:
		moved = false
		for id in available(done):
			var e := entry(id)
			if skip.has(e.strand):
				continue
			done[id] = true
			order.append(id)
			moved = true
	return order


## Whether `after` and the strand gates loop back on themselves (a mission waiting on itself).
func has_cycle() -> bool:
	var state: Dictionary = {}
	for id in ids():
		if _cycle_from(id, state):
			return true
	return false


func _cycle_from(id: String, state: Dictionary) -> bool:
	var st := int(state.get(id, 0))
	if st == 1:
		return true
	if st == 2:
		return false
	state[id] = 1
	var e := entry(id)
	if e != null:
		var deps: Array[String] = e.after.duplicate()
		deps.append_array(strand(e.strand).opens.ids())
		for d in deps:
			if _cycle_from(d, state):
				return true
	state[id] = 2
	return false


# --- Time windows (G-592) --------------------------------------------------------------------

## The season of game day `day` (1 = the first day), from the overlay's calendar.
func season_of(day: int) -> String:
	var months: Array = calendar.get("months", [])
	if months.is_empty():
		return ""
	var per := maxi(1, int(calendar.get("days_per_month", 30)))
	var start := int(calendar.get("start_day", 1))
	var m := posmod(floori(float(day - start) / float(per)), months.size())
	return str(months[m])


static func hour_in(hours: Dictionary, hour: float) -> bool:
	if hours.is_empty():
		return true
	var from := float(hours.get("from", 0.0))
	var to := float(hours.get("to", 24.0))
	var h := fposmod(hour, 24.0)
	if from <= to:
		return h >= from and h < to
	return h >= from or h < to


## Whether the entry may start at `hour` on `day` (its hours and season).
func in_window(id: String, hour: float, day: int) -> bool:
	var e := entry(id)
	if e == null:
		return false
	if e.season != "" and season_of(day) != e.season:
		return false
	return hour_in(e.hours, hour)


## Game hours to WAIT at `hour` until the entry's hour window opens (0 when open now, or when
## only the season is wrong: a season is not waited out).
static func wait_hours(hours: Dictionary, hour: float) -> float:
	if hour_in(hours, hour):
		return 0.0
	return fposmod(float(hours.get("from", 0.0)) - fposmod(hour, 24.0), 24.0)
