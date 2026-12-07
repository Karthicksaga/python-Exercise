## The campaign (G-1410, `suggestions/2026-11-28-godot-aaa-missions-proposal.md`): four acts and
## Cyclone Lifeline as data on the missions layer. Shape and order, the new mechanics (objectives an
## earlier choice switches on or off, the map blackout, the train cab's precision stop, red signals as
## a goal), the save, the minimap beacons, and every marker on the real streets and railway.
extends "res://tests/unit/rules/rules_test.gd"

const SAVE := "user://test-campaign.json"
const DT := 1.0 / 60.0
const IDS := ["koyambedu-4am", "master-reel", "rigged-meter", "kasimedu-dawn", "beach-tambaram-express", "ther-thiruvizha",
	"anna-salai-blackout", "emergency-cab", "bandh-betrayal", "cyclone-lifeline", "gst-convoy", "thinnai-dawn"]
const ACTS := {
	"act1": ["koyambedu-4am", "master-reel", "rigged-meter"],
	"act2": ["kasimedu-dawn", "beach-tambaram-express", "ther-thiruvizha"],
	"act3": ["anna-salai-blackout", "emergency-cab", "bandh-betrayal", "cyclone-lifeline"],
	"act4": ["gst-convoy", "thinnai-dawn"],
}
const GOAL_KINDS := ["no_damage", "par_time", "time_left", "no_police", "cargo", "quiet_zone", "no_suspicion", "no_retry", "no_red_light"]
const BANNED := ["google", "uber", "ola ", "swiggy", "zomato", "amazon", "flipkart", "starbucks", "mcdonald", "kfc", "domino", "apollo", "fortis", "tata", "reliance", "airtel", "jio", "hdfc", "sbi ", "icici", "saravana", "pothys", "nalli", "sangeetha", "anjappar", "adyar ananda", "bata", "nike", "adidas", "kapaleeshwarar", "prasad", "avm"]

var c := GameContent.load_file()
var _src: RegionalWorldSource = null


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func src() -> RegionalWorldSource:
	if _src == null:
		_src = RegionalWorldSource.new()
		_src.open_index()
	return _src


func road_distance(p: Vector2) -> float:
	var best := INF
	for r in src().roads_near(p, 80.0):
		for i in range(r.points.size() - 1):
			best = minf(best, Geometry2D.get_closest_point_to_segment(p, r.points[i], r.points[i + 1]).distance_to(p))
	return best


## The nearest road of the city's own (v1) roads or the regional roads, as the baker saw them.
func baked_road_distance(p: Vector2) -> float:
	var best := road_distance(p)
	for r in CityTestKit.v1().roads_near(p, 80.0):
		for i in range(r.points.size() - 1):
			best = minf(best, Geometry2D.get_closest_point_to_segment(p, r.points[i], r.points[i + 1]).distance_to(p))
	return best


func inside_building(p: Vector2) -> bool:
	for b in src().read_chunk(src().cell_at(p)).buildings:
		if StreetFurniture.point_in_polygon(p, b.outline):
			return true
	return false


func m(id: String) -> MissionData.Mission:
	return c.any_mission(id)


func runner_with(flags: Dictionary = {}) -> MissionRunner:
	return MissionRunner.new(c.missions, {}, c.all_extras(), {"flags": flags})


## Steps the runner `seconds` of game time with the same status.
func run(r: MissionRunner, seconds: float, p: MissionData.PlayerStatus) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i in ceili(seconds / DT):
		all.append_array(r.update(DT, p))
	return all


func at(o: MissionData.Objective, mode: String, speed: float = 0.0) -> MissionData.PlayerStatus:
	return MissionData.PlayerStatus.make(o.x, o.z, mode, speed)


# --- Shape and order -------------------------------------------------------------------------------

func test_twelve_campaign_missions_with_briefs_goals_and_known_kinds() -> bool:
	ok(c.ok(), "content loads: %s" % c.error)
	eq(c.campaign.map(func(x: MissionData.Mission) -> String: return x.id), IDS)
	eq(c.campaign.map(func(x: MissionData.Mission) -> int: return x.stage), [27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38])
	eq(c.extras.size(), 5, "the five v2 extras are unchanged")
	for x in c.campaign:
		eq(x.kind, "extra", x.id)
		gt(x.brief.length(), 150, "%s has a real brief" % x.id)
		le(x.goals.size(), Medals.MAX_GOALS, x.id)
		for g in x.goals:
			ok(GOAL_KINDS.has(str(g["kind"])), "%s: goal %s is a known kind" % [x.id, g["kind"]])
		for o in x.objectives:
			ok(["reach", "enter", "defeat", "evade", "chase", "tail", "choice", "fragile", "cab_stop"].has(o.type), "%s: %s" % [x.id, o.type])
			if o.next != "" and o.next != "end":
				ok(x.objectives.any(func(y: MissionData.Objective) -> bool: return y.id == o.next), "%s: next %s exists" % [x.id, o.next])
			for opt in o.options:
				var to := str(opt.get("next", ""))
				ok(to == "" or to == "end" or x.objectives.any(func(y: MissionData.Objective) -> bool: return y.id == to), "%s: option %s goes somewhere real" % [x.id, opt["id"]])
		if x.id != "thinnai-dawn":
			ge(x.reward, 900, x.id)
			ok(x.goals.size() >= 3, "%s has three bonus goals" % x.id)
			ok(x.objectives.any(func(o: MissionData.Objective) -> bool: return o.checkpoint), "%s has a checkpoint" % x.id)
	return true


func test_the_four_acts_open_one_after_another_from_their_contacts() -> bool:
	var g := c.graph
	ok(g.ok(), g.error)
	var contacts := {"act1": "kanmani", "act2": "anthony", "act3": "ilango", "act4": "thangaraj"}
	for act: String in ACTS:
		var s := g.strand(act)
		not_nil(s, act)
		eq(s.contact, contacts[act], "%s is given by %s" % [act, contacts[act]])
		eq(s.entries.map(func(e: MissionGraph.Entry) -> String: return e.id), ACTS[act], "%s in order" % act)
		for id: String in ACTS[act]:
			ok(Tr.has_key("ow.strand.%s" % act) and Tr.has_key("ow.contact.%s" % s.contact) and Tr.has_key("ow.role.%s" % s.contact), "%s's names are translated" % act)
			not_nil(c.any_mission(id), id)
	var prologue := {"morning-walk": true, "borrowed-wheels": true}
	ok(g.available(prologue).has("koyambedu-4am"), "Act I opens after the prologue")
	var done := prologue.duplicate()
	for act: String in ["act1", "act2", "act3", "act4"]:
		for id: String in ACTS[act]:
			ok(g.is_available(id, done), "%s is next once the one before is done" % id)
			for later_act: String in ACTS:
				for later: String in ACTS[later_act]:
					if later != id and not done.has(later) and g.is_available(later, done):
						ok(false, "%s is open before %s" % [later, id])
			done[id] = true
	return true


# --- Mechanics ---------------------------------------------------------------------------------------

func test_an_earlier_choice_decides_who_waits_in_the_bandh() -> bool:
	var plain := runner_with()
	ok(plain.start("bandh-betrayal"), "starts")
	var b := m("bandh-betrayal")
	run(plain, 0.1, MissionData.PlayerStatus.make(0, 0, "auto"))
	var load := b.objectives[1]
	run(plain, 15.0, at(load, "auto"))
	eq(plain.objective().type, "evade", "no deal with the dispatcher: the police checkpoint")
	var dealt := runner_with({"meter_deal": true})
	dealt.start("bandh-betrayal")
	run(dealt, 0.1, MissionData.PlayerStatus.make(0, 0, "auto"))
	run(dealt, 15.0, at(load, "auto"))
	eq(dealt.objective().type, "defeat", "the deal: his men block the road")
	eq(dealt.objective().group, "bandh_gang")
	run(dealt, 0.2, at(dealt.objective(), "foot").with_cleared(["bandh_gang"]))
	eq(dealt.objective().label, b.objectives[4].label, "the police are skipped after the fight")
	var gang: Array = c.enemies.get("bandh_gang", [])
	eq(gang.size(), 4, "the gang has its four spots")
	eq(b.brief_if.keys(), ["meter_deal", "meter_exposed"], "the brief reacts to either choice")
	return true


func test_the_rigged_meter_choice_is_saved_and_reaches_the_ending() -> bool:
	var r := runner_with()
	r.start("rigged-meter")
	var rm := m("rigged-meter")
	run(r, 0.1, at(rm.objectives[0], "foot"))
	run(r, 0.1, MissionData.PlayerStatus.make(0, 0, "auto"))
	eq(r.objective().type, "tail", "then the tail")
	# Finish the tail 40 m from the scooter all the way (between near and far, never noticed).
	var guard := 0
	while r.objective() != null and r.objective().type == "tail" and guard < 200000:
		var q: Dictionary = r.tail_target()
		var pos := Vector2(float(q["x"]), float(q["z"])) + Vector2(40.0, 0.0)
		r.update(DT, MissionData.PlayerStatus.make(pos.x, pos.y, "auto", 10.0))
		guard += 1
	eq(r.objective().type, "choice", "followed him unseen to the depot")
	r.choose("expose")
	ok(r.has_flag("meter_exposed"), "the choice is a flag")
	eq(r.objective().id, "press", "telling Nirmala: drive to her office")
	eq(r.extras_state()["flags"], {"meter_exposed": true}, "the flag is part of the save")
	return true


func test_the_cab_stop_needs_the_cab_the_station_and_the_mark() -> bool:
	var r := runner_with()
	r.start("emergency-cab")
	var ec := m("emergency-cab")
	run(r, 0.1, at(ec.objectives[0], "foot"))
	eq(r.objective().vehicle, "cab")
	var on_foot := at(ec.objectives[1], "foot")
	run(r, 1.0, on_foot)
	eq(r.objective().vehicle, "cab", "standing on the platform is not driving")
	var cab := at(ec.objectives[1], "foot")
	cab.in_cab = true
	run(r, 0.1, cab)
	eq(r.objective().station, "Kodambakkam", "in the cab: on to Kodambakkam")
	var wrong := at(r.objective(), "foot")
	wrong.in_cab = true
	wrong.cab_station = "Nungambakkam"
	run(r, 0.5, wrong)
	eq(r.objective().station, "Kodambakkam", "another station does not count")
	var there := at(r.objective(), "foot")
	there.in_cab = true
	there.cab_station = "Kodambakkam"
	there.cab_error = -15.0
	run(r, 0.1, there)
	eq(r.objective().station, "Guindy", "Kodambakkam within 20 m")
	var long := at(r.objective(), "foot")
	long.in_cab = true
	long.cab_station = "Guindy"
	long.cab_error = 8.5
	run(r, 0.5, long)
	eq(r.objective().station, "Guindy", "8.5 m past the mark is not within 8 m")
	long.cab_error = 7.5
	var events := run(r, 0.1, long)
	ok(events.any(func(e: Dictionary) -> bool: return e["type"] == "completed"), "7.5 m: done")
	return true


func test_red_lights_and_signals_at_danger_cost_the_goal() -> bool:
	var r := runner_with()
	r.start("emergency-cab")
	var p := MissionData.PlayerStatus.make(0, 0, "foot")
	p.in_cab = true
	p.signals_passed = 2
	run(r, 0.5, p)
	eq(r.stats().red_lights, 0, "signals passed before the mission do not count")
	p.signals_passed = 3
	run(r, 0.1, p)
	eq(r.stats().red_lights, 1, "one signal passed at danger")
	var road := MissionData.PlayerStatus.make(0, 0, "car")
	road.red_light = true
	r.update(DT, road)
	eq(r.stats().red_lights, 2, "and a red light on the road")
	var goal := {"id": "signals", "kind": "no_red_light"}
	no(Medals.met(goal, r.stats()), "the goal is lost")
	ok(Medals.met(goal, MissionStats.new()), "a clean run keeps it")
	return true


func test_the_blackout_hides_the_marker_from_the_maps() -> bool:
	var s := MissionSession.open(SAVE)
	ok(s.runner.start("cyclone-lifeline"), "starts")
	var cy := m("cyclone-lifeline")
	var dark := -1
	for i in cy.objectives.size():
		if cy.objectives[i].no_gps:
			dark = i
	eq(dark, 4, "phase 2 is the blackout")
	# Walk the runner to the blackout: bike, canister, coast road, auto.
	var p := MissionData.PlayerStatus.make(0, 0, "bike")
	s.step(DT, p)
	for i in 3:
		var o := s.runner.objective()
		if o.type == "enter":
			s.step(DT, MissionData.PlayerStatus.make(0, 0, o.vehicle))
		else:
			for k in 1200:
				s.step(DT, MissionData.PlayerStatus.make(o.x, o.z, "bike"))
				if s.runner.objective() != o:
					break
	s.step(DT, MissionData.PlayerStatus.make(0, 0, "auto"))
	ok(s.runner.objective().no_gps, "in the blackout now: %s" % s.runner.objective().label)
	var t := s.target(Vector2.ZERO, "auto", [])
	ok(bool(t.get("no_gps", false)), "the target says so")
	var layer := MissionsLayer.new()
	layer.session = s
	layer.target = t
	var markers := layer.map_markers(Vector2.ZERO, INF)
	no(markers.any(func(x: Dictionary) -> bool: return bool(x.get("primary", false))), "no mission marker on the maps")
	layer.target = {"x": 1.0, "z": 2.0, "radius": 5.0, "kind": MarkerKind.MISSION}
	ok(layer.map_markers(Vector2.ZERO, INF).any(func(x: Dictionary) -> bool: return bool(x.get("primary", false))), "a normal marker is drawn")
	layer.free()
	gt(MissionSession.NO_GPS_SHOW, 50.0, "close by, the marker in the world shows")
	return true


func test_the_lifeline_canister_carries_its_damage_from_phase_to_phase() -> bool:
	var r := runner_with()
	r.start("cyclone-lifeline")
	var cy := m("cyclone-lifeline")
	run(r, 0.1, MissionData.PlayerStatus.make(0, 0, "bike"))
	run(r, 15.0, at(cy.objectives[1], "bike"))
	eq(r.objective().type, "fragile", "phase 1")
	var hit := at(cy.objectives[1], "bike", 10.0)
	hit.crash = 0.8
	r.update(DT, hit)
	var after_crash := r.stability().value
	lt(after_crash, 100.0, "the crash shook the canister")
	run(r, 0.2, at(cy.objectives[2], "bike"))
	eq(r.objective().type, "enter", "phase 2: the auto")
	run(r, 0.1, MissionData.PlayerStatus.make(0, 0, "auto"))
	eq(r.objective().type, "fragile", "the blackout drive is fragile too")
	le(r.stability().value, after_crash + 1.0, "the damage came along (only the slow recovery)")
	# Phase 5 is on foot and timed; the flood at the gate is deep.
	var last := cy.objectives[cy.objectives.size() - 1]
	eq(last.mode, "foot")
	gt(last.time_limit, 30.0)
	var floods := cy.objectives[9].hazards
	ok(floods.any(func(h: HazardZone) -> bool: return h.max_depth >= HazardZone.STALL_DEPTH and h.start == 0.0), "the underpass stalls an engine from the start")
	return true


func test_the_epilogue_has_three_endings() -> bool:
	for pick: Array in [["house", "door", "ending_house"], ["union", "stand", "ending_union"], ["dossier", "press", "ending_dossier"]]:
		var r := runner_with()
		r.start("thinnai-dawn")
		var th := m("thinnai-dawn")
		run(r, 0.1, at(th.objectives[0], "foot"))
		eq(r.objective().type, "choice")
		r.choose(str(pick[0]))
		eq(r.objective().id, str(pick[1]), "%s goes to %s" % pick)
		ok(r.has_flag(str(pick[2])), str(pick[2]))
		var events := run(r, 0.1, at(r.objective(), "foot"))
		ok(events.any(func(e: Dictionary) -> bool: return e["type"] == "completed"), "%s ends the campaign" % pick[0])
	return true


# --- The save, the phone and the minimap ------------------------------------------------------------

func test_campaign_progress_flags_and_medals_survive_a_reload() -> bool:
	var s := MissionSession.open(SAVE)
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": ["morning-walk", "borrowed-wheels"], "money": 500, "medals": {}, "flags": {}, "extrasDone": [], "life": {"day": 1, "stories": []}})
	s.store.write()
	s.reload()
	ok(s.start_offer("koyambedu-4am", 4.0, 1), "Kanmani's first job at 4 AM")
	s.step(DT, MissionData.PlayerStatus.make(0, 0, "auto"))
	for n in 2:
		# The session's own content: drive to each stop and wait while the crates change hands.
		var o := s.runner.objective()
		for i in 1800:
			s.step(DT, MissionData.PlayerStatus.make(o.x, o.z, "auto"))
			if s.runner.objective() != o:
				break
	ok(s.runner.done_ids().has("koyambedu-4am"), "finished (%s)" % (s.runner.objective().label if s.runner.objective() != null else "-"))
	eq(s.runner.medal_of("koyambedu-4am"), Medals.GOLD, "in time, no crash, no police")
	var back := MissionSession.open(SAVE)
	ok(back.runner.done_ids().has("koyambedu-4am"), "still finished after a reload")
	eq(back.runner.medal_of("koyambedu-4am"), Medals.GOLD, "the medal is kept")
	ok(back.offers(12.0, 1).any(func(o: Dictionary) -> bool: return str(o["id"]) == "master-reel"), "Kanmani offers the next one")
	# A choice flag made in a campaign mission is in the save too.
	back.store.read()
	var prog: Dictionary = back.store.section(SaveStore.PROGRESS)
	prog["flags"] = {"meter_deal": true}
	back.store.set_section(SaveStore.PROGRESS, prog)
	back.store.write()
	back.reload()
	ok(back.runner.has_flag("meter_deal"), "the flag reloads")
	ok(back.brief_for(m("bandh-betrayal")).contains("cut back"), "and the Bandh's brief reacts to it")
	return true


func test_act_contacts_are_beacons_on_the_minimap_and_the_phone() -> bool:
	var s := MissionSession.open(SAVE)
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": ["morning-walk", "borrowed-wheels"], "money": 0, "medals": {}, "flags": {}, "extrasDone": [], "life": {"day": 1, "stories": []}})
	s.store.write()
	s.reload()
	var layer := MissionsLayer.new()
	layer.session = s
	layer.offers = s.offers(4.0, 1)
	var kan := c.graph.contact("kanmani")
	var near := layer.contact_markers(Vector2(kan.x, kan.z) + Vector2(50, 0), Minimap.RANGE)
	ok(near.any(func(x: Dictionary) -> bool: return str(x["id"]) == "koyambedu-4am" and str(x["letter"]) == "K"), "Kanmani's K on the minimap near her stall")
	var all := layer.contact_markers(Vector2.ZERO, INF)
	ok(all.any(func(x: Dictionary) -> bool: return str(x["id"]) == "koyambedu-4am"), "and on the full map")
	layer.free()
	var msgs := s.phone_rows("messages")
	ok(msgs.any(func(x: Dictionary) -> bool: return str(x["detail"]) == Tr.t("ow.msg.koyambedu-4am")), "her message is on the phone")
	return true


# --- The map -----------------------------------------------------------------------------------------

func test_every_marker_stands_on_a_street_or_at_its_station() -> bool:
	var stations: Dictionary = c.campaign_anchors["stations"]
	var station_points: Array[Vector2] = []
	for k: String in stations:
		station_points.append(Vector2(float(stations[k]["x"]), float(stations[k]["z"])))
	var checked := 0
	for x in c.campaign:
		for o in x.objectives:
			if o.type == "choice" or o.type == "evade" or (o.type == "enter" and o.vehicle != "cab"):
				continue
			if o.type == "cab_stop" or o.vehicle == "cab" or o.by_train:
				var nearest := INF
				for sp in station_points:
					nearest = minf(nearest, sp.distance_to(Vector2(o.x, o.z)))
				lt(nearest, 1.0, "%s / %s: at a station" % [x.id, o.label.left(30)])
				continue
			var points: Array[Vector2] = []
			if o.type == "chase" or o.type == "tail":
				for i in range(0, o.path.size(), 7):
					points.append(Vector2(float(o.path[i]["x"]), float(o.path[i]["z"])))
			else:
				points.append(Vector2(o.x, o.z))
				if o.goods != null:
					points.append(Vector2(o.goods.kerb_x, o.goods.kerb_z))
				if o.fare != null:
					points.append(Vector2(o.fare.kerb_x, o.fare.kerb_z))
			for p in points:
				checked += 1
				lt(road_distance(p), 20.0 if o.type != "chase" and o.type != "tail" else 8.0, "%s / %s: on a street at %s" % [x.id, o.label.left(30), p])
				if o.type != "chase" and o.type != "tail":
					no(inside_building(p), "%s / %s: not inside a building at %s" % [x.id, o.label.left(30), p])
			for h in o.hazards:
				lt(road_distance(Vector2(h.x, h.z)), 25.0, "%s: %s on a street" % [x.id, h.label])
			for r in o.rough:
				lt(road_distance(Vector2(float(r["x"]), float(r["z"]))), 8.0, "%s: a %s on a street" % [x.id, r["kind"]])
	gt(float(checked), 120.0, "many points checked")
	return true


## A vehicle to get into waits by the place before (mid-mission), or within a short drive of the
## first stop (the mission's own start: Anna Salai for the blackout's ambulance).
func test_each_mission_has_its_vehicle_parked_nearby() -> bool:
	for x in c.campaign:
		for i in x.objectives.size():
			var o := x.objectives[i]
			if o.type != "enter" or o.vehicle == "cab":
				continue
			var near := Vector2(x.objectives[i - 1].x, x.objectives[i - 1].z) if i > 0 else Vector2(x.objectives[1].x, x.objectives[1].z)
			var reach := 150.0 if i > 0 else 1500.0
			ok(c.parking.any(func(sp: Dictionary) -> bool: return str(sp["kind"]) == o.vehicle and Vector2(float(sp["x"]), float(sp["z"])).distance_to(near) < reach),
				"%s: a %s waits near \"%s\"" % [x.id, o.vehicle, o.label.left(30)])
	for sp in c.parking:
		if str(sp["id"]).contains("koyambedu") or str(sp["id"]).contains("cyclone") or str(sp["id"]).contains("convoy"):
			var p := Vector2(float(sp["x"]), float(sp["z"]))
			lt(road_distance(p), 12.0, "%s stands on a street" % sp["id"])
	return true


func test_fights_stay_out_of_peace_zones_and_the_festival_has_none() -> bool:
	var zones := PeaceZones.from_data(CultureData.load_file())
	var fights := 0
	for x in c.campaign:
		for o in x.objectives:
			if o.type == "defeat" or o.hostiles != "":
				fights += 1
				ok(zones.allows("violence", Vector2(o.x, o.z)), "%s: %s is outside a peace zone" % [x.id, o.label])
				ok(c.enemies.has(o.group if o.group != "" else o.hostiles), "%s: its group has spots" % x.id)
	eq(fights, 4, "Koyambedu's lane, the harbour, the Bandh ambush and the convoy")
	var festival := m("ther-thiruvizha")
	no(festival.objectives.any(func(o: MissionData.Objective) -> bool: return o.type == "defeat" or o.type == "evade" or o.hostiles != ""), "no fight at the festival")
	eq(festival.quiet_zones.size(), 1, "the temple streets are a quiet zone")
	return true


func test_the_content_is_original_and_nobody_young_is_in_danger() -> bool:
	var text := FileAccess.get_file_as_string(GameContent.AAA_PATH).to_lower()
	for word: String in BANNED:
		ok(not text.contains(word), "no %s in the campaign" % word)
	for word: String in ["child", "kid ", "boy ", "girl ", "baby", "toddler", "school bus", "schoolchild", "student"]:
		ok(not text.contains(word), "no %s: nobody young is anywhere near danger" % word)
	return true


func test_the_baked_routes_join_their_places() -> bool:
	var anchors: Dictionary = c.campaign_anchors["anchors"]
	var paths: Dictionary = c.campaign_anchors["paths"]
	eq(paths.size(), 11)
	for name: String in paths:
		var path: Array = paths[name]
		gt(Chase.path_length(path), 500.0, "%s is a real route" % name)
		# Long straight stretches (a bridge, a highway) are fine; every 40 m of them is on a road of
		# the data it was baked from (the city's own roads, the regional ones beyond them).
		var worst := 0.0
		for i in range(1, path.size()):
			var a := Vector2(float(path[i - 1]["x"]), float(path[i - 1]["z"]))
			var b := Vector2(float(path[i]["x"]), float(path[i]["z"]))
			var steps := ceili(a.distance_to(b) / 40.0)
			for k in range(1, steps):
				worst = maxf(worst, baked_road_distance(a.lerp(b, float(k) / float(steps))))
		lt(worst, 12.0, "%s runs along roads all the way" % name)
	for name: String in anchors:
		var a: Dictionary = anchors[name]
		lt(road_distance(Vector2(float(a["x"]), float(a["z"]))), 2.0, "%s is on a road" % name)
	return true


func test_every_text_is_translated_and_the_new_goods_have_names() -> bool:
	var keys := ContentKeys.scan()
	var n := 0
	for k: String in keys:
		for id: String in IDS:
			if k.begins_with("c.missions.%s." % id):
				n += 1
				ok(Tr.catalog("en").texts.has(k) and Tr.catalog("ta").texts.has(k), k)
	gt(float(n), 150.0, "the campaign's strings were found")
	for item: String in ["flowers", "reel", "oxygen", "canister", "rations"]:
		ok(GoodsStop.NAME_KEYS.has(item) and GoodsStop.CAP_KEYS.has(item), item)
		ok(Tr.has_key("goods.%s.one" % item) and Tr.has_key("goods.cap.%s.other" % item), "%s is named in both languages" % item)
	return true
