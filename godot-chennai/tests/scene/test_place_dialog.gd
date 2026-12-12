extends TestCase
## GO INSIDE at the player's own Home through the real main scene and the real HUD (owner, 11 Dec
## 2026: "Go Inside home button ... two or three options showed ... those buttons not worked"): the
## button appears at the door, a tap opens the place dialog, each option is tapped like a finger
## would (an input event at the button's centre, not a call to the handler) and does what it says:
## SLEEP moves the clock to the morning and heals, CHANGE CLOTHES puts the next outfit on the
## player's own model, LEAVE closes the dialog and play goes on. Also the dialog's layout at 915x412
## in English and in Tamil (every button at least 48 tall, nothing overlapping).

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 120

var main: Main
var missions: MissionsLayer
var hud: MissionHud
var home := Vector2.ZERO


func _start(kind: String = "home") -> bool:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	main = MAIN.instantiate()
	root.add_child(main)
	if not await wait_until(func() -> bool: return main.state == &"title", LOAD_FRAMES):
		return false
	main.play()
	missions = main.find_child("MissionsLayer", false, false) as MissionsLayer
	hud = missions.hud
	return await _go_to(kind)


## Stands the player at the entrance of the place of `kind` and waits for GO INSIDE.
func _go_to(kind: String) -> bool:
	for p in missions.session.content.places:
		if str(p["kind"]) == kind:
			home = Vector2(float(p["x"]), float(p["z"]))
	# As the homes test does: the player there first (the streaming follows them), then the ground.
	main.rig.place(WorldOrigin.to_scene(home, 0.3), 0.0)
	main.world.look_at_world(home, 0.0)
	if not await main.world.wait_ready_around(home, 60.0):
		return false
	main.rig.place(WorldOrigin.to_scene(home, 0.3), 0.0)
	await wait_physics_frames(20)
	return await wait_until(func() -> bool: return hud.inside_button.is_visible_in_tree(), 60 * 10)


## A finger's tap on a control through the phone's input path (`Input.parse_input_event` with
## `InputEventScreenTouch` in window pixels; the engine emulates the mouse as on Android, as
## `test_pause_tap.gd` does): down and up at its centre.
func _tap(c: Control) -> void:
	var at := c.get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * (c.size * 0.5))
	var move := InputEventMouseMotion.new()
	move.position = at
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	await wait_frames(1)
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await wait_frames(2)


func _button(id: String) -> Button:
	return hud.buttons.get(id) as Button


func test_go_inside_at_home_and_every_option_works() -> bool:
	assert_true(await _start(), "the game started and GO INSIDE shows at the Home")
	var session := missions.session
	var pressed := [0]
	hud.inside_button.pressed.connect(func() -> void: pressed[0] = int(pressed[0]) + 1)
	await _tap(hud.inside_button)
	if not hud.dialog.visible:
		var st := missions.status()
		print("  GO INSIDE: pressed %d, at (%.1f, %.1f) %s, place %s, held %s, paused %s" % [int(pressed[0]), st.x, st.z, st.mode, missions.session.place_near(Vector2(st.x, st.z), st.mode), missions.held, tree.paused])
	assert_true(hud.dialog.visible, "the tap opened the Home's dialog")
	assert_true(tree.paused, "the world waits while the dialog is open")
	var ids: PackedStringArray = []
	for id: String in hud.buttons:
		ids.append(id)
	assert_true(ids.has("sleep") and ids.has("clothes") and ids.has("close"), "SLEEP, CHANGE CLOTHES and LEAVE (%s)" % ", ".join(ids))
	# SLEEP: until 07:00, health back to full, saved.
	GameLoop.clock.hour = 22.0
	session.health = 40.0
	await _tap(_button("sleep"))
	assert_near(GameLoop.clock.hour, 7.0, 0.05, "slept until seven")
	assert_near(session.health, Life.MAX_HEALTH, 0.01, "health restored")
	assert_true(hud.dialog.visible, "the dialog stays for the next choice")
	assert_contains(hud.dialog_message.text, "7:00", "and says so")
	# CHANGE CLOTHES: the next outfit, on the player's own model, and saved for the next game.
	var before := str(session.life.outfit()["id"])
	var figure := main.rig.body.figure
	await _tap(_button("clothes"))
	var after := str(session.life.outfit()["id"])
	assert_true(after != before, "a different outfit (%s → %s)" % [before, after])
	assert_near(PlayerCast.tint_of(figure.model), PlayerCast.TINTS[Life.outfit_tint(after)].x, 0.001, "the player's model wears its colour")
	assert_true(Life.outfit_tint(after) != Life.outfit_tint(before), "a colour of its own")
	assert_contains(hud.dialog_message.text.to_lower(), "change into", "the dialog says what is worn now")
	var back := SaveStore.new().read()
	assert_eq(str(Life.life_from_save(back.section(SaveStore.PROGRESS))["outfit"]), after, "the outfit is saved")
	assert_eq(int(CharacterWiring.read_choice(SaveStore.DEFAULT_PATH)["tint"]), Life.outfit_tint(after), "and the model's colour with the character")
	await _tap(_button("clothes"))
	assert_eq(str(session.life.outfit()["id"]), before, "and back again (two outfits to start with)")
	assert_near(PlayerCast.tint_of(figure.model), PlayerCast.TINTS[Life.outfit_tint(before)].x, 0.001, "the colour follows")
	# LEAVE: the dialog closes and play goes on.
	await _tap(_button("close"))
	assert_false(hud.dialog.visible, "LEAVE closed the dialog")
	assert_false(tree.paused, "play goes on")
	assert_true(main.rig.reads_devices, "the controls work again")
	main.queue_free()
	return true


func test_the_place_dialog_fits_in_english_and_tamil() -> bool:
	# The HUD on a 915x412 screen (1830x824 is the same in UI units), with the rows the game shows:
	# the Home's and the mall's (the longest list), in English, Tamil and both.
	var session := MissionSession.open("user://place-dialog-layout.json")
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL, Tr.Mode.BOTH]:
		Tr.set_mode(mode)
		for place_id: String in ["home", "mall"]:
			var vp := SubViewport.new()
			vp.size = Vector2i(915, 412)
			root.add_child(vp)
			var h := MissionHud.new()
			vp.add_child(h)
			await wait_frames(2)
			var rows := session.place_actions(place_id, 21.0)
			for r in rows:
				r["title"] = r["label"]
				r["button"] = Tr.t("dlg.go")
			h.show_dialog(Tr.src(str(session.content.place(place_id).get("name", ""))), "21:00 · ₹500", rows, [{"id": "close", "label": Tr.t("dlg.leave"), "quiet": true}])
			await wait_frames(4)
			var tag := "%s/%s" % [Tr.Mode.keys()[mode], place_id]
			assert_true(h.size.is_equal_approx(Vector2(915, 412)), "%s: the HUD is 915x412 (%s)" % [tag, h.size])
			var screen := Rect2(Vector2.ZERO, h.size).grow(0.5)
			var scroll := h.dialog_rows.get_parent() as ScrollContainer
			var view := scroll.get_global_rect()
			var rects: Array[Rect2] = []
			for id: String in h.buttons:
				var btn := h.buttons[id]
				var r := btn.get_global_rect()
				assert_true(r.size.y >= 47.5, "%s: %s is at least 48 tall (%.0f)" % [tag, id, r.size.y])
				# A row's button may be scrolled out of the list's view; the ones shown are on the screen.
				if id == "close" or view.intersects(r):
					assert_true(screen.encloses(r) or id != "close", "%s: %s is on the screen (%s)" % [tag, id, r])
				for o in rects:
					assert_false(o.intersects(r), "%s: %s overlaps another button" % [tag, id])
				rects.append(r)
			var leave := h.buttons["close"].get_global_rect()
			assert_false(view.intersects(leave), "%s: LEAVE is outside the scrolling list" % tag)
			assert_true(Rect2(Vector2.ZERO, h.size).encloses(h.dialog.get_global_rect().grow(-0.5)), "%s: the dialog fits the screen (%s)" % [tag, h.dialog.get_global_rect()])
			vp.queue_free()
	Tr.set_mode(Tr.Mode.ENGLISH)
	return true


## Every option of the Home (its stories too), the hospital, the gym, the mall and the cinema, tapped once through the HUD:
## each one answers (a new message, money charged, time passed, the gym's needle) and none errors;
## LEAVE closes each dialog.
func test_every_option_of_every_place_answers() -> bool:
	assert_true(await _start(), "started")
	var session := missions.session
	session.runner.earn(20000)
	for kind: String in ["home", "hospital", "gym", "mall", "cinema"]:
		assert_true(await _go_to(kind), "%s: GO INSIDE shows at the entrance" % kind)
		await _tap(hud.inside_button)
		assert_true(hud.dialog.visible, "%s: the dialog opened" % kind)
		var ids: PackedStringArray = []
		for id: String in hud.buttons:
			if id != "close":
				ids.append(id)
		assert_true(ids.size() >= 1, "%s: options (%s)" % [kind, ", ".join(ids)])
		for id in ids:
			var b := _button(id)
			if b == null:
				# A choice reopened the dialog with other rows (bought, or closed); open it again.
				if not hud.dialog.visible:
					await _tap(hud.inside_button)
				b = _button(id)
			if b == null or b.disabled:
				continue
			session.health = 50.0
			var money := session.runner.balance()
			var hour := GameLoop.clock.hour
			var text := hud.dialog_message.text
			await _tap(b)
			var answered := hud.dialog_message.text != text or session.runner.balance() != money or not is_equal_approx(GameLoop.clock.hour, hour) or hud.needle_box.visible or not hud.dialog.visible
			assert_true(answered, "%s: %s answered (%s)" % [kind, id, hud.dialog_message.text])
			assert_false(hud.dialog_message.text.contains(Tr.t("msn.nothing")), "%s: %s is a known action" % [kind, id])
			print("  %s/%s: ₹%d → ₹%d, %.2f h → %.2f h: %s" % [kind, id, money, session.runner.balance(), hour, GameLoop.clock.hour, hud.dialog_message.text])
			if id.begins_with("story:"):
				assert_true(session.stories.story() != null, "%s: the story started" % id)
				assert_false(hud.dialog.visible, "%s: the dialog closed for it" % id)
			if id.begins_with("outfit:"):
				var worn := id.trim_prefix("outfit:")
				assert_eq(str(session.life.outfit()["id"]), worn, "%s: bought and worn" % id)
				assert_near(PlayerCast.tint_of(main.rig.body.figure.model), PlayerCast.TINTS[Life.outfit_tint(worn)].x, 0.001, "%s: on the player's model" % id)
			if hud.needle_box.visible:
				# The gym's needle: LIFT until the set is done, then the result shows in the dialog.
				for i in Life.WORKOUT_REPS:
					await _tap(hud.lift_button)
				assert_false(hud.needle_box.visible, "%s: the set ended after %d lifts" % [kind, Life.WORKOUT_REPS])
				assert_true(hud.dialog.visible, "%s: back in the gym's dialog" % kind)
		if hud.dialog.visible:
			await _tap(_button("close"))
		assert_false(hud.dialog.visible, "%s: LEAVE closed the dialog" % kind)
		assert_false(tree.paused, "%s: play goes on" % kind)
	main.queue_free()
	return true
