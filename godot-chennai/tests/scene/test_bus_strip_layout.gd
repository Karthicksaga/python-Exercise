extends TestCase
## The in-bus strip (G-1326) at phone sizes: inside the screen, below the transit hint, clear of the
## mission column (left) and JOBS / minimap (right), showing 3 or 4 stops (no scrolling list), no
## row clipped or overlapping, in English, Tamil and both.


func _strip_state(rows: int) -> RouteBoard.StripState:
	var st := RouteBoard.StripState.new()
	st.ref = "147C"
	st.dest_en = "Ambattur O.T."
	st.dest_ta = "அம்பத்தூர்"
	st.via = [{"en": "Thirumangalam", "ta": "திருமங்கலம்"}, {"en": "Anna Nagar Tower", "ta": ""}, {"en": "Koyambedu", "ta": "கோயம்பேடு"}]
	st.current = 4
	st.next = 5
	st.dist = 340.0
	st.eta_minutes = 1.0
	st.fraction = 0.4
	st.total_stops = 20
	st.window = RouteBoard.window(20, 4, 5, rows)
	for k in st.window:
		st.stops.append({"number": k, "en": "A fairly long stop name number %d" % k, "ta": "நீண்ட நிறுத்தத்தின் பெயர் %d" % k})
	return st


func test_strip_fits_at_phone_sizes_in_every_language() -> bool:
	var old := Tr.mode
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL, Tr.Mode.BOTH]:
		Tr.mode = mode
		for ui: Vector2 in [Vector2(915, 412), Vector2(1830, 824), Vector2(640, 320)]:
			var vp := SubViewport.new()
			vp.size = Vector2i(ui)
			root.add_child(vp)
			var hint := TransitHint.new()
			vp.add_child(hint)
			var strip := BusStrip.new()
			vp.add_child(strip)
			await wait_frames(2)
			var rows := strip.window_size()
			check(rows == (4 if ui.y >= 360.0 else 3), "%s: window of %d stops" % [ui, rows])
			hint.compact = rows < RouteBoard.WINDOW
			hint.show_ride("Next stop: Thirumangalam", "அடுத்த நிறுத்தம்: திருமங்கலம்", "Route 147C", true)
			await wait_frames(2)
			strip.place_below(hint.panel.position.y + hint.panel.size.y + BusStrip.GAP)
			strip.show_state(_strip_state(rows))
			await wait_frames(3)
			var r := strip.panel_rect()
			var tag := "%s mode %d" % [ui, mode]
			check(Rect2(Vector2.ZERO, ui).encloses(r), "%s: strip %s on screen" % [tag, r])
			check(r.position.y >= hint.panel_rect().end.y, "%s: strip below the hint" % tag)
			check(r.end.y <= ui.y * 0.75, "%s: strip off the thumbs (%s)" % [tag, r])
			if ui.x >= 900.0:
				var column := Rect2(16, 0, 330, ui.y)
				var right := Rect2(ui.x - TransitHint.RIGHT_CLEAR + 8.0, 0, TransitHint.RIGHT_CLEAR, ui.y)
				check(not r.intersects(column) and not r.intersects(right), "%s: clear of the mission column and JOBS" % tag)
			var shown := 0
			var prev_bottom := -1.0
			for l in strip.rows:
				var row := l.get_parent() as Control
				if not row.visible:
					continue
				shown += 1
				var lr := l.get_global_rect()
				check(r.encloses(lr), "%s: row %s inside the panel" % [tag, lr])
				check(lr.position.y >= prev_bottom - 0.5, "%s: rows do not overlap (%s after %.0f)" % [tag, lr, prev_bottom])
				check(lr.size.y >= 14.0, "%s: row tall enough to read (%s)" % [tag, lr])
				prev_bottom = lr.end.y
			assert_eq(shown, rows, "%s: %d stop rows shown, none scrolling" % [tag, rows])
			for part: Control in [strip.ref_label, strip.dest_label, strip.via_label, strip.next_label, strip.eta_label]:
				check(r.encloses(part.get_global_rect()), "%s: %s inside the panel" % [tag, part.name])
			var left_edge := strip.rows[0].get_global_rect().position.x
			check(strip.ref_label.get_global_rect().end.x <= left_edge + 0.5, "%s: route number clear of the stop rows" % tag)
			check(strip.via_label.get_global_rect().end.x <= left_edge + 0.5, "%s: via line clear of the stop rows" % tag)
			check(strip.rows[0].get_theme_font("font") is FontVariation, "Tamil through the fallback font")
			vp.queue_free()
	Tr.mode = old
	return true


func test_strip_marks_current_and_next_and_updates_the_bar() -> bool:
	var strip := BusStrip.new()
	root.add_child(strip)
	await wait_frames(2)
	var st := _strip_state(4)
	strip.show_state(st)
	var cur_i := st.window.find(4)
	var nxt_i := st.window.find(5)
	assert_true(strip.rows[cur_i].get_theme_color("font_color") == UiTheme.AMBER, "the current stop is amber")
	assert_true(strip.rows[nxt_i].get_theme_color("font_color") == UiTheme.TEXT, "the next stop is bright")
	assert_true(strip.rows[cur_i].get_theme_color("font_color") != strip.rows[0 if cur_i != 0 else 3].get_theme_color("font_color"), "other stops are dim")
	assert_near(strip.bar_fill.anchor_right, 0.4, 0.001, "the bar shows 40 per cent")
	assert_contains(strip.via_label.text, "Thirumangalam", "via line names the first via place")
	assert_contains(strip.next_label.text, "name number 5", "next stop name")
	strip.queue_free()
	return true
