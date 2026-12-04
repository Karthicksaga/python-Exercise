extends TestCase
## The Kaipesi phone in the missions layer (G-950, part 1): off screen until a contact has new
## work or an alert comes, then it slides in without holding the game; ON MY WAY sets the way
## to the contact, MESSAGES opens the phone's messages. The layer's own stepping is off; the
## test steps the pop-up (`_step_notices`) so each case is exact.

const SAVE := "user://test-phone-popup.json"

var g: MissionsGround


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = MissionsGround.make(SAVE)
	root.add_child(g)
	await wait_physics_frames(2)
	g.layer.active = false
	g.layer.spawn_parking = false


func _free() -> MissionData.PlayerStatus:
	return MissionData.PlayerStatus.make(0.0, 0.0, "foot", 0.0)


## Write the finished stages to the save and reload (as `Jump` does).
func _done(stages: Array) -> void:
	var s := g.layer.session
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": stages, "money": 0, "medals": {}, "flags": {}, "extrasDone": [], "life": {"day": 1, "stories": []}})
	s.store.write()
	s.reload()


func test_the_phone_is_off_screen_until_new_work_comes() -> bool:
	var layer := g.layer
	assert_false(layer.popup.visible, "the phone is hidden at the start")
	_done(["morning-walk", "borrowed-wheels"])
	var unread := layer.session.phone_unread()
	assert_true(unread > 0, "contacts have work waiting (%d)" % unread)
	layer._step_notices(PhoneNotices.SHOW_SECONDS, _free())
	assert_false(layer.popup.visible, "the messages already there do not pop the phone")
	# Raja's first job is finished: his next one is a new message during play.
	_done(["morning-walk", "borrowed-wheels", "auto-shift"])
	layer._step_notices(MissionsLayer.INBOX_STEP, _free())
	assert_true(layer.popup.is_showing(), "new work slides the phone in")
	assert_eq(str(layer.popup.notice.get("key", "")), "raja.parcel-run", "Raja's next job")
	assert_eq(layer.popup.from_label.text, MissionSession.contact_name("raja"), "with who sent it")
	assert_false(layer.get_tree().paused, "the game keeps running behind it")
	assert_true(layer.popup.yes_button.custom_minimum_size.y >= UiTheme.MIN_TARGET, "ON MY WAY is a 48 dp target")
	assert_eq(layer.popup.mouse_filter, Control.MOUSE_FILTER_IGNORE, "only the phone itself takes touches")
	layer.popup.press(false)
	layer._step_notices(MissionsLayer.INBOX_STEP, _free())
	assert_false(layer.popup.is_showing(), "LATER: it does not come back for the same message")
	return true


func test_on_my_way_points_to_the_contact_and_the_phone_slides_away() -> bool:
	var layer := g.layer
	layer.notify("task", "Kanmani", "4 AM at Koyambedu", "Bring the crates.", {"icon": "K", "target": {"x": 120.0, "z": -40.0, "name": "Kanmani"}})
	layer._step_notices(0.1, _free())
	assert_true(layer.popup.is_showing(), "the task is on the phone")
	assert_eq(layer.popup.yes_button.text, Tr.line("phone.on_my_way"), "ON MY WAY")
	layer.popup.press(true)
	assert_false(layer.popup.is_showing(), "answered: it slides away")
	assert_true(layer.notices.shown().is_empty(), "and the rules forget it")
	assert_contains(layer.hud.toast_text(), "Kanmani", "the toast names where to go")
	return true


func test_an_unanswered_notice_slides_away_by_itself() -> bool:
	var layer := g.layer
	layer.notify("task", "Padma", "Ther", "")
	layer._step_notices(0.1, _free())
	assert_true(layer.popup.is_showing(), "shown")
	layer._step_notices(PhoneNotices.SHOW_SECONDS + 0.1, _free())
	assert_false(layer.popup.is_showing(), "gone after %.0f s, the message stays in MESSAGES" % PhoneNotices.SHOW_SECONDS)
	return true


func test_nothing_pops_while_a_dialog_is_open_and_an_alert_opens_messages() -> bool:
	var layer := g.layer
	layer.notify("alert", Tr.t("flood.phone.from"), "Water rising", "Leave the subway.", {"icon": "!"})
	layer._dialog = "board"
	layer._step_notices(0.1, _free())
	assert_false(layer.popup.visible, "not over a dialog")
	layer._dialog = ""
	layer._step_notices(0.1, _free())
	assert_true(layer.popup.is_showing(), "then it slides in")
	assert_eq(layer.popup.no_button.text, Tr.line("phone.messages_button"), "an alert offers MESSAGES")
	layer.popup.press(false)
	assert_true(layer.phone.is_open(), "MESSAGES opens the phone")
	assert_eq(layer.phone.tab, "messages", "on its messages")
	layer.phone.close()
	assert_false(layer.get_tree().paused, "closing it lets the game run again")
	return true


## G-951: a contact rings; ANSWER shows what they say, ON MY WAY points the way.
func test_a_call_rings_is_answered_and_points_the_way() -> bool:
	var layer := g.layer
	layer.notify("call", "Kanmani", "4 AM at Koyambedu", "The lorries are in! Where are you?", {"icon": "K", "target": {"x": 80.0, "z": 30.0, "name": "Kanmani"}})
	var wanted := _free()
	wanted.wanted = 2
	layer._step_notices(0.1, wanted)
	assert_false(layer.popup.visible, "no call while two police stars are on you")
	layer._step_notices(0.1, _free())
	assert_true(layer.popup.ringing, "it rings")
	assert_eq(layer.popup.yes_button.text, Tr.line("phone.answer"), "ANSWER")
	assert_false(layer.popup.body_label.visible, "what they say waits until you pick up")
	layer.popup.press(true)
	assert_false(layer.popup.ringing, "picked up")
	assert_true(layer.popup.body_label.visible, "now what they say shows")
	assert_eq(layer.popup.no_button.text, Tr.line("phone.hang_up"), "HANG UP")
	layer._step_notices(PhoneNotices.RING_SECONDS + 1.0, _free())
	assert_true(layer.popup.is_showing(), "a call in progress does not ring out")
	layer.popup.press(true)
	assert_false(layer.popup.is_showing(), "ON MY WAY ends the call")
	assert_contains(layer.hud.toast_text(), "Kanmani", "and says where to go")
	return true


func test_a_declined_call_is_a_missed_call() -> bool:
	var layer := g.layer
	layer.notify("call", "Durai", "", "Bring my bike back.")
	layer._step_notices(0.1, _free())
	layer.popup.press(false)
	assert_false(layer.popup.is_showing(), "DECLINE")
	assert_contains(layer.hud.toast_text(), "Durai", "a missed call from Durai")
	return true


## G-952: P brings up the dial pad; a good code gives its power and the phone slides away.
func test_the_dial_pad_gives_powers_and_says_when_a_code_is_wrong() -> bool:
	var layer := g.layer
	assert_false(layer.dialer.visible, "the dial pad is hidden")
	layer.toggle_dialer()
	assert_true(layer.dialer.is_open(), "P: it slides in")
	assert_false(layer.get_tree().paused, "the game keeps running")
	for k: String in ["9", "9", "9", "#"]:
		layer.dialer.press_key(k)
	assert_eq(layer.dialer.hint_label.text, Tr.line("phone.cheat_wrong"), "a wrong code says so")
	assert_eq(layer.dialer.code, "", "and clears")
	var before := layer.session.runner.balance()
	for k: String in ["1", "2", "3", "4", "#"]:
		layer.dialer.press_key(k)
	assert_near(float(layer.session.runner.balance() - before), Cheats.KAASU, 0.5, "Lucky Kaasu pays")
	for k: String in ["2", "5", "8", "0", "#"]:
		layer.dialer.press_key(k)
	assert_eq(layer.dialer.code, "1234", "a good code locks the pad until it slides away")
	await wait_game_seconds(PhoneDialer.HIDE_AFTER + 0.3)
	assert_false(layer.dialer.is_open(), "it slides away after a good code")
	layer.toggle_dialer()
	for k: String in ["2", "5", "8", "0", "#"]:
		layer.dialer.press_key(k)
	layer._step_cheats(0.1)
	assert_near(layer.rig.body.power_scale, Cheats.RUN_SCALE, 0.001, "Kaapi Rush: the player runs faster")
	assert_contains(layer.power_label.text, Tr.line("cheat.kaapi"), "the power shows with its time")
	var shielded: Array[bool] = [false]
	layer.shield = func(on: bool) -> void: shielded[0] = on
	await wait_game_seconds(PhoneDialer.HIDE_AFTER + 0.3)
	layer.toggle_dialer()
	for k: String in ["7", "7", "7", "7", "#"]:
		layer.dialer.press_key(k)
	layer._step_cheats(0.1)
	assert_true(shielded[0], "Kolam Shield turns the fight's shield on")
	layer._step_cheats(61.0)
	assert_false(shielded[0], "and off after a minute")
	assert_near(layer.rig.body.power_scale, 1.0, 0.001, "running is normal again")
	assert_eq(layer.power_label.text, "", "no powers listed")
	return true


## G-953: HOME on the phone shows its apps; each opens the game's own screen.
func test_home_shows_the_apps_and_each_opens_its_screen() -> bool:
	var layer := g.layer
	layer.toggle_dialer()
	layer.dialer.home_button.pressed.emit()
	assert_true(layer.dialer.is_home(), "HOME: the home screen")
	assert_contains(layer.dialer.money_label.text, str(layer.session.runner.balance()), "it shows the money")
	assert_true(layer.dialer.weather_label.text != "", "and the weather")
	for id: String in layer.dialer.apps:
		assert_true(layer.dialer.apps[id].custom_minimum_size.y >= UiTheme.MIN_TARGET, "%s is a 48 dp target" % id)
	layer.dialer.choose_app("cheats")
	assert_false(layer.dialer.is_home(), "CHEATS: back to the pad")
	assert_true(layer.dialer.is_open(), "still open")
	layer.dialer.home_button.pressed.emit()
	layer.dialer.choose_app("missions")
	assert_false(layer.dialer.is_open(), "an app closes the small phone")
	assert_true(layer.phone.is_open(), "and opens the full phone")
	assert_eq(layer.phone.tab, "missions", "on MISSIONS")
	layer.phone.close()
	var asked: Array[bool] = [false]
	layer.journal_wanted.connect(func() -> void: asked[0] = true)
	layer.toggle_dialer()
	layer.dialer.home_button.pressed.emit()
	layer.dialer.choose_app("journal")
	assert_true(asked[0], "JOURNAL asks the app for the heritage journal")
	return true
