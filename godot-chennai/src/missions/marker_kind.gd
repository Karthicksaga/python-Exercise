class_name MarkerKind
extends RefCounted
## What a marker on the ground and on the map means (G-282): the words and the colour the player
## reads, per kind, so the beacon, the minimap and the full map say the same thing. Pure data; the
## composition root hands `{kind, label, colour}` to whoever draws.
##
## PICKUP: someone or something is collected here. DROPOFF: the ride or delivery ends here.
## MISSION: go here (a stage's place). FIGHT: people to beat. VEHICLE: the vehicle to get into.
## PLACE: a place you can go inside. TARGET: someone to catch or follow.
## CONTACT (G-595): someone who gives a strand's missions (their letter in their colour).
## CHARACTER: one of the city's characters with a short chain (a "?").

const PICKUP := &"pickup"
const DROPOFF := &"dropoff"
const MISSION := &"mission"
const FIGHT := &"fight"
const VEHICLE := &"vehicle"
const PLACE := &"place"
const TARGET := &"target"
const CONTACT := &"contact"
const CHARACTER := &"character"

## Full-map layers only (G-611), never a beacon or a stage's marker, so not in ALL: a home for
## sale (the Homes for sale chip) and a traffic jam (the Jams chip).
const HOME := &"home"
const JAM := &"jam"

const ALL: Array[StringName] = [PICKUP, DROPOFF, MISSION, FIGHT, VEHICLE, PLACE, TARGET, CONTACT, CHARACTER]
## The translation key of each kind's words.
const LABEL_KEYS := {
	PICKUP: "map.kind.pickup",
	DROPOFF: "map.kind.dropoff",
	MISSION: "map.kind.mission",
	FIGHT: "map.kind.fight",
	VEHICLE: "map.kind.vehicle",
	PLACE: "map.kind.place",
	TARGET: "map.kind.target",
	CONTACT: "map.kind.contact",
	CHARACTER: "map.kind.character",
	HOME: "map.kind.home",
	JAM: "map.kind.jam",
}
## Green to collect, blue to hand over, amber (the game's accent) for the mission, red for a fight.
const COLOURS := {
	PICKUP: Color("#46d17a"),
	DROPOFF: Color("#4aa8ff"),
	MISSION: Color("#ffb703"),
	FIGHT: Color("#ff6b5a"),
	VEHICLE: Color("#8be3ff"),
	PLACE: Color("#40d9cc"),
	TARGET: Color("#ffffff"),
	CONTACT: Color("#ffd166"),
	CHARACTER: Color("#e8e8e8"),
	HOME: Color("#c792ea"),
	JAM: Color("#ff8c42"),
}


## The kind's words in the chosen language, on one line (markers, legend, beacon).
static func label_of(kind: StringName) -> String:
	return Tr.line(str(LABEL_KEYS.get(kind, "map.kind.mission")))


static func colour_of(kind: StringName) -> Color:
	return COLOURS.get(kind, COLOURS[MISSION])


## The kind of a stage objective's marker.
static func of_objective(o: MissionData.Objective) -> StringName:
	if o == null:
		return MISSION
	match o.type:
		"reach", "fragile", "hazard_zone":
			# G-1950: a fragile or hazard leg that drops its patient or goods is a drop-off too.
			if o.fare != null:
				return PICKUP if o.fare.board > 0 and o.fare.alight == 0 else DROPOFF
			if o.goods != null:
				return PICKUP if o.goods.action == "load" else DROPOFF
			return MISSION
		"defeat":
			return FIGHT
		"enter":
			return VEHICLE
		"chase", "tail":
			return TARGET
	return MISSION


## The kind of a city job's stop (the vehicle first when the player is not in it).
static func of_stop(s: JobData.Stop) -> StringName:
	if s == null:
		return MISSION
	if s.fare != null:
		return PICKUP if s.fare.board > 0 and s.fare.alight == 0 else DROPOFF
	if s.goods != null:
		return PICKUP if s.goods.action == "load" else DROPOFF
	return MISSION
