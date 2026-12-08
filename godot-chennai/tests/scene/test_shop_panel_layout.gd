extends TestCase
## The shop's touch panel (G-1700) and the fuel gauge (G-1711) at phone sizes: on screen, buttons at
## least 48 px and inside the panel, nothing overlapping, long lists scroll instead of running off;
## the gauge's line and buttons sit just above the speed plate, on screen, clear of the pedals.


func _in_viewport(node: Control, ui: Vector2) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(ui)
	root.add_child(vp)
	vp.add_child(node)
	return vp


func _rows(n: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for i in n:
		rows.append({"id": "item%d" % i, "title": "Sugarcane juice %d" % i, "detail": "₹25 a glass · +14 health", "button": "DRINK ₹25", "disabled": i == 2})
	return rows


func test_the_panel_fits_phone_screens() -> bool:
	var ok := true
	for ui: Vector2 in [Vector2(915, 412), Vector2(1830, 824), Vector2(640, 320)]:
		var panel := ShopPanel.new()
		var vp := _in_viewport(panel, ui)
		await wait_frames(2)
		panel.open("Juice shop", "₹1,250", _rows(6))
		await wait_frames(4)
		var screen := Rect2(Vector2.ZERO, ui)
		var r := panel.panel_rect()
		ok = check(screen.encloses(r), "%s: the panel %s is on screen" % [ui, r]) and ok
		var close := panel.close_button.get_global_rect()
		ok = check(r.encloses(close) and close.size.y >= UiTheme.MIN_TARGET, "%s: CLOSE %s inside, 48 px" % [ui, close]) and ok
		var view := panel.scroll.get_global_rect()
		var seen: Array[Rect2] = []
		for i in 6:
			var b := panel.button_of("item%d" % i)
			var br := b.get_global_rect()
			ok = check(br.size.y >= UiTheme.MIN_TARGET and br.size.x >= UiTheme.MIN_TARGET, "%s: row %d button %s at least 48 px" % [ui, i, br]) and ok
			if view.encloses(br):
				for other in seen:
					ok = check(not other.intersects(br), "%s: row buttons do not overlap" % ui) and ok
				seen.append(br)
				ok = check(not br.intersects(close), "%s: a row is clear of CLOSE" % ui) and ok
		ok = check(seen.size() >= 2, "%s: at least two rows show (%d)" % [ui, seen.size()]) and ok
		ok = check(view.end.y <= close.position.y + 1.0, "%s: the list ends above CLOSE (it scrolls)" % ui) and ok
		ok = check(panel.title_label.get_global_rect().end.x <= panel.wallet_label.get_global_rect().position.x + 1.0, "%s: title and purse do not overlap" % ui) and ok
		var picked := [""]
		panel.chosen.connect(func(id: String) -> void: picked[0] = id)
		panel.button_of("item1").pressed.emit()
		ok = check(str(picked[0]) == "item1", "%s: a row's button says which row" % ui) and ok
		panel.close()
		ok = check(not panel.is_open(), "%s: CLOSE closes" % ui) and ok
		vp.queue_free()
	return ok


func test_the_fuel_line_sits_above_the_speed_plate() -> bool:
	var ok := true
	for ui: Vector2 in [Vector2(915, 412), Vector2(1830, 824), Vector2(640, 320)]:
		var controls := DrivingControls.new()
		controls.set_anchors_preset(Control.PRESET_FULL_RECT)
		var vp := _in_viewport(controls, ui)
		await wait_frames(2)
		controls.set_mode(&"driving")
		controls.set_readout("42 km/h   D")
		var gauge := FuelGauge.new()
		controls.readout.add_child(gauge)
		await wait_frames(3)
		var screen := Rect2(Vector2.ZERO, ui)
		var plate := controls.readout.get_global_rect()
		for b: Button in [gauge.petrol_button, gauge.pour_button]:
			# At a pump PETROL shows (and wins over POUR); elsewhere with a can, POUR.
			gauge.show_state(0.05, true, false, Tr.t("fuel.low_line", [1.2]), 0.6, b == gauge.petrol_button, true)
			await wait_frames(3)
			ok = check(b.is_visible_in_tree(), "%s: %s shows" % [ui, b.name]) and ok
			var br := b.get_global_rect()
			ok = check(screen.encloses(br), "%s: %s %s on screen" % [ui, b.name, br]) and ok
			ok = check(br.size.y >= UiTheme.MIN_TARGET, "%s: %s at least 48 px" % [ui, b.name]) and ok
			ok = check(br.end.y <= plate.position.y, "%s: %s just above the speed plate" % [ui, b.name]) and ok
			for other: Control in [controls.gas, controls.brake, controls.exit_button, controls.horn]:
				if other.visible:
					ok = check(not br.intersects(other.get_global_rect()), "%s: %s clear of %s" % [ui, b.name, other.name]) and ok
		ok = check(screen.encloses(gauge.info.get_global_rect()), "%s: the line is on screen" % ui) and ok
		for other: Control in [controls.gas, controls.brake]:
			ok = check(not gauge.info.get_global_rect().intersects(other.get_global_rect()), "%s: the line is clear of %s" % [ui, other.name]) and ok
		# Empty: the longer line and POUR CAN.
		gauge.show_state(0.0, true, true, Tr.t("fuel.empty_line"), 0.6, false, true)
		await wait_frames(3)
		ok = check(screen.encloses(gauge.info.get_global_rect()) and screen.encloses(gauge.pour_button.get_global_rect()), "%s: empty line and POUR CAN on screen" % ui) and ok
		ok = check(not gauge.pour_button.get_global_rect().intersects(controls.gas.get_global_rect()), "%s: POUR CAN clear of GAS" % ui) and ok
		vp.queue_free()
	return ok
