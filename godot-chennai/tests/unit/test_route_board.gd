extends TestCase
## The bus route display (G-1326): the via places of a real route in the order the bus passes
## them, the board's page sequencer (in order, wraps, static with reduced motion), and the in-bus
## strip following a simulated run along a route stop by stop.


func _net() -> TransitNetwork:
	if not TransitNetwork.available():
		return null
	var net := TransitNetwork.load_dir()
	return net if net.ok() else null


func _long_route(net: TransitNetwork) -> TransitNetwork.Route:
	var best: TransitNetwork.Route = null
	for r in net.routes:
		if r.stops.size() >= 12 and RouteBoard.via(net, r).size() >= 3 and (best == null or r.stops.size() > best.stops.size()):
			best = r
	return best


func test_via_follows_the_route_order_on_every_real_route() -> bool:
	var net := _net()
	if net == null:
		return check(true, "no transit build (skipped)")
	var with_via := 0
	for r in net.routes:
		var via := RouteBoard.via(net, r)
		assert_true(via.size() <= RouteBoard.VIA_COUNT, "route %s: at most %d via places" % [r.ref, RouteBoard.VIA_COUNT])
		var last := 0
		var names: Dictionary = {}
		for v in via:
			var k := int(v["number"])
			assert_true(k > last, "route %s: via stop numbers rise along the route (%d after %d)" % [r.ref, k, last])
			assert_true(k < r.stops.size() - 1, "route %s: no via at the terminus" % r.ref)
			assert_eq(r.stops[k], int(v["stop"]), "route %s: the via is that stop of the route" % r.ref)
			assert_false(names.has(String(v["en"]).to_lower()), "route %s: no repeated name %s" % [r.ref, v["en"]])
			assert_ne_text(String(v["en"]).to_lower(), r.to_name.to_lower(), "route %s: the via is not the destination" % r.ref)
			names[String(v["en"]).to_lower()] = true
			last = k
		if via.size() >= 2:
			with_via += 1
	assert_true(with_via >= 40, "%d routes have 2 or more via places" % with_via)
	return true


func assert_ne_text(a: String, b: String, label: String) -> bool:
	return check(a != b, label)


func test_via_reverses_with_the_direction() -> bool:
	var net := _net()
	if net == null:
		return check(true, "no transit build (skipped)")
	var r := _long_route(net)
	if not assert_true(r != null, "a long route with 3 via places"):
		return true
	var back := TransitNetwork.Route.new()
	back.ref = r.ref
	for k in range(r.stops.size() - 1, -1, -1):
		back.stops.append(r.stops[k])
	var fwd := RouteBoard.via(net, r)
	var rev := RouteBoard.via(net, back)
	assert_true(rev.size() >= 2, "the return run has via places too")
	var prev_at := r.stops.size() + 1
	for v in rev:
		# Position of that stop in the forward route: falls as the return bus goes on.
		var at := r.stops.find(int(v["stop"]))
		assert_true(at < prev_at, "return via %s comes after the one before it in the return direction" % v["en"])
		prev_at = at
	var prev := -1
	for v in fwd:
		assert_true(int(v["number"]) > prev, "forward via %s in forward order" % v["en"])
		prev = int(v["number"])
	return true


func test_no_business_names_on_the_board() -> bool:
	for n: String in ["Saravana Theatre", "City Mall", "Some Hospital", "Binny Mills", "Royal Hotel"]:
		assert_true(RouteBoard._is_business(n), "%s is kept off the board" % n)
	for n: String in ["Otteri", "Purasawalkam", "Anna Nagar", "R.K. Road"]:
		assert_false(RouteBoard._is_business(n), "%s may be shown" % n)
	return true


func test_pages_destination_first_then_via_in_order() -> bool:
	var net := _net()
	if net == null:
		return check(true, "no transit build (skipped)")
	var r := _long_route(net)
	if not assert_true(r != null, "a long route"):
		return true
	var pages := RouteBoard.pages(net, r)
	var via := RouteBoard.via(net, r)
	assert_eq(pages.size(), via.size() + 1, "destination page plus one page per via")
	assert_eq(pages[0], RouteSign.compose(r.to_name, r.to_ta), "page 1 is the destination")
	for i in via.size():
		var p := pages[i + 1]
		assert_true(p.contains("via"), "page %d says via" % (i + 2))
		assert_true(p.contains(RouteSign.compose(String(via[i]["en"]), "").left(12)), "page %d names via stop %d in route order (%s)" % [i + 2, i + 1, p.replace("\n", " / ")])
		assert_true(p.begins_with(RouteBoard.VIA_TA), "Tamil word for via above the English")
	return true


func test_page_clock_cycles_in_order_and_wraps() -> bool:
	var seen: Array[int] = []
	for i in 9:
		seen.append(RouteBoard.page_at(4, i * RouteBoard.PAGE_SECONDS + 0.1, false))
	assert_eq(seen, [0, 1, 2, 3, 0, 1, 2, 3, 0] as Array[int], "pages 1,2,3,4 then round again")
	assert_eq(RouteBoard.page_at(4, 1000.3, true), 0, "reduced motion: always page 1")
	assert_eq(RouteBoard.page_at(1, 77.0, false), 0, "one page stays")
	return true


func test_sign_flips_pages_in_game_time_and_holds_with_reduced_motion() -> bool:
	var font := TransitFonts.with_tamil()
	var sign := RouteSign.make(Vector3(1.3, 3.0, 5.0), font)
	root.add_child(sign)
	var pages: Array[String] = ["P0", "P1", "P2"]
	sign.show_route("29C", "Besant Nagar", "", pages, false)
	var shown: Array[String] = []
	for i in 7:
		await wait_physics_frames(1)
		shown.append(sign.destination_text())
		var target := GameLoop.game_seconds + RouteBoard.PAGE_SECONDS
		var start := RouteBoard.page_at(3, GameLoop.game_seconds, false)
		await wait_until(func() -> bool: return RouteBoard.page_at(3, GameLoop.game_seconds, false) != start, 60 * 4)
		await wait_physics_frames(1)
		if target < 0.0:
			return false
	# Each step moved to the next page, wrapping 0,1,2,0,1,2,0 (whatever page it started on).
	var idx: Array[int] = []
	for t in shown:
		idx.append(pages.find(t))
	for i in range(1, idx.size()):
		assert_eq(idx[i], (idx[i - 1] + 1) % 3, "step %d shows the next page (%s)" % [i, shown])
	assert_eq(sign.ref_text(), "29C", "the route number stays while the pages change")
	var still := RouteSign.make(Vector3(1.3, 3.0, 5.0), font)
	root.add_child(still)
	still.show_route("29C", "Besant Nagar", "", pages, true)
	await wait_game_seconds(RouteBoard.PAGE_SECONDS * 2.5)
	assert_eq(still.destination_text(), "P0", "reduced motion: page 1 stays")
	assert_eq(still.page(), 0, "reduced motion: page index 0")
	sign.queue_free()
	still.queue_free()
	return true


func test_strip_follows_a_simulated_run_stop_by_stop() -> bool:
	var net := _net()
	if net == null:
		return check(true, "no transit build (skipped)")
	var r := _long_route(net)
	if not assert_true(r != null, "a long route"):
		return true
	var passed: Array[int] = []
	var progress := 0.0
	var length := r.stop_at[r.stops.size() - 1]
	while progress < length - 1.0:
		# The bus's state as RouteBuses reports it: next = first stop not yet reached.
		var nxt := 0
		while nxt < r.stops.size() and r.stop_at[nxt] <= progress + 0.01:
			nxt += 1
		var st := RouteBoard.strip_from_progress(net, r, progress, nxt, false, 4)
		if nxt < r.stops.size():
			assert_eq(st.next, nxt, "next stop at %.0f m" % progress)
			assert_eq(st.current, nxt - 1, "current stop at %.0f m" % progress)
			assert_true(st.window.has(st.next) or st.next >= r.stops.size(), "the window holds the next stop")
			assert_true(st.current < 0 or st.window.has(st.current), "the window holds the current stop")
			assert_true(st.fraction >= 0.0 and st.fraction <= 1.0, "bar fraction in range")
			assert_near(st.dist, r.stop_at[nxt] - progress, 0.01, "distance to the next stop")
		if passed.is_empty() or passed[passed.size() - 1] != st.current:
			passed.append(st.current)
		progress += 7.0
	for i in range(1, passed.size()):
		assert_eq(passed[i], passed[i - 1] + 1, "stops advance one after another (%d then %d)" % [passed[i - 1], passed[i]])
	assert_true(passed.size() >= r.stops.size() - 1, "every stop became the current one in turn (%d of %d)" % [passed.size(), r.stops.size()])
	# Standing at stop 5: that stop is the current one, the next is 6, bar empty.
	var at := RouteBoard.strip_from_progress(net, r, r.stop_at[5], 5, true, 4)
	assert_eq(at.current, 5, "standing at stop 5: it is the current one")
	assert_eq(at.next, 6, "and the next is 6")
	assert_near(at.fraction, 0.0, 0.001, "bar empty at the stop")
	# By distance (the bus job): 120 m short of stop 7.
	var d := RouteBoard.strip_from_distance(net, r, 7, 120.0, false, 3)
	assert_eq(d.next, 7, "by distance: next 7")
	assert_eq(d.current, 6, "by distance: current 6")
	assert_eq(d.window.size(), 3, "window of 3")
	var last := RouteBoard.strip_from_progress(net, r, length - 5.0, r.stops.size() - 1, false, 4)
	assert_eq(last.window[last.window.size() - 1], r.stops.size() - 1, "the window ends at the last stop")
	return true


func test_window_stays_on_the_route() -> bool:
	assert_eq(RouteBoard.window(10, 0, 1, 4), PackedInt32Array([0, 1, 2, 3]), "start of the route")
	assert_eq(RouteBoard.window(10, 5, 6, 4), PackedInt32Array([4, 5, 6, 7]), "one passed stop above the current")
	assert_eq(RouteBoard.window(10, 9, -1, 4), PackedInt32Array([6, 7, 8, 9]), "end of the route")
	assert_eq(RouteBoard.window(2, 0, 1, 4), PackedInt32Array([0, 1]), "a two-stop route")
	assert_eq(RouteBoard.window(10, -1, 0, 3), PackedInt32Array([0, 1, 2]), "before the first stop")
	return true


func test_names_follow_the_language() -> bool:
	assert_eq(RouteBoard.pick_name("Otteri", "ஓட்டேரி", Tr.Mode.ENGLISH), "Otteri", "English")
	assert_eq(RouteBoard.pick_name("Otteri", "ஓட்டேரி", Tr.Mode.TAMIL), "ஓட்டேரி", "Tamil")
	assert_eq(RouteBoard.pick_name("Otteri", "", Tr.Mode.TAMIL), "Otteri", "Tamil falls back to English")
	assert_eq(RouteBoard.pick_name("Otteri", "ஓட்டேரி", Tr.Mode.BOTH), "ஓட்டேரி · Otteri", "both: Tamil first")
	return true
