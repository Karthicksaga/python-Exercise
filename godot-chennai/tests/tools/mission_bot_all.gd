extends Node
## The body of `mission_bot_run.gd`: plays the runs `--from` to `--to` (every mission, story and city
## job, then the failure paths on a few) with `MissionBot`, one at a time from a fresh save (a
## failure is recorded and the next run plays), appending one JSON line per run to `--jsonl` as it
## finishes, so a long sweep can be split into batches; `--report` writes the markdown report from
## those lines (inventory, PASS/FAIL per run, the first failing step and its error). Not a test.

const DEFAULT_OUT := "D:/tmp-build/mission_bot_report.md"
const DEFAULT_JSONL := "D:/tmp-build/mission_bot_results.jsonl"
## The failures players hit, each on an item it applies to.
const FAILURE_RUNS: Array[Dictionary] = [
	{"id": "cab-ride", "kind": "job", "opts": {"leave": true}, "what": "taxi: get out mid-fare and back in"},
	{"id": "ambulance-run", "kind": "job", "opts": {"leave": true}, "what": "ambulance: get out with the patient aboard and back in"},
	{"id": "courier", "kind": "job", "opts": {"timeout": true}, "what": "courier: the clock runs out"},
	{"id": "ambulance-run", "kind": "job", "opts": {"timeout": true}, "what": "ambulance: the clock runs out"},
	{"id": "cab-ride", "kind": "job", "opts": {"wanted": true}, "what": "taxi: three police stars mid-fare"},
	{"id": "hospital-transfer", "kind": "job", "opts": {"knockout": true}, "what": "ambulance: knocked out mid-run"},
	{"id": "monsoon-night", "kind": "mission", "opts": {"wreck": true}, "what": "ambulance mission: wrecked on the strict leg, RETRY"},
	{"id": "anna-salai-blackout", "kind": "mission", "opts": {"wreck": true}, "what": "oxygen run: ambulance wrecked on the strict leg, RETRY"},
]


func _ready() -> void:
	_run.call_deferred()


## Every run in order: the items, then the failure paths ({kind, id, group, what, opts}).
static func runs(content: GameContent) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in MissionBot.all_items(content):
		var r := it.duplicate()
		r["what"] = ""
		r["opts"] = {}
		out.append(r)
	for fr in FAILURE_RUNS:
		var r := fr.duplicate(true)
		r["group"] = "failure path"
		out.append(r)
	return out


func _run() -> void:
	await get_tree().process_frame
	var out := DEFAULT_OUT
	var jsonl := DEFAULT_JSONL
	var only := PackedStringArray()
	var from := 0
	var to := 100000
	var report := false
	var audit := false
	var failures := true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--jsonl="):
			jsonl = arg.trim_prefix("--jsonl=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",", false)
		elif arg.begins_with("--from="):
			from = arg.trim_prefix("--from=").to_int()
		elif arg.begins_with("--to="):
			to = arg.trim_prefix("--to=").to_int()
		elif arg == "--report":
			report = true
		elif arg == "--audit":
			audit = true
		elif arg == "--no-failures":
			failures = false
	var content := GameContent.load_file()
	var all := runs(content)
	if report:
		_write_report(content, all, jsonl, out, audit)
		get_tree().quit(0)
		return
	var bot := MissionBot.new(get_tree(), self)
	var passed := 0
	var played := 0
	for i in range(from, mini(to, all.size())):
		var run: Dictionary = all[i]
		if not only.is_empty() and not only.has(str(run["id"])):
			continue
		if not failures and str(run["group"]) == "failure path":
			continue
		played += 1
		print("[bot] %d play %s (%s) %s" % [i, run["id"], run["group"], run["what"]])
		var r: Dictionary = await bot.play({"kind": run["kind"], "id": run["id"]}, (run["opts"] as Dictionary).duplicate())
		passed += 1 if bool(r["ok"]) else 0
		r["index"] = i
		r["group"] = run["group"]
		r["what"] = run["what"]
		_append(jsonl, r)
		print("[bot] %d %s %s | %s | %s" % [i, "PASS" if bool(r["ok"]) else "FAIL", run["id"], r["step"], r["error"]])
	bot.close()
	print("[bot] batch %d..%d: %d of %d PASS" % [from, mini(to, all.size()), passed, played])
	get_tree().quit(0)


static func _append(path: String, r: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("mission bot: cannot write %s" % path)
		return
	f.seek_end()
	var row := r.duplicate()
	row["checks"] = Array(r["checks"] as PackedStringArray)
	row["notes"] = Array(r["notes"] as PackedStringArray)
	row["steps"] = Array(r["steps"] as PackedStringArray)
	f.store_line(JSON.stringify(row))
	f.close()


static func _write_report(content: GameContent, all: Array[Dictionary], jsonl: String, out: String, audit: bool) -> void:
	var results: Dictionary = {}
	var text := FileAccess.get_file_as_string(jsonl)
	for line in text.split("\n", false):
		var d: Variant = JSON.parse_string(line)
		if d is Dictionary:
			# The last run of an index wins (a batch run again after a fix).
			results[int((d as Dictionary)["index"])] = d
	var lines := PackedStringArray()
	lines.append("# Mission bot report")
	lines.append("")
	lines.append("Written %s from %s. Every run from a fresh save on `MissionsGround`: the real MissionsLayer (its fixed step, HUD, JOBS board, briefing card, place dialogs), Driving, vehicles and FareFigures. Travel between markers is a teleport; fights, police and the train cab are filled in through the layer's hooks (`combat_status`, `cab_status`)." % [Time.get_datetime_string_from_system(), jsonl])
	lines.append("")
	var items := MissionBot.all_items(content)
	lines.append("## Inventory (%d items)" % items.size())
	lines.append("")
	lines.append("| id | type | start | steps | vehicle |")
	lines.append("|---|---|---|---|---|")
	for it in items:
		lines.append("| %s | %s | %s | %s | %s |" % [it["id"], it["group"], _start_of(content, it), _cell("; ".join(MissionBot.steps_of(content, it))), _vehicles_of(content, it)])
	lines.append("")
	lines.append("## Playthroughs")
	lines.append("")
	lines.append("| # | id | type | result | first failing step | error / failed checks | paid | medal |")
	lines.append("|---|---|---|---|---|---|---|---|")
	var passed := 0
	var played := 0
	var f_passed := 0
	var f_played := 0
	var details := PackedStringArray()
	for i in all.size():
		if not results.has(i):
			continue
		var r: Dictionary = results[i]
		var ok := bool(r["ok"])
		if str(all[i]["group"]) == "failure path":
			f_played += 1
			f_passed += 1 if ok else 0
		else:
			played += 1
			passed += 1 if ok else 0
		var label := str(all[i]["id"]) + (" (%s)" % all[i]["what"] if str(all[i]["what"]) != "" else "")
		lines.append("| %d | %s | %s | %s | %s | %s | %d | %s |" % [i, label, all[i]["group"], "PASS" if ok else "FAIL", _cell(str(r["step"])), _cell(_problems(r)), int(r["paid"]), str(r["medal"])])
		details.append(_detail(label, r))
	lines.append("")
	lines.append("## Totals")
	lines.append("")
	lines.append("- Playthroughs: %d of %d PASS (of %d items)" % [passed, played, items.size()])
	lines.append("- Failure paths: %d of %d PASS" % [f_passed, f_played])
	if audit:
		lines.append("")
		lines.append_array(MissionMarkerAudit.report(content))
	lines.append("")
	lines.append("## Step logs")
	lines.append("")
	lines.append_array(details)
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	print("[bot] report %s: playthroughs %d/%d PASS, failure paths %d/%d PASS" % [out, passed, played, f_passed, f_played])


static func _cell(t: String) -> String:
	return t.replace("|", "/").replace("\n", " ").left(600)


static func _problems(r: Dictionary) -> String:
	var parts := PackedStringArray()
	if str(r["error"]) != "":
		parts.append(str(r["error"]))
	for c: Variant in r["checks"]:
		parts.append(str(c))
	return "; ".join(parts)


static func _detail(label: String, r: Dictionary) -> String:
	var steps := PackedStringArray()
	for s: Variant in r["steps"]:
		steps.append(str(s))
	var t := "- **%s**: %s (%.0f s real). Steps: %s." % [label, "PASS" if bool(r["ok"]) else "FAIL", float(r["seconds"]), " / ".join(steps)]
	var notes := PackedStringArray()
	for n: Variant in r["notes"]:
		notes.append(str(n))
	if not notes.is_empty():
		t += " Notes: %s." % "; ".join(notes)
	if not bool(r["ok"]):
		t += " Problems: %s" % _problems(r)
	return t


static func _start_of(c: GameContent, it: Dictionary) -> String:
	var id := str(it["id"])
	if str(it["kind"]) == "job":
		var j := c.job(id)
		return "JOBS board%s%s" % [" (rep %d)" % j.min_reputation if j.min_reputation > 0 else "", " %s" % JobRunner.hours_text(j.hours) if not j.hours.is_empty() else ""]
	var g := c.graph
	if g == null or g.entry(id) == null:
		return "not offered"
	if g.is_auto(id):
		return "prologue (by itself)"
	var s := g.strand_of(id)
	var e := g.entry(id)
	return "TALK %s%s" % [s.contact if s != null else "?", " %s" % JobRunner.hours_text(e.hours) if not e.hours.is_empty() else ""]


static func _vehicles_of(c: GameContent, it: Dictionary) -> String:
	var kind := str(it["kind"])
	if kind == "job":
		return c.job(str(it["id"])).vehicle
	var kinds := PackedStringArray()
	var steps: Array[MissionData.Objective] = []
	if kind == "story":
		for st in c.stories:
			if st.id == str(it["id"]):
				steps = st.steps
	else:
		steps = c.any_mission(str(it["id"])).objectives
	for o in steps:
		var k := o.vehicle if o.type == "enter" else ""
		if k != "" and not kinds.has(k):
			kinds.append(k)
	return ", ".join(kinds) if not kinds.is_empty() else "foot"
