class_name HitStop
extends Node
## The hit-stop of a landed blow (decision G-1302): the whole picture holds for a moment
## (`Engine.time_scale` down to `SLOW` of what it was), then goes on. At most
## `MeleeFeel.MAX_HIT_STOP_FRAMES` drawn frames (the owner's limit, 7 Dec 2026), or the blow's own
## seconds if that is shorter, counted in real frame time so it is the same length on a 30 fps phone
## and a 60 fps desktop. Replaces the old rules-only hold (the enemies' rules skipped 3-6 physics
## frames while the player and the picture went on).
##
## Safe with the other users of the time scale (`game-feel` gotchas):
## - it puts back the scale it found, never a hard 1.0 (the SLOWMO cheat's 0.3 stays 0.3);
## - a blow landing during a stop does not start another or stretch it past the frame cap;
## - if someone else changes the scale meanwhile (the knock-out's slow motion, a cheat), theirs is
##   kept and the stop just ends;
## - leaving the tree, `release()` or the frame cap always end it; `process_mode` ALWAYS, so a pause
##   cannot strand the game slowed.
## Input pressed during the stop is kept by the swing's buffer (`SwingClock.BUFFER` 0.4 s).

## The time scale during a stop, as a share of the scale before it (near zero: a freeze).
const SLOW := 0.05

## Stops started (tests, the debug panel).
var stops: int = 0
## Frames the last stop held the picture (tests).
var last_frames: int = 0

var _active: bool = false
var _base: float = 1.0
var _set: float = 1.0
var _left: float = 0.0
var _frames: int = 0
var _fresh: bool = false


func _init() -> void:
	name = "HitStop"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Hold the picture for `seconds` of real time (capped at the frame limit). False when nothing
## started: no time, a stop already on (one per impact), or time already stopped.
func stop(seconds: float) -> bool:
	if seconds <= 0.0 or _active or Engine.time_scale <= 0.0:
		return false
	_base = Engine.time_scale
	_set = _base * SLOW
	Engine.time_scale = _set
	_active = true
	_left = seconds
	_frames = 0
	_fresh = true
	stops += 1
	set_process(true)
	return true


## Whether a stop holds the picture now.
func active() -> bool:
	return _active


## End a stop now (knocked out, busted, a test), putting back the scale it found.
func release() -> void:
	if not _active:
		return
	_active = false
	last_frames = _frames
	set_process(false)
	# Someone else changed the scale during the stop (the knock-out's slow motion, a cheat): keep theirs.
	if is_equal_approx(Engine.time_scale, _set):
		Engine.time_scale = _base


func _process(delta: float) -> void:
	if not _active:
		set_process(false)
		return
	# The frame the stop began in was timed before it: its delta says nothing about the stop.
	if _fresh:
		_fresh = false
		return
	_frames += 1
	# `_process` delta is scaled by the time scale; the real frame time is delta / scale.
	_left -= delta / maxf(Engine.time_scale, 0.0001)
	if _frames >= MeleeFeel.MAX_HIT_STOP_FRAMES or _left <= 0.0:
		release()


func _exit_tree() -> void:
	release()
