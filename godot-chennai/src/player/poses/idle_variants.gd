class_name IdleVariants
extends RefCounted
## When a person standing still does something other than the plain idle (decision G-960): look
## round, shift their weight, stretch, or take the phone out after a long wait. Pure timing, no
## nodes: `step` in game time says which variant plays and how strongly (`amount`, faded in and
## out); `HumanFigure` draws it (`BodyPosture`, the `phone` upper-body clip). The random source is
## seeded, so a test and a replay see the same sequence.
##
## Numbers are game-design estimates judged by eye: nobody fidgets in the first seconds of a stop,
## variants come every few seconds after that, never the same one twice running, and the phone only
## after a long wait.

const NONE := &""
const LOOK := &"look_around"
const SHIFT := &"weight_shift"
const STRETCH := &"stretch"
const PHONE := &"phone"
const ALL: Array[StringName] = [LOOK, SHIFT, STRETCH, PHONE]
## Seconds standing before the first variant may start (min, max).
const FIRST_AFTER := Vector2(3.5, 6.0)
## Seconds of plain idle between two variants (min, max).
const BETWEEN := Vector2(3.0, 7.0)
## How long each variant lasts (min, max seconds).
const LENGTH := {LOOK: Vector2(3.0, 4.5), SHIFT: Vector2(2.6, 4.0), STRETCH: Vector2(2.4, 3.0), PHONE: Vector2(8.0, 13.0)}
## How often each is chosen among those allowed (relative).
const WEIGHT := {LOOK: 4.0, SHIFT: 4.0, STRETCH: 1.5, PHONE: 2.0}
## The phone comes out only after this long standing.
const PHONE_AFTER := 16.0
## Fade in and out, seconds; a variant interrupted (the person moves) fades this fast.
const FADE := 0.5
const CUT_FADE := 0.15

## The variant playing (NONE between variants) and seconds into it.
var variant: StringName = NONE
var time: float = 0.0
## Its length, seconds.
var length: float = 0.0
## Seconds standing since the person last moved.
var standing: float = 0.0
## Variants started since creation (tests).
var started: int = 0
## Variants started, by kind (tests).
var counts: Dictionary[StringName, int] = {LOOK: 0, SHIFT: 0, STRETCH: 0, PHONE: 0}
var _wait: float = 0.0
var _last: StringName = NONE
var _cut: float = 0.0
var _was_idle: bool = true
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## False: the phone is never chosen (someone without the clip, or a gameplay system holds the hands).
var phone_allowed: bool = true


func _init(seed_value: int = 1) -> void:
	_rng.seed = seed_value
	_wait = _rng.randf_range(FIRST_AFTER.x, FIRST_AFTER.y)


## One step of `dt` game seconds; `idle`: standing still and free (no action, seat or carry).
func step(dt: float, idle: bool) -> void:
	if not idle:
		standing = 0.0
		if variant != NONE and _cut <= 0.0:
			# Cut short: fade out from wherever the envelope is.
			_cut = maxf(0.0001, CUT_FADE * amount())
		if _cut > 0.0:
			_cut -= dt
			if _cut <= 0.0:
				_end()
		if _was_idle:
			# A new stop starts the count again: no fidgeting in its first seconds.
			_wait = _rng.randf_range(FIRST_AFTER.x, FIRST_AFTER.y)
		_was_idle = false
		return
	if not _was_idle:
		_wait = maxf(_wait, FIRST_AFTER.x)
	_was_idle = true
	standing += dt
	if _cut > 0.0:
		_cut -= dt
		if _cut <= 0.0:
			_end()
		return
	if variant != NONE:
		time += dt
		if time >= length:
			_end()
		return
	_wait -= dt
	if _wait <= 0.0:
		_begin(_pick())


## Starts variant `v` now (review shots and tests; the game picks its own).
func force(v: StringName) -> void:
	if ALL.has(v):
		_cut = 0.0
		_begin(v)


## How strongly the variant shows now, 0..1 (faded in and out).
func amount() -> float:
	if variant == NONE:
		return 0.0
	var a := minf(smoothstep(0.0, FADE, time), smoothstep(0.0, FADE, length - time))
	if _cut > 0.0:
		a = minf(a, _cut / CUT_FADE)
	return clampf(a, 0.0, 1.0)


## Share of the variant's length gone, 0..1 (its own motion follows this).
func progress() -> float:
	return clampf(time / length, 0.0, 1.0) if length > 0.0 else 0.0


## The next variant, never the last one again; the phone only after PHONE_AFTER.
func _pick() -> StringName:
	var total := 0.0
	for v in ALL:
		if _allowed(v):
			total += float(WEIGHT[v])
	var roll := _rng.randf() * total
	for v in ALL:
		if not _allowed(v):
			continue
		roll -= float(WEIGHT[v])
		if roll <= 0.0:
			return v
	return LOOK if _last != LOOK else SHIFT


func _allowed(v: StringName) -> bool:
	if v == _last:
		return false
	if v == PHONE:
		return phone_allowed and standing >= PHONE_AFTER
	return true


func _begin(v: StringName) -> void:
	variant = v
	time = 0.0
	var span: Vector2 = LENGTH[v]
	length = _rng.randf_range(span.x, span.y)
	started += 1
	counts[v] += 1
	_last = v


func _end() -> void:
	variant = NONE
	time = 0.0
	length = 0.0
	_cut = 0.0
	_wait = _rng.randf_range(BETWEEN.x, BETWEEN.y)
