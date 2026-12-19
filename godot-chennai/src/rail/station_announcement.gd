class_name StationAnnouncement
extends RefCounted
## What the station loudspeaker and the coach say, in words (G-2701): the Southern Railway style
## platform call ("பயணிகளின் கனிவான கவனத்திற்கு. வண்டி எண் 4 0 1 1 5, …") with the train's number,
## kind, where it comes from and goes to and its platform, and on board the next station and the
## side its doors open on. Every one of the 125 stations gets it from its own names (OSM `name:ta`).
## Text only for now: the spoken clips come later from the same keys. Train numbers are made up in
## the railway's style (suburban and MRTS 4xxxx, express 12xxx), steady for a departure.
## Pure logic: the Tamil and English lines are built from the catalogs (`Tr.lang`).


## The kind of train as it is called out, by the line's `system`.
const KIND_KEYS: Dictionary[String, String] = {
	"suburban": "rail.pa.kind.suburban",
	"mrts": "rail.pa.kind.mrts",
	"express": "rail.pa.kind.express",
}
## The door sides as they are called out (a stop's `side`: 1 platform on the left of travel).
const SIDE_LEFT := "rail.pa.side.left"
const SIDE_RIGHT := "rail.pa.side.right"
## Places beyond the map's edge have no station on the map to take a Tamil name from.
const PLACE_PREFIX := "rail.pa.place."
## Tamil vowel signs and the endings of the "from" case (-இலிருந்து) after them.
const _SIGNS_Y := ["ி", "ீ", "ெ", "ே", "ை"]
const _SIGNS_V := ["ா", "ூ", "ொ", "ோ", "ௌ"]
const PULLI := "்"


## The made-up number of departure `departure` on `line`: five digits, the same every time it is
## asked for that departure. The Metro has none ("").
static func train_number(line: RailLine, departure: int) -> String:
	if line.is_metro():
		return ""
	var h := absi(hash("%s:%d" % [line.id, posmod(departure, 1000)]))
	if line.system == "express":
		return "12%03d" % (h % 1000)
	return "4%04d" % (h % 10000)


## The number read digit by digit, as the loudspeaker does ("4 0 1 1 5").
static func spoken_number(number: String) -> String:
	var digits := PackedStringArray()
	for i in number.length():
		digits.append(number[i])
	return " ".join(digits)


## A Tamil place name in the "from" case: சென்னை கடற்கரை → சென்னை கடற்கரையிலிருந்து,
## தாம்பரம் → தாம்பரத்திலிருந்து, எழும்பூர் → எழும்பூரிலிருந்து, கிண்டி → கிண்டியிலிருந்து.
## Estimated rules (needs native review); a name not in Tamil letters keeps a hyphen ("X-இலிருந்து").
static func tamil_from(name: String) -> String:
	if name == "":
		return ""
	var last := name.right(1)
	if name.ends_with("ம்"):
		return name.left(-2) + "த்திலிருந்து"
	if last == PULLI or last == "ு":
		return name.left(-1) + "ிலிருந்து"
	if last in _SIGNS_Y:
		return name + "யிலிருந்து"
	if last in _SIGNS_V:
		return name + "விலிருந்து"
	if _is_tamil_consonant(last):
		# A name written without its final pulli (சென்ட்ரல): read as the consonant (சென்ட்ரலிலிருந்து).
		return name + "ிலிருந்து"
	if _is_tamil_vowel(last):
		return name + "விலிருந்து"
	return name + "-இலிருந்து"


static func _is_tamil_consonant(c: String) -> bool:
	var u := c.unicode_at(0)
	return u >= 0x0B95 and u <= 0x0BB9


static func _is_tamil_vowel(c: String) -> bool:
	var u := c.unicode_at(0)
	return u >= 0x0B85 and u <= 0x0B94


## The place one end of `line` names in a language: its stop's own name when the line stops there,
## else the catalog's name for a place beyond the map (`rail.pa.place.<slug>`), else the English.
static func place_name(line: RailLine, place: String, locale: String) -> String:
	if locale != "ta":
		return place
	for st in line.stops:
		if st.name == place and st.name_ta != "":
			return st.name_ta
	var ta := Tr.raw(place_key(place), "ta")
	return ta if ta != "" else place


## The catalog key for a place beyond the map: "rail.pa.place.howrah_junction".
static func place_key(place: String) -> String:
	var slug := place.to_lower().replace(".", "").strip_edges()
	return PLACE_PREFIX + slug.replace(" ", "_").replace("-", "_")


## The platform call for the train `departure` of `line` coming to stop `index` (platform `platform`):
## at the line's first stop it is leaving, at its last it ends here (unless the line runs on past
## the map), else it is arriving. In the
## display mode (`Tr.mode`): Tamil, English, or Tamil above English.
static func platform_call(line: RailLine, index: int, platform: int, departure: int) -> String:
	return _compose(func(locale: String) -> String: return platform_call_in(line, index, platform, departure, locale))


static func platform_call_in(line: RailLine, index: int, platform: int, departure: int, locale: String) -> String:
	# A line that runs on past the map's edge has no last stop here, nor a first one when it comes in.
	var last := index == line.stops.size() - 1 and not line.to.beyond
	var first := index == 0 and not line.from.beyond
	var to := place_name(line, line.to.name, locale)
	var from := place_name(line, line.from.name, locale)
	if locale == "ta":
		from = tamil_from(from)
	if line.is_metro():
		if last:
			return Tr.lang("rail.pa.metro_ends", locale, [platform])
		return Tr.lang("rail.pa.metro", locale, [to, platform])
	var number := train_number(line, departure)
	var kind_key: String = KIND_KEYS.get(line.system, "rail.pa.kind.suburban")
	var kind := StringName(kind_key)
	if first:
		return Tr.lang("rail.pa.departs", locale, [number, kind, to, platform])
	if last:
		return Tr.lang("rail.pa.terminates", locale, [number, kind, from, platform])
	return Tr.lang("rail.pa.arriving", locale, [number, kind, from, to, platform])


## On board, leaving a stop: the next station `index` of `line`, when it is due (`due`, a `Tr.Ref`
## or text), and the side the doors open on there.
static func next_station(line: RailLine, index: int, due: Variant) -> String:
	return _compose(func(locale: String) -> String: return next_station_in(line, index, due, locale))


static func next_station_in(line: RailLine, index: int, due: Variant, locale: String) -> String:
	var stop := line.stops[index]
	var name := stop.name_ta if locale == "ta" and stop.name_ta != "" else stop.name
	var side := StringName(door_side_key(stop))
	if index == line.stops.size() - 1 and not line.to.beyond:
		return Tr.lang("rail.pa.next_last", locale, [name, due, side])
	return Tr.lang("rail.pa.next", locale, [name, due, side])


## The key of the side the doors open on at `stop`: its platform's side of the direction of travel.
static func door_side_key(stop: RailLine.Stop) -> String:
	return SIDE_LEFT if stop.side >= 0 else SIDE_RIGHT


## The text in the display mode, each language built with its own place names (like `Tr.t`).
static func _compose(build: Callable) -> String:
	if Tr.mode == Tr.Mode.ENGLISH:
		return String(build.call("en"))
	if Tr.mode == Tr.Mode.TAMIL:
		return String(build.call("ta"))
	var ta := String(build.call("ta"))
	var en := String(build.call("en"))
	return en if ta == en else ta + "\n" + en
