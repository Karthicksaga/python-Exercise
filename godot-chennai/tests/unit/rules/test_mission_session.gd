extends TestCase
## MissionSession (G-130): the stages, jobs, stories and life sharing one purse and one save,
## stepped in game time without nodes. The scene tests (`tests/scene/test_missions_layer.gd`)
## play the same through the real player and vehicles.

const SAVE := "user://test-mission-session.json"
const DT := 1.0 / 60.0


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _session() -> MissionSession:
	return MissionSession.open(SAVE)


func _step(s: MissionSession, seconds: float, x: float, z: float, mode: String = "foot", speed: float = 0.0) -> void:
	for i in ceili(seconds / DT):
		s.step(DT, MissionData.PlayerStatus.make(x, z, mode, speed))


func test_content_has_places_and_stories() -> bool:
	var s := _session()
	assert_true(s.content.ok(), "content loads")
	var kinds: Array[String] = []
	for p in s.content.places:
		kinds.append(str(p["kind"]))
	assert_eq(kinds, ["home", "hospital", "gym", "mall", "cinema"] as Array[String], "the five life places")
	assert_eq(s.content.stories.size(), 3, "three stories")
	assert_eq((s.content.stories[0].steps[2] as StoryRunner.Step).activity, "checkup", "activity steps keep their activity")
	return true


func test_stage_1_on_foot_pays_50_and_survives_a_restart() -> bool:
	var s := _session()
	assert_eq(s.runner.mission().id, "morning-walk", "stage 1 first")
	var t := s.target(Vector2(0, 0), "foot", [])
	assert_false(t.is_empty(), "stage 1 has a marker")
	var toasts: Array[String] = []
	s.notice.connect(func(title: String, _d: String, _s: float) -> void: toasts.append(title))
	_step(s, 0.5, float(t["x"]) + 30.0, float(t["z"]))
	assert_eq(s.runner.balance(), 0, "not paid away from the marker")
	_step(s, 0.1, float(t["x"]), float(t["z"]))
	assert_eq(s.runner.balance(), 50, "paid ₹50")
	assert_true(toasts.has("Stage 1 complete"), "completion toast")
	_step(s, MissionSession.NEXT_BRIEF_DELAY + 0.1, 0, 0)
	# G-591 (intended change): the stages are strands now; the prologue's second mission follows by
	# itself and is announced with its strand ("Prologue 2/2: ..."), not as "Stage 2".
	assert_true(toasts.any(func(x: String) -> bool: return x.begins_with("Prologue 2/2:")), "the prologue's next brief after the delay")
	assert_eq(s.objective().label, "Get in the hatchback", "stage 2's first objective")
	var again := _session()
	assert_eq(again.runner.balance(), 50, "money restored from the save")
	assert_eq(again.runner.mission().id, "borrowed-wheels", "stage restored from the save")
	return true


func test_stage_2_needs_the_car_and_a_full_stop() -> bool:
	var s := _session()
	var first := s.target(Vector2.ZERO, "foot", [])
	_step(s, 0.1, float(first["x"]), float(first["z"]))
	var car: Dictionary = s.content.parked("car-start")
	var vehicles := [{"kind": "car", "x": float(car["x"]), "z": float(car["z"])}, {"kind": "bike", "x": 0.0, "z": 0.0}]
	var marker := s.target(Vector2(0, 0), "foot", vehicles)
	assert_near(float(marker["x"]), float(car["x"]), 0.01, "the marker points at the hatchback")
	_step(s, 0.1, float(car["x"]), float(car["z"]), "car")
	assert_eq(s.objective().label, "Drive to Kilpauk Garden Road, Kilpauk", "getting in moves the objective on")
	var park := s.target(Vector2.ZERO, "car", vehicles)
	_step(s, 0.5, float(park["x"]), float(park["z"]), "foot")
	assert_eq(s.runner.balance(), 50, "on foot does not count")
	# G-1953: out of the car (on foot or flying) the marker and the line lead back to it.
	for mode: String in ["foot", MissionSession.FLYING]:
		var back := s.target(Vector2.ZERO, mode, vehicles)
		assert_near(float(back["x"]), float(car["x"]), 0.01, "%s: the marker leads back to the hatchback" % mode)
		assert_contains(str(s.view(mode, 10.0)["objective"]), Tr.t("veh.noun.car"), "%s: and the line says so" % mode)
	assert_eq(s.view("car", 10.0)["objective"], "Drive to Kilpauk Garden Road, Kilpauk", "in the car: where to")
	_step(s, 0.5, float(park["x"]), float(park["z"]), "car", 8.0)
	assert_eq(s.runner.balance(), 50, "driving through does not count")
	_step(s, 0.1, float(park["x"]), float(park["z"]), "car", 0.5)
	assert_eq(s.runner.balance(), 200, "a full stop pays ₹150")
	# G-591 (intended change): after the prologue nothing plays by itself; Raja anna offers stage 3.
	assert_true(s.runner.mission() == null, "no stage queued after the prologue")
	var ids: Array = s.offers(12.0, 1).map(func(o: Dictionary) -> String: return str(o["id"]))
	# G-1410: and Kanmani's Act I of the campaign.
	assert_eq(ids, ["auto-shift", "bike-courier", "monsoon-night", "paati-checkup", "koyambedu-4am", "gym-bet"], "five strands and Selva open")
	return true


func test_a_marker_flown_over_does_not_count() -> bool:
	var s := _session()
	var t := s.target(Vector2.ZERO, "foot", [])
	_step(s, 0.5, float(t["x"]), float(t["z"]), MissionSession.FLYING)
	assert_eq(s.runner.balance(), 0, "over the marker in the helicopter is not a walk to it")
	assert_contains(str(s.view(MissionSession.FLYING, 5.0)["objective"]), Tr.t("flight.land_first"), "the line says to land")
	assert_contains(str(s.view("car", 5.0)["objective"]), Tr.t("msn.on_foot"), "driving: get out and walk")
	_step(s, 0.1, float(t["x"]), float(t["z"]))
	assert_eq(s.runner.balance(), 50, "on foot it counts")
	return true


func test_new_game_clears_progress() -> bool:
	var s := _session()
	var first := s.target(Vector2.ZERO, "foot", [])
	_step(s, 0.1, float(first["x"]), float(first["z"]))
	s.jobs.gain_reputation(10)
	s.life.finish_story("gym-bet")
	s.save()
	s.new_game()
	assert_eq(s.runner.balance(), 0, "money gone")
	assert_eq(s.runner.mission().id, "morning-walk", "back to stage 1")
	assert_eq(s.jobs.reputation(), JobRunner.START_REPUTATION, "reputation back to the start")
	var again := _session()
	assert_eq(again.runner.balance(), 0, "the save is cleared too")
	assert_eq(again.runner.mission().id, "morning-walk", "the saved stage is cleared too")
	assert_eq(again.stories.offered_at("gym").size(), 1, "stories offered again")
	return true


func test_the_board_offers_every_job_and_each_jobs_vehicle_is_parked() -> bool:
	var s := _session()
	var rows := s.board_rows(12.0)
	assert_eq(rows.size(), 13, "every job on the board")
	var parked := {}
	for p in s.content.parking:
		parked[str(p["kind"])] = true
	for j in s.content.jobs:
		assert_true(parked.has(j.vehicle), "a %s is parked for %s" % [j.vehicle, j.id])
	var marina: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r["id"] == "marina-evening")[0]
	assert_contains(str(marina["disabled"]), "16:00", "the Marina drive is offered in the evening only")
	var bus: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r["id"] == "bus-route")[0]
	assert_eq(str(bus["disabled"]), "Needs reputation 55", "the bus needs reputation")
	assert_true(s.take_job("ambulance-run", 12.0), "take the ambulance run")
	assert_eq(s.view("foot", -1.0)["objective"], "Get in the ambulance", "the panel asks for the ambulance")
	var amb: Dictionary = s.content.parked("ambulance")
	var t := s.target(Vector2.ZERO, "foot", [{"kind": "ambulance", "x": float(amb["x"]), "z": float(amb["z"])}])
	assert_near(float(t["x"]), float(amb["x"]), 0.01, "the marker points at the ambulance")
	var rows_now := s.board_rows(12.0)
	assert_eq(str(rows_now[0]["disabled"]), "On this job now", "the job being worked is marked")
	assert_contains(s.board_message(), "Quitting costs", "the board says what quitting costs")
	s.quit_job()
	assert_eq(s.jobs.reputation(), JobRunner.START_REPUTATION - JobRunner.FAIL_REPUTATION, "quitting costs reputation")
	return true


func test_a_fares_passenger_boards_and_alights() -> bool:
	var s := _session()
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": ["morning-walk", "borrowed-wheels"], "money": 200})
	s.store.write()
	s.reload()
	# G-591: stage 3 is chosen at Raja anna now.
	assert_true(s.start_offer("auto-shift", 12.0, 1), "START at Raja anna")
	assert_eq(s.runner.mission().id, "auto-shift", "stage 3")
	_step(s, 0.1, 0, 0, "auto")
	assert_eq(s.objective().label, "Pick up the passenger", "pick-up objective")
	var pick := s.target(Vector2.ZERO, "auto", [])
	var scene := s.fare_scene()
	var fare: FareStop = scene["stop"]
	assert_eq(fare.people()[0]["stage"], "waiting", "waiting at the kerb")
	var stages: Array[String] = []
	for i in 600:
		s.step(DT, MissionData.PlayerStatus.make(float(pick["x"]), float(pick["z"]), "auto", 0.0))
		if s.fare_scene().is_empty() or s.fare_scene()["stop"] != fare:
			break
		var st: String = fare.people()[0]["stage"]
		if stages.is_empty() or stages[-1] != st:
			stages.append(st)
	assert_eq(stages, ["walking", "entering"] as Array[String], "walks over, then gets in")
	assert_eq(s.objective().label, "Drop the passenger", "the drop next")
	assert_eq(s.runner.aboard(), 1, "one aboard")
	var drop := s.target(Vector2.ZERO, "auto", [])
	var drop_fare: FareStop = s.fare_scene()["stop"]
	stages.clear()
	for i in 900:
		s.step(DT, MissionData.PlayerStatus.make(float(drop["x"]), float(drop["z"]), "auto", 0.0))
		if s.runner.balance() > 200:
			break
		var st: String = drop_fare.people()[0]["stage"]
		if stages.is_empty() or stages[-1] != st:
			stages.append(st)
	assert_eq(stages, ["exiting", "leaving"] as Array[String], "gets out, walks off")
	assert_eq(s.runner.balance(), 500, "paid only once they are off")
	return true


func test_places_offer_their_activities_and_charge() -> bool:
	var s := _session()
	s.runner.earn(1000)
	var home: Dictionary = s.content.place("home")
	assert_eq(s.place_near(Vector2(float(home["x"]), float(home["z"])), "foot")["id"], "home", "home's entrance on foot")
	assert_true(s.place_near(Vector2(float(home["x"]), float(home["z"])), "car").is_empty(), "not from a car")
	var ids: Array = s.place_actions("home", 22.0).map(func(a: Dictionary) -> String: return a["id"])
	assert_true(ids.has("sleep") and ids.has("clothes") and ids.has("story:paati-checkup"), "home: sleep, clothes and Paati's story")
	var sleep := s.do_place("home", "sleep", 22.0)
	assert_near(float(sleep["hours"]), 9.0, 0.01, "sleep from 22:00 to 07:00")
	var film := s.do_place("cinema", "film:sambar-sunday", 10.0)
	assert_true(bool(film["ok"]) and (film["lines"] as Array).size() == 7, "a film with its audience")
	assert_eq(s.runner.balance(), 1000 - Life.TICKET_PRICE, "the ticket is paid")
	var gym := s.do_place("gym", "workout", 9.0, 4)
	assert_eq(s.life.fitness(), 1, "a good workout raises fitness")
	assert_true(bool(gym["ok"]), "workout done")
	s.do_place("gym", "story:gym-bet", 9.0)
	assert_eq(s.stories.story().id, "gym-bet", "the gym bet starts")
	assert_eq(s.do_place("gym", "activity:gym-bet", 9.0, 3)["ok"], false, "three reps lose the bet")
	s.do_place("gym", "activity:gym-bet", 9.0, 4)
	assert_eq(s.stories.step_number(), 1, "four reps: on to the race")
	return true


# --- The open world (G-591..G-596) ------------------------------------------------------------

func _save_done(ids: Array, extras: Array = [], stories: Array = []) -> MissionSession:
	var s := _session()
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": ids, "money": 1000, "medals": {}, "flags": {}, "extrasDone": extras, "life": {"day": 1, "stories": stories}})
	s.store.write()
	s.reload()
	return s


## The design's example: a save on stage 12 opens Stand 4, Kitchens 2, Street 6, Truth, Seva,
## Family and Selva; each is started at its contact, and the panel names the strand.
func test_an_old_save_on_stage_12_offers_the_strands_at_their_contacts() -> bool:
	var ids: Array = []
	for m: MissionData.Mission in MissionSession.open(SAVE).content.missions.slice(0, 11):
		ids.append(m.id)
	var s := _save_done(ids)
	assert_true(s.runner.mission() == null, "nothing queued")
	var offers := s.offers(12.0, 1)
	assert_eq(offers.map(func(o: Dictionary) -> String: return str(o["id"])), ["beach-road-brawl", "stadium-biryani", "tea-shop", "planted-chain", "monsoon-night", "paati-checkup", "koyambedu-4am", "gym-bet"], "what is open (G-1410: with Act I)")
	var tea: Dictionary = offers[2]
	assert_eq([tea["contact"], tea["icon"], tea["index"], tea["count"]], ["durai", "D", 6, 9], "Street 6 at Durai")
	assert_eq(str(tea["name"]), "\"Spanner\" Durai", "named")
	var at := Vector2(float(tea["x"]), float(tea["z"]))
	assert_eq(str(s.offer_near(at + Vector2(3, 0), 12.0, 1).get("id", "")), "tea-shop", "TALK within reach")
	assert_true(s.offer_near(at + Vector2(12, 0), 12.0, 1).is_empty(), "not from across the road")
	assert_true(s.start_offer("tea-shop", 12.0, 1), "START")
	assert_eq(s.runner.mission().id, "tea-shop", "Protection money runs")
	assert_eq(str(s.view("foot", -1.0)["title"]), "Street 6/9 · Protection money", "the panel names the strand")
	assert_true(s.offer_near(at, 12.0, 1).is_empty(), "no TALK while on a mission")
	assert_false(s.start_offer("stadium-biryani", 12.0, 1), "one mission at a time")
	s.leave_stage()
	assert_true(s.runner.mission() == null, "left: free roam again")
	assert_eq(s.offers(12.0, 1).size(), 8, "Durai still offers it (eight with Act I, G-1410)")
	return true


func test_a_strand_mission_counts_trust_and_announces_what_it_opens() -> bool:
	var s := _save_done(["morning-walk", "borrowed-wheels", "auto-shift"])
	var toasts: Array[String] = []
	s.notice.connect(func(title: String, _d: String, _s: float) -> void: toasts.append(title))
	assert_true(s.start_offer("parcel-run", 12.0, 1), "START Parcel run")
	var m := s.runner.mission()
	# Finish it as `test_every_stage_can_be_completed_by_the_runner` does: meet each objective.
	var guard := 0
	while s.runner.mission() != null and s.runner.mission().id == "parcel-run" and guard < 20000:
		guard += 1
		var o := s.runner.objective()
		var p := MissionData.PlayerStatus.make(o.x, o.z, o.mode if o.mode != "" else "car", 0.0)
		if o.type == "enter":
			p.mode = o.vehicle
		s.step(0.1, p)
	assert_eq(s.runner.done_ids().has(m.id), true, "Parcel run done")
	assert_eq(s.trust_of("raja"), 1, "Raja anna's trust grows with a strand mission")
	# Raja anna's next first, then Durai's (each toast waits for the one before).
	_step(s, MissionSession.NEXT_BRIEF_DELAY + 5.0, 0, 0)
	assert_true(toasts.has("Raja anna has work for you"), "Stand 3 is announced")
	assert_true(toasts.has("\"Spanner\" Durai has work for you"), "Street opened by the parcels is announced")
	var back := _session()
	assert_eq(back.trust_of("raja"), 1, "trust is saved")
	return true


func test_a_family_story_starts_at_its_contact() -> bool:
	var s := _save_done(["morning-walk", "borrowed-wheels"])
	var row: Dictionary = s.offers(12.0, 1).filter(func(o: Dictionary) -> bool: return o["id"] == "paati-checkup")[0]
	assert_eq(row["kind"], MissionGraph.STORY, "a story")
	assert_true(s.start_offer("paati-checkup", 12.0, 1), "TALK to Amma starts the story")
	assert_true(s.stories.story() != null and s.stories.story().id == "paati-checkup", "the story runs")
	assert_true(s.busy(), "busy while it runs")
	return true


## G-592: a mission with hours waits; WAIT passes the time like a sleep and counts the day.
func test_hours_wait_and_the_day_counts() -> bool:
	var s := _save_done(["morning-walk", "borrowed-wheels"])
	var night: Dictionary = s.offers(12.0, 1).filter(func(o: Dictionary) -> bool: return o["id"] == "monsoon-night")[0]
	assert_false(bool(night["in_window"]), "Monsoon Night is a night run")
	assert_near(float(night["wait"]), 7.0, 0.001, "seven hours from noon to 19:00")
	assert_false(s.start_offer("monsoon-night", 12.0, 1), "not at noon")
	var out := s.wait_for("monsoon-night", 12.0)
	assert_true(bool(out["ok"]), "WAIT")
	assert_near(float(out["hours"]), 7.0, 0.001, "the clock moves seven hours")
	assert_eq(s.life.day(), 1, "same day")
	var late := s.wait_for("monsoon-night", 6.0)
	assert_near(float(late["hours"]), 13.0, 0.001, "from 6:00 it is 13 hours")
	assert_eq(s.life.day(), 1, "6 + 13 is still the same day")
	var tomorrow := s.wait_for("hall-ticket", 10.0)
	assert_true(bool(tomorrow["ok"]), "WAIT for Hall Ticket")
	assert_eq(s.life.day(), 2, "waiting past midnight counts the day, as a sleep does")
	assert_true(s.start_offer("monsoon-night", 19.5, 2), "at 19:30 Divya has it")
	return true


func test_the_phone_lists_messages_strands_and_the_checklist() -> bool:
	var s := _save_done(["morning-walk", "borrowed-wheels", "auto-shift"])
	assert_eq(s.phone_unread(), 6, "six contacts with work (G-1410: Kanmani too)")
	var msgs := s.phone_rows("messages")
	assert_eq(str(msgs[0]["title"]), "Raja anna", "from Raja anna")
	assert_eq(str(msgs[0]["detail"]), "Three parcels in Chetpet, the boy is sick.", "his own line")
	assert_true(bool(msgs[0]["unread"]), "unread")
	s.mark_messages_read()
	assert_eq(s.phone_unread(), 0, "read")
	assert_eq(_session().phone_unread(), 0, "read state is saved")
	var missions := s.phone_rows("missions")
	var stand: Dictionary = missions.filter(func(r: Dictionary) -> bool: return r["id"] == "strand:stand")[0]
	assert_eq(str(stand["title"]), "The Stand 1/5", "the Stand's progress")
	var replay: Dictionary = missions.filter(func(r: Dictionary) -> bool: return r["id"] == "auto-shift")[0]
	assert_eq(str(replay["button"]), "REPLAY", "a finished mission can be replayed")
	var street: Dictionary = missions.filter(func(r: Dictionary) -> bool: return r["id"] == "strand:street")[0]
	assert_eq(str(street["detail"]), "Opens after Parcel run", "why Street is locked")
	assert_true(s.phone_choose("missions", "auto-shift"), "REPLAY starts it")
	assert_eq(s.runner.mission().id, "auto-shift", "Auto shift replays")
	assert_true(s.runner.is_replay(), "as a replay")
	assert_contains(s.phone_header("checklist"), "% done", "the checklist header")
	return true


func test_paati_boards_car_and_hospital_marker_stands_at_front_gate() -> bool:
	var s := _save_done(["morning-walk", "borrowed-wheels"])
	var hosp := s.content.place("hospital")
	var gate := HospitalSites.all()[1].to_world(Vector3(0, 0, 2.5))
	assert_true(Vector2(float(hosp["x"]), float(hosp["z"])).distance_to(gate) < 3.0, "Sugam Hospital entrance stands at the hospital gate, not opposite the road")
	assert_true(s.start_offer("paati-checkup", 12.0, 1), "Paati's check-up starts")
	assert_false(s.upcoming_fare().is_empty(), "Paati waits on the kerb before entering the car")
	_step(s, 0.25, 12.6, 54.5, "car")
	var scene := s.fare_scene()
	assert_false(scene.is_empty(), "Paati pickup active once in car")
	assert_eq(str((scene["stop"] as FareStop).fare.person), "elderly-woman", "Paati uses elderly-woman figure")
	# Pull up by Home so Paati walks over and boards.
	for i in 60:
		_step(s, 0.25, 18.0, 42.8, "car")
		if s.stories.aboard() > 0:
			break
	assert_eq(s.stories.aboard(), 1, "Paati entered and is riding inside the car")
	assert_false(s.play_stage("auto-shift"), "Cannot start a stage while Paati is riding")
	assert_false(s.take_job("courier", 10.0), "Cannot take a job while Paati is riding")
	return true
