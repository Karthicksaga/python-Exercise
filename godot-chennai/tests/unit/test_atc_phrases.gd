extends TestCase
## Radio phraseology (G-2204): every `atc.*` line exists in English and Tamil (Tamil marked for
## native review), instructions start with the callsign and readbacks end with it, every
## placeholder is filled, wind and callsigns read the standard way, and SAY AGAIN repeats a line.

const ARGS := {"callsign": "Kili 214", "runway": "09", "gate": "3", "n": 2, "delay": "60", "wind_dir": "090", "wind_kt": "10", "tower": "Chennai Tower", "text": "x", "place": "Chennai", "airline": "Kili", "number": "214"}


func before_each() -> void:
	Tr.set_mode(Tr.Mode.ENGLISH)


static func _all_keys() -> Array[String]:
	var out: Array[String] = []
	for table: Dictionary in [AtcPhrases.TOWER, AtcPhrases.READBACK, AtcPhrases.REQUEST, AtcPhrases.BUTTON, AtcPhrases.NEXT]:
		for k: Variant in table:
			out.append(str(table[k]))
	out.append_array(AtcPhrases.AIRLINES)
	out.append_array(["atc.rb.wilco", "atc.tower_name", "atc.tower_generic", "atc.callsign"])
	return out


func test_every_line_exists_in_both_languages() -> bool:
	var en := Tr.catalog("en")
	var ta := Tr.catalog("ta")
	for key in _all_keys():
		assert_true(key.begins_with("atc."), "%s is an atc key" % key)
		assert_true(en.texts.has(key), "%s in English" % key)
		assert_true(ta.texts.has(key), "%s in Tamil" % key)
		var status: String = ta.status.get(key, "")
		assert_true(status == TrCatalog.STATUS_UNREVIEWED or status == TrCatalog.STATUS_REVIEWED, "%s Tamil has a review status (%s)" % [key, status])
	return true


func test_instructions_lead_with_the_callsign_and_readbacks_end_with_it() -> bool:
	for phrase: StringName in AtcPhrases.TOWER:
		var text := Tr.t(AtcPhrases.tower_key(phrase), ARGS)
		assert_false(text.contains("{"), "%s: every placeholder filled (%s)" % [phrase, text])
		if phrase != &"runway_change":
			assert_true(text.begins_with("Kili 214, "), "%s starts with the callsign: %s" % [phrase, text])
	for kind: StringName in AtcPhrases.READBACK:
		var rb := Tr.t(AtcPhrases.readback_key(kind), ARGS)
		assert_false(rb.contains("{"), "%s readback filled" % kind)
		assert_true(rb.ends_with(", Kili 214."), "%s readback ends with the callsign: %s" % [kind, rb])
	for req: StringName in AtcPhrases.REQUEST:
		var said := Tr.t(AtcPhrases.request_key(req), ARGS)
		assert_true(said.begins_with("Chennai Tower, Kili 214, "), "%s: station called, then who calls: %s" % [req, said])
	assert_eq(Tr.t(AtcPhrases.readback_key(&"nonsense"), ARGS), "Wilco, Kili 214.", "anything else: wilco")
	return true


func test_tamil_lines_keep_the_callsign_and_runway() -> bool:
	for phrase: StringName in AtcPhrases.TOWER:
		var ta := Tr.lang(AtcPhrases.tower_key(phrase), "ta", ARGS)
		assert_false(ta.contains("{"), "%s Tamil filled" % phrase)
		var en_raw := Tr.raw(AtcPhrases.tower_key(phrase), "en")
		if en_raw.contains("{callsign}"):
			assert_true(ta.contains("Kili 214"), "%s Tamil names the aircraft" % phrase)
		if en_raw.contains("{runway}"):
			assert_true(ta.contains("09"), "%s Tamil names the runway" % phrase)
	return true


func test_wind_reads_in_tens_of_degrees_and_knots() -> bool:
	assert_eq(AtcPhrases.wind_args(94.0, 5.0), {"wind_dir": "090", "wind_kt": "10"}, "090 at 10")
	assert_eq(AtcPhrases.wind_args(2.0, 3.0), {"wind_dir": "360", "wind_kt": "6"}, "north is 360")
	assert_eq(AtcPhrases.wind_args(-30.0, 0.0), {"wind_dir": "330", "wind_kt": "0"}, "wrapped")
	var t := Tr.t("atc.cleared_land", {"callsign": "Mayil 300", "runway": "25", "wind_dir": "250", "wind_kt": "12"})
	assert_eq(t, "Mayil 300, wind 250 at 12 knots, runway 25, cleared to land.", "a landing clearance")
	return true


func test_callsigns_and_tower_names() -> bool:
	assert_eq(AtcPhrases.callsign(0, 214), "Kili 214", "airline and number")
	assert_eq(AtcPhrases.callsign(5, 101), "Mayil 101", "airlines wrap round")
	var r1 := AiRandom.new(7)
	var r2 := AiRandom.new(7)
	var reg := AtcPhrases.registration(r1)
	assert_eq(reg, AtcPhrases.registration(r2), "registrations are deterministic")
	assert_true(reg.begins_with("VT-") and reg.length() == 6, "an Indian-style registration: %s" % reg)
	assert_eq(AtcPhrases.tower_name("Chennai International Airport"), "Chennai Tower", "first word only, never the official name")
	assert_eq(AtcPhrases.tower_name("Tambaram Air Force Station"), "Tambaram Tower", "Tambaram")
	assert_eq(AtcPhrases.tower_name(""), "Tower", "no name")
	return true


func test_messages_keep_key_and_arguments_for_redrawing() -> bool:
	var m := AtcPhrases.message("tower", &"a1", "atc.line_up", {"callsign": "Kuyil 9", "runway": "07"}, &"instruction")
	assert_eq(str(m["text"]), "Kuyil 9, runway 07, line up and wait.", "English text")
	assert_eq(str(m["key"]), "atc.line_up", "the key")
	assert_eq(m["to"], &"a1", "who it is for")
	Tr.set_mode(Tr.Mode.TAMIL)
	assert_true(Tr.t(str(m["key"]), m["args"]).contains("Kuyil 9"), "redrawn in Tamil from the key")
	Tr.set_mode(Tr.Mode.ENGLISH)
	var again := Tr.t("atc.say_again", {"callsign": "Kuyil 9", "text": Tr.ref(str(m["key"]), m["args"])})
	assert_eq(again, "Kuyil 9, I say again: Kuyil 9, runway 07, line up and wait.", "say again quotes the line")
	return true
