class_name TrafficHours
extends RefCounted
## Chennai's traffic through the day as data (decision G-1060): how much of the traffic pool is
## out, what it is made of, how fast it moves and how much more the main roads carry than the
## lanes, hour by hour of the game clock (`GameClock`). Estimates of how the city's roads are used,
## not counts:
##
## - 02:00-05:00 thin and fast: a few taxis, autos and goods lorries (heavy goods vehicles keep out
##   of the city by day, so most lorries run at night).
## - 08:00-11:00 the morning peak: office traffic, buses, autos; two-wheelers dominate.
## - midday medium; 17:00-21:00 the evening peak, the heaviest, crawling on the main roads
##   (Anna Salai, GST Road, OMR and the other arterials named in ARTERIALS).
## - late night thin again: taxis, autos, goods lorries; the buses thin out with the schedule.
##
## No festivals yet. Pure logic (the AI thread reads it): every curve is a list of
## Vector2(hour, value) points, linear between them and wrapping at midnight (`TrafficDensity.sample`).

## Share of the traffic pool out at each hour (1: the busiest hour).
const VOLUME: Array[Vector2] = [
	Vector2(0, 0.22), Vector2(1, 0.16), Vector2(2, 0.1), Vector2(5, 0.1), Vector2(6, 0.32), Vector2(7, 0.62),
	Vector2(8, 0.9), Vector2(9.5, 0.95), Vector2(11, 0.82), Vector2(12, 0.66), Vector2(15, 0.64), Vector2(16.5, 0.82),
	Vector2(17.5, 1.0), Vector2(20, 1.0), Vector2(21, 0.85), Vector2(22, 0.56), Vector2(23, 0.36), Vector2(24, 0.22),
]

## What the traffic out is made of, by role, at key hours (shares of the traffic out; linear
## between the rows, wrapping at midnight). Roles: two-wheelers, autos, private cars, taxis, goods
## lorries and carriers, buses.
const ROLES: Array[StringName] = [&"bike", &"auto", &"car", &"taxi", &"goods", &"bus"]
const MIX: Array[Dictionary] = [
	{"hour": 0.0, "bike": 0.2, "auto": 0.24, "car": 0.15, "taxi": 0.16, "goods": 0.22, "bus": 0.03},
	{"hour": 3.0, "bike": 0.12, "auto": 0.22, "car": 0.1, "taxi": 0.2, "goods": 0.34, "bus": 0.02},
	{"hour": 5.0, "bike": 0.24, "auto": 0.2, "car": 0.13, "taxi": 0.1, "goods": 0.2, "bus": 0.13},
	{"hour": 8.5, "bike": 0.4, "auto": 0.17, "car": 0.26, "taxi": 0.04, "goods": 0.02, "bus": 0.11},
	{"hour": 13.0, "bike": 0.33, "auto": 0.2, "car": 0.26, "taxi": 0.06, "goods": 0.05, "bus": 0.1},
	{"hour": 18.5, "bike": 0.42, "auto": 0.17, "car": 0.27, "taxi": 0.04, "goods": 0.01, "bus": 0.09},
	{"hour": 22.0, "bike": 0.3, "auto": 0.22, "car": 0.2, "taxi": 0.1, "goods": 0.12, "bus": 0.06},
	{"hour": 24.0, "bike": 0.2, "auto": 0.24, "car": 0.15, "taxi": 0.16, "goods": 0.22, "bus": 0.03},
]
## Looks whose role is not their group's (`AgentPresets.Kind.name` -> role). Every other look takes
## its group (`Kind.group`: bike, auto, car, bus).
const ROLE_OF_LOOK := {&"taxi": &"taxi", &"goods_carrier": &"goods", &"truck_a": &"goods", &"truck_b": &"goods"}

## Cruising speed against the day's usual, all roads: faster on the empty night roads.
const SPEED: Array[Vector2] = [
	Vector2(0, 1.08), Vector2(2, 1.15), Vector2(5, 1.15), Vector2(6.5, 1.05), Vector2(8, 1.0), Vector2(22, 1.0), Vector2(24, 1.08),
]
## Cruising speed on the main roads (motorway, trunk, primary, secondary) on top of SPEED: the
## peaks crawl there.
const MAIN_SPEED: Array[Vector2] = [
	Vector2(0, 1.0), Vector2(7, 1.0), Vector2(8.5, 0.78), Vector2(10.5, 0.8), Vector2(12, 0.95), Vector2(16.5, 0.95),
	Vector2(18, 0.7), Vector2(20.5, 0.72), Vector2(21.5, 0.92), Vector2(24, 1.0),
]
## How strongly traffic keeps to the bigger roads: each stretch's weight (road class and shops,
## `TrafficDensity.edge_busyness`) is raised to this power, for where vehicles appear and which way
## they turn at a junction. 1 as the weights are; more at the peaks (the arterials fill, the lanes
## stay quiet).
const ROAD_BIAS: Array[Vector2] = [
	Vector2(0, 1.1), Vector2(5, 1.05), Vector2(7, 1.2), Vector2(8.5, 1.4), Vector2(11, 1.3), Vector2(13, 1.15),
	Vector2(16.5, 1.25), Vector2(18, 1.45), Vector2(20.5, 1.4), Vector2(22, 1.2), Vector2(24, 1.1),
]
## Named arterials (lower case, as OSM names them in English) that take extra traffic at the
## peaks, on top of their road class. Only names a road really has match; "if present".
const ARTERIALS: PackedStringArray = [
	"anna salai", "mount road", "grand southern trunk", "gst road", "rajiv gandhi salai", "old mahabalipuram",
	"omr", "east coast road", "poonamallee high road", "kamarajar salai", "jawaharlal nehru salai",
	"inner ring road", "100 feet road", "periyar e.v.r. salai", "ev periyar salai", "arcot road",
	"velachery main road", "sardar patel road", "t.t.k. road", "cathedral road", "radhakrishnan salai",
	"chennai bypass", "outer ring road", "durgabai deshmukh road", "anna nagar 2nd avenue",
]
## An arterial's weight at the peak is multiplied by (1 + ARTERIAL_PEAK * peakness).
const ARTERIAL_PEAK := 0.8
## Main road classes (MAIN_SPEED).
const MAIN_CLASSES: Array[StringName] = [&"motorway", &"trunk", &"primary", &"secondary"]


## 0..1: share of the traffic pool out at this hour.
static func volume(hour: float) -> float:
	return TrafficDensity.sample(VOLUME, hour)


## 0..1: how far into a rush hour (1 at the evening peak's top); 0 at night.
static func peakness(hour: float) -> float:
	return clampf((volume(hour) - 0.6) / 0.4, 0.0, 1.0)


## Shares of the traffic out by role at this hour (they add up to 1).
static func role_shares(hour: float) -> Dictionary[StringName, float]:
	var h := fposmod(hour, 24.0)
	var a: Dictionary = MIX[0]
	var b: Dictionary = MIX[MIX.size() - 1]
	for i in range(1, MIX.size()):
		if h <= float(MIX[i]["hour"]):
			a = MIX[i - 1]
			b = MIX[i]
			break
	var span := float(b["hour"]) - float(a["hour"])
	var t := (h - float(a["hour"])) / span if span > 0.0 else 0.0
	var out: Dictionary[StringName, float] = {}
	var total := 0.0
	for r in ROLES:
		var v := lerpf(float(a[String(r)]), float(b[String(r)]), t)
		out[r] = v
		total += v
	for r in ROLES:
		out[r] = out[r] / total if total > 0.0 else 1.0 / ROLES.size()
	return out


## The role of a traffic look (ROLE_OF_LOOK, else its group; unknown groups count as cars).
static func role_of(k: AgentPresets.Kind) -> StringName:
	if ROLE_OF_LOOK.has(k.name):
		return ROLE_OF_LOOK[k.name]
	return k.group if ROLES.has(k.group) else &"car"


## Per kind (index into `kinds`): its share of the traffic out at this hour. A role's share is
## spread over its looks by their shares in the pool's mix, so the looks keep their proportions.
static func kind_weights(kinds: Array[AgentPresets.Kind], hour: float) -> PackedFloat32Array:
	var shares := role_shares(hour)
	var role_total: Dictionary[StringName, float] = {}
	for k in kinds:
		var r := role_of(k)
		role_total[r] = role_total.get(r, 0.0) + k.share
	var out := PackedFloat32Array()
	out.resize(kinds.size())
	for i in kinds.size():
		var r := role_of(kinds[i])
		out[i] = shares.get(r, 0.0) * kinds[i].share / role_total[r] if role_total[r] > 0.0 else 0.0
	return out


## Cruising speed factor on a road class at this hour (SPEED, and MAIN_SPEED on main roads).
static func speed(road_class: StringName, hour: float) -> float:
	var s := TrafficDensity.sample(SPEED, hour)
	if MAIN_CLASSES.has(road_class):
		s *= TrafficDensity.sample(MAIN_SPEED, hour)
	return s


static func road_bias(hour: float) -> float:
	return TrafficDensity.sample(ROAD_BIAS, hour)


## True when a road's name is one of the ARTERIALS.
static func is_arterial(road_name: String) -> bool:
	if road_name.is_empty():
		return false
	var lower := road_name.to_lower()
	for n in ARTERIALS:
		if lower.contains(n):
			return true
	return false


## Per edge of `g`: 1 for a stretch of a named arterial, else 0 (once per area).
static func arterial_edges(g: RoadGraph) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(g.edge_count())
	var by_road: Dictionary[int, int] = {}
	for e in g.edge_count():
		var ri := g.edge_road[e]
		if not by_road.has(ri):
			by_road[ri] = 1 if is_arterial(g.road(e).name) else 0
		out[e] = by_road[ri]
	return out


## Spawn and turning weights at this hour: each base weight raised to `road_bias`, arterials more
## at the peaks. `arterial` may be empty.
static func edge_weights(base: PackedFloat32Array, arterial: PackedByteArray, hour: float) -> PackedFloat32Array:
	var bias := road_bias(hour)
	var boost := 1.0 + ARTERIAL_PEAK * peakness(hour)
	var out := PackedFloat32Array()
	out.resize(base.size())
	var marked := arterial.size() == base.size()
	for e in base.size():
		var w := pow(maxf(0.0, base[e]), bias)
		if marked and arterial[e] == 1:
			w *= boost
		out[e] = w
	return out
