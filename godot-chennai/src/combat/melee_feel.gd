## How each of the player's blows feels when it lands (decision G-1301, the owner's "the punch is good,
## but I still need an improvement", 7 Dec 2026): the knock-back, the struck person's reaction, the
## hit-stop, the camera shake, the puff and the sound's weight, by blow. The chain climbs: a jab
## rocks, the cross rocks harder and pushes a step, the hook and uppercut stagger, a kick shoves, the
## finisher is the biggest. Pure data and small rules (no nodes); the wiring turns them into effects
## and the rules (`Combat`) use `knock_scale`.
##
## Budgets (`game-feel` tiers, `chennai-game-design` §5): hit-stop is real seconds capped at
## `MAX_HIT_STOP_FRAMES` drawn frames whatever the frame rate; trauma stays in the small-to-medium
## tiers (0.18-0.45; shake is trauma squared, so a jab barely moves the lens) and is off with reduced
## motion. Every number is a game-design estimate judged by eye, not a measurement.
class_name MeleeFeel
extends RefCounted

## The most drawn frames a hit-stop may hold the picture (the owner's limit, 7 Dec 2026).
const MAX_HIT_STOP_FRAMES := 3

## Per blow: `knock` multiplies the rules' light or heavy knock-back (`Melee.COMBAT_FEEL`); `react`
## the struck figure's reaction strength (`ActionClips.reaction_band`: under 1.3 a flinch, from 1.3 a
## stagger, from 1.55 a big hit); `hit_stop` seconds of hit-stop; `trauma` camera trauma; `fov`
## degrees of the camera's FOV kick (0 none); `puff` the hit puff's size; `weight` 0..1 the impact
## sound's weight (pitch lower and a body thud under it when heavy).
const BLOWS := {
	"jab": {"knock": 1.0, "react": 1.0, "hit_stop": 0.03, "trauma": 0.18, "fov": 0.0, "puff": 0.85, "weight": 0.2},
	"cross": {"knock": 1.8, "react": 1.35, "hit_stop": 0.045, "trauma": 0.25, "fov": 1.2, "puff": 1.1, "weight": 0.45},
	"hook": {"knock": 1.0, "react": 1.45, "hit_stop": 0.06, "trauma": 0.32, "fov": 2.4, "puff": 1.35, "weight": 0.75},
	"uppercut": {"knock": 1.1, "react": 1.5, "hit_stop": 0.065, "trauma": 0.34, "fov": 2.4, "puff": 1.4, "weight": 0.8},
	"front_kick": {"knock": 1.25, "react": 1.6, "hit_stop": 0.07, "trauma": 0.36, "fov": 2.4, "puff": 1.45, "weight": 0.9},
	"low_kick": {"knock": 2.2, "react": 1.3, "hit_stop": 0.045, "trauma": 0.24, "fov": 0.0, "puff": 1.0, "weight": 0.5},
	"bat": {"knock": 1.0, "react": 1.5, "hit_stop": 0.07, "trauma": 0.4, "fov": 2.4, "puff": 1.6, "weight": 0.85},
}
## The chain's finisher and a counter (after a dodge or a parry) on top of the blow's own feel.
const FINISHER := {"react": 1.7, "hit_stop": 0.1, "trauma": 0.42, "fov": 3.6, "puff": 1.6, "weight": 1.0}
const COUNTER := {"react": 1.6, "hit_stop": 0.08, "trauma_mult": 1.3, "fov": 3.6, "puff": 1.45, "weight": 0.9}
## A blow that lands on nobody in a fight (a pedestrian): a little less shake than on a fighter.
const CIVILIAN_TRAUMA_MULT := 0.85
## A blow taken by the player, by the enemy's move: the player's reaction strength and how hard they
## are pushed back (m/s, the body's `knock`).
const TAKEN := {
	"jab": {"react": 1.0, "push": 1.4},
	"cross": {"react": 1.1, "push": 1.6},
	"hook": {"react": 1.35, "push": 2.0},
	"front_kick": {"react": 1.5, "push": 2.6},
	"low_kick": {"react": 1.2, "push": 1.5},
	"bat": {"react": 1.45, "push": 2.2},
}


## The feel of blow `move` ("jab" … "bat"; "" or anything else is treated as a jab), with the
## finisher's or a counter's extra weight: {knock, react, hit_stop, trauma, fov, puff, weight}.
static func blow(move: String, finisher: bool = false, counter: bool = false) -> Dictionary:
	# A street prop's blow feels like itself (G-1600, `FightProps.feel`).
	var base: Dictionary = BLOWS[move] if BLOWS.has(move) else (FightProps.feel(move) if FightProps.is_prop(move) else BLOWS["jab"])
	var f: Dictionary = base.duplicate()
	if counter:
		f["react"] = maxf(float(f["react"]), float(COUNTER["react"]))
		f["hit_stop"] = maxf(float(f["hit_stop"]), float(COUNTER["hit_stop"]))
		f["trauma"] = float(f["trauma"]) * float(COUNTER["trauma_mult"])
		f["fov"] = maxf(float(f["fov"]), float(COUNTER["fov"]))
		f["puff"] = maxf(float(f["puff"]), float(COUNTER["puff"]))
		f["weight"] = maxf(float(f["weight"]), float(COUNTER["weight"]))
	if finisher:
		for key: String in FINISHER:
			f[key] = maxf(float(f[key]), float(FINISHER[key]))
	f["trauma"] = minf(float(f["trauma"]), 0.5)
	return f


## How much a blow multiplies the rules' knock-back (1 for anything not in `BLOWS`, e.g. a shot).
static func knock_scale(move: String) -> float:
	if FightProps.is_prop(move):
		return float(FightProps.feel(move)["knock"])
	return float((BLOWS[move] as Dictionary)["knock"]) if BLOWS.has(move) else 1.0


## The struck figure's reaction strength for an enemy hit: by the blow when it is one of the player's
## (a counter or the finisher at least as strong as theirs), else the old rule (heavy 1.4, light 1.0).
static func reaction_strength(move: String, heavy: bool, counter: bool, finisher: bool = false) -> float:
	if BLOWS.has(move) or FightProps.is_prop(move):
		return float(blow(move, finisher, counter)["react"])
	if counter:
		return 1.6
	return 1.4 if heavy else 1.0


## The player's reaction to an enemy's blow `move` (the bat when `bat`): {react, push}.
static func taken(move: String, bat: bool = false) -> Dictionary:
	if bat:
		return TAKEN["bat"]
	return TAKEN.get(move, TAKEN["jab"])


## Whole drawn frames a hit-stop of `seconds` holds at `fps` frames a second, capped at
## `MAX_HIT_STOP_FRAMES` (at least 1 for any stop at all). What a phone at 30 fps and a desktop at
## 60 fps show for the same blow.
static func hit_stop_frames(seconds: float, fps: float) -> int:
	if seconds <= 0.0 or fps <= 0.0:
		return 0
	return clampi(ceili(seconds * fps - 1e-6), 1, MAX_HIT_STOP_FRAMES)
