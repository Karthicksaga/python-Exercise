extends "res://tests/unit/rules/combat_helpers.gd"
## Bodies in a street fight (the owner's play test of 17 Dec 2026: "police fighting: still I see some
## collisions"). A scripted fight between parked vehicles and a wall: a bare-handed player who keeps
## punching, police officers out of their car and a street crew. Measured every step, on the rules'
## own positions (the fighters are drawn where these are): a fighter's body (`BODY_ROOM` round its
## centre) inside a vehicle or a wall, two fighters inside each other (`BODY_GAP` centre to centre),
## a fighter inside the player. The world is rectangles with the same three questions the game asks
## Jolt (`CombatWorld`), answered exactly here.

## A person's body round the centre, metres (shoulders about 0.45 m across).
const BODY_ROOM := 0.25
const BODY_GAP := 0.5

## [centre x, centre z, half x, half z] axis-aligned boxes: two parked cars, a police car, a wall.
var _boxes: Array[Rect2] = []


func _box(cx: float, cz: float, hx: float, hz: float) -> void:
	_boxes.append(Rect2(cx - hx, cz - hz, hx * 2.0, hz * 2.0))


## Distance along a ray from (x, z) in unit direction (dx, dz) to the first box, or null within `m`.
## A ray starting inside a box meets it at once (as the game's chest-height ray does not: Jolt only
## reports the far side; the rules must keep bodies out of boxes in the first place).
func _cast(x: float, z: float, dx: float, dz: float, m: float) -> Variant:
	var best := INF
	for r in _boxes:
		var t0 := -INF
		var t1 := INF
		var o := [x, z]
		var d := [dx, dz]
		var lo := [r.position.x, r.position.y]
		var hi := [r.end.x, r.end.y]
		var miss := false
		for a in 2:
			var oa: float = o[a]
			var da: float = d[a]
			if absf(da) < 1e-9:
				if oa < float(lo[a]) or oa > float(hi[a]):
					miss = true
				continue
			var ta := (float(lo[a]) - oa) / da
			var tb := (float(hi[a]) - oa) / da
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		if miss or t0 > t1 or t1 < 0.0:
			continue
		# Starting inside: the game's ray reports nothing (it leaves through the far face, not counted).
		if t0 < 0.0:
			continue
		best = minf(best, t0)
	return best if best <= m else null


func _world() -> CombatWorld:
	return CombatWorld.make(
		func(ax: float, az: float, bx: float, bz: float) -> bool:
			var d := Vector2(bx - ax, bz - az)
			var l := d.length()
			return l < 0.01 or _cast(ax, az, d.x / l, d.y / l, l) == null,
		func(x: float, z: float, dx: float, dz: float, m: float) -> Variant: return _cast(x, z, dx, dz, m),
		func(x: float, z: float, dx: float, dz: float, m: float) -> Variant: return _cast(x, z, dx, dz, m))


## How deep a body at (x, z) is in the nearest box: > 0 when its BODY_ROOM overlaps one.
func _in_solid(x: float, z: float) -> float:
	var worst := 0.0
	for r in _boxes:
		var cx := clampf(x, r.position.x, r.end.x)
		var cz := clampf(z, r.position.y, r.end.y)
		var d := Vector2(x - cx, z - cz).length()
		var inside := x > r.position.x and x < r.end.x and z > r.position.y and z < r.end.y
		var depth := BODY_ROOM + (minf(minf(x - r.position.x, r.end.x - x), minf(z - r.position.y, r.end.y - z)) if inside else -d)
		worst = maxf(worst, depth)
	return worst


## Runs `seconds` of the fight; the player at `path` (a function of time -> Vector2), punching every
## `punch_every` s. Returns {solid, bodies, player, frames}: enemy-frames with a body in a box, pairs
## inside each other, fighters inside the player.
func _fight(combat: Combat, seconds: float, path: Callable, punch_every: float) -> Dictionary:
	var counts := {"solid": 0, "bodies": 0, "player": 0, "frames": 0, "deepest": 0.0}
	var p := player()
	var t := 0.0
	var next_punch := 0.0
	while t < seconds:
		var at: Vector2 = path.call(t)
		p.x = at.x
		p.z = at.y
		var events: Array[Dictionary] = []
		if t >= next_punch:
			next_punch = t + punch_every
			combat.punch(p, events)
		combat.update(1.0 / 60.0, p)
		combat.health = Combat.PLAYER_MAX_HEALTH
		t += 1.0 / 60.0
		var standing: Array[Combat.Enemy] = []
		for e in combat.enemies:
			if e.health > 0.0 and e.floored <= 0.0:
				standing.append(e)
		for i in standing.size():
			var e := standing[i]
			counts["frames"] = int(counts["frames"]) + 1
			var depth := _in_solid(e.x, e.z)
			if depth > 0.02:
				counts["solid"] = int(counts["solid"]) + 1
				counts["deepest"] = maxf(float(counts["deepest"]), depth)
			if Vector2(e.x - p.x, e.z - p.z).length() < BODY_GAP:
				counts["player"] = int(counts["player"]) + 1
			for j in range(i + 1, standing.size()):
				var o := standing[j]
				if Vector2(e.x - o.x, e.z - o.z).length() < BODY_GAP:
					counts["bodies"] = int(counts["bodies"]) + 1
	return counts


func _street() -> void:
	_boxes.clear()
	# A parked car along the kerb just left of the player, a second one ahead of it, the police car
	# stopped across behind, a compound wall on the right.
	_box(-1.9, 0.0, 0.9, 2.2)
	_box(-1.9, -5.6, 0.9, 2.2)
	_box(1.0, 5.0, 2.2, 0.95)
	_box(4.2, 0.0, 0.15, 12.0)


func _report(label: String, c: Dictionary) -> void:
	var n := maxf(1.0, float(c["frames"]))
	print("[bodies] %s: in a vehicle or wall %d of %d fighter-steps (%.1f %%, deepest %.2f m), inside each other %d, inside the player %d" % [
		label, c["solid"], c["frames"], 100.0 * float(c["solid"]) / n, c["deepest"], c["bodies"], c["player"]])


func test_police_on_foot_keep_out_of_cars_walls_and_each_other() -> bool:
	_street()
	var combat := Combat.new(_world(), SeededRandom.new(77))
	# Out of the police car behind the player (as `PoliceWiring._deploy` puts them, a side each).
	combat.spawn_group("police:1", [spot(-0.6, 6.6, false, 100.0), spot(2.6, 6.6, false, 100.0), spot(1.0, 8.8, false, 100.0)])
	for e in combat.enemies:
		e.alerted = true
		e.surround = true
		e.style = Melee.style_of(e.id)
	var still := _fight(combat, 20.0, func(_t: float) -> Vector2: return Vector2(0.2, 0.5), 0.7)
	_report("police, player still between car and wall", still)
	# The player walks along the parked cars, the officers after him.
	var walking := _fight(combat, 20.0, func(t: float) -> Vector2: return Vector2(-0.3 + 0.4 * sin(t * 0.5), 2.0 - 7.0 * absf(sin(t * 0.15))), 0.9)
	_report("police, player walking along the cars", walking)
	ok(int(still["solid"]) == 0 and int(walking["solid"]) == 0, "no officer's body in a vehicle or the wall (%d, %d)" % [still["solid"], walking["solid"]])
	ok(int(still["bodies"]) == 0 and int(walking["bodies"]) == 0, "no two officers inside each other (%d, %d)" % [still["bodies"], walking["bodies"]])
	ok(int(still["player"]) == 0 and int(walking["player"]) == 0, "no officer inside the player (%d, %d)" % [still["player"], walking["player"]])
	return true


func test_a_crew_and_the_police_together_keep_their_bodies_apart() -> bool:
	_street()
	var combat := Combat.new(_world(), SeededRandom.new(5))
	combat.spawn_group("crew", [spot(1.5, -3.0, false), spot(2.5, -2.0, false), spot(0.0, -4.0, false), spot(-0.4, -2.4, false)])
	combat.spawn_group("police:2", [spot(-0.6, 6.6, false, 100.0), spot(2.6, 6.6, false, 100.0)])
	for e in combat.enemies:
		e.alerted = true
		e.surround = true
	var c := _fight(combat, 25.0, func(t: float) -> Vector2: return Vector2(0.6 + 0.5 * sin(t * 0.7), 0.5 * cos(t * 0.4)), 0.6)
	_report("crew and police, player between car and wall", c)
	ok(int(c["solid"]) == 0, "no fighter's body in a vehicle or the wall (%d)" % c["solid"])
	ok(int(c["bodies"]) == 0, "no two fighters inside each other (%d)" % c["bodies"])
	ok(int(c["player"]) == 0, "no fighter inside the player (%d)" % c["player"])
	return true
