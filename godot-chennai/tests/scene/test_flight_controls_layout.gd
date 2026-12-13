extends TestCase
## The helicopter's touch controls (G-1502, chennai-game-design §3) at the phone sizes, the worst
## case 640 x 320 included: everything inside the screen, buttons at least 48 x 48 and 8 apart,
## nothing overlapping; the stick on the left half, UP and DOWN under the right thumb (UP above or
## beside DOWN, never under the stick), GET OUT only once landed; a left-handed player gets the
## mirror. The stick reads a drag: up flies forward, right turns right; let go, it centres. With the
## HUD in its driving corner (as `MissionsLayer` sets it while flying) GET OUT is clear of JOBS, the
## minimap and PAUSE (a first build left the HUD in its walking corner: GET OUT under JOBS at 640 x 320).

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320), Vector2i(915, 686)]


func _controls(size: Vector2i, settings: ControlSettings = null) -> FlightControls:
	var vp := SubViewport.new()
	vp.size = size
	root.add_child(vp)
	var c := FlightControls.new()
	if settings != null:
		c.settings = settings
	vp.add_child(c)
	c.visible = true
	return c


func _rects(c: FlightControls) -> Dictionary:
	var out := {}
	for n: Control in [c.up_button, c.down_button, c.exit_button, c.fire_button, c.readout]:
		if n.is_visible_in_tree():
			out[n.name] = n.get_global_rect()
	return out


func test_flight_set_fits_every_size() -> bool:
	for size in SIZES:
		var c := _controls(size)
		c.set_can_exit(true)
		c.set_readout(Tr.t("flight.readout", [118, 144]))
		await wait_frames(3)
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		var rects := _rects(c)
		check(rects.size() == 5, "%s: UP, DOWN, GET OUT, FIRE and the read-out show (%s)" % [size, rects.keys()])
		var names: Array = rects.keys()
		for i in names.size():
			var a: Rect2 = rects[names[i]]
			check(screen.encloses(a), "%s: %s inside the screen %s" % [size, names[i], a])
			if names[i] != &"Readout":
				check(a.size.x >= UiTheme.MIN_TARGET and a.size.y >= UiTheme.MIN_TARGET, "%s: %s at least 48x48 (%s)" % [size, names[i], a.size])
			for j in range(i + 1, names.size()):
				var b: Rect2 = rects[names[j]]
				check(not a.grow(4.0).intersects(b.grow(4.0)), "%s: %s and %s at least 8 apart" % [size, names[i], names[j]])
		var half := Vector2(size) / 2.0
		var zone := c.stick.get_global_rect()
		check(zone.get_center().x < half.x, "%s: the stick zone is the left side %s" % [size, zone])
		var fire: Rect2 = rects[&"Fire"]
		check(fire.get_center().x > half.x and not zone.intersects(fire), "%s: FIRE on the right, clear of the stick" % size)
		for n: StringName in [&"Up", &"Down"]:
			var r: Rect2 = rects[n]
			check(r.get_center().x > half.x and r.get_center().y > half.y, "%s: %s bottom-right" % [size, n])
			check(not zone.intersects(r), "%s: %s clear of the stick" % [size, n])
		check(not zone.intersects(rects[&"Exit"] as Rect2), "%s: GET OUT clear of the stick" % size)
		check(c.readout.get_theme_font_size(&"font_size") >= 12 or c.readout.get_theme_font_size(&"font_size") == 0, "read-out text at least 12")
		c.get_parent().queue_free()
		await wait_frames(1)
	return true


func test_get_out_shows_only_when_landed() -> bool:
	var c := _controls(Vector2i(915, 412))
	await wait_frames(2)
	check(not c.exit_button.is_visible_in_tree(), "flying: no GET OUT")
	c.set_can_exit(true)
	await wait_frames(1)
	check(c.exit_button.is_visible_in_tree(), "landed: GET OUT")
	var pressed := [0]
	c.exit_pressed.connect(func() -> void: pressed[0] += 1)
	c.exit_button.set_held(true)
	c.exit_button.set_held(false)
	check(pressed[0] == 1, "GET OUT asks to get out (%d)" % pressed[0])
	return true


func test_left_handed_mirror() -> bool:
	var s := ControlSettings.new()
	s.left_handed = true
	var c := _controls(Vector2i(915, 412), s)
	await wait_frames(3)
	var half := 915.0 / 2.0
	check(c.up_button.get_global_rect().get_center().x < half, "left-handed: UP on the left")
	check(c.stick.get_global_rect().get_center().x > half, "left-handed: the stick on the right")
	return true


func test_the_stick_reads_a_drag_and_centres() -> bool:
	var c := _controls(Vector2i(915, 412))
	await wait_frames(2)
	var at := c.stick.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = at - c.stick.get_global_rect().position
	c.stick._gui_input(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = down.position + Vector2(30.0, -200.0)
	c.stick._gui_input(drag)
	var v := c.stick_value()
	check(v.y > 0.9, "a drag up flies forward (%s)" % v)
	check(v.x > 0.05 and v.x < 0.5, "a little right turns a little (%s)" % v)
	check(v.length() <= 1.0001, "never past full")
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	c.stick._gui_input(up)
	check(c.stick_value() == Vector2.ZERO, "let go, it centres")
	check(c.lift_value() == 0.0, "no button held: hold height")
	c.up_button.set_held(true)
	check(c.lift_value() == 1.0, "UP climbs")
	c.up_button.set_held(false)
	c.down_button.set_held(true)
	check(c.lift_value() == -1.0, "DOWN sinks")
	return true


func test_get_out_is_clear_of_the_hud_corner() -> bool:
	for size in SIZES:
		var c := _controls(size)
		var vp := c.get_parent() as SubViewport
		var hud := MissionHud.new()
		vp.add_child(hud)
		var pause := PauseMenu.new()
		vp.add_child(pause)
		pause.show_pause_button(true)
		hud.set_driving(true)
		c.set_can_exit(true)
		await wait_frames(3)
		# FIRE too (G-1955): it lay over the minimap and its turn strip.
		var fire := c.fire_button.get_global_rect()
		hud.minimap.set_turn(&"left", "100 m", "Street", "1 km left")
		await wait_frames(1)
		for n: Control in [hud.jobs_button, hud.minimap, hud.minimap.turn_strip, pause.pause_button]:
			if n.is_visible_in_tree():
				check(not fire.intersects(n.get_global_rect()), "%s: FIRE %s clear of %s %s" % [size, fire, n.name, n.get_global_rect()])
		var out := c.exit_button.get_global_rect()
		for pair: Array in [["JOBS", hud.jobs_button], ["the minimap", hud.minimap], ["PAUSE", pause.pause_button]]:
			var n := pair[1] as Control
			if n != null and n.is_visible_in_tree():
				check(not out.grow(4.0).intersects(n.get_global_rect().grow(4.0)), "%s: GET OUT %s at least 8 from %s %s" % [size, out, pair[0], n.get_global_rect()])
		vp.queue_free()
		await wait_frames(1)
	return true


func test_fire_fits_in_every_language_and_hand() -> bool:
	var old := Tr.mode
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL, Tr.Mode.BOTH]:
		Tr.set_mode(mode)
		for left: bool in [false, true]:
			for size: Vector2i in [Vector2i(915, 412), Vector2i(640, 320)]:
				var st := ControlSettings.new()
				st.left_handed = left
				var c := _controls(size, st)
				c.set_can_exit(true)
				c.set_readout(Tr.t("flight.readout", [118, 144]))
				c.set_ammo(300)
				await wait_frames(3)
				var f := c.fire_button.get_global_rect()
				var tag := "mode %d left %s %s" % [mode, left, size]
				check(Rect2(Vector2.ZERO, Vector2(size)).encloses(f), "%s: FIRE inside the screen %s" % [tag, f])
				check(f.size.x >= UiTheme.MIN_TARGET and f.size.y >= UiTheme.MIN_TARGET, "%s: FIRE at least 48x48 (%s)" % [tag, f.size])
				for n: Control in [c.up_button, c.down_button, c.exit_button, c.readout]:
					check(not f.grow(4.0).intersects(n.get_global_rect().grow(4.0)), "%s: FIRE at least 8 from %s" % [tag, n.name])
				var thumb := c.fire_button.get_theme_font("font")
				var widest := 0.0
				for line in c.fire_button.text.split("\n"):
					widest = maxf(widest, thumb.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.fire_button.get_theme_font_size("font_size")).x)
				check(widest <= f.size.x, "%s: the word fits the plate (%.0f of %.0f)" % [tag, widest, f.size.x])
				check(c.ammo_label.get_global_rect().size.x > 0.0 and f.encloses(c.ammo_label.get_global_rect()), "%s: the count is on the plate" % tag)
				c.get_parent().queue_free()
				await wait_frames(1)
	Tr.set_mode(old)
	return true
