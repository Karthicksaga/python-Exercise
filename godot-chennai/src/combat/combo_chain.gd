## The player's close-combat chain (decision G-950): which blow the next HIT throws. Five blows
## kept going by pressing HIT within `Melee.COMBAT_FEEL["combo_window"]` of the last: jab, cross,
## hook, uppercut, and a front kick that finishes the chain (`finisher`: it knocks a standing enemy
## off their feet). A pause starts again at the jab; HIT pressed while running opens with the cross
## (a lunge); right after a dodge or a parried blow (`counter`) the next HIT is the riposte
## uppercut. KICK alternates the low and the front kick and ends the chain. Pure logic: the wiring
## asks for the move when a swing starts; the rules get the same move when it lands.
class_name ComboChain
extends RefCounted

## Seconds since the last blow (the window is the rules' `combo_window`).
var since := 99.0
## Index into `Melee.CHAIN` of the next blow while the chain is alive.
var step := 0
## The last blow chosen ("" none yet).
var last := ""
## True when the last blow chosen ends the chain (the finisher).
var finisher := false
var _last_kick := "low_kick"


func advance(dt: float) -> void:
	since += dt


## The next blow for HIT. `running`: the player is moving at a run (opens on the cross);
## `counter`: a counter window is open (the riposte uppercut; the chain's count is kept).
func next_hit(running: bool = false, counter: bool = false) -> String:
	var chain: Array = Melee.CHAIN
	if since > float(Melee.COMBAT_FEEL["combo_window"]):
		step = 1 if running else 0
	finisher = false
	var move: String
	if counter:
		move = "uppercut"
	else:
		move = str(chain[step])
		finisher = step == chain.size() - 1
		step = 0 if finisher else step + 1
	since = 0.0
	last = move
	return move


## The next kick for KICK (alternating), which ends the chain.
func next_kick() -> String:
	_last_kick = "front_kick" if _last_kick == "low_kick" else "low_kick"
	step = 0
	since = 0.0
	finisher = false
	last = _last_kick
	return _last_kick


## Forget the chain (knocked down, into a vehicle).
func reset() -> void:
	step = 0
	since = 99.0
	last = ""
	finisher = false
