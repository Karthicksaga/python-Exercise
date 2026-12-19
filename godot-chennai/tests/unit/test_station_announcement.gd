extends TestCase
## The loudspeaker's and the coach's calls in words (G-2701): every stop of every line gets a full
## call in Tamil and English with its own place names, made-up train numbers keep their style, the
## Tamil "from" case follows the name's ending, and the doors open on the platform's side.

var _network: RailNetwork = null
var _saved_mode: Tr.Mode = Tr.Mode.ENGLISH


func before_each() -> void:
	_saved_mode = Tr.mode
	Tr.hide_unreviewed = false


func _net() -> RailNetwork:
	if _network == null:
		_network = RailNetwork.load_file()
	return _network


func _line(id: String) -> RailLine:
	for line in _net().lines:
		if line.id == id:
			return line
	return null


func test_the_tamil_from_case_follows_the_names_ending() -> bool:
	assert_eq(StationAnnouncement.tamil_from("சென்னை கடற்கரை"), "சென்னை கடற்கரையிலிருந்து", "ends in ை")
	assert_eq(StationAnnouncement.tamil_from("தாம்பரம்"), "தாம்பரத்திலிருந்து", "ends in ம்")
	assert_eq(StationAnnouncement.tamil_from("எழும்பூர்"), "எழும்பூரிலிருந்து", "ends in a consonant")
	assert_eq(StationAnnouncement.tamil_from("கிண்டி"), "கிண்டியிலிருந்து", "ends in ி")
	assert_eq(StationAnnouncement.tamil_from("செங்கல்பட்டு"), "செங்கல்பட்டிலிருந்து", "ends in ு")
	assert_eq(StationAnnouncement.tamil_from("ஹவுரா சந்திப்பு"), "ஹவுரா சந்திப்பிலிருந்து", "ends in ு after a pulli")
	assert_eq(StationAnnouncement.tamil_from("திருப்பதி"), "திருப்பதியிலிருந்து", "ends in ி")
	assert_eq(StationAnnouncement.tamil_from("சென்னை சென்ட்ரல"), "சென்னை சென்ட்ரலிலிருந்து", "a name missing its final pulli")
	assert_eq(StationAnnouncement.tamil_from("Mysuru"), "Mysuru-இலிருந்து", "a name not in Tamil letters")
	return true


func test_train_numbers_keep_the_railways_style_and_stay_the_same() -> bool:
	var sub := _line("beach-tambaram")
	var express := _line("coromandel-out")
	var metro := _line("metro-blue-north")
	assert_true(sub != null and express != null and metro != null, "the lines are in the file")
	var n := StationAnnouncement.train_number(sub, 7)
	assert_eq(n.length(), 5, "five digits")
	assert_true(n.begins_with("4") and n.is_valid_int(), "a suburban number starts with 4 (%s)" % n)
	assert_eq(StationAnnouncement.train_number(sub, 7), n, "the same departure keeps its number")
	assert_true(StationAnnouncement.train_number(express, 0).begins_with("12"), "an express number starts with 12")
	assert_eq(StationAnnouncement.train_number(metro, 3), "", "the Metro calls no number")
	assert_eq(StationAnnouncement.spoken_number("40115"), "4 0 1 1 5", "read digit by digit")
	return true


func test_every_stop_of_every_line_gets_a_full_call_in_both_languages() -> bool:
	var calls := 0
	for line in _net().lines:
		for i in line.stops.size():
			for locale: String in ["en", "ta"]:
				var text := StationAnnouncement.platform_call_in(line, i, 2, 5, locale)
				var where := "%s stop %d (%s)" % [line.id, i, locale]
				assert_true(text != "" and not text.begins_with("rail.pa"), "%s has a call" % where)
				assert_false(text.contains("{"), "%s fills every placeholder: %s" % [where, text])
				assert_contains(text, "2", "%s names the platform" % where)
				if not line.is_metro():
					assert_contains(text, StationAnnouncement.train_number(line, 5), "%s names the train" % where)
				calls += 1
			var ta := StationAnnouncement.platform_call_in(line, i, 2, 5, "ta")
			assert_contains(ta, "நடைமேடை", "%s stop %d: the Tamil call says platform" % [line.id, i])
	assert_true(calls > 400, "calls for every stop of every line (%d)" % calls)
	return true


func test_tamil_calls_use_tamil_place_names_even_beyond_the_map() -> bool:
	for line in _net().lines:
		for end: RailLine.End in [line.from, line.to]:
			var ta := StationAnnouncement.place_name(line, end.name, "ta")
			assert_true(ta != end.name, "%s: %s has a Tamil name (%s)" % [line.id, end.name, ta])
			if end.beyond:
				assert_true(Tr.catalog("ta").texts.has(StationAnnouncement.place_key(end.name)), "%s has a catalog key" % end.name)
	var call := StationAnnouncement.platform_call_in(_line("beach-tambaram"), 5, 2, 5, "ta")
	assert_contains(call, "சென்னை கடற்கரையிலிருந்து", "where it comes from, in the from case")
	assert_contains(call, "தாம்பரம் செல்லும்", "where it goes")
	assert_contains(call, "பயணிகளின் கனிவான கவனத்திற்கு", "the loudspeaker's opening")
	var en := StationAnnouncement.platform_call_in(_line("beach-tambaram"), 5, 2, 5, "en")
	assert_contains(en, "from Chennai Beach to Tambaram", "the English names both ends")
	return true


func test_the_first_and_last_stops_say_leaving_and_ends_here() -> bool:
	var line := _line("beach-tambaram")
	var first := StationAnnouncement.platform_call_in(line, 0, 1, 0, "en")
	var last := StationAnnouncement.platform_call_in(line, line.stops.size() - 1, 1, 0, "en")
	assert_contains(first, "will leave from platform 1", "the first stop: leaving")
	assert_contains(last, "This train ends here", "the last stop: ends here")
	var metro := _line("metro-green-north")
	assert_contains(StationAnnouncement.platform_call_in(metro, 0, 1, 0, "en"), "towards", "the Metro's call")
	return true


func test_on_board_the_next_station_names_the_door_side() -> bool:
	var line := _line("beach-tambaram")
	var stop := line.stops[3]
	var side := "left" if stop.side >= 0 else "right"
	var en := StationAnnouncement.next_station_in(line, 3, "2 min", "en")
	assert_contains(en, "Next station: %s" % stop.name, "names the station")
	assert_contains(en, "Doors open on the %s" % side, "the platform's side")
	var ta := StationAnnouncement.next_station_in(line, 3, "2 min", "ta")
	assert_contains(ta, stop.name_ta, "the Tamil name in Tamil")
	assert_contains(ta, "இடது" if side == "left" else "வலது", "the side in Tamil")
	var last := StationAnnouncement.next_station_in(line, line.stops.size() - 1, "2 min", "en")
	assert_contains(last, "the last stop", "the last stop says so")
	return true


func test_both_mode_puts_tamil_above_english() -> bool:
	var line := _line("beach-tambaram")
	Tr.set_mode(Tr.Mode.BOTH)
	var both := StationAnnouncement.platform_call(line, 5, 2, 5)
	Tr.set_mode(Tr.Mode.ENGLISH)
	var en := StationAnnouncement.platform_call(line, 5, 2, 5)
	Tr.set_mode(_saved_mode)
	var parts := both.split("\n")
	assert_eq(parts.size(), 2, "two lines")
	assert_contains(parts[0], "நடைமேடை", "Tamil first")
	assert_eq(parts[1], en, "then the English")
	return true
