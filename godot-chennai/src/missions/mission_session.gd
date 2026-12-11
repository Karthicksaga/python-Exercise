## One game's missions, jobs and life together (the rules half of `Game.ts` + `JobDesk.ts` +
## `PlaceDesk.ts` in the Three.js game): the stage runner, the job runner, the short stories and
## everyday life, sharing one purse and one save file. Pure logic, no nodes (AGENTS.md: the
## `missions` module), stepped with game-time `dt` by the composition root (`MissionsLayer`).
##
## The game tells it where the player is (`MissionData.PlayerStatus`) and which vehicles are
## parked where; it answers with the marker (`target`), the HUD panel (`view`), the job board
## rows, and signals for toasts and result screens. Decision G-130.
class_name MissionSession
extends RefCounted

## A short message in the middle of the screen (`Hud.showToast`).
signal notice(title: String, detail: String, seconds: float)
## A result screen that holds the game until closed (job complete or failed, story ending):
## `board` offers a JOB BOARD button beside CONTINUE.
signal result(title: String, message: String, board: bool)
## Something worth a sound: "chime", "fanfare", "cash", "fail".
signal cue(name: StringName)
## The save file was written.
signal saved()
## G-140: a stage was failed; offers RETRY (from the checkpoint) and START OVER. `checkpoint`: the
## index the retry resumes at (0: the stage's start).
signal retry_offered(reason: String, reason_id: String, checkpoint: int)
## G-142: a choice objective asks; `options` [{id, label, detail, reward, ...}].
signal choice_asked(title: String, options: Array)
## A choice raised the police heat (stars) for the combat runtime to apply.
signal heat_raised(stars: int)
## G-146: a dynamic event started or ended; `event` {kind, text, duration, time}.
signal event_started(event: Dictionary)
signal event_ended(event: Dictionary)
## G-142: a stage or extra was completed: the medals screen. `goals` [{label, met}], `medal`
## ("" for none), `paid` rupees, `replay`.
signal stage_result(title: String, medal: String, goals: Array, paid: int, replay: bool)
## G-143: a meter crossed into the warning band ("stability" or "suspicion").
signal meter_warning(meter: String)

## Seconds between a stage's completion toast and the next stage's brief (TS: 4.2 s timers;
## here in game time so tests replay it).
const NEXT_BRIEF_DELAY := 4.2
## How far a vehicle marker reaches round the vehicle (`Game.target`).
const VEHICLE_RADIUS := 2.6
## Labels of the vehicle kinds on the board and in the HUD (`VEHICLE_TYPES[kind].label`).
const VEHICLE_LABELS := {"car": "Hatchback", "auto": "Auto-rickshaw", "bike": "Motorbike", "ambulance": "Ambulance", "bus": "City bus"}
## The same words as translation keys: the label (board, capital) and the noun (inside a sentence).
const VEHICLE_LABEL_KEYS := {"car": "veh.label.car", "auto": "veh.label.auto", "bike": "veh.label.bike", "ambulance": "veh.label.ambulance", "bus": "veh.label.bus"}
const VEHICLE_NOUN_KEYS := {"car": "veh.noun.car", "auto": "veh.noun.auto", "bike": "veh.noun.bike", "ambulance": "veh.noun.ambulance", "bus": "veh.noun.bus"}
const EVENT_ZONE_KEYS := {"detour": "event.zone.detour", "procession": "event.zone.procession", "bandh": "event.zone.bandh"}
const EVENT_TITLE_KEYS := {"detour": "event.title.detour", "procession": "event.title.procession", "rain": "event.title.rain", "bandh": "event.title.bandh", "passenger_change": "event.title.passenger_change"}

var content: GameContent
var store: SaveStore
var runner: MissionRunner
var jobs: JobRunner
var stories: StoryRunner
var life: Life
## G-146: the seeded events of the job or stage being played, and the zones they made.
var events: DynamicEvents = null
var _event_zones: Array[Dictionary] = []
var _event_clock := 0.0
var _attempt := 0
## True while a dynamic event is making it rain (the layer puts the weather back afterwards).
var rain_from_event := false
var _warned := {"stability": false, "suspicion": false}
## Notices waiting for their game time: [{at, title, detail, seconds}].
var _later: Array[Dictionary] = []
var _clock := 0.0
var _last_objective: MissionData.Objective = null
## G-594: the open-world save section (`SaveStore.world()`): trust, messages read.
var world: Dictionary = SaveStore.empty_world()
## G-1163: seconds of play (counted by `step`, which runs only while a game is played), saved in
## `SaveStore.PLAY` and shown on the Saves screen.
var play_seconds := 0.0
## Objective types that end at a marker and can carry people or goods (`MissionRunner._arm_timer`).
const REACH_LIKE: Array[String] = ["reach", "fragile", "hazard_zone"]
## How far from a contact's spot (beyond its radius) TALK is offered, in metres.
const TALK_REACH := 2.5
## G-1410: in a blackout (`Objective.no_gps`) the marker in the world shows only this close (m).
const NO_GPS_SHOW := 120.0
## Trust a contact can reach (G-594; perks come in phase 3).
const MAX_TRUST := 5


## A session over the baked content and a save file (`SaveStore.DEFAULT_PATH` in the game; tests
## pass their own). Reads the save: a missing or damaged file is a new game.
static func open(save_path: String = SaveStore.DEFAULT_PATH, content_path: String = GameContent.DEFAULT_PATH) -> MissionSession:
	var s := MissionSession.new()
	s.content = GameContent.load_file(content_path)
	s.store = SaveStore.new(save_path)
	s.reload()
	return s


## Read the save file again and rebuild every runner from it (what reopening the game does).
func reload() -> void:
	store.read()
	runner = MissionRunner.new(content.missions, store.progress(), content.all_extras(), store.extras())
	var record: Variant = store.section(SaveStore.JOBS, {})
	jobs = JobRunner.new(record if record is Dictionary else {})
	var progress: Variant = store.section(SaveStore.PROGRESS, {})
	var life_saved: Variant = Life.life_from_save(progress)
	life = Life.new(life_saved)
	stories = StoryRunner.new(content.stories, (life.state().get("stories", []) as Array))
	if content.graph != null and content.graph.ok():
		runner.use_graph(content.graph)
	world = store.world()
	var play: Variant = store.section(SaveStore.PLAY, {})
	play_seconds = maxf(0.0, float((play as Dictionary).get("seconds", 0.0))) if play is Dictionary else 0.0
	_later.clear()
	_last_objective = null


## Write the stage progress (with the life state), the job record and the hour.
func save(hour: float = -1.0) -> Error:
	compose(hour)
	var error := store.write()
	saved.emit()
	return error


## Put the session's state into the store without writing the file (G-1163: an autosave copies it
## into a slot from here). Returns the store's data.
func compose(hour: float = -1.0) -> Dictionary:
	store.save_progress(runner.progress())
	store.save_extras(runner.extras_state())
	var progress: Variant = store.section(SaveStore.PROGRESS, {})
	store.set_section(SaveStore.PROGRESS, Life.save_with_life(progress, life.state()))
	store.set_section(SaveStore.JOBS, jobs.record())
	if runner.graph() != null:
		store.save_world(world)
	if hour >= 0.0:
		store.set_section(SaveStore.HOUR, hour)
	store.set_section(SaveStore.PLAY, {"seconds": snappedf(play_seconds, 0.1)})
	return store.data


## Forget all progress (NEW GAME): stages, money, reputation, life and stories.
func new_game() -> void:
	runner.reset()
	jobs.reset()
	life.reset()
	stories.reset()
	_later.clear()
	_last_objective = null
	world = SaveStore.empty_world()
	play_seconds = 0.0
	store.data = {}
	save()


## The toast that opens play: the current stage's brief, or free roam.
func announce_stage() -> void:
	var m := runner.mission()
	if m != null:
		notice.emit(_notice_title(m), brief_for(m), 5.0)
	elif runner.graph() != null and not runner.everything_done():
		notice.emit(Tr.t("ow.open_title"), Tr.t("ow.open_detail"), 5.0)
	else:
		notice.emit(Tr.t("title.free_roam"), Tr.t("msn.all_done_detail"), 4.0)


## "Stage 3: Auto shift", or with the graph "The Stand 1/5: Auto shift".
func _notice_title(m: MissionData.Mission) -> String:
	var lab := _label(m.id)
	if not lab.is_empty():
		return Tr.t("ow.notice_strand", [lab["title"], lab["index"], lab["count"], Tr.srcref(m.title)])
	return Tr.t("msn.stage_notice", [m.stage, Tr.srcref(m.title)])


## {title (a Tr.ref), index, count} of an entry in its strand, or {} without a graph.
func _label(id: String) -> Dictionary:
	var g := runner.graph()
	if g == null:
		return {}
	var lab := g.label_of(id)
	if lab.is_empty():
		return {}
	return {"title": strand_title(g.strand(str(lab["strand"]))), "index": lab["index"], "count": lab["count"]}


## One fixed step. `impact`: a crash of the player's vehicle this step (> 0), for job bumps.
func step(dt: float, p: MissionData.PlayerStatus, impact: float = 0.0) -> void:
	_clock += dt
	play_seconds += dt
	_step_events(dt, p)
	_flush_later()
	# A story or a city job puts the stage on hold until it is finished or quit (`Game.fixedUpdate`).
	if stories.story() != null:
		_on_story(stories.update(dt, p))
	if jobs.job() != null:
		if impact > 0.0:
			_on_job(jobs.bump())
		_on_job(jobs.update(dt, p.x, p.z, p.mode, p.speed))
	elif stories.story() == null:
		_on_stage(runner.update(dt, p))
		_watch_meters()
	var o := runner.objective()
	if o != _last_objective:
		_last_objective = o


func _flush_later() -> void:
	while not _later.is_empty() and float(_later[0]["at"]) <= _clock:
		var n: Dictionary = _later.pop_front()
		notice.emit(n["title"], n["detail"], n["seconds"])


func _notice_later(delay: float, title: String, detail: String, seconds: float) -> void:
	# Kept in time order (G-591: several notices can be queued at once), equal times first-come.
	var at := _clock + delay
	var i := _later.size()
	while i > 0 and float(_later[i - 1]["at"]) > at:
		i -= 1
	_later.insert(i, {"at": at, "title": title, "detail": detail, "seconds": seconds})


func _on_stage(stage_events: Array[Dictionary]) -> void:
	for e in stage_events:
		match str(e["type"]):
			"objective":
				cue.emit(&"chime")
			"checkpoint":
				notice.emit(Tr.t("msn.checkpoint"), Tr.t("msn.checkpoint_detail"), 2.0)
			"completed":
				_on_completed(e)
			"failed":
				var fm: MissionData.Mission = e["mission"]
				cue.emit(&"fail")
				var cp := int(e.get("checkpoint", 0))
				notice.emit(str(e["reason"]), Tr.t("msn.back_checkpoint", [Tr.srcref(fm.title)]) if cp > 0 else Tr.t("msn.starts_again", [Tr.srcref(fm.title)]), 3.5)
				retry_offered.emit(str(e["reason"]), str(e.get("reason_id", "")), cp)
			"forwarded":
				cue.emit(&"fail")
				notice.emit(str(e["reason"]), Tr.t("msn.half_pay", [Tr.srcref(str(e["label"]))]) if float(e["scale"]) <= 0.5 else Tr.src(str(e["label"])), 4.0)
			"choice":
				cue.emit(&"chime")
				var asked := runner.objective()
				choice_asked.emit(Tr.src(asked.label) if asked != null else "", e["options"])
			"chosen":
				var opt: Dictionary = e["option"]
				cue.emit(&"click")
				var rep := int(opt.get("reputation", 0))
				if rep > 0:
					jobs.gain_reputation(rep)
				var heat := int(opt.get("wanted", 0))
				if heat > 0:
					heat_raised.emit(heat)
				var gain := int(opt.get("reward", 0))
				notice.emit(Tr.src(str(opt.get("label", ""))), "+₹%s" % rupees(gain) if gain > 0 else "", 3.0)
				save()
			"allDone":
				_notice_later(NEXT_BRIEF_DELAY, Tr.t("msn.all_complete"), Tr.t("msn.all_complete_detail"), 6.0)


func _on_completed(e: Dictionary) -> void:
	var m: MissionData.Mission = e["mission"]
	var medal := str(e.get("medal", ""))
	var replay := bool(e.get("replay", false))
	cue.emit(&"fanfare")
	var rep: Variant = ""
	if m.reputation > 0 and not replay:
		var gained := jobs.gain_reputation(m.reputation)
		rep = Tr.ref("msn.rep_plus", {"sp": " ", "g": gained}) if gained > 0 else ""
	var paid := int(e.get("paid", m.reward))
	# Weapons a stage hands over wait for the combat runtime (phase 5).
	var head := Tr.t("msn.stage_complete", [m.stage]) if m.kind == "stage" and not replay else Tr.t("msn.mission_complete", [Tr.srcref(m.title)])
	var medal_part: Variant = Tr.ref("msn.medal_suffix", {"sp": " ", "m": Tr.ref(Medals.KEYS.get(medal, "hud.medal.bronze"))}) if medal != "" else ""
	notice.emit(head, Tr.t("msn.complete_detail", [Tr.srcref(m.title), rupees(paid), rep, medal_part]), 4.0)
	if not m.goals.is_empty():
		var rows: Array[Dictionary] = []
		var met: Array = e.get("goals_met", [])
		for g in m.goals:
			rows.append({"label": Tr.src(str(g.get("label", ""))), "met": met.has(str(g.get("id", "")))})
		stage_result.emit(Tr.src(m.title), medal, rows, paid, replay)
		if medal == "gold":
			cue.emit(&"fanfare")
	end_events()
	var next := runner.mission()
	if next != null and not runner.is_replay() and (m.kind == "stage" or runner.graph() != null) and not replay:
		_notice_later(NEXT_BRIEF_DELAY, _notice_title(next), brief_for(next), 5.0)
	if runner.graph() != null and not replay:
		_world_completed(m.id)
	save()


## The mission's brief with the lines its set choice flags add (a later stage reacting).
func brief_for(m: MissionData.Mission) -> String:
	var text := Tr.src(m.brief)
	for flag: Variant in m.brief_if:
		if runner.has_flag(str(flag)):
			text += " " + Tr.src(str(m.brief_if[flag]))
	return text


## The player chose option `id` of the question being asked.
func choose(id: String) -> void:
	_on_stage(runner.choose(id))


## RETRY: nothing to rebuild (the runner is at the checkpoint); START OVER: from the first objective.
func start_over() -> void:
	runner.restart_stage()
	end_events()


## Where a retry puts the player: {x, z, mode} of the checkpoint, or {} for the stage's start.
func checkpoint_place() -> Dictionary:
	return runner.checkpoint_place()


# --- Dynamic events (G-146) ---------------------------------------------------------------------

func _wants_events(p: MissionData.PlayerStatus) -> bool:
	var j := jobs.job()
	if j != null:
		return jobs.started()
	var m := runner.mission()
	return stories.story() == null and m != null and m.dynamic and runner.objective() != null and p.mode != "foot"


func _step_events(dt: float, p: MissionData.PlayerStatus) -> void:
	if not _wants_events(p):
		if events != null:
			end_events()
		return
	if events == null:
		_attempt += 1
		var j := jobs.job()
		var id: String = j.id if j != null else runner.mission().id
		var fares := (j != null and (j.kind == "cab" or j.kind == "bus" or j.kind == "ambulance")) or (j == null and runner.fare() != null)
		events = DynamicEvents.new("%s#%d" % [id, _attempt], fares)
		_event_clock = 0.0
	_event_clock += dt
	var started := events.step(dt, false)
	if not events.last_ended.is_empty():
		_end_event(events.last_ended)
	if not started.is_empty():
		_begin_event(started, p)
	_event_zones = _event_zones.filter(func(z: Dictionary) -> bool: return float(z["until"]) > _event_clock)


func _begin_event(e: Dictionary, p: MissionData.PlayerStatus) -> void:
	var seconds := float(e.get("time", 0.0))
	if seconds != 0.0:
		if jobs.job() != null:
			jobs.extend(seconds)
		else:
			runner.extend_time(seconds)
	var kind := str(e["kind"])
	if kind == "rain":
		rain_from_event = true
	var tgt := _event_target(p)
	if tgt != Vector2.INF and (kind == "detour" or kind == "procession" or kind == "bandh"):
		var from := Vector2(p.x, p.z)
		var ahead := from + (tgt - from).normalized() * minf(140.0, from.distance_to(tgt) * 0.5)
		var zone := HazardZone.new()
		zone.kind = "strike" if kind == "bandh" else ("procession" if kind == "procession" else "strike")
		zone.label = Tr.t(EVENT_ZONE_KEYS[kind])
		zone.x = ahead.x
		zone.z = ahead.y
		zone.radius = 40.0 if kind == "bandh" else (30.0 if kind == "procession" else 18.0)
		zone.max_radius = zone.radius
		zone.blocks = kind != "procession"
		zone.inside_scale = 0.4
		zone.start = _event_clock
		_event_zones.append({"zone": zone, "until": _event_clock + float(e["duration"]), "kind": kind})
	cue.emit(&"chime")
	notice.emit(Tr.t(EVENT_TITLE_KEYS.get(kind, "event.title.other")), Tr.t(str(e["key"])) if e.has("key") else str(e["text"]), 4.0)
	event_started.emit(e)


func _end_event(e: Dictionary) -> void:
	if str(e["kind"]) == "rain":
		rain_from_event = false
	_event_zones = _event_zones.filter(func(z: Dictionary) -> bool: return str(z["kind"]) != str(e["kind"]))
	event_ended.emit(e)


## Stop the run's events and forget their zones (the job or stage is over).
func end_events() -> void:
	if events != null and not events.active().is_empty():
		event_ended.emit(events.active())
	events = null
	rain_from_event = false
	_event_zones.clear()


func _event_target(p: MissionData.PlayerStatus) -> Vector2:
	var t := job_stop_target() if jobs.job() != null else _objective_target(runner.objective(), Vector2(p.x, p.z), [])
	return Vector2(float(t["x"]), float(t["z"])) if not t.is_empty() else Vector2.INF


## What the hazards do at a point now (the stage's own zones and the events'): the slowest speed
## scale, stalled if any stalls. {inside, speed_scale, stalled, depth}.
func hazard_effect(x: float, z: float, rain: float) -> Dictionary:
	var out: Dictionary = {"inside": false, "speed_scale": 1.0, "stalled": false, "depth": 0.0}
	var all := hazard_zones()
	for h in all:
		var zone: HazardZone = h["zone"]
		var e := zone.effect(x, z, float(h["t"]), rain)
		if bool(e["inside"]):
			out["inside"] = true
			out["speed_scale"] = minf(float(out["speed_scale"]), float(e["speed_scale"]))
			out["stalled"] = bool(out["stalled"]) or bool(e["stalled"])
			out["depth"] = maxf(float(out["depth"]), float(e["depth"]))
	return out


## Every zone to draw or to apply: [{zone: HazardZone, t: its clock}].
func hazard_zones() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if jobs.job() == null and stories.story() == null:
		for z in runner.hazards():
			out.append({"zone": z, "t": runner.objective_clock()})
	for z in _event_zones:
		out.append({"zone": z["zone"], "t": _event_clock})
	return out


func _watch_meters() -> void:
	var o := runner.objective()
	var stab := o != null and o.type == "fragile"
	var low := stab and runner.stability().is_warning()
	if low and not bool(_warned["stability"]):
		meter_warning.emit("stability")
	_warned["stability"] = low
	var tw := runner.tail()
	var high := tw != null and tw.is_warning()
	if high and not bool(_warned["suspicion"]):
		meter_warning.emit("suspicion")
	_warned["suspicion"] = high


# --- The open world: contacts, offers, briefings (G-591..G-594) ------------------------------------

## Finished stages, extras and stories as one set {id: true}: the graph's view of progress.
func done_set() -> Dictionary:
	var d := runner.done_ids()
	for id: Variant in life.state().get("stories", []):
		d[str(id)] = true
	return d


## Something is being played (a chosen mission, a city job, a story): contacts wait.
func busy() -> bool:
	return runner.is_replay() or jobs.job() != null or stories.story() != null


## A strand's title in the chosen language (a character's chain is titled by their name).
static func strand_title(s: MissionGraph.Strand) -> Variant:
	if s == null:
		return ""
	return Tr.ref("ow.contact.%s" % s.contact) if s.character else Tr.ref("ow.strand.%s" % s.id)


static func contact_name(id: String) -> String:
	return Tr.line("ow.contact.%s" % id)


## A finished entry: its contact's trust grows (G-594), and whatever it opened is announced.
func _world_completed(id: String) -> void:
	var g := runner.graph()
	var s := g.strand_of(id)
	if s != null and s.contact != "":
		var trust: Dictionary = world["trust"]
		trust[s.contact] = mini(MAX_TRUST, int(trust.get(s.contact, 0)) + 1)
	var before := done_set()
	before.erase(id)
	var was := g.available(before)
	# After whatever is already waiting to be said (the next prologue brief).
	var delay := NEXT_BRIEF_DELAY if _later.is_empty() else float(_later[_later.size() - 1]["at"]) - _clock + 4.5
	for o in offers(-1.0, life.day()):
		if was.has(str(o["id"])) or str(o["id"]) == id:
			continue
		_notice_later(delay, Tr.t("ow.new_offer", [o["name"]]), Tr.t("ow.new_offer_detail", [o["title"], o["strand_title"]]), 4.0)
		delay += 4.5


## What each contact offers now: one row per open strand whose next entry is available
## {id, kind, contact, strand, character, icon, colour, x, z, radius, name, role, strand_title,
## index, count, title, brief, reward, hours, season, in_window, wait}. `hour` < 0: windows are
## not checked.
func offers(hour: float, day: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var g := runner.graph()
	if g == null:
		return out
	var done := done_set()
	for s in g.strands:
		if s.auto or not g.strand_open(s, done):
			continue
		var next := g.next_in(s.id, done)
		if next == "" or not g.is_available(next, done):
			continue
		var who := g.contact(s.contact)
		if who == null:
			continue
		out.append(_offer(who, s, g.entry(next), hour, day))
	return out


func _offer(who: MissionGraph.Contact, s: MissionGraph.Strand, e: MissionGraph.Entry, hour: float, day: int) -> Dictionary:
	var title := ""
	var brief := ""
	var reward := 0
	if e.kind == MissionGraph.STORY:
		for st in content.stories:
			if st.id == e.id:
				title = Tr.src(st.title)
				brief = Tr.src(st.brief)
				reward = st.reward
	else:
		var m := content.any_mission(e.id)
		if m != null:
			title = Tr.src(m.title)
			brief = brief_for(m)
			reward = m.reward
	var open := hour < 0.0 or runner.graph().in_window(e.id, hour, day)
	var wait := 0.0 if open else MissionGraph.wait_hours(e.hours, hour)
	return {"id": e.id, "kind": e.kind, "contact": who.id, "strand": s.id, "character": s.character,
		"icon": who.icon, "colour": who.colour, "x": who.x, "z": who.z, "radius": who.radius,
		"name": contact_name(who.id), "role": Tr.line("ow.role.character") if s.character else Tr.line("ow.role.%s" % who.id),
		"strand_title": Tr.line("ow.contact.%s" % who.id) if s.character else Tr.line("ow.strand.%s" % s.id),
		"index": e.index, "count": s.entries.size(), "title": title, "brief": brief, "reward": reward,
		"hours": e.hours, "season": e.season, "in_window": open, "wait": wait}


## The offer of the contact the player stands at (`at`, world metres), or {} (also while busy).
func offer_near(at: Vector2, hour: float, day: int) -> Dictionary:
	if busy() or runner.graph() == null:
		return {}
	for o in offers(hour, day):
		if Vector2(float(o["x"]), float(o["z"])).distance_to(at) <= float(o["radius"]) + TALK_REACH:
			return o
	return {}


## Start the offer `id` (TALK, then START on the briefing card): a mission through the runner, a
## story through the story runner. False when it is not open, outside its hours, or something else
## is being played.
func start_offer(id: String, hour: float, day: int) -> bool:
	var g := runner.graph()
	if g == null or busy():
		return false
	if not g.is_available(id, done_set()) or not g.in_window(id, hour, day):
		return false
	var e := g.entry(id)
	if e.kind == MissionGraph.STORY:
		_on_story(stories.start(id))
		return stories.story() != null
	if not runner.start(id):
		return false
	end_events()
	_last_objective = null
	var m := runner.mission()
	notice.emit(_notice_title(m), brief_for(m), 5.0)
	return true


## WAIT at a contact whose hours have not come (G-592): time passes like a sleep (the day counts
## over midnight). Returns {ok, message, cost, hours}; the game moves its clock by `hours`.
func wait_for(id: String, hour: float) -> Dictionary:
	var g := runner.graph()
	var e: MissionGraph.Entry = g.entry(id) if g != null else null
	if e == null:
		return {"ok": false, "message": Tr.t("msn.nothing"), "cost": 0, "hours": 0.0}
	var hours := MissionGraph.wait_hours(e.hours, hour)
	if hours <= 0.0:
		return {"ok": false, "message": Tr.t("msn.not_now"), "cost": 0, "hours": 0.0}
	var out := life.wait(Life.now_of(hour, runner.balance(), health), hours)
	save()
	return out


func trust_of(contact: String) -> int:
	return int((world["trust"] as Dictionary).get(contact, 0))


## SKIP this part after repeated failures (G-593): pays half, no medal.
func skip_part() -> void:
	_on_stage(runner.skip_part())


## The SKIPMISSION cheat (`CheatsWiring`): this part counts as done, at the skip pay, no medal.
func cheat_skip_part() -> bool:
	var events := runner.cheat_skip_part()
	_on_stage(events)
	return not events.is_empty()


# --- The phone (G-596) ------------------------------------------------------------------------------

func _read() -> Array:
	return (world["messages"] as Dictionary)["read"]


## The ids of the messages read so far (the Kaipesi pop-up skips none of them, G-1450).
func read_ids() -> Array:
	return _read()


func phone_unread() -> int:
	return PhoneInbox.unread(runner.graph(), done_set(), _read())


## Every message shown so far counts as read (the phone's MESSAGES tab was looked at).
func mark_messages_read() -> void:
	var read := _read()
	var changed := false
	for m in PhoneInbox.messages(runner.graph(), done_set(), read):
		if not read.has(str(m["id"])):
			read.append(str(m["id"]))
			changed = true
	if changed:
		save()


## A mission's or story's title in the chosen language, by id.
func entry_title(id: String) -> String:
	var m := content.any_mission(id)
	if m != null:
		return Tr.src(m.title)
	for st in content.stories:
		if st.id == id:
			return Tr.src(st.title)
	return id


## The text a contact sends when `entry` opens: its own line, else a general one.
static func message_text(entry: String, title: String) -> String:
	var key := "ow.msg.%s" % entry
	return Tr.t(key) if Tr.has_key(key) else Tr.t("ow.msg.default", [title])


## The rows of a phone tab (see `PhoneScreen.set_rows`).
func phone_rows(tab: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var g := runner.graph()
	if g == null:
		return rows
	var done := done_set()
	match tab:
		"messages":
			for m in PhoneInbox.messages(g, done, _read()):
				var who := g.contact(str(m["contact"]))
				var s := g.strand(str(m["strand"]))
				var e := g.entry(str(m["entry"]))
				rows.append({"id": str(m["id"]), "title": contact_name(who.id), "detail": message_text(e.id, entry_title(e.id)),
					"meta": Tr.line("ow.strand_pos", [strand_title(s), e.index, s.entries.size()]), "unread": bool(m["unread"]), "colour": who.colour})
		"missions":
			for pr in PhoneInbox.progress(g, done):
				var s := g.strand(str(pr["strand"]))
				var who := g.contact(s.contact)
				var detail := ""
				var next := g.next_in(s.id, done)
				if next == "":
					detail = Tr.t("phone.strand_done")
				elif g.is_available(next, done):
					detail = Tr.t("phone.next_auto", [entry_title(next)]) if s.auto else Tr.t("phone.next", [entry_title(next), contact_name(who.id) if who != null else ""])
				else:
					var names := PackedStringArray()
					for n: Variant in (g.why_locked(next, done)["needs"] as Array):
						names.append(entry_title(str(n)))
					detail = Tr.t("phone.locked", [" / ".join(names)])
				var row := {"id": "strand:%s" % s.id, "title": Tr.line("ow.strand_pos", [strand_title(s), int(pr["done"]), int(pr["count"])]), "detail": detail, "meta": "", "unread": false}
				if who != null:
					row["colour"] = who.colour
				rows.append(row)
				for e: Dictionary in pr["entries"]:
					if not bool(e["done"]) or str(e["kind"]) != MissionGraph.MISSION:
						continue
					var m := content.any_mission(str(e["id"]))
					var medal := runner.medal_of(m.id)
					var disabled := ""
					if busy():
						disabled = Tr.t("phone.busy")
					rows.append({"id": m.id, "title": "   " + Tr.src(m.title), "detail": Tr.t("msn.pay_replay", [rupees(floori(float(m.reward) * MissionRunner.REPLAY_SCALE))]),
						"meta": Tr.line(Medals.KEYS[medal]) if medal != "" else "", "button": Tr.t("phone.replay"), "disabled": disabled})
		"checklist":
			var c := PhoneInbox.checklist(g, done)
			for part: Dictionary in c["parts"]:
				var of := int(part["count"])
				rows.append({"id": "part:%s" % str(part["id"]), "title": Tr.t("phone.part.%s" % str(part["id"])),
					"detail": Tr.t("phone.part_count", [int(part["done"]), of]) if of > 0 else Tr.t("phone.part_later"),
					"meta": Tr.line("phone.percent_of", [roundi(float(part["percent"])), roundi(float(part["weight"]))])})
	return rows


func phone_header(tab: String) -> String:
	if tab == "checklist":
		return Tr.t("phone.checklist_header", [roundi(float(PhoneInbox.checklist(runner.graph(), done_set())["percent"]))])
	if tab == "missions":
		return Tr.t("phone.missions_header")
	return ""


## A row's button on the phone: REPLAY a finished mission. False if it cannot start now.
func phone_choose(tab: String, id: String) -> bool:
	if tab == "missions":
		return play_stage(id)
	return false


# --- Stages tab: replay and extras (G-142) ---------------------------------------------------------

## One row per stage that can be played again or is an extra: {id, title, detail, meta, disabled}.
func stage_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var extras_done: Array = runner.extras_state()["extrasDone"]
	for m in runner.replayable():
		var medal := runner.medal_of(m.id)
		var done := runner.stages_done() > 0 and m.kind == "stage"
		var pay := Tr.ref("msn.pay_up_to", [rupees(m.reward)]) if m.kind == "extra" and not extras_done.has(m.id) else Tr.ref("msn.pay_replay", [rupees(floori(float(m.reward) * MissionRunner.REPLAY_SCALE))])
		var medal_part: Variant = Tr.ref("msn.medal_suffix", {"sp": " ", "m": Tr.ref(Medals.KEYS.get(medal, "hud.medal.bronze"))}) if medal != "" else ""
		var lab := _label(m.id)
		var where: Variant = Tr.ref("ow.strand_pos", [lab["title"], lab["index"], lab["count"]]) if not lab.is_empty() else (Tr.ref("msn.mission") if m.kind == "extra" else Tr.ref("title.stage", [m.stage]))
		var meta := Tr.line("msn.stage_meta", [where, pay, medal_part])
		var disabled := ""
		if jobs.job() != null:
			disabled = Tr.t("msn.finish_job_first")
		elif stories.story() != null:
			disabled = Tr.t("phone.busy")
		elif runner.is_replay() and runner.mission().id == m.id:
			disabled = Tr.t("msn.playing_now")
		rows.append({"id": m.id, "title": Tr.src(m.title), "detail": brief_for(m), "meta": meta, "disabled": disabled, "done": done})
	return rows


## Play a stage again, or an extra, from the Stages tab; false if it is not open.
func play_stage(id: String) -> bool:
	if jobs.job() != null or stories.story() != null or not runner.play(id):
		return false
	end_events()
	var m := runner.mission()
	notice.emit(Tr.src(m.title), brief_for(m), 5.0)
	return true


func leave_stage() -> void:
	runner.leave_replay()
	end_events()


func _on_job(events: Array[Dictionary]) -> void:
	for e in events:
		var j: JobData.Job = e.get("job") as JobData.Job
		match str(e["type"]):
			"accepted":
				_share_moved.clear()
				notice.emit(Tr.src(j.title), Tr.src(j.brief), 5.0)
			"started":
				cue.emit(&"chime")
				notice.emit(Tr.t("msn.clock_running"), Tr.t("msn.clock_detail", [clock_text(j.time_limit)]), 3.0)
			"stop":
				cue.emit(&"chime")
			"bump":
				notice.emit(Tr.t("msn.bump"), Tr.t("msn.bump_patient") if j.kind == "ambulance" else Tr.t("msn.bump_cost"), 1.4)
			"boarded":
				_share_moved[int((e.get("passenger", {}) as Dictionary).get("id", -1))] = _clock
				cue.emit(&"chime")
				notice.emit(Tr.t("msn.passenger_in"), Tr.t("msn.aboard", [int(e.get("aboard", 0)), int(ShareShift.SHARE_AUTO["capacity"])]), 2.2)
			"dropped":
				_share_moved[int((e.get("passenger", {}) as Dictionary).get("id", -1))] = _clock
				runner.earn(float(e.get("fare", 0)))
				save()
				cue.emit(&"cash")
				notice.emit(Tr.t("msn.fare_plus", [int(e.get("fare", 0))]), Tr.t("msn.aboard", [int(e.get("aboard", 0)), int(ShareShift.SHARE_AUTO["capacity"])]), 1.8)
			"missed":
				notice.emit(Tr.t("msn.missed_stop"), Tr.t("msn.missed_detail"), 2.4)
			"left":
				notice.emit(Tr.t("msn.passed_waiting"), Tr.t("msn.passed_detail"), 2.2)
			"avoid":
				notice.emit(Tr.t("msn.jammed", [str(e.get("name", ""))]), Tr.t("msn.jammed_detail"), 2.5)
			"completed":
				var r: Dictionary = e["result"]
				var rj: JobData.Job = r["job"]
				var is_share: bool = r.has("share")
				# A share auto's fares were paid one by one as people got off.
				if not is_share:
					runner.earn(float(r["pay"]))
				save()
				cue.emit(&"fanfare")
				cue.emit(&"cash")
				var stars: int = r["stars"]
				var notes: Array[String] = []
				for n: Variant in r["notes"]:
					notes.append(str(n))
				var rep: int = r["reputation"]
				result.emit(Tr.t("msn.shift_over" if is_share else "msn.job_complete", [Tr.srcref(rj.title)]), Tr.t("msn.job_result", [rupees(int(r["pay"])), "★".repeat(stars), "☆".repeat(5 - stars), RulesMath.js_round_int(float(r["seconds"])), "+" if rep >= 0 else "", rep, ". ".join(notes)]), true)
			"failed":
				var fine := runner.charge(float(e.get("fine", 0)))
				save()
				cue.emit(&"fail")
				result.emit(Tr.t("msn.job_failed"), Tr.t("msn.job_failed_detail", [str(e["reason"]), Tr.t("msn.fine", [rupees(fine)]) + " " if fine > 0 else "", int(e["reputation"])]), true)


func _on_story(events: Array[Dictionary]) -> void:
	for e in events:
		var s: StoryRunner.Story = e["story"]
		match str(e["type"]):
			"started":
				notice.emit(Tr.src(s.title), Tr.src(s.brief), 5.0)
			"step":
				cue.emit(&"chime")
			"completed":
				var reward: int = e["reward"]
				runner.earn(reward)
				life.finish_story(s.id)
				if runner.graph() != null:
					_world_completed(s.id)
				save()
				cue.emit(&"fanfare")
				result.emit(Tr.t("msn.story_done", [Tr.srcref(s.title)]), "%s%s" % [Tr.src(s.ending), " +₹%s." % rupees(reward) if reward > 0 else ""], false)
			"failed":
				cue.emit(&"fail")
				notice.emit(str(e["reason"]), Tr.t("msn.story_over", [Tr.srcref(s.title)]), 3.5)


# --- What the game draws -------------------------------------------------------------------

## The objective being played: a story's step, else the stage's (not a job's).
func objective() -> MissionData.Objective:
	var st := stories.step()
	return st if st != null else runner.objective()


## The marker: {x, z, radius} or {} (`Game.currentTarget`). `vehicles`: the parked and driven
## vehicles as [{kind, x, z}] in world metres; `mode`: how the player travels now.
func target(at: Vector2, mode: String, vehicles: Array) -> Dictionary:
	var j := jobs.job()
	if j == null:
		return _objective_target(objective(), at, vehicles, mode)
	if mode != j.vehicle:
		return _nearest_vehicle(j.vehicle, at, vehicles)
	return job_stop_target()


## How the player travels while flying the helicopter (`PlayerStatus.mode`): no marker counts in the air.
const FLYING := "flying"


## G-1953: the vehicle kind the objective must be done in and the player is not in, or "".
static func missing_vehicle(o: MissionData.Objective, mode: String) -> String:
	if o == null or not (o.type in REACH_LIKE) or o.mode == mode or not VEHICLE_NOUN_KEYS.has(o.mode):
		return ""
	return o.mode


## G-1953: the objective's line for how the player travels now: "Get back in the hatchback" out of
## the vehicle it needs, its label with what to do first while driving or flying one that is walked
## to; else its own label. `note`: what the stage adds to the label ("" none).
static func objective_text(o: MissionData.Objective, mode: String, note: String) -> String:
	var kind := missing_vehicle(o, mode)
	if kind != "" and mode == FLYING:
		return Tr.line("msn.label_note", [Tr.ref("msn.get_back_in", [Tr.ref(str(VEHICLE_NOUN_KEYS[kind]))]), Tr.ref("flight.land_first")])
	if kind != "":
		return Tr.line("msn.get_back_in", [Tr.ref(str(VEHICLE_NOUN_KEYS[kind]))])
	if o.type in REACH_LIKE and mode == FLYING:
		return Tr.line("msn.label_note", [Tr.srcref(o.label), Tr.ref("flight.land_first")])
	if o.type in REACH_LIKE and o.mode == "foot" and mode != "foot":
		return Tr.line("msn.label_note", [Tr.srcref(o.label), Tr.ref("msn.on_foot")])
	return Tr.line("msn.label_note", [Tr.srcref(o.label), note]) if note != "" else Tr.src(o.label)


func _objective_target(o: MissionData.Objective, at: Vector2, vehicles: Array, mode: String = "") -> Dictionary:
	var kind := missing_vehicle(o, mode) if mode != "" else ""
	if kind != "":
		# Out of the vehicle the objective needs: back to the nearest one first, as a job does.
		var ride := _nearest_vehicle(kind, at, vehicles)
		if not ride.is_empty():
			return ride
	var t := _objective_target_of(o, at, vehicles)
	# G-1410: a blackout objective's marker is not drawn on the maps (the layer reads `no_gps`).
	if not t.is_empty() and o.no_gps:
		t["no_gps"] = true
	return t


func _objective_target_of(o: MissionData.Objective, at: Vector2, vehicles: Array) -> Dictionary:
	if o == null:
		return {}
	var kind := MarkerKind.of_objective(o)
	if o.type == "enter" and o.vehicle == "cab":
		# G-1410: the train's cab is boarded at a station: the marker is the station.
		return {"x": o.x, "z": o.z, "radius": o.radius, "kind": kind}
	match o.type:
		"reach", "defeat", "activity", "fragile", "hazard_zone", "cab_stop":
			if stories.story() != null and stories.fare() != null and stories.fare_pickup():
				return {"x": o.fare.pickup_x, "z": o.fare.pickup_z, "radius": maxf(o.radius, 14.0), "kind": MarkerKind.PICKUP}
			if stories.story() != null and stories.fare() != null:
				return {"x": o.x, "z": o.z, "radius": o.radius, "kind": MarkerKind.DROPOFF if o.fare.alight > 0 else MarkerKind.PICKUP}
			return {"x": o.x, "z": o.z, "radius": o.radius, "kind": kind}
		"tail":
			var t: Variant = runner.tail_target()
			return {"x": float(t["x"]), "z": float(t["z"]), "radius": o.near, "kind": kind} if t is Dictionary else {}
		"choice":
			return {}
		"evade":
			# Losing the police has no marker: the stars on the HUD show how it is going.
			return {}
		"chase":
			var q: Variant = runner.quarry()
			if q is Dictionary:
				return {"x": float(q["x"]), "z": float(q["z"]), "radius": o.radius, "kind": kind}
			return {}
	return _nearest_vehicle(o.vehicle, at, vehicles)


func _nearest_vehicle(kind: String, at: Vector2, vehicles: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for v: Dictionary in vehicles:
		if str(v["kind"]) != kind:
			continue
		var d := Vector2(float(v["x"]), float(v["z"])).distance_to(at)
		if d < best_d:
			best_d = d
			best = {"x": float(v["x"]), "z": float(v["z"]), "radius": VEHICLE_RADIUS, "kind": MarkerKind.VEHICLE}
	if best.is_empty():
		# None in the city yet (they appear as the player nears): lead to the nearest parking spot.
		for spot in content.parking:
			if str(spot["kind"]) != kind:
				continue
			var d := Vector2(float(spot["x"]), float(spot["z"])).distance_to(at)
			if d < best_d:
				best_d = d
				best = {"x": float(spot["x"]), "z": float(spot["z"]), "radius": VEHICLE_RADIUS, "kind": MarkerKind.VEHICLE}
	return best


## The job's next stop once the player is in its vehicle (`JobDesk.stopTarget`).
func job_stop_target() -> Dictionary:
	var shift := jobs.share()
	if shift != null:
		if not jobs.started():
			var first: Dictionary = shift.route.points[0]
			return {"x": float(first["x"]), "z": float(first["z"]), "radius": 8.0, "kind": MarkerKind.MISSION}
		var next := next_share_stop(shift)
		var share_kind := MarkerKind.PICKUP if next["kind"] == "pickup" else (MarkerKind.DROPOFF if next["kind"] == "drop" else MarkerKind.MISSION)
		return {"x": next["x"], "z": next["z"], "radius": next["radius"], "kind": share_kind}
	var s := jobs.stop()
	return {"x": s.x, "z": s.z, "radius": s.radius, "kind": MarkerKind.of_stop(s)} if s != null else {}


## The share auto's next thing to do, whichever comes first along the route: a pick-up, a drop,
## or the end (`nextShareStop`). {kind, x, z, radius}.
static func next_share_stop(shift: ShareShift) -> Dictionary:
	var end := shift.end_point()
	var best := {"kind": "end", "x": float(end["x"]), "z": float(end["z"]), "radius": float(ShareShift.SHARE_AUTO["end_radius"]), "at": INF}
	for p: Dictionary in shift.riding():
		if float(p["drop_at"]) < float(best["at"]):
			var drop: Dictionary = p["drop"]
			best = {"kind": "drop", "x": float(drop["x"]), "z": float(drop["z"]), "radius": float(ShareShift.SHARE_AUTO["drop_radius"]), "at": float(p["drop_at"])}
	if shift.aboard() < int(ShareShift.SHARE_AUTO["capacity"]):
		for p: Dictionary in shift.waiting():
			if float(p["at"]) < float(best["at"]):
				var stop: Dictionary = p["stop"]
				best = {"kind": "pickup", "x": float(stop["x"]), "z": float(stop["z"]), "radius": float(ShareShift.SHARE_AUTO["board_radius"]), "at": float(p["at"])}
	best.erase("at")
	return best


## The HUD's mission panel: {title, objective, distance (-1: none), seconds_left (-1: none)}, or
## {} when there is nothing to do (`Hud.setMission`).
func view(mode: String, distance: float) -> Dictionary:
	var j := jobs.job()
	if j != null:
		return _job_view(j, mode == j.vehicle, distance)
	var st := stories.story()
	if st != null:
		var step_now := stories.step()
		return _panel(Tr.src_line(st.title), objective_text(step_now, mode, "") if step_now != null else "", distance, stories.seconds_left())
	var m := runner.mission()
	var o := runner.objective()
	if m == null or o == null:
		return {}
	var note := ""
	if runner.fare() != null:
		note = runner.fare().note()
	if note == "" and runner.goods() != null:
		note = runner.goods().note()
	var title := Tr.line("msn.panel_stage", [m.stage, Tr.srcref(m.title)]) if m.kind == "stage" else Tr.line("msn.panel_replay" if runner.is_replay() and runner.stages_done() > 0 and m.kind == "stage" else "msn.panel_mission", [Tr.srcref(m.title)])
	var lab := _label(m.id)
	if not lab.is_empty():
		# G-591: "The Stand 2/5 · Parcel run"; a finished one played again is a replay.
		title = Tr.line("msn.panel_replay", [Tr.srcref(m.title)]) if runner.is_replay() and runner.done_ids().has(m.id) else Tr.line("msn.panel_strand", [lab["title"], lab["index"], lab["count"], Tr.srcref(m.title)])
	var panel := _panel(title, objective_text(o, mode, note), distance, runner.seconds_left())
	panel["stability"] = runner.stability().value if o.type == "fragile" else -1.0
	panel["stability_label"] = Tr.line("hud.patient") if o.ruin == "patient_lost" else Tr.line("hud.cargo")
	panel["suspicion"] = runner.tail().suspicion if runner.tail() != null else -1.0
	panel["hazard"] = bool(runner.hazard_effect()["inside"])
	return panel


static func _panel(title: String, text: String, distance: float, seconds: Variant) -> Dictionary:
	return {"title": title, "objective": text, "distance": distance, "seconds_left": float(seconds) if seconds != null else -1.0}


func _job_view(j: JobData.Job, in_vehicle: bool, distance: float) -> Dictionary:
	var vehicle: Variant = Tr.ref(str(VEHICLE_NOUN_KEYS.get(j.vehicle, "veh.noun.car")))
	var bumps: Variant = Tr.nref("msn.bumps", jobs.bumps(), {"sp": " "}) if jobs.bumps() > 0 else ""
	var shift := jobs.share()
	if shift != null:
		var next := next_share_stop(shift)
		var near := distance >= 0.0 and distance <= float(next["radius"])
		var text := ""
		if not in_vehicle:
			text = Tr.line("msn.get_back_in" if jobs.started() else "msn.get_in", [vehicle])
		elif not jobs.started():
			text = Tr.line("msn.drive_to_start_at", [shift.route.from])
		elif next["kind"] == "pickup":
			text = Tr.line("msn.stop_let_in") if near else Tr.line("msn.waving")
		elif next["kind"] == "drop":
			text = Tr.line("msn.stop_drop") if near else Tr.line("msn.drop_where")
		else:
			text = Tr.line("msn.drive_to_end", [shift.route.to])
		return _panel(Tr.line("msn.job_panel_share", [Tr.srcref(j.title), shift.aboard(), int(ShareShift.SHARE_AUTO["capacity"]), shift.fares(), bumps]), text, distance, jobs.seconds_left())
	var s := jobs.stop()
	if s == null:
		return {}
	var note := ""
	if jobs.fare() != null:
		note = jobs.fare().note()
	if note == "" and jobs.goods() != null:
		note = jobs.goods().note()
	var dwell: Variant = jobs.dwell_left()
	var text := Tr.src(s.label)
	if not in_vehicle:
		text = Tr.line("msn.get_back_in" if jobs.started() else "msn.get_in", [vehicle])
	elif note != "":
		text = Tr.line("msn.label_note", [Tr.srcref(s.label), note])
	elif dwell != null:
		text = Tr.line("msn.stop_wait", [Tr.srcref(s.label), ceili(float(dwell))])
	elif not jobs.started() and j.start_radius >= 0.0:
		text = Tr.line("msn.drive_to_start", [Tr.srcref(s.label)])
	var avoided: Variant = Tr.ref("msn.avoided", {"sp": " ", "s": RulesMath.js_round_int(jobs.avoid_seconds()), "name": j.avoid.name}) if j.avoid != null and jobs.avoid_seconds() >= 1.0 else ""
	return _panel(Tr.line("msn.job_panel", [Tr.srcref(j.title), bumps, avoided]), text, distance, jobs.seconds_left())


## People getting in or out now, for drawing: {stop: FareStop, aboard, kind, marker: {x, z}}
## or {} (`Game.fareScene`).
func fare_scene() -> Dictionary:
	var j := jobs.job()
	if j != null:
		var s := jobs.stop()
		if jobs.fare() == null or s == null:
			return {}
		return {"stop": jobs.fare(), "aboard": jobs.aboard(), "kind": j.vehicle, "marker": {"x": s.x, "z": s.z}}
	if stories.story() != null:
		if stories.fare() == null or stories.step() == null or stories.step().type != "reach":
			return {}
		var so := stories.step()
		var mx := so.fare.pickup_x if stories.fare_pickup() else so.x
		var mz := so.fare.pickup_z if stories.fare_pickup() else so.z
		return {"stop": stories.fare(), "aboard": stories.aboard(), "kind": stories.fare().vehicle, "marker": {"x": mx, "z": mz}}
	var o := runner.objective()
	# G-1950: a fragile or hazard leg carries its people like a reach (the runner arms their stop for
	# all three); only "reach" was drawn, so Monsoon Night's patient never got out at the hospital.
	if runner.fare() == null or o == null or not (o.type in REACH_LIKE):
		return {}
	return {"stop": runner.fare(), "aboard": runner.aboard(), "kind": runner.fare().vehicle, "marker": {"x": o.x, "z": o.z}}


## G-1951: when each share auto rider got in or out (session clock), by passenger id.
var _share_moved: Dictionary = {}
## Seconds a share rider takes to walk from the kerb to the auto once it has stopped for them (the
## rules seat them at once; this is only how they are drawn).
const SHARE_WALK := 1.6


## G-1951: the share auto's people to draw, in the shape of `FareStop.people()` plus where each
## one's kerb is: [{action, index, stage, share, walk_seconds, kerb_x, kerb_z}], or [] without a
## shift. Those waiting stand at their kerb; one who got in walks over and gets in, then rides; one
## who got out climbs out and walks off to the kerb beside their drop. Without it the share auto's
## passengers were never drawn at all (the mission bot, 10 Dec 2026).
func share_people() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var shift := jobs.share()
	if jobs.job() == null or shift == null:
		return out
	var door := FareStop.door_time("auto")
	var off := float(FareStop.FARES["walk_off"]) / float(FareStop.FARES["walk_speed"])
	for p in shift.passengers():
		var state := str(p["state"])
		var stop: Dictionary = p["stop"]
		var kerb := Vector2(float(p["x"]), float(p["z"]))
		var since := _clock - float(_share_moved.get(int(p["id"]), -INF))
		var row := {"action": "board", "index": out.size(), "stage": "waiting", "share": 0.0, "walk_seconds": SHARE_WALK, "kerb_x": kerb.x, "kerb_z": kerb.y}
		match state:
			"waiting":
				pass
			"riding":
				if since < SHARE_WALK:
					row["stage"] = "walking"
					row["share"] = since / SHARE_WALK
				elif since < SHARE_WALK + door:
					row["stage"] = "entering"
					row["share"] = (since - SHARE_WALK) / door
				else:
					row["stage"] = "inside"
			"dropped":
				if since >= door + off:
					continue
				# Out on the kerb beside the drop, the side they waited on.
				var drop: Dictionary = p["drop"]
				var side := kerb - Vector2(float(stop["x"]), float(stop["z"]))
				row["action"] = "alight"
				row["kerb_x"] = float(drop["x"]) + side.x
				row["kerb_z"] = float(drop["z"]) + side.y
				row["walk_seconds"] = off
				if since < door:
					row["stage"] = "exiting"
					row["share"] = since / door
				else:
					row["stage"] = "leaving"
					row["share"] = (since - door) / off
			_:
				continue
		out.append(row)
	return out


## The pick-up the player is heading for while the current objective is still getting into the
## vehicle (G-283): {stop: FareStop, kind, marker} with the people already waiting, so a passenger
## stands at the pick-up before the player has even found the vehicle; or {}. Never while the
## pick-up itself is current (`fare_scene` has it then) and never for a job.
func upcoming_fare() -> Dictionary:
	if jobs.job() != null:
		return {}
	if stories.story() != null:
		var st := stories.story()
		var idx := stories.step_number()
		if idx >= st.steps.size() or st.steps[idx].type != "enter":
			return {}
		for k in range(idx + 1, st.steps.size()):
			var o := st.steps[k]
			if o.type == "enter":
				continue
			if o.type == "reach" and o.fare != null and o.fare.board > 0:
				var pf := o.fare
				var px := o.fare.pickup_x if o.fare.has_pickup else o.x
				var pz := o.fare.pickup_z if o.fare.has_pickup else o.z
				if o.fare.has_pickup:
					pf = MissionData.Fare.make(o.fare.board, 0, o.fare.pickup_x, o.fare.pickup_z, o.fare.patient)
					pf.person = o.fare.person
				if _preview == null or _preview_fare != o.fare:
					_preview_fare = o.fare
					_preview = FareStop.new(pf, o.mode if o.mode != "" else "car")
				return {"stop": _preview, "kind": o.mode, "marker": {"x": px, "z": pz}}
			break
		return {}
	var m := runner.mission()
	if m == null:
		return {}
	var i := runner.objective_number()
	if i >= m.objectives.size() or m.objectives[i].type != "enter":
		return {}
	for k in range(i + 1, m.objectives.size()):
		var o := m.objectives[k]
		if o.type == "enter":
			continue
		if o.type == "reach" and o.fare != null and o.fare.board > 0:
			if _preview == null or _preview_fare != o.fare:
				_preview_fare = o.fare
				_preview = FareStop.new(o.fare, o.mode if o.mode != "" else "car")
			return {"stop": _preview, "kind": o.mode, "marker": {"x": o.x, "z": o.z}}
		break
	return {}


var _preview: FareStop = null
var _preview_fare: MissionData.Fare = null


## Goods changing hands now: {stop: GoodsStop, kind, cargo: Array[String]} or {}.
func goods_scene() -> Dictionary:
	var j := jobs.job()
	if j != null:
		if jobs.goods() == null:
			return {}
		var list: Array = []
		for st in j.stops:
			list.append(st.goods)
		return {"stop": jobs.goods(), "kind": j.vehicle, "cargo": GoodsStop.cargo_aboard(list, jobs.stop_number(), jobs.goods())}
	var m := runner.mission()
	if stories.story() != null or m == null or runner.goods() == null:
		return {}
	var goods_list: Array = []
	for o in m.objectives:
		goods_list.append(o.goods if o.type == "reach" or o.type == "fragile" else null)
	return {"stop": runner.goods(), "kind": runner.goods().vehicle, "cargo": GoodsStop.cargo_aboard(goods_list, runner.objective_number(), runner.goods())}


## Vehicle kinds the player may get into now: everything, but a job or an "enter" objective
## names the one it needs (the marker points there).
func wanted_vehicle() -> String:
	var j := jobs.job()
	if j != null:
		return j.vehicle
	var o := objective()
	return o.vehicle if o != null and o.type == "enter" else ""


# --- The job board ---------------------------------------------------------------------------

## The board's text above the rows.
func board_message() -> String:
	var current := jobs.job()
	if current != null:
		return Tr.t("msn.board_on_job", [Tr.srcref(current.title), current.fine])
	return Tr.t("msn.board_default", [jobs.reputation()])


## One row per job: {id, title, detail, meta, disabled ("" when it can be taken)} (`JobDesk.openBoard`).
func board_rows(hour: float) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var current := jobs.job()
	var best: Dictionary = jobs.record()["best"]
	for j in content.jobs:
		var check := jobs.available(j, hour)
		var meta := Tr.line("msn.job_meta", [Tr.ref(str(VEHICLE_LABEL_KEYS.get(j.vehicle, "veh.label.car"))), j.payout, RulesMath.js_round_int(j.time_limit / 60.0)])
		if not j.hours.is_empty():
			meta += " · %s" % JobRunner.hours_text(j.hours)
		if best.has(j.id):
			meta += " · %s" % Tr.line("msn.best", [int(best[j.id])])
		var disabled := ""
		if stories.story() != null:
			disabled = Tr.t("phone.busy")
		elif not bool(check["ok"]):
			disabled = Tr.t("msn.on_this_job") if current != null and current.id == j.id else str(check["reason"])
		rows.append({"id": j.id, "title": Tr.src(j.title), "detail": Tr.src(j.brief), "meta": meta, "disabled": disabled})
	return rows


## Take a job from the board; false if the board refuses it now.
func take_job(id: String, hour: float) -> bool:
	var j := content.job(id)
	if j == null or stories.story() != null:
		return false
	return not _on_job_returning(jobs.accept(j, hour)).is_empty()


func quit_job() -> void:
	_on_job(jobs.quit())


## Clear an interrupted board job without failing again (knock-out or arrest respawn).
func cancel_job() -> void:
	jobs.cancel()


func _on_job_returning(events: Array[Dictionary]) -> Array[Dictionary]:
	_on_job(events)
	return events


# --- Life places (`PlaceDesk.ts`) -----------------------------------------------------------

## The player's health, 0 to 100. Only places change it until the combat runtime (phase 5).
var health := float(Life.MAX_HEALTH)
## Came to the hospital by ambulance just now (treatment is free).
var by_ambulance := false


## The place whose entrance is within reach of a player on foot at `at`, or {}.
func place_near(at: Vector2, mode: String) -> Dictionary:
	if mode != "foot":
		return {}
	for p in content.places:
		if Vector2(float(p["x"]), float(p["z"])).distance_to(at) <= float(p["radius"]) + 1.0:
			return p
	return {}


## What can be done inside: [{id, label, detail}] (ids "sleep", "clothes", "treat", "queue",
## "workout", "escalator", "snack:<id>", "outfit:<id>", "film:<id>", "popcorn", "story:<id>",
## "activity:<id>"). `hour`: the game clock.
func place_actions(place_id: String, hour: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p := content.place(place_id)
	if p.is_empty():
		return out
	var wanted := stories.wanted(place_id)
	if wanted != null:
		out.append({"id": "activity:%s" % wanted.activity, "label": Tr.src(wanted.label), "detail": Tr.t("msn.story_tag")})
	match str(p["kind"]):
		"home":
			out.append({"id": "sleep", "label": Tr.t("msn.sleep", [Life.clock_text(Life.SLEEP_UNTIL)]), "detail": Tr.t("msn.sleep_detail", [_hours(Life.sleep_hours(hour))])})
			out.append({"id": "clothes", "label": Tr.t("msn.clothes"), "detail": Tr.t("msn.wearing", [Tr.ref(str(life.outfit()["key"]))])})
		"hospital":
			out.append({"id": "treat", "label": Tr.t("msn.treatment"), "detail": Tr.t("msn.treat_free") if by_ambulance else Tr.t("msn.treat_fee", [Life.treatment_fee(health, false)])})
			out.append({"id": "queue", "label": Tr.t("msn.free_counter"), "detail": Tr.t("msn.queue_hours", [_hours(Life.FREE_QUEUE_HOURS)])})
		"gym":
			out.append({"id": "workout", "label": Tr.t("msn.workout", [Life.WORKOUT_REPS]), "detail": Tr.t("msn.workout_detail", [Life.GYM_PASS, life.fitness(), Life.MAX_FITNESS])})
		"mall":
			out.append({"id": "escalator", "label": Tr.t("msn.escalator"), "detail": Tr.t("msn.escalator_detail")})
			for snack in Life.SNACKS:
				out.append({"id": "snack:%s" % snack["id"], "label": Tr.t(str(snack["key"])), "detail": Tr.t("msn.snack_detail", [snack["price"], snack["health"]])})
			for o in Life.OUTFITS:
				if int(o["price"]) > 0:
					out.append({"id": "outfit:%s" % o["id"], "label": Tr.t(str(o["key"])), "detail": Tr.t("msn.owned") if life.owns(o["id"]) else Tr.t("msn.price", [o["price"]])})
		"cinema":
			var show := Life.next_show(hour)
			for f in Life.FILMS:
				out.append({"id": "film:%s" % f["id"], "label": Tr.t("msn.film_label", [Tr.ref(str(f["key"]) + ".title"), Tr.ref(str(f["key"]) + ".genre")]), "detail": Tr.t("msn.film_detail", [Life.TICKET_PRICE, Life.clock_text(float(show["start"]))])})
			out.append({"id": "popcorn", "label": Tr.t("msn.popcorn"), "detail": Tr.t("msn.price", [Life.POPCORN_PRICE])})
	for st in stories.offered_at(place_id):
		if stories.story() == null:
			out.append({"id": "story:%s" % st.id, "label": Tr.t("msn.story_label", [Tr.srcref(st.title)]), "detail": Tr.t("msn.story_detail", [st.reward, Tr.srcref(st.brief)])})
	return out


static func _hours(h: float) -> String:
	return ("%.1f" % h).trim_suffix(".0")


## Do one place action. `good`: good reps of a workout (the needle game). Returns the outcome
## {ok, message, cost, hours, lines?}; money is charged here, `hours` is for the game clock.
func do_place(place_id: String, action: String, hour: float, good: int = 0) -> Dictionary:
	var now := Life.now_of(hour, runner.balance(), health)
	var out: Dictionary = {}
	var parts := action.split(":", true, 1)
	var what := parts[1] if parts.size() > 1 else ""
	match parts[0]:
		"sleep":
			out = life.sleep(now)
		"clothes":
			out = life.change_clothes()
		"treat":
			out = life.treat(now, by_ambulance)
			if bool(out["ok"]):
				by_ambulance = false
		"queue":
			out = life.free_queue(now)
		"workout":
			out = life.workout(now, good)
		"escalator":
			out = life.escalator(now)
		"snack":
			out = life.buy_snack(now, what)
		"outfit":
			out = life.buy_outfit(now, what)
		"film":
			out = life.watch(now, what)
		"popcorn":
			out = life.popcorn(now)
		"story":
			_on_story(stories.start(what))
			return {"ok": true, "message": "", "cost": 0, "hours": 0.0, "close": true}
		"activity":
			var st := stories.wanted(place_id)
			if st == null or st.activity != what:
				return {"ok": false, "message": Tr.t("msn.not_now"), "cost": 0, "hours": 0.0}
			if what == "gym-bet" and good < 4:
				return {"ok": false, "message": Tr.t("msn.reps_try", [good]), "cost": 0, "hours": 0.0}
			_on_story(stories.activity(place_id, what))
			return {"ok": true, "message": "", "cost": 0, "hours": 0.0, "close": true}
		_:
			return {"ok": false, "message": Tr.t("msn.nothing"), "cost": 0, "hours": 0.0}
	if bool(out.get("ok", false)):
		runner.charge(float(out.get("cost", 0)))
		if out.has("health"):
			health = float(out["health"])
		save()
	return out


# --- Small helpers ---------------------------------------------------------------------------

## "1,23,456" (Indian grouping, `toLocaleString("en-IN")`).
static func rupees(n: int) -> String:
	var s := str(absi(n))
	if s.length() > 3:
		var head := s.left(s.length() - 3)
		var out := s.right(3)
		while head.length() > 2:
			out = head.right(2) + "," + out
			head = head.left(head.length() - 2)
		s = head + "," + out
	return ("-" if n < 0 else "") + s


## "4:05"
static func clock_text(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]


## "120 m", "1.4 km"
static func distance_text(metres: float) -> String:
	return Tr.line("hud.km", ["%.1f" % (metres / 1000.0)]) if metres >= 1000.0 else Tr.line("hud.m", [RulesMath.js_round_int(metres)])
