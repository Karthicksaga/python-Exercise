extends TestCase
## The Kaipesi pop-up's rules (G-1450, `PhoneNotices`): which notice shows, in what order, when the
## game is busy, how long one stays, and that a message pops the phone only once.


func test_a_notice_shows_once_the_game_is_free_and_goes_after_its_time() -> bool:
	var n := PhoneNotices.new()
	var id := n.post("task", "Kanmani", "4 AM at Koyambedu", "Bring the crates.", {"target": {"x": 1.0, "z": 2.0}})
	assert_true(id != "", "a task is queued")
	assert_true(n.step(0.1, true).is_empty(), "nothing pops while the game is busy")
	assert_eq(n.pending(), 1, "it waits")
	var shown := n.step(0.1, false)
	assert_eq(str(shown.get("id", "")), id, "it pops when the game is free")
	assert_eq(str(n.shown()["from"]), "Kanmani", "the notice on screen")
	assert_true(n.step(PhoneNotices.SHOW_SECONDS - 0.5, false).is_empty(), "still on screen, nothing new")
	assert_false(n.shown().is_empty(), "not gone before its time")
	n.step(1.0, false)
	assert_true(n.shown().is_empty(), "gone after %.0f s unanswered" % PhoneNotices.SHOW_SECONDS)
	return true


func test_alerts_go_before_tasks_and_one_shows_at_a_time() -> bool:
	var n := PhoneNotices.new()
	n.post("task", "Padma", "Ther", "")
	n.post("task", "Nirmala", "Meter", "")
	n.post("alert", "Flood control", "Water rising", "")
	assert_eq(str(n.step(0.1, false)["kind"]), "alert", "the alert first")
	assert_true(n.step(0.1, false).is_empty(), "one at a time")
	var a := n.answer(str(n.shown()["id"]), true)
	assert_true(bool(a["accepted"]), "answered OK")
	assert_eq(str(n.step(0.1, false)["from"]), "Padma", "then the tasks in order")
	return true


func test_a_message_pops_once_and_unknown_kinds_are_refused() -> bool:
	var n := PhoneNotices.new()
	assert_eq(n.post("ad", "x", "", ""), "", "an unknown kind is refused (calls became a kind in G-1451)")
	n.mark_seen(["kanmani.koyambedu-4am"])
	assert_eq(n.post("task", "Kanmani", "", "", {"key": "kanmani.koyambedu-4am"}), "", "a message there at the start does not pop")
	assert_true(n.post("task", "Padma", "", "", {"key": "padma.ther"}) != "", "a new message pops")
	assert_eq(n.post("task", "Padma", "", "", {"key": "padma.ther"}), "", "but only once")
	assert_eq(n.answer("notice:999", true), {}, "an answer for a notice not on screen does nothing")
	n.clear()
	assert_eq(n.pending(), 0, "NEW GAME forgets the queue")
	assert_false(n.was_seen("padma.ther"), "and what was seen")
	return true


func test_a_full_queue_drops_the_oldest_task_never_an_alert() -> bool:
	var n := PhoneNotices.new()
	n.post("alert", "Flood control", "first", "")
	for i in PhoneNotices.QUEUE_MAX:
		n.post("task", "c%d" % i, "", "")
	assert_eq(n.pending(), PhoneNotices.QUEUE_MAX, "never more than %d wait" % PhoneNotices.QUEUE_MAX)
	assert_eq(str(n.step(0.1, false)["title"]), "first", "the alert stayed")
	n.answer(str(n.shown()["id"]), true)
	assert_eq(str(n.step(0.1, false)["from"]), "c1", "the oldest task went")
	return true


## G-1451: a call rings, can be picked up, and rings out as missed; nobody calls a wanted player.
func test_a_call_rings_out_as_missed_and_waits_while_the_police_are_after_you() -> bool:
	var n := PhoneNotices.new()
	var missed: Array[String] = []
	n.missed.connect(func(m: Dictionary) -> void: missed.append(str(m["from"])))
	n.post("call", "Kanmani", "4 AM", "The lorries are in!")
	n.post("task", "Padma", "Ther", "")
	assert_eq(str(n.step(0.1, false, false)["from"]), "Padma", "with police stars the call waits, the text shows")
	n.answer(str(n.shown()["id"]), false)
	assert_true(n.step(0.1, false, false).is_empty(), "still no call")
	var call := n.step(0.1, false, true)
	assert_eq(str(call["kind"]), "call", "the call rings once the police are gone")
	n.step(PhoneNotices.RING_SECONDS + 0.1, false)
	assert_eq(missed, ["Kanmani"] as Array[String], "unanswered: a missed call")
	assert_true(n.shown().is_empty(), "and it is gone")
	var id := n.post("call", "Durai", "", "")
	n.step(0.1, false)
	assert_true(n.pick_up(id), "ANSWER")
	assert_false(n.pick_up(id), "only once")
	n.step(PhoneNotices.RING_SECONDS + 1.0, false)
	assert_false(n.shown().is_empty(), "a picked-up call does not ring out")
	n.answer(id, false)
	assert_eq(missed.size(), 1, "hanging up a picked-up call is not a missed call")
	var id2 := n.post("call", "Selvi", "", "")
	n.step(0.1, false)
	n.answer(id2, false)
	assert_eq(missed.size(), 2, "DECLINE counts as missed")
	return true
