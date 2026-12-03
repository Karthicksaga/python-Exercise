class_name ControlsLayout
extends RefCounted
## Where every touch control sits (decision G-177): one pure function per control set, from the
## play area's size in UI units (the 915x412 base scales with the screen) and the settings.
## The right-handed layout is computed; the left-handed one is its exact mirror
## (`x' = width - x - w`), so nothing is laid out twice and a test can compare them. Rects are in
## the play area's own coordinates (inside the safe area). Sizes are the 915x412 dp values;
## the button-size setting scales them, never under `MIN_TARGET`.
##
## New schemes or combat buttons are added here: a new key in the dictionaries below and a
## button node in the controls that reads it.

const MIN_TARGET := 48.0

## On foot.
## Hit-area sizes: the glass circle drawn inside is about 80 % of these (G-290), so a button is
## smaller to the eye than before and still at least 48 dp to the thumb.
const ACTION_SIZE := 100.0
const JUMP_SIZE := 70.0
const RUN_SIZE := 70.0
## The fight's buttons (G-414): HIT on the thumb's arc left of ACTION, FIRE above it (only with a
## loaded gun), the weapon pill left of FIRE (only with more than one gun).
const HIT_SIZE := 70.0
const FIRE_SIZE := 64.0
const WEAPON_SIZE := 56.0
const FOOT_RIGHT := 20.0
const FOOT_BOTTOM := 36.0
const FOOT_GAP := 10.0
## Share of the width, from the stick's side, where a touch takes the stick (the rest looks).
const MOVE_SHARE := 0.45
const STICK_RADIUS := 56.0
const STICK_REST := 28.0

## Driving (G-575, the prototype's dashboard cluster, in UI units at the 915x412 base): GAS is a
## tall pedal where the thumb rests, BRAKE a wider one beside it, the gear pill D/R above BRAKE,
## HORN straight above GAS, a small HANDBRAKE left of BRAKE.
const GAS_SIZE := Vector2(80, 140)
const BRAKE_SIZE := Vector2(96, 96)
const HORN_SIZE := 56.0
const HANDBRAKE_SIZE := 54.0
## The gear pill is as wide as BRAKE; its height is the 48 dp minimum.
const GEAR_HEIGHT := 48.0
## GET OUT, a labelled pill in the top-right row beside PAUSE (G-494; it was a 48 round X).
const EXIT_SIZE := Vector2(104, 48)
const DRIVE_RIGHT := 16.0
## Room under the pedals for BRAKE's "hold to reverse" line, clear of the map credit.
const DRIVE_BOTTOM := 36.0
const DRIVE_GAP := 12.0
## The thumb's space round the pedals (the prototype's 0.9em gutter).
const PEDAL_GAP := 11.5
const READOUT_SIZE := Vector2(180, 40)
## Share of the width, from the steering side, where a touch steers.
const STEER_SHARE := 0.5
## The steering ring at rest (the prototype's 13em ring, 166 across).
const STEER_REST_SIZE := 166.0
const STEER_REST_LEFT := 20.0
## The arrow steering scheme (G-607, the prototype's 6.6em x 7em arrows): two tall buttons on the
## steering side, outer and inner, where the thumb rests.
const ARROW_SIZE := Vector2(88, 104)
const ARROW_GAP := 12.0
## CAMERA (G-605): a round button under GET OUT, in the top-right row that never mirrors; 56
## across so its word fits in Tamil too.
const CAMERA_SIZE := 56.0
## LOOK (the owner's bug report, 1 Dec 2026: no touch way to hold LOOK BACK): a round button the
## same size as CAMERA, stacked under it in the same never-mirrored column.
const LOOK_SIZE := 56.0


static func _px(v: float, k: float) -> float:
	return maxf(MIN_TARGET, v * k)


static func _mirror(r: Rect2, width: float) -> Rect2:
	return Rect2(width - r.position.x - r.size.x, r.position.y, r.size.x, r.size.y)


static func _handed(rects: Dictionary, area: Vector2, s: ControlSettings) -> Dictionary:
	if not s.left_handed:
		return rects
	var out := {}
	for key: Variant in rects:
		out[key] = _mirror(rects[key] as Rect2, area.x)
	return out


## On foot. Keys: &"action", &"jump", &"run" (the toggle-run button, only shown when the setting
## is on), &"hit", &"fire", &"weapon" (the fight's buttons), &"stick" (the stick's ring at rest), &"move_zone", &"look_zone".
static func foot(area: Vector2, s: ControlSettings) -> Dictionary:
	var k := s.button_scale()
	var a := _px(ACTION_SIZE, k)
	var j := _px(JUMP_SIZE, k)
	var r := _px(RUN_SIZE, k)
	var action := Rect2(area.x - FOOT_RIGHT - a, area.y - FOOT_BOTTOM - a, a, a)
	var jump := Rect2(action.position.x + (a - j) * 0.5, action.position.y - FOOT_GAP - j, j, j)
	var hs := _px(HIT_SIZE, k)
	var fs := _px(FIRE_SIZE, k)
	var ws := _px(WEAPON_SIZE, k)
	var hit := Rect2(action.position.x - FOOT_GAP - hs, area.y - FOOT_BOTTOM - hs, hs, hs)
	var fire := Rect2(hit.position.x + (hs - fs) * 0.5, hit.position.y - FOOT_GAP - fs, fs, fs)
	var weapon := Rect2(fire.position.x - FOOT_GAP - ws, fire.position.y + (fs - ws) * 0.5, ws, ws)
	# The toggle-run button sits on the thumb's arc, left of HIT.
	var run := Rect2(hit.position.x - FOOT_GAP - r, area.y - FOOT_BOTTOM - r, r, r)
	var ring := Vector2.ONE * STICK_RADIUS * 2.0
	var rects := {
		&"action": action,
		&"jump": jump,
		&"run": run,
		&"hit": hit,
		&"fire": fire,
		&"weapon": weapon,
		&"stick": Rect2(Vector2(STICK_REST, area.y - STICK_REST - ring.y), ring),
		&"move_zone": Rect2(0.0, 0.0, area.x * MOVE_SHARE, area.y),
		&"look_zone": Rect2(area.x * MOVE_SHARE, 0.0, area.x * (1.0 - MOVE_SHARE), area.y),
	}
	return _handed(rects, area, s)


## Driving, scheme A (wheel). Keys: &"gas", &"brake", &"horn", &"gear" (the D/R pill),
## &"handbrake", &"exit", &"readout", &"steer_zone" (a touch there steers), &"steer_rest" (the
## ring's place when idle).
static func driving(area: Vector2, s: ControlSettings) -> Dictionary:
	var k := s.button_scale()
	var gas_size := Vector2(_px(GAS_SIZE.x, k), _px(GAS_SIZE.y, k))
	var brake_size := Vector2(_px(BRAKE_SIZE.x, k), _px(BRAKE_SIZE.y, k))
	var horn := _px(HORN_SIZE, k)
	var hand := _px(HANDBRAKE_SIZE, k)
	var gear_h := _px(GEAR_HEIGHT, k)
	var gas := Rect2(area.x - DRIVE_RIGHT - gas_size.x, area.y - DRIVE_BOTTOM - gas_size.y, gas_size.x, gas_size.y)
	var brake := Rect2(gas.position.x - PEDAL_GAP - brake_size.x, area.y - DRIVE_BOTTOM - brake_size.y, brake_size.x, brake_size.y)
	var gear := Rect2(brake.position.x, brake.position.y - PEDAL_GAP - gear_h, brake_size.x, gear_h)
	# HORN straight above GAS, centred on it.
	var horn_rect := Rect2(gas.get_center().x - horn * 0.5, gas.position.y - PEDAL_GAP - horn, horn, horn)
	var hand_rect := Rect2(brake.position.x - PEDAL_GAP - hand, area.y - DRIVE_BOTTOM - hand, hand, hand)
	var exit_rect := Rect2(area.x - EXIT_SIZE.x, 0.0, EXIT_SIZE.x, maxf(EXIT_SIZE.y, MIN_TARGET))
	var rects := {
		&"gas": gas,
		&"brake": brake,
		&"horn": horn_rect,
		&"gear": gear,
		&"handbrake": hand_rect,
		&"exit": exit_rect,
		&"readout": Rect2((area.x - READOUT_SIZE.x) * 0.5, area.y - READOUT_SIZE.y, READOUT_SIZE.x, READOUT_SIZE.y),
		&"steer_zone": Rect2(0.0, 0.0, area.x * STEER_SHARE, area.y),
		&"steer_rest": Rect2(STEER_REST_LEFT, area.y - STEER_REST_SIZE - 10.0, STEER_REST_SIZE, STEER_REST_SIZE),
	}
	if s.scheme == ControlSettings.SCHEME_ARROWS:
		var arrow := Vector2(_px(ARROW_SIZE.x, k), _px(ARROW_SIZE.y, k))
		var outer := Rect2(STEER_REST_LEFT, area.y - DRIVE_BOTTOM - arrow.y, arrow.x, arrow.y)
		rects[&"steer_a"] = outer
		rects[&"steer_b"] = Rect2(outer.end.x + ARROW_GAP, outer.position.y, arrow.x, arrow.y)
	# The readout is centred already; mirroring keeps it so. GET OUT stays in the top-right row
	# with PAUSE and JOBS, which never mirror: mirrored, it sat on the mission column (G-494).
	var out := _handed(rects, area, s)
	out[&"exit"] = exit_rect
	return out


## CAMERA while driving (G-605): under GET OUT at the right edge, never mirrored (the top-right row
## of GET OUT, PAUSE and JOBS stays put for either hand, G-494).
## With Large buttons on a short screen HORN reaches up under it: CAMERA then steps left of HORN.
static func camera(area: Vector2, s: ControlSettings) -> Rect2:
	var r := Rect2(area.x - CAMERA_SIZE, maxf(EXIT_SIZE.y, MIN_TARGET) + 8.0, CAMERA_SIZE, CAMERA_SIZE)
	var horn: Rect2 = driving(area, s)[&"horn"]
	if r.grow(4.0).intersects(horn.grow(4.0)):
		r.position.x = horn.position.x - 8.0 - CAMERA_SIZE
	return r


## LOOK while driving: held to glance back, directly under CAMERA at the same right edge (never
## mirrored, same column). Steps left of HORN too on a short screen, same rule as CAMERA.
static func look(area: Vector2, s: ControlSettings) -> Rect2:
	var cam := camera(area, s)
	var r := Rect2(area.x - LOOK_SIZE, cam.end.y + 8.0, LOOK_SIZE, LOOK_SIZE)
	var horn: Rect2 = driving(area, s)[&"horn"]
	if r.grow(4.0).intersects(horn.grow(4.0)):
		r.position.x = horn.position.x - 8.0 - LOOK_SIZE
	return r


## Only the touchable buttons of a layout (not zones, ring or readout), for tests and hit checks.
static func buttons_of(rects: Dictionary) -> Dictionary:
	var out := {}
	for key: Variant in rects:
		if key in [&"action", &"jump", &"run", &"hit", &"fire", &"weapon", &"gas", &"brake", &"horn", &"gear", &"handbrake", &"exit", &"steer_a", &"steer_b"]:
			out[key] = rects[key]
	return out
