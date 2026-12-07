## The open-world mission graph (G-590): the overlay `world_missions.json` over the baked missions,
## extras and stories. Data checks from the design's phase 0 (every id exactly once, no cycles,
## everything reachable, the Street strand skippable, no fight in a peace zone) and the graph's
## answers (available, next in a strand, why locked, what an old save opens). The map checks of
## the contact spots are in `test_content_on_map.gd`.
extends "res://tests/unit/rules/rules_test.gd"

var c := GameContent.load_file()


func graph() -> MissionGraph:
	return c.graph


func done_of(ids: Array) -> Dictionary:
	var d: Dictionary = {}
	for id: Variant in ids:
		d[str(id)] = true
	return d


func test_the_overlay_loads() -> bool:
	ok(c.ok(), "content loads: %s" % c.error)
	not_nil(graph(), "the graph is there")
	ok(graph().ok(), "the graph parses: %s" % graph().error)
	# G-1410: the campaign's four act contacts joined the seven contacts and one character.
	eq(graph().contacts.size(), 12, "eleven contacts and one character")
	return true


func test_every_mission_extra_and_story_appears_exactly_once() -> bool:
	var want: Array[String] = []
	for m in c.missions:
		want.append(m.id)
	for m in c.extras:
		want.append(m.id)
	for m in c.campaign:
		want.append(m.id)
	for s in c.stories:
		want.append(s.id)
	var listed := graph().listed_ids()
	for id in want:
		eq(listed.count(id), 1, "%s once" % id)
	for id in listed:
		ok(want.has(id), "%s is a real mission or story" % id)
	eq(listed.size(), want.size(), "41 entries: 21 stages, 5 extras, 12 campaign missions, 3 stories")
	# Missions are missions and stories are stories.
	for s in c.stories:
		eq(graph().entry(s.id).kind, MissionGraph.STORY, "%s is a story" % s.id)
	for m in c.missions:
		eq(graph().entry(m.id).kind, MissionGraph.MISSION, "%s is a mission" % m.id)
	return true


func test_no_cycles_and_every_gate_names_a_real_entry() -> bool:
	no(graph().has_cycle(), "no mission waits on itself")
	for s in graph().strands:
		for id in s.opens.ids():
			not_nil(graph().entry(id), "%s opens after a real entry (%s)" % [s.id, id])
		for e in s.entries:
			for a in e.after:
				not_nil(graph().entry(a), "%s waits on a real entry (%s)" % [e.id, a])
				eq(graph().entry(a).strand, e.strand, "%s waits only inside its strand" % e.id)
		if s.contact != "":
			not_nil(graph().contact(s.contact), "%s has its contact" % s.id)
	return true


func test_everything_is_reachable_from_a_new_game() -> bool:
	var reached := graph().reachable_without([])
	eq(reached.size(), graph().ids().size(), "every entry can be reached")
	eq(graph().available({}), ["morning-walk"] as Array[String], "a new game starts with the walk")
	return true


func test_the_street_strand_can_be_skipped() -> bool:
	var street := graph().strand("street")
	ok(street.adult and street.skippable, "Street is adult and skippable")
	var without := graph().reachable_without(["street"])
	for id in graph().ids():
		if graph().entry(id).strand == "street":
			no(without.has(id), "%s is Street's" % id)
		else:
			ok(without.has(id), "%s is reached without Street" % id)
	return true


func test_no_fight_or_police_objective_in_a_peace_zone() -> bool:
	var zones := PeaceZones.from_data(CultureData.load_file())
	gt(zones.zones.size(), 0, "the peace zones load")
	var all: Array[MissionData.Mission] = []
	all.append_array(c.missions)
	all.append_array(c.extras)
	var checked := 0
	for m in all:
		var fights := not m.weapons.is_empty()
		for o in m.objectives:
			var violent := o.type == "defeat" or o.type == "evade" or o.hostiles != "" or (fights and o.type != "enter")
			if not violent or o.type == "evade":
				continue
			checked += 1
			ok(zones.allows("violence", Vector2(o.x, o.z)), "%s: %s is outside a peace zone" % [m.id, o.label])
	gt(checked, 10, "the fights were checked")
	for s in graph().strands:
		if s.adult:
			var who := graph().contact(s.contact)
			ok(zones.allows("violence", Vector2(who.x, who.z)), "%s stands outside a peace zone" % who.id)
	return true


func test_after_the_prologue_four_strands_open() -> bool:
	var after := graph().available(done_of(["morning-walk", "borrowed-wheels"]))
	# G-1410: Act I of the campaign opens with the prologue too.
	eq(after, ["auto-shift", "bike-courier", "monsoon-night", "paati-checkup", "koyambedu-4am", "gym-bet"] as Array[String], "Stand, Kitchens, Seva, Family, Act I and Selva")
	no(graph().is_available("park-trouble", done_of(["morning-walk", "borrowed-wheels"])), "Street waits for Stand 2")
	ok(graph().is_available("park-trouble", done_of(["morning-walk", "borrowed-wheels", "auto-shift", "parcel-run"])), "Durai calls after the parcels")
	return true


## The design's example: a player who was on stage 12 has Prologue, Stand 1 to 3, Kitchens 1 and
## Street 1 to 5 done, and picks from Stand 4, Kitchens 2, Street 6, Seva, Family and Truth.
func test_an_old_save_on_stage_12_maps_onto_the_strands() -> bool:
	var done: Array[String] = []
	for m: MissionData.Mission in c.missions.slice(0, 11):
		done.append(m.id)
	var d := done_of(done)
	eq(graph().next_in("stand", d), "beach-road-brawl", "Stand 4")
	eq(graph().next_in("kitchens", d), "stadium-biryani", "Kitchens 2")
	eq(graph().next_in("street", d), "tea-shop", "Street 6")
	eq(graph().available(d), ["beach-road-brawl", "stadium-biryani", "tea-shop", "planted-chain", "monsoon-night", "paati-checkup", "koyambedu-4am", "gym-bet"] as Array[String], "what is open (G-1410: with Act I)")
	return true


## Every stage, with every stage before it done, is available: the old linear order is one way
## through the graph, so old saves and the jump-to-stage helpers stay valid.
func test_the_old_stage_order_is_one_path_through_the_graph() -> bool:
	var d: Dictionary = {}
	for m in c.missions:
		ok(graph().is_available(m.id, d), "%s is open after the stages before it" % m.id)
		d[m.id] = true
	return true


func test_why_locked_and_requires_name_what_is_missing() -> bool:
	var g := graph()
	match_obj(g.why_locked("parcel-run", {}), {"reason": "strand"})
	eq(g.why_locked("parcel-run", done_of(["morning-walk", "borrowed-wheels"])), {"reason": "after", "needs": ["auto-shift"] as Array[String]})
	eq(g.why_locked("morning-walk", done_of(["morning-walk"]))["reason"], "done")
	eq(g.why_locked("morning-walk", {})["reason"], "")
	eq(g.requires("parcel-run"), ["morning-walk", "borrowed-wheels", "auto-shift"] as Array[String])
	# Truth opens after Street 4 or Sabha 1: the cheaper branch from what is done.
	var via_sabha := g.requires("planted-chain", done_of(["morning-walk", "borrowed-wheels", "bike-courier", "stadium-biryani", "wedding-party"]))
	eq(via_sabha, ["mumbai-mail"] as Array[String], "through Padma")
	return true


func test_labels_give_the_strand_and_position() -> bool:
	eq(graph().label_of("parcel-run"), {"strand": "stand", "title": "The Stand", "index": 2, "count": 5})
	eq(graph().label_of("nope"), {})
	ok(graph().is_auto("morning-walk"), "the prologue starts by itself")
	no(graph().is_auto("auto-shift"), "the Stand needs Raja anna")
	return true


func test_a_bad_file_is_an_error_not_a_crash() -> bool:
	ok(not MissionGraph.parse({"format": "other", "version": 1}).ok())
	ok(not MissionGraph.load_file("res://nope.json").ok())
	var twice := MissionGraph.parse({"format": MissionGraph.FORMAT, "version": 1, "strands": [{"id": "a", "missions": [{"id": "x"}, {"id": "x"}]}]})
	ok(not twice.ok(), "an id twice is an error")
	return true


## Every name the overlay shows has its text in both languages (the keys are built from ids, so
## the i18n scan cannot see them: this test does).
func test_every_contact_and_strand_has_its_text() -> bool:
	for who in graph().contacts:
		ok(Tr.has_key("ow.contact.%s" % who.id), "%s has a name" % who.id)
	for s in graph().strands:
		if s.character:
			continue
		ok(Tr.has_key("ow.strand.%s" % s.id), "%s has a title" % s.id)
		if s.contact != "":
			ok(Tr.has_key("ow.role.%s" % s.contact), "%s has a role" % s.contact)
		for e in s.entries:
			if e.message != "":
				ok(Tr.has_key("ow.msg.%s" % e.id), "%s has its message" % e.id)
	return true


## G-592: hour windows (also past midnight), seasons and how long WAIT takes.
func test_hour_windows_seasons_and_waits() -> bool:
	ok(MissionGraph.hour_in({}, 3.0), "no window: any hour")
	ok(MissionGraph.hour_in({"from": 6, "to": 9}, 6.0), "from is inside")
	no(MissionGraph.hour_in({"from": 6, "to": 9}, 9.0), "to is outside")
	ok(MissionGraph.hour_in({"from": 19, "to": 5}, 23.5), "a night window before midnight")
	ok(MissionGraph.hour_in({"from": 19, "to": 5}, 2.0), "and after it")
	no(MissionGraph.hour_in({"from": 19, "to": 5}, 12.0), "not at noon")
	eq(MissionGraph.wait_hours({"from": 6, "to": 9}, 7.0), 0.0, "open now: no wait")
	eq(MissionGraph.wait_hours({"from": 6, "to": 9}, 10.0), 20.0, "after the window: tomorrow")
	eq(MissionGraph.wait_hours({"from": 19, "to": 5}, 12.5), 6.5, "until the evening")
	# Hall Ticket is a morning run, Monsoon Night a night one (the data).
	ok(graph().in_window("hall-ticket", 7.0, 1))
	no(graph().in_window("hall-ticket", 14.0, 1))
	ok(graph().in_window("monsoon-night", 22.0, 1))
	no(graph().in_window("monsoon-night", 12.0, 1))
	ok(graph().in_window("auto-shift", 3.0, 1), "no hours: always")
	eq(graph().season_of(1), "monsoon", "the game starts in the monsoon (November)")
	eq(graph().season_of(31), "margazhi", "a month on: Margazhi")
	eq(graph().season_of(361), "monsoon", "a year on")
	var seasonal := MissionGraph.parse({"format": MissionGraph.FORMAT, "version": 1, "calendar": graph().calendar, "strands": [{"id": "a", "missions": [{"id": "kutcheri", "season": "margazhi"}]}]})
	no(seasonal.in_window("kutcheri", 18.0, 1), "a Margazhi mission waits for December")
	ok(seasonal.in_window("kutcheri", 18.0, 40))
	return true


## Phone rows (G-596): one message per open strand, read state kept by id; strand progress; the
## checklist adds the weights it can count.
func test_the_phone_inbox_lists_work_and_progress() -> bool:
	var d := done_of(["morning-walk", "borrowed-wheels"])
	var msgs := PhoneInbox.messages(graph(), d, [])
	eq(msgs.map(func(m: Dictionary) -> String: return str(m["id"])), ["raja.auto-shift", "selvi.bike-courier", "divya.monsoon-night", "amma.paati-checkup", "kanmani.koyambedu-4am", "selva.gym-bet"], "one message per contact with work (G-1410: Kanmani's Act I)")
	eq(PhoneInbox.unread(graph(), d, ["raja.auto-shift"]), 5, "one read")
	d["auto-shift"] = true
	eq(PhoneInbox.messages(graph(), d, ["raja.auto-shift"])[0]["id"], "raja.parcel-run", "the next mission is a new message")
	var pr := PhoneInbox.progress(graph(), d)
	eq(pr[1]["strand"], "stand")
	eq([pr[1]["done"], pr[1]["count"], pr[1]["open"]], [1, 5, true])
	no(bool(pr[4]["open"]), "Street not open yet")
	var c := PhoneInbox.checklist(graph(), d)
	var all := done_of(graph().ids())
	eq(PhoneInbox.checklist(graph(), {})["percent"], 0.0, "nothing done: 0 %")
	eq(PhoneInbox.checklist(graph(), all)["percent"], 60.0, "everything there is today: strands 45 + characters 15")
	gt(float(c["percent"]), 0.0)
	return true
