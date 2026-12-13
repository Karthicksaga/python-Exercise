extends RefCounted
## Watches the drawn people of `CityLife` round the player frame by frame (the owner's report of 11 Dec
## 2026: "the NPC position is moving … behind me, around me") and counts what a player would call
## broken: jumps, sliding (moving other than the way they face), moving on idle legs, heading snaps,
## people appearing or vanishing close in front, standing people carried off their spot, bodies inside
## each other or the player. Call `sample()` once per physics frame.

const NEAR := 15.0
const WINDOW := 12

var life: CityLife
var body: Node3D
## Camera look on the ground (unit), set by the caller.
var look := Vector2(0, -1)
var frames := 0
var person_frames := 0
var jumps := 0
var worst_jump := 0.0
var slides := 0
var idle_moves := 0
var snaps := 0
var backs := 0
var pops_in := 0
var pops_out := 0
var inside_player := 0
var deepest := 9.0
## Standing crowd key -> furthest it was drawn from where it was first seen.
var moved: Dictionary[int, float] = {}
var _home: Dictionary[int, Vector2] = {}
## key -> Array of [pos, yaw, clip, frame] (last WINDOW + 1 samples)
var _trail: Dictionary[int, Array] = {}
var examples: PackedStringArray = []
var _quiet := 0


## The player was put somewhere else: what is drawn changes for that, not for walking near people.
func moved_player() -> void:
	_trail.clear()
	_quiet = 45


func _note(what: String) -> void:
	if examples.size() < 40:
		examples.append(what)


static func is_street(key: int) -> bool:
	return (key <= -100000 and key > -200000) or key >= 0


func sample() -> void:
	frames += 1
	_quiet = maxi(0, _quiet - 1)
	var me := WorldOrigin.to_world(body.global_position)
	var poses: Dictionary[int, int] = {}
	for p in life._people:
		poses[p.key] = p.pose
	var seen: Dictionary[int, bool] = {}
	for key: int in life.pool._by_key:
		if not is_street(key):
			continue
		var v := life.pool._by_key[key]
		if not v.visible:
			continue
		var pos := WorldOrigin.to_world(v.global_position)
		var f3 := -v.global_basis.z
		var yaw := atan2(-f3.x, -f3.z)
		var d := pos.distance_to(me)
		if poses.has(key) and poses[key] != CrowdField.WALK:
			if not _home.has(key):
				_home[key] = pos
				moved[key] = 0.0
			moved[key] = maxf(moved[key], pos.distance_to(_home[key]))
		if d > NEAR:
			_trail.erase(key)
			continue
		seen[key] = true
		person_frames += 1
		deepest = minf(deepest, d)
		if d < 0.45:
			inside_player += 1
		var trail: Array = _trail.get(key, [])
		if trail.is_empty() or int(trail[-1][3]) < frames - 1:
			trail = []
			var first: bool = not _trail.has(key)
			if first and frames > 30 and _quiet == 0 and d < NEAR - 1.0 and (pos - me).dot(look) > 0.5 * d:
				pops_in += 1
				_note("pop in key %d at %.1f m" % [key, d])
		else:
			var was: Vector2 = trail[-1][0]
			var dpos := pos.distance_to(was)
			worst_jump = maxf(worst_jump, dpos)
			if dpos > 0.2:
				jumps += 1
				_note("jump key %d %.2f m at %.1f m" % [key, dpos, d])
			if absf(angle_difference(float(trail[-1][1]), yaw)) > 0.35:
				snaps += 1
				_note("snap key %d %.2f rad at %.1f m pose %d" % [key, angle_difference(float(trail[-1][1]), yaw), d, poses.get(key, -1)])
			if trail.size() >= 2:
				var d0: Vector2 = was - (trail[-2][0] as Vector2)
				var d1 := pos - was
				if d0.length() > 0.005 and d1.length() > 0.005 and d0.dot(d1) < -0.3 * d0.length() * d1.length():
					backs += 1
					if backs % 10 == 1:
						_note("trembles key %d %s at %.1f m pose %d: %v then %v" % [key, v.clip, d, poses.get(key, -1), d0, d1])
		trail.append([pos, yaw, v.clip, frames])
		if trail.size() > WINDOW + 1:
			trail.pop_front()
			var old: Array = trail[0]
			var travel := pos - (old[0] as Vector2)
			var dist := travel.length()
			# Over a fifth of a second: more than 0.35 m/s.
			if dist > 0.07:
				var f := Vector2(-sin(yaw), -cos(yaw))
				if travel.dot(f) < 0.6 * dist:
					slides += 1
					if slides % 15 == 1:
						_note("slide key %d %.2f m/s clip %s at %.1f m pose %d" % [key, dist * 60.0 / WINDOW, v.clip, d, poses.get(key, -1)])
				if v.clip == &"idle" or v.clip == &"talk":
					idle_moves += 1
					if idle_moves % 15 == 1:
						_note("idle move key %d %.2f m/s %s at %.1f m" % [key, dist * 60.0 / WINDOW, v.clip, d])
		_trail[key] = trail
	for key: int in _trail.keys():
		if not seen.has(key):
			var last: Array = (_trail[key] as Array)[-1]
			var d := (last[0] as Vector2).distance_to(me)
			if not life.pool._by_key.has(key) and _quiet == 0 and d < NEAR - 1.0 and ((last[0] as Vector2) - me).dot(look) > 0.5 * d:
				pops_out += 1
				_note("pop out key %d at %.1f m" % [key, d])
			_trail.erase(key)


## Standing people carried more than `far` metres off their spot.
func carried(far: float = 0.3) -> int:
	var n := 0
	for key: int in moved:
		if moved[key] > far:
			n += 1
	return n


func report() -> String:
	var worst := 0.0
	for key: int in moved:
		worst = maxf(worst, moved[key])
	return "people probe: %d frames, %d person-frames within %d m | jumps %d (worst %.2f m), vibrations %d, slides %d, idle-leg moves %d, heading snaps %d, pops in %d out %d, inside the player %d (nearest %.2f m) | standing %d, carried off their spot %d (worst %.2f m)" % [frames, person_frames, int(NEAR), jumps, worst_jump, backs, slides, idle_moves, snaps, pops_in, pops_out, inside_player, deepest, moved.size(), carried(), worst]
