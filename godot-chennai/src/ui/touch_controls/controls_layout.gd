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
## CAMERA (G-605): a round button in the top-right corner cluster that never mirrors; 56
## across so its word fits in Tamil too.
const CAMERA_SIZE := 56.0
## LOOK (the owner's bug report, 1 Dec 2026: no touch way to hold LOOK BACK): a round button the
## same size as CAMERA, in the same never-mirrored cluster.
const LOOK_SIZE := 56.0

## The top-right corner cluster (G-1270, the owner's report of 6 Dec 2026: "PAUSE in the middle,
## the MAP also in the middle"): PAUSE in the very corner of the safe area, the minimap plate as
## near to it as fits, then GET OUT, CAMERA, LOOK and JOBS packed towards the corner. In the HUD's
## coordinates: the safe area minus `HUD_GUTTER` (`PauseMenu`, `DrivingControls` and `MissionHud`
## all use it); `TouchControls` keeps its own `TOUCH_GUTTER`.
const HUD_GUTTER := 16.0
const TOUCH_GUTTER := 12.0
const PAUSE_SIZE := 48.0
const JOBS_SIZE := Vector2(72, 48)
## Everything in the cluster is at least this far apart (the 8 dp rule).
const CLUSTER_GAP := 8.0
## Left of this x (HUD coordinates) is the mission column (330 wide) and its gap.
const COLUMN_ROOM := 342.0
## Plate sizes tried at each spot, biggest first; under the smallest the minimap is hidden.
const MAP_PLATES: Array[float] = [136.0, 128.0, 120.0, 116.0, 112.0, 104.0, 100.0, 96.0, 92.0, 88.0, 84.0]
## The turn strip's room under the plate (`Minimap.STRIP_GAP + STRIP_HEIGHT`), kept free always so
## the plate does not change size when a route is set.
const MAP_STRIP := 64.0


static func _px(v: float, k: float) -> float:
	return maxf(MIN_TARGET, v * k)


static func _mirror(r: Rect2, width: float) -> Rect2:
	return Rect2(width - r.position.x - r.size.x, r.position.y, r.size.x, r.size.y)


static func _handed(rects: Dictionary, area: Vector2, left: bool) -> Dictionary:
	if not left:
		return rects
	var out := {}
	for key: Variant in rects:
		out[key] = _mirror(rects[key] as Rect2, area.x)
	return out


## On foot. Keys: &"action", &"jump", &"run" (the toggle-run button, only shown when the setting
## is on), &"hit", &"fire", &"weapon" (the fight's buttons), &"stick" (the stick's ring at rest), &"move_zone", &"look_zone".
static func foot(area: Vector2, s: ControlSettings) -> Dictionary:
	return _foot(area, s, s.left_handed)


static func _foot(area: Vector2, s: ControlSettings, left: bool) -> Dictionary:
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
	return _handed(rects, area, left)


## Driving, scheme A (wheel). Keys: &"gas", &"brake", &"horn", &"gear" (the D/R pill),
## &"handbrake", &"exit", &"readout", &"steer_zone" (a touch there steers), &"steer_rest" (the
## ring's place when idle). GET OUT comes from the corner cluster (`corner`, G-1270): it never
## mirrors (G-494) and sits the same for either hand.
static func driving(area: Vector2, s: ControlSettings) -> Dictionary:
	var out := _drive(area, s, s.left_handed)
	out[&"exit"] = corner(area, s, true)[&"exit"]
	return out


static func _drive(area: Vector2, s: ControlSettings, left: bool) -> Dictionary:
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
	var rects := {
		&"gas": gas,
		&"brake": brake,
		&"horn": horn_rect,
		&"gear": gear,
		&"handbrake": hand_rect,
		&"readout": Rect2((area.x - READOUT_SIZE.x) * 0.5, area.y - READOUT_SIZE.y, READOUT_SIZE.x, READOUT_SIZE.y),
		&"steer_zone": Rect2(0.0, 0.0, area.x * STEER_SHARE, area.y),
		&"steer_rest": Rect2(STEER_REST_LEFT, area.y - STEER_REST_SIZE - 10.0, STEER_REST_SIZE, STEER_REST_SIZE),
	}
	if s.scheme == ControlSettings.SCHEME_ARROWS:
		var arrow := Vector2(_px(ARROW_SIZE.x, k), _px(ARROW_SIZE.y, k))
		var outer := Rect2(STEER_REST_LEFT, area.y - DRIVE_BOTTOM - arrow.y, arrow.x, arrow.y)
		rects[&"steer_a"] = outer
		rects[&"steer_b"] = Rect2(outer.end.x + ARROW_GAP, outer.position.y, arrow.x, arrow.y)
	# The readout is centred already; mirroring keeps it so. GET OUT is not here: it is in the
	# corner cluster, which never mirrors (mirrored, it sat on the mission column, G-494).
	return _handed(rects, area, left)


## CAMERA while driving (G-605): in the corner cluster (`corner`), never mirrored.
static func camera(area: Vector2, s: ControlSettings) -> Rect2:
	return corner(area, s, true)[&"camera"]


## LOOK while driving: held to glance back, in the corner cluster (`corner`), never mirrored.
static func look(area: Vector2, s: ControlSettings) -> Rect2:
	return corner(area, s, true)[&"look"]


## The top-right corner cluster (G-1270), in the HUD's coordinates (`area` = the safe area minus
## `HUD_GUTTER`, the same area `driving` takes). Keys: &"pause" (always the very corner), &"map"
## (the minimap plate; an empty Rect2 when no plate of at least the smallest size fits) and
## &"map_room" (plate and turn strip), &"jobs"; driving also &"exit", &"camera", &"look".
##
## One rule, so nothing lands "in the middle" by accident: PAUSE takes the corner; the plate takes
## the spot nearest the corner (rightmost) where any size fits, as big as fits there; then each
## button in turn takes the rightmost spot left free, the highest first. A spot is clear of every
## button of the control set for EITHER hand (so the cluster is the same left- or right-handed,
## like G-494's row), of what is already placed (8 apart) and of the mission column.
## `jobs_width`: JOBS's real width (a longer Tamil word makes it wider than `JOBS_SIZE`).
static func corner(area: Vector2, s: ControlSettings, is_driving: bool, jobs_width: float = JOBS_SIZE.x) -> Dictionary:
	var blocked: Array[Rect2] = []
	for left: bool in [false, true]:
		var set_rects: Dictionary
		if is_driving:
			set_rects = _drive(area, s, left)
		else:
			# The touch controls lay out inside their own (smaller) gutter: into HUD coordinates.
			var d := HUD_GUTTER - TOUCH_GUTTER
			set_rects = _foot(area + Vector2.ONE * d * 2.0, s, left)
			for key: Variant in set_rects:
				var r: Rect2 = set_rects[key]
				set_rects[key] = Rect2(r.position - Vector2.ONE * d, r.size)
		for key: Variant in buttons_of(set_rects):
			blocked.append(set_rects[key] as Rect2)
		if is_driving:
			blocked.append(set_rects[&"readout"] as Rect2)
	var out := {}
	var pause := Rect2(area.x - PAUSE_SIZE, 0.0, PAUSE_SIZE, PAUSE_SIZE)
	out[&"pause"] = pause
	var placed: Array[Rect2] = [pause]
	var map := _place_map(area, blocked, placed)
	out[&"map"] = map
	out[&"map_room"] = Rect2(map.position, map.size + Vector2(0.0, MAP_STRIP)) if map.has_area() else Rect2()
	if map.has_area():
		placed.append(out[&"map_room"] as Rect2)
	var jobs := Vector2(maxf(JOBS_SIZE.x, jobs_width), JOBS_SIZE.y)
	var items: Array[Array] = [[&"jobs", jobs]]
	if is_driving:
		items = [[&"exit", Vector2(EXIT_SIZE.x, maxf(EXIT_SIZE.y, MIN_TARGET))], [&"camera", Vector2.ONE * CAMERA_SIZE], [&"look", Vector2.ONE * LOOK_SIZE], [&"jobs", jobs]]
	var band: float = (out[&"map_room"] as Rect2).end.y if map.has_area() else area.y * 0.5
	for item: Array in items:
		var r := _pack(area, item[1] as Vector2, blocked, placed, band)
		out[item[0]] = r
		if r.has_area():
			placed.append(r)
	return out


static func _clear(r: Rect2, area: Vector2, blocked: Array[Rect2], placed: Array[Rect2]) -> bool:
	if r.position.x < COLUMN_ROOM or r.position.y < 0.0 or r.end.x > area.x + 0.01 or r.end.y > area.y + 0.01:
		return false
	var g := CLUSTER_GAP * 0.5
	for b in blocked:
		if r.grow(g).intersects(b.grow(g)):
			return false
	for p in placed:
		if r.grow(g).intersects(p.grow(g)):
			return false
	return true


## Right edges worth trying, nearest the corner first: the screen's edge and 8 left of everything
## already placed or in the way.
static func _rights(area: Vector2, blocked: Array[Rect2], placed: Array[Rect2]) -> Array[float]:
	var out: Array[float] = [area.x]
	for r in blocked:
		out.append(r.position.x - CLUSTER_GAP)
	for r in placed:
		out.append(r.position.x - CLUSTER_GAP)
	out.sort()
	out.reverse()
	return out


static func _place_map(area: Vector2, blocked: Array[Rect2], placed: Array[Rect2]) -> Rect2:
	for right in _rights(area, blocked, placed):
		for plate in MAP_PLATES:
			var rect := Rect2(right - plate, 0.0, plate, plate)
			if _clear(Rect2(rect.position, rect.size + Vector2(0.0, MAP_STRIP)), area, blocked, placed):
				return rect
	return Rect2()


static func _pack(area: Vector2, size: Vector2, blocked: Array[Rect2], placed: Array[Rect2], band: float) -> Rect2:
	var tops: Array[float] = [0.0]
	for p in placed:
		tops.append(p.end.y + CLUSTER_GAP)
	tops.sort()
	# First within the cluster's band (no lower than the plate and its strip, or the top half), so a
	# button never ends up floating between the strip and the pedals; only then anywhere free.
	for limit: float in [band, area.y]:
		for right in _rights(area, blocked, placed):
			for top in tops:
				var rect := Rect2(right - size.x, top, size.x, size.y)
				if rect.end.y <= limit + 0.01 and _clear(rect, area, blocked, placed):
					return rect
	return Rect2()


## Only the touchable buttons of a layout (not zones, ring or readout), for tests and hit checks.
static func buttons_of(rects: Dictionary) -> Dictionary:
	var out := {}
	for key: Variant in rects:
		if key in [&"action", &"jump", &"run", &"hit", &"fire", &"weapon", &"gas", &"brake", &"horn", &"gear", &"handbrake", &"exit", &"steer_a", &"steer_b"]:
			out[key] = rects[key]
	return out
