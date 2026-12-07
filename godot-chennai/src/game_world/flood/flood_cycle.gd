class_name FloodCycle
extends RefCounted
## The monsoon flood's stages (decision G-1430): pure logic, advanced in game time. While it rains
## the water builds up stage by stage (heavy rain, the subways fill, knee-deep streets, the rivers
## overflow, the city under water); when the rain stops it drains back the same way, faster. The
## flood datum `level` (metres) eases towards the stage's level, so the water visibly rises and
## falls; `FloodGround` turns it into a depth at any point.
##
## Modes: OFF (no floods), RAIN (follows the rain, the default) and PINNED (held at one stage,
## from the pause menu, so a stage can be looked at; the app keeps the rain on for it).

signal stage_changed(stage: int, rising: bool)

enum Stage { NONE, HEAVY_RAIN, SUBWAYS, KNEE, RIVERS, CITY }
enum Mode { OFF, RAIN, PINNED }

## The flood datum of each stage, metres. An area is under water where this is above its lift
## (`FloodGround`): at KNEE the lowest areas (lift 0) are knee-deep, at CITY the default area
## (lift 1.4) is ankle-deep and the lowest are chest-deep.
const LEVELS: Array[float] = [-1.0, -0.3, 0.0, 0.55, 1.1, 1.8]
## Game seconds of steady rain from one stage to the next.
const STAGE_SECONDS := 45.0
## Rain this long (game seconds) before the first stage.
const RAIN_TO_FIRST := 1.0
## The built-up rain drains this many times faster than it builds when the rain stops.
const DRAIN_RATE := 1.5
## Metres per game second the datum rises and falls.
const RISE_SPEED := 0.04
const FALL_SPEED := 0.03
## Water standing in a subway (a covered road) when it is full, metres. It fills between the
## HEAVY_RAIN and SUBWAYS levels, before any street floods.
const SUBWAY_FULL := 1.6
## Translation keys: each stage's name and the alert line under it.
const NAME_KEYS: Array[String] = ["flood.stage.0", "flood.stage.1", "flood.stage.2", "flood.stage.3", "flood.stage.4", "flood.stage.5"]
const DETAIL_KEYS: Array[String] = ["flood.detail.0", "flood.detail.1", "flood.detail.2", "flood.detail.3", "flood.detail.4", "flood.detail.5"]

var mode: Mode = Mode.RAIN
## The stage PINNED holds.
var pinned: Stage = Stage.SUBWAYS
## Game seconds of rain built up (RAIN mode).
var rain_time: float = 0.0
var stage: Stage = Stage.NONE
## The flood datum now, metres.
var level: float = LEVELS[0]


## The stage that `rain_time` gives.
static func stage_for(rain_seconds: float) -> Stage:
	if rain_seconds < RAIN_TO_FIRST:
		return Stage.NONE
	var n := 1 + floori((rain_seconds - RAIN_TO_FIRST) / STAGE_SECONDS)
	return mini(n, Stage.CITY) as Stage


## Rain built up at the start of a stage (for jumping to it).
static func rain_for(s: Stage) -> float:
	if s == Stage.NONE:
		return 0.0
	return RAIN_TO_FIRST + (int(s) - 1) * STAGE_SECONDS


## One game step.
func advance(dt: float, raining: bool) -> void:
	var next: Stage = Stage.NONE
	match mode:
		Mode.OFF:
			rain_time = 0.0
		Mode.PINNED:
			rain_time = rain_for(pinned)
			next = pinned
		_:
			var top := rain_for(Stage.CITY) + STAGE_SECONDS
			if raining:
				rain_time = minf(rain_time + dt, top)
			else:
				rain_time = maxf(rain_time - dt * DRAIN_RATE, 0.0)
			next = stage_for(rain_time)
	if next != stage:
		var rising := next > stage
		stage = next
		stage_changed.emit(int(stage), rising)
	var target := LEVELS[stage]
	level = move_toward(level, target, (RISE_SPEED if target > level else FALL_SPEED) * dt)


## Water in a subway now, metres (0 … SUBWAY_FULL).
func subway_depth() -> float:
	var t := inverse_lerp(LEVELS[Stage.HEAVY_RAIN], LEVELS[Stage.SUBWAYS], level)
	return clampf(t, 0.0, 1.0) * SUBWAY_FULL


## True while there is any water to draw.
func wet() -> bool:
	return level > LEVELS[Stage.HEAVY_RAIN] + 0.001


## The pause menu's press: Off → With the rain → Stage 2 … 5 → Off.
func next_setting() -> void:
	match mode:
		Mode.OFF:
			mode = Mode.RAIN
		Mode.RAIN:
			mode = Mode.PINNED
			pinned = Stage.SUBWAYS
		_:
			if pinned < Stage.CITY:
				pinned = (int(pinned) + 1) as Stage
			else:
				mode = Mode.OFF


## The setting as saved: "off", "rain" or "stage:N".
func setting() -> String:
	match mode:
		Mode.OFF:
			return "off"
		Mode.PINNED:
			return "stage:%d" % int(pinned)
	return "rain"


func set_setting(value: String) -> void:
	mode = Mode.RAIN
	if value == "off":
		mode = Mode.OFF
	elif value.begins_with("stage:"):
		var n := clampi(value.substr(6).to_int(), Stage.HEAVY_RAIN, Stage.CITY)
		mode = Mode.PINNED
		pinned = n as Stage
