## The fighting system's numbers and small rules (port of `combat/src/Melee.ts`, the 22 Nov
## 2026 redesign, TD-27): the punch combo, how hard a hit knocks someone, block and dodge, the
## lock-on target, what a hit does to a pedestrian, and how enemies share the attacking.
## Game-design estimates.
class_name Melee
extends RefCounted

const COMBAT_FEEL := {
	"combo_window": 0.7,
	# The jab and cross do the same damage on purpose (G-1301): a harder cross (1.15 was tried) leaves a
	# 100-health thug under `retreat_below` after the one-two, so they back off and the hook whiffs. The
	# cross is told apart by its push, reaction, hit-stop, shake and sound (`MeleeFeel`).
	"combo": {"jab": 1.0, "cross": 1.0, "hook": 1.4, "uppercut": 1.5},
	"kicks": {
		"front_kick": {"damage": 1.15, "range": 2.15},
		"low_kick": {"damage": 0.85, "range": 1.65},
	},
	"counter_mult": 1.5,
	"counter_window": 0.9,
	"light": {"stun": 0.35, "knock": 0.25},
	"heavy": {"stun": 0.9, "knock": 1.3},
	"heavy_from": 45.0,
	"block_share": 0.2,
	"dodge_for": 0.35,
	"dodge_every": 0.8,
	"dodge_distance": 2.6,
	"windup": 0.4,
	"attackers": 2,
	"circle_at": 3.6,
	"circle_speed": 1.5,
	"gunman_space": 4.5,
	"strafe_speed": 1.6,
	"retreat_below": 0.3,
	"retreat_for": 3.0,
	"lock_range": 12.0,
	"lock_arc": 1.9,
	"lock_keep": 15.0,
	"lock_switch_within": 2.2,
	"civilian_health": 60.0,
	# G-950…G-953 (the close-combat round): the chain's finisher, the timed block, enemy feints,
	# flanks, the telegraph from behind and the call for friends.
	"finisher_mult": 1.25,
	# Seconds after a stun wears off in which a light blow (a jab or cross, not a counter) hurts but
	# does not break the enemy's blow off: they fight through and trade, so mashing HIT does not
	# stun-lock (G-952). Heavy blows, counters and finishers still do.
	"poise_for": 0.5,
	"floored_for": 3.4,
	"perfect_block": 0.22,
	"parry_counter_window": 1.2,
	"feint_every": 3,
	"feint_at": 0.5,
	"feint_cooldown": 0.55,
	"behind_arc": 1.75,
	"behind_windup": 1.4,
	"flank_angle": 2.4,
	"call_below": 0.5,
	"call_reach": 30.0,
	"follow_up_cooldown": 0.6,
}
## The player's HIT chain (G-950, `ComboChain`): five blows, the front kick finishes it.
const CHAIN: Array[String] = ["jab", "cross", "hook", "uppercut", "front_kick"]
## An enemy's blows: damage share of its fists and extra wind-up seconds (a heavier blow is
## telegraphed longer, so it is fair to read). Game-design estimates.
const ENEMY_MOVES := {
	"jab": {"damage": 1.0, "windup": 0.0},
	"cross": {"damage": 1.0, "windup": 0.0},
	"hook": {"damage": 1.25, "windup": 0.08},
	"front_kick": {"damage": 1.3, "windup": 0.12},
	"low_kick": {"damage": 1.0, "windup": 0.04},
	"bat": {"damage": 1.0, "windup": 0.0},
}
## How each kind of street fighter fights (G-952): the moves it picks from (the first is the
## opener), and whether it feints or works round to the player's flank while it waits its turn.
const STYLES := {
	"brawler": {"moves": ["jab", "cross", "hook"], "feints": false, "flanks": false},
	"feinter": {"moves": ["jab", "cross", "hook", "front_kick"], "feints": true, "flanks": false},
	"flanker": {"moves": ["jab", "low_kick", "front_kick", "cross"], "feints": false, "flanks": true},
}
const STYLE_ORDER: Array[String] = ["brawler", "feinter", "flanker"]


## The fighting style of enemy `id` (deterministic: the same thug fights the same way).
static func style_of(id: int) -> String:
	return STYLE_ORDER[posmod(id, STYLE_ORDER.size())]


## The move an enemy of `style` throws for a roll in [0, 1).
static func enemy_move(style: String, roll: float) -> String:
	var moves: Array = (STYLES.get(style, STYLES["brawler"]) as Dictionary)["moves"]
	return str(moves[clampi(int(roll * float(moves.size())), 0, moves.size() - 1)])


## Which way a dodge goes for the stick in the player's own frame (x right, y forward):
## {kind: "left" | "right" | "back", side: -1 or 1, dir: Vector2 in the same frame (unit)}. Back
## when the stick is mostly pulled back; to that side when pushed sideways; with the stick
## centred or pushed forward, a slip to the side opposite the last one (`last_side`).
static func dodge_direction(stick: Vector2, last_side: float) -> Dictionary:
	var side := -signf(last_side) if not is_zero_approx(last_side) else 1.0
	if stick.length() >= 0.3:
		if stick.y < 0.0 and absf(stick.x) < -stick.y:
			return {"kind": "back", "side": side, "dir": Vector2(0.0, -1.0)}
		if absf(stick.x) >= 0.2:
			side = signf(stick.x)
	var dir := Vector2(side, -0.45).normalized()
	return {"kind": "right" if side > 0.0 else "left", "side": side, "dir": dir}


## The next lock target round the player from the current one (G-951, the manual switch):
## `turn` +1 the next one anticlockwise seen from above (to the player's left of the current
## bearing), -1 clockwise. Only enemies within `lock_range` that `sees` accepts; with no current
## lock (or the current out of reach), the nearest. -1 when nobody qualifies.
static func switch_lock(px: float, pz: float, candidates: Array, current: int, turn: int, sees: Callable) -> int:
	var eligible: Array[Dictionary] = []
	var cur: Dictionary = {}
	for c: Dictionary in candidates:
		var d := RulesMath.hypot(float(c["x"]) - px, float(c["z"]) - pz)
		if d > float(COMBAT_FEEL["lock_range"]) or d < 0.2 or not sees.call(c):
			continue
		eligible.append(c)
		if int(c["id"]) == current:
			cur = c
	if eligible.is_empty():
		return -1
	if cur.is_empty():
		var best := -1
		var best_d := INF
		for c in eligible:
			var d := RulesMath.hypot(float(c["x"]) - px, float(c["z"]) - pz)
			if d < best_d:
				best_d = d
				best = int(c["id"])
		return best
	var ref := atan2(-(float(cur["x"]) - px), -(float(cur["z"]) - pz))
	var chosen := current
	var least := INF
	for c in eligible:
		if int(c["id"]) == current:
			continue
		var b := atan2(-(float(c["x"]) - px), -(float(c["z"]) - pz))
		var delta := fposmod(b - ref, TAU) if turn >= 0 else fposmod(ref - b, TAU)
		if delta > 1e-4 and delta < least:
			least = delta
			chosen = int(c["id"])
	return chosen


## Which punch a swing is, given the last one and the seconds since it.
static func next_combo_move(last: String, since_last: float) -> String:
	if last == "" or since_last > float(COMBAT_FEEL["combo_window"]):
		return "jab"
	if last == "jab":
		return "cross"
	if last == "cross":
		return "hook"
	return "jab"


## {stun, knock, heavy} for a hit of this damage; `move` a combo punch, kick, "bat", or "".
static func hit_reaction(damage: float, move: String = "") -> Dictionary:
	if FightProps.is_prop(move):
		# A street prop gives its own reaction (G-1600): a broom pushes, a pan floors, a chappal stings.
		return FightProps.reaction(move)
	var heavy := move == "hook" or move == "uppercut" or move == "bat" or move == "front_kick" or damage >= float(COMBAT_FEEL["heavy_from"])
	var feel: Dictionary = COMBAT_FEEL["heavy"] if heavy else COMBAT_FEEL["light"]
	return {"stun": feel["stun"], "knock": feel["knock"], "heavy": heavy}


## A pedestrian hit: {health, outcome} with outcome flinch, stumble, injured (knocked out by
## fists or the bat: down, then up and limping) or killed (guns).
static func attack_outcome(health: float, damage: float, weapon: String) -> Dictionary:
	var left := maxf(0.0, health - damage)
	if left > 0.0:
		var heavy: bool = hit_reaction(damage, weapon if weapon == "bat" or FightProps.is_prop(weapon) else "")["heavy"]
		return {"health": left, "outcome": "stumble" if heavy else "flinch"}
	var melee := weapon == "fists" or weapon == "bat" or FightProps.is_prop(weapon)
	return {"health": 0.0, "outcome": "injured" if melee else "killed"}


## The enemy the player's attacks turn to (port of `chooseLock`). `candidates`: [{id, x, z}];
## `current`: the locked id or -1; `sees`: Callable(candidate) -> bool. Returns an id or -1.
static func choose_lock(px: float, pz: float, heading: float, candidates: Array, current: int, sees: Callable) -> int:
	var kept: Dictionary = {}
	if current >= 0:
		for c: Dictionary in candidates:
			if int(c["id"]) == current:
				kept = c
				break
	var kept_at := RulesMath.hypot(float(kept["x"]) - px, float(kept["z"]) - pz) if not kept.is_empty() else INF
	for c: Dictionary in candidates:
		var d := RulesMath.hypot(float(c["x"]) - px, float(c["z"]) - pz)
		if int(c["id"]) != current and d <= float(COMBAT_FEEL["lock_switch_within"]) and d < kept_at - 1.5 and sees.call(c):
			return c["id"]
	if not kept.is_empty() and kept_at <= float(COMBAT_FEEL["lock_keep"]) and sees.call(kept):
		return kept["id"]
	var best := -1
	var best_score := INF
	for c: Dictionary in candidates:
		var distance := RulesMath.hypot(float(c["x"]) - px, float(c["z"]) - pz)
		if distance > float(COMBAT_FEEL["lock_range"]) or distance < 0.2:
			continue
		var off := RulesMath.angle_between(atan2(-(float(c["x"]) - px), -(float(c["z"]) - pz)), heading)
		if off > float(COMBAT_FEEL["lock_arc"]):
			continue
		var score := distance + off * 2.5
		if score < best_score and sees.call(c):
			best = c["id"]
			best_score = score
	return best


## Which melee enemies may attack now: those already attacking (while within 8 m), then the
## nearest, up to `attackers`. `fighters`: [{id, distance}]; `current`: set (id -> true).
static func choose_attackers(fighters: Array, current: Dictionary) -> Dictionary:
	var chosen := {}
	var by_distance := RulesMath.stable_sorted(fighters, func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	var cap: int = COMBAT_FEEL["attackers"]
	for f: Dictionary in by_distance:
		if current.has(f["id"]) and float(f["distance"]) < 8.0 and chosen.size() < cap:
			chosen[f["id"]] = true
	for f: Dictionary in by_distance:
		if chosen.size() < cap:
			chosen[f["id"]] = true
	return chosen
