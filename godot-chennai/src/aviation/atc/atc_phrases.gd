class_name AtcPhrases
extends RefCounted
## Radio phraseology for the tower and the aircraft (decision G-2204): standard-style lines, the
## callsign first on an instruction and last on a readback ("Kili 214, runway 07, cleared to land."
## / "Cleared to land runway 07, Kili 214."). Every line is a text key `atc.*` (English in
## `assets/i18n/en.csv`, Tamil in `ta.csv` marked `needs native review`); a message keeps its key
## and arguments so a HUD can draw it again in another language, plus `text` in the display mode
## at the time it was said. Pure, no scene access.
##
## Real towers speak English everywhere; the game still offers its Tamil lines in Tamil and Both
## modes (G-2204), because the radio panel is ordinary game text.

## Tower instructions, by phrase id.
const TOWER := {
	&"taxi_holding": "atc.taxi_holding",
	&"taxi_gate": "atc.taxi_gate",
	&"taxi_cross_hold": "atc.taxi_cross_hold",
	&"cross_runway": "atc.cross_runway",
	&"hold_traffic": "atc.hold_traffic",
	&"hold_short_landing": "atc.hold_short_landing",
	&"hold_short_spacing": "atc.hold_short_spacing",
	&"line_up": "atc.line_up",
	&"cleared_takeoff": "atc.cleared_takeoff",
	&"continue_approach": "atc.continue_approach",
	&"extend": "atc.extend",
	&"cleared_land": "atc.cleared_land",
	&"go_around_occupied": "atc.go_around_occupied",
	&"go_around_no_clearance": "atc.go_around_no_clearance",
	&"go_around_ack": "atc.go_around_ack",
	&"vacate": "atc.vacate",
	&"vacated": "atc.vacated",
	&"handoff": "atc.handoff",
	&"abort_takeoff": "atc.abort_takeoff",
	&"incursion": "atc.incursion",
	&"runway_entered": "atc.runway_entered",
	&"traffic_alert": "atc.traffic_alert",
	&"runway_change": "atc.runway_change",
	&"pushback": "atc.pushback",
	&"parked": "atc.parked",
	&"unable": "atc.unable",
	&"say_again": "atc.say_again",
	&"nothing_to_repeat": "atc.nothing_to_repeat",
}

## What an aircraft reads back, by the clearance kind it got.
const READBACK := {
	&"taxi_via": "atc.rb.taxi",
	&"hold_short": "atc.rb.hold_short",
	&"line_up": "atc.rb.line_up",
	&"cleared_takeoff": "atc.rb.takeoff",
	&"cleared_land": "atc.rb.land",
	&"go_around": "atc.rb.go_around",
	&"hold_position": "atc.rb.hold",
	&"vacated": "atc.rb.vacated",
	&"continue_approach": "atc.rb.continue",
	&"pushback": "atc.rb.pushback",
	&"handoff": "atc.rb.handoff",
}

## What the player says when they press a request.
const REQUEST := {
	&"taxi": "atc.req.taxi",
	&"takeoff": "atc.req.takeoff",
	&"landing": "atc.req.landing",
	&"pushback": "atc.req.pushback",
	&"go_around": "atc.req.go_around",
	&"vacate": "atc.req.vacate",
	&"say_again": "atc.req.say_again",
}

## The request buttons' labels.
const BUTTON := {
	&"taxi": "atc.btn.taxi",
	&"takeoff": "atc.btn.takeoff",
	&"landing": "atc.btn.land",
	&"pushback": "atc.btn.pushback",
	&"go_around": "atc.btn.go_around",
	&"vacate": "atc.btn.vacate",
	&"say_again": "atc.btn.say_again",
}

## The player's next step, shown under the radio line.
const NEXT := {
	&"request_taxi": "atc.next.request_taxi",
	&"pushback": "atc.next.pushback",
	&"taxi": "atc.next.taxi",
	&"hold": "atc.next.hold",
	&"request_takeoff": "atc.next.request_takeoff",
	&"line_up": "atc.next.line_up",
	&"takeoff": "atc.next.takeoff",
	&"climb_away": "atc.next.climb_away",
	&"request_landing": "atc.next.request_landing",
	&"approach": "atc.next.approach",
	&"land": "atc.next.land",
	&"go_around": "atc.next.go_around",
	&"vacate": "atc.next.vacate",
	&"taxi_gate": "atc.next.taxi_gate",
	&"parked": "atc.next.parked",
	&"leave_runway": "atc.next.leave_runway",
	&"cross": "atc.next.cross",
}

## Invented airline names for AI callsigns (Tamil bird names; no real airline).
const AIRLINES: Array[String] = ["atc.airline.kili", "atc.airline.mayil", "atc.airline.kuyil", "atc.airline.annam"]


## A radio message: `{from, to, key, args, text, kind}`. `from` is "tower" or a callsign, `to` the
## aircraft id it is about (&"" for all stations), `kind` &"instruction", &"readback", &"request",
## &"warning" or &"info".
static func message(from: String, to: StringName, key: String, args: Dictionary, kind: StringName) -> Dictionary:
	return {"from": from, "to": to, "key": key, "args": args, "text": Tr.t(key, args), "kind": kind}


static func tower_key(phrase: StringName) -> String:
	return str(TOWER.get(phrase, "atc.unable"))


static func readback_key(clearance_kind: StringName) -> String:
	return str(READBACK.get(clearance_kind, "atc.rb.wilco"))


static func request_key(req: StringName) -> String:
	return str(REQUEST.get(req, "atc.req.say_again"))


static func button_key(req: StringName) -> String:
	return str(BUTTON.get(req, "atc.btn.say_again"))


static func next_key(step: StringName) -> String:
	return str(NEXT.get(step, "atc.next.hold"))


## The tower's name on the radio: "<place> Tower", the place being the first word of the
## airport's name in the map data ("Chennai", "Tambaram"), never the full official name.
static func tower_name(airport_name: String) -> String:
	var place := airport_name.strip_edges().split(" ", false)
	var first := place[0] if place.size() > 0 else ""
	if first == "":
		return Tr.t("atc.tower_generic")
	return Tr.t("atc.tower_name", {"place": first})


## An AI airliner's callsign ("Kili 214"): an invented airline and a flight number.
static func callsign(airline: int, number: int) -> String:
	var key: String = AIRLINES[posmod(airline, AIRLINES.size())]
	return Tr.t("atc.callsign", {"airline": Tr.ref(key), "number": str(number)})


## A light aircraft's registration ("VT-KQB"): letters are not translated.
static func registration(r: AiRandom) -> String:
	var letters := "ABCDEFGHJKLMNPQRSTUVWXYZ"
	var s := "VT-"
	for i in 3:
		s += letters[int(r.next() * letters.length()) % letters.length()]
	return s


## Wind for the radio: direction to the nearest 10 degrees (360 for north), speed in knots.
static func wind_args(dir_deg: float, speed_ms: float) -> Dictionary:
	var d := int(roundf(fposmod(dir_deg, 360.0) / 10.0)) * 10
	if d == 0:
		d = 360
	return {"wind_dir": "%03d" % d, "wind_kt": str(int(roundf(speed_ms * 1.943844)))}
