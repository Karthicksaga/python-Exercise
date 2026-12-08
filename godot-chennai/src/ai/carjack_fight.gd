## A carjack driver who "fights back" (decision J1/4A, "Madras 24/7 Hijack & Reverse"): a short,
## real 1-on-1 duel beside the car, not the general multi-enemy `Combat` used for gangs and guns.
## Pure logic (no scene node), like `Combat`/`Melee`: `Carjacking` feeds it real input each step
## and draws its events on `CombatFigure`/`PoseRig`. Game-design estimates.
##
## Moves: the existing punch combo (jab, cross, hook, via `CombatFigure.play_strike`), a front
## kick (longer reach) and a low kick (shorter, cannot be blocked high), a block (hold: melee
## damage cut sharply) and a dodge (a moment untouchable, a short sidestep). Landing a blow while
## the other fighter is mid wind-up is a counter (bonus damage). The driver's AI closes in,
## circles, occasionally telegraphs a slower "haymaker" cross and sometimes blocks or sidesteps an
## incoming player attack, in the spirit of `combat.gd`'s enemy loop but for one opponent in a
## tight space beside the car. Out of scope for now (documented, not built): a grabbed clinch with
## knees and a throw -- the player's moves are punches, kicks, block and dodge only.
class_name CarjackFight
extends RefCounted

signal event(kind: StringName, data: Dictionary)
## A move started (its wind-up begins now): `who` "player" or "driver", `move` the key into
## `WINDUP`/`TOTAL`. The caller plays the matching `CombatFigure` pose (`play_strike`/`play_kick`).
signal move_started(who: String, move: StringName)

const MAX_HEALTH := 100.0
## Reach of each move, metres (roughly facing distance between the two fighters).
const RANGE := {"jab": 1.65, "cross": 1.7, "hook": 1.45, "front_kick": 2.05, "low_kick": 1.55}
const DAMAGE := {"jab": 7.0, "cross": 11.0, "hook": 15.0, "haymaker": 20.0, "front_kick": 12.0, "low_kick": 9.0}
## Wind-up and total move time, seconds (the player's own moves use `StrikePose`/`KickPose`
## timing; these mirror it so the rules and the pose agree on when a blow lands).
const WINDUP := {"jab": 0.12, "cross": 0.12, "hook": 0.16, "haymaker": 0.4, "front_kick": 0.22, "low_kick": 0.2}
const TOTAL := {"jab": 0.38, "cross": 0.38, "hook": 0.5, "haymaker": 0.95, "front_kick": 0.6, "low_kick": 0.52}
## Holding BLOCK: melee hits (not a low kick, which goes under a high guard) do this share of damage.
const BLOCK_SHARE := 0.2
## A dodge: untouchable for this long, usable again after this long.
const DODGE_FOR := 0.3
const DODGE_EVERY := 0.7
const DODGE_DISTANCE := 1.4
## A counter (hit landed on an opponent still in their wind-up): damage multiplier.
const COUNTER_MULT := 1.5
## A hook, the haymaker or 45+ damage is a "heavy" hit: longer stun, a chance of knockdown.
const HEAVY_FROM := 20.0
const KNOCKDOWN_BELOW := 0.4
const KNOCKDOWN_CHANCE := 0.4
## Seconds a knocked-down fighter stays down before getting up.
const DOWN_TIME := 1.4
## The driver's rhythm: how close he tries to stay, how often he attacks, the haymaker's share.
const AI_RANGE := 1.5
const AI_COOLDOWN_MIN := 0.7
const AI_COOLDOWN_MAX := 1.5
const AI_HAYMAKER_SHARE := 0.2
const AI_BLOCK_CHANCE := 0.25
const AI_DODGE_CHANCE := 0.15
## The player's own fighter when no button is pressed (owner, 7 Dec 2026: "the auto driver came
## outside and started fighting, but I'm just idling; he and I should fight at least a couple of
## seconds"). After AUTO_AFTER seconds without a press the player's character fights on its own:
## it raises the guard against most blows it sees coming (always the slow haymaker) and answers
## with its own jab or cross on a slower rhythm than a thumb can. Pressing anything hands control
## back at once. Tuned so a player who does nothing still trades blows for many seconds and only
## narrowly wins or loses, while tapping PUNCH wins in a few seconds (`test_carjack_fight`).
const AUTO_AFTER := 0.8
const AUTO_BLOCK_CHANCE := 0.55
const AUTO_COOLDOWN_MIN := 0.85
const AUTO_COOLDOWN_MAX := 1.35


class Fighter:
	extends RefCounted
	var health := CarjackFight.MAX_HEALTH
	## The move under way ("" none), seconds into it, whether its hit frame already landed.
	var move: StringName = &""
	var move_t := 0.0
	var landed := false
	var blocking := false
	var dodge_left := 0.0
	var dodge_wait := 0.0
	var stun := 0.0
	var down := false
	## Seconds left on the ground after a knockdown (7 Dec 2026: before, nobody ever got up, and a
	## knocked-down player could do nothing for the rest of the duel).
	var down_left := 0.0
	var cooldown := 0.0

	func busy() -> bool:
		return move != &""

	func dodging() -> bool:
		return dodge_left > 0.0


var player := Fighter.new()
var driver := Fighter.new()
## "" while it goes on, else "player" or "driver" (the winner).
var winner := ""
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _ai_next := 0.0
var _ai_haymaker := false
## The player's own punch combo and kick alternation (PUNCH always throws the combo's next move,
## as the general game's HIT button does; KICK alternates front and low for variety).
var _player_combo_last := ""
var _player_since_punch := 99.0
var _player_last_kick := &"low_kick"
## False: the driver never attacks, blocks or dodges on his own (tests that only want to check the
## player's own moves without his AI's randomness in the way).
var ai_enabled := true
## False: the player's fighter never acts on its own (tests of the presses alone).
var auto_defend := true
## Seconds since the player last pressed anything in the duel; whether the player's fighter is
## fighting on its own now (for the HUD and tests).
var player_idle := 0.0
var auto_active := false
var _auto_cooldown := 0.4
var _auto_blocking := false
## A PUNCH or KICK pressed while the last move still runs is kept this long and thrown as soon as the
## fighter is free (as the street fight's HIT is, G-950), so a quick thumb is never ignored.
const PRESS_BUFFER := 0.4
var _buffered: StringName = &""
var _buffer_left := 0.0


func _init(seed_value: int = 0) -> void:
	_rng.seed = seed_value


func is_move(kind: StringName) -> bool:
	return WINDUP.has(String(kind))


## The player throws a punch or a kick (kind: jab/cross/hook/front_kick/low_kick). No-op while
## busy, blocking, dodging or already decided.
func player_attack(kind: StringName) -> void:
	_attack(player, kind)


## PUNCH: the next move of the combo (jab, cross, hook), as the general game's combo does.
func player_punch() -> StringName:
	_pressed()
	if winner != "" or player.busy() or player.blocking or player.dodging() or player.down or player.stun > 0.0:
		_buffer(&"punch")
		return &""
	var move := Melee.next_combo_move(_player_combo_last, _player_since_punch)
	_player_combo_last = move
	_player_since_punch = 0.0
	_attack(player, StringName(move))
	return StringName(move)


## KICK: alternates front and low kick so both show up without needing a distance check.
func player_kick() -> StringName:
	_pressed()
	if winner != "" or player.busy() or player.blocking or player.dodging() or player.down or player.stun > 0.0:
		_buffer(&"kick")
		return &""
	var move: StringName = &"front_kick" if _player_last_kick == &"low_kick" else &"low_kick"
	_player_last_kick = move
	_attack(player, move)
	return move


func player_block(on: bool) -> void:
	if on:
		_pressed()
	elif auto_active:
		# The auto guard is the fighter's own while nothing is pressed.
		return
	if winner == "":
		player.blocking = on and not player.busy() and not player.dodging() and not player.down


## A moment untouchable, with a short step away from the driver. True when it starts.
func player_dodge() -> bool:
	_pressed()
	if winner != "" or player.dodge_wait > 0.0 or player.busy() or player.down:
		return false
	player.dodge_left = DODGE_FOR
	player.dodge_wait = DODGE_EVERY
	player.blocking = false
	return true


func _buffer(kind: StringName) -> void:
	if winner == "" and not player.down:
		_buffered = kind
		_buffer_left = PRESS_BUFFER


## A press of the player's: control is theirs again.
func _pressed() -> void:
	player_idle = 0.0
	if auto_active:
		auto_active = false
		if _auto_blocking:
			player.blocking = false
			_auto_blocking = false


func _attack(f: Fighter, kind: StringName) -> void:
	if winner != "" or f.busy() or f.blocking or f.dodging() or f.down or f.stun > 0.0:
		return
	if not is_move(kind):
		return
	f.move = kind
	f.move_t = 0.0
	f.landed = false
	move_started.emit("driver" if f == driver else "player", kind)


## Advances one step: cooldowns, the driver's own choices, both fighters' moves landing on the
## other, stun recovery. `dt` seconds.
func step(dt: float) -> void:
	if winner != "":
		return
	_player_since_punch += dt
	player.dodge_wait = maxf(0.0, player.dodge_wait - dt)
	player.dodge_left = maxf(0.0, player.dodge_left - dt)
	driver.dodge_left = maxf(0.0, driver.dodge_left - dt)
	player.stun = maxf(0.0, player.stun - dt)
	driver.stun = maxf(0.0, driver.stun - dt)
	driver.cooldown = maxf(0.0, driver.cooldown - dt)
	for f: Fighter in [player, driver]:
		if f.down and f.health > 0.0:
			f.down_left -= dt
			if f.down_left <= 0.0:
				f.down = false
				f.stun = maxf(f.stun, 0.2)
				event.emit(&"got_up", {"who": "driver" if f == driver else "player"})
	player_idle += dt
	if _buffered != &"":
		_buffer_left -= dt
		if _buffer_left <= 0.0:
			_buffered = &""
		elif not player.busy() and not player.blocking and not player.dodging() and not player.down and player.stun <= 0.0:
			var kind := _buffered
			_buffered = &""
			if kind == &"kick":
				player_kick()
			else:
				player_punch()
	_auto_step(dt)
	_step_move(player, driver, dt)
	if winner != "":
		return
	_ai_step(dt)
	_step_move(driver, player, dt)


func _step_move(a: Fighter, b: Fighter, dt: float) -> void:
	if a.move == &"":
		return
	a.move_t += dt
	var key := String(a.move)
	var hit_at: float = WINDUP[key]
	if not a.landed and a.move_t >= hit_at:
		a.landed = true
		_resolve_hit(a, b, a.move)
		if winner != "":
			return
	if a.move_t >= float(TOTAL[key]):
		a.move = &""
		a.move_t = 0.0
		a.landed = false


func _resolve_hit(a: Fighter, b: Fighter, kind: StringName) -> void:
	var key := String(kind)
	if b.dodging():
		event.emit(&"dodged", {"by": "driver" if b == driver else "player"})
		return
	if b.down or b.stun > 0.0 and b.move == &"":
		pass  # a stunned, grounded opponent can still be hit (no special case needed)
	var low := key == "low_kick"
	if b.blocking and not low:
		var blocked_dmg := float(DAMAGE[key]) * BLOCK_SHARE
		b.health = maxf(0.0, b.health - blocked_dmg)
		event.emit(&"blocked", {"amount": blocked_dmg})
		_check_winner(a, b)
		return
	var counter := b.busy() and not b.landed
	var dmg: float = float(DAMAGE[key]) * (COUNTER_MULT if counter else 1.0)
	b.health = maxf(0.0, b.health - dmg)
	var heavy := dmg >= HEAVY_FROM
	b.stun = maxf(b.stun, 0.5 if heavy else 0.25)
	event.emit(&"hit", {"by": "driver" if a == driver else "player", "move": key, "damage": dmg, "heavy": heavy, "counter": counter})
	if heavy and b.health > 0.0 and b.health < MAX_HEALTH * KNOCKDOWN_BELOW and _rng.randf() < KNOCKDOWN_CHANCE:
		b.down = true
		b.down_left = DOWN_TIME
		b.move = &""
		b.blocking = false
		event.emit(&"knockdown", {"who": "driver" if b == driver else "player"})
	_check_winner(a, b)


func _check_winner(_a: Fighter, b: Fighter) -> void:
	if b.health <= 0.0:
		b.health = 0.0
		b.down = true
		winner = "driver" if b == player else "player"
		event.emit(&"won", {"winner": winner})


## The driver's own choices: close distance is assumed handled by the caller (both fighters stand
## at striking range); this only decides what he throws and whether he blocks or dodges an
## incoming player attack.
func _ai_step(dt: float) -> void:
	if not ai_enabled or driver.busy() or driver.down or driver.stun > 0.0:
		return
	# Sees the player winding up: sometimes blocks or sidesteps.
	if player.busy() and not player.landed and not driver.blocking and not driver.dodging():
		var r := _rng.randf()
		if r < AI_BLOCK_CHANCE:
			driver.blocking = true
			return
		elif r < AI_BLOCK_CHANCE + AI_DODGE_CHANCE:
			driver.dodge_left = DODGE_FOR
			return
	driver.blocking = false
	if driver.cooldown > 0.0:
		return
	driver.cooldown = AI_COOLDOWN_MIN + _rng.randf() * (AI_COOLDOWN_MAX - AI_COOLDOWN_MIN)
	var pick := _rng.randf()
	if pick < AI_HAYMAKER_SHARE:
		_attack(driver, &"haymaker")
	elif pick < AI_HAYMAKER_SHARE + 0.35:
		_attack(driver, &"jab")
	elif pick < AI_HAYMAKER_SHARE + 0.6:
		_attack(driver, &"low_kick")
	else:
		_attack(driver, &"front_kick")


## The player's fighter on its own (AUTO_AFTER seconds without a press): the guard up against a blow
## it sees coming, down once it has passed, and its own jab or cross between his attacks.
func _auto_step(dt: float) -> void:
	if not auto_defend or not ai_enabled or winner != "":
		return
	auto_active = player_idle >= AUTO_AFTER
	if not auto_active:
		return
	_auto_cooldown = maxf(0.0, _auto_cooldown - dt)
	if player.down or player.stun > 0.0 or player.busy() or player.dodging():
		return
	var coming := driver.busy() and not driver.landed
	if coming:
		if not player.blocking and (driver.move == &"haymaker" or _rng.randf() < AUTO_BLOCK_CHANCE):
			player.blocking = true
			_auto_blocking = true
		return
	if _auto_blocking:
		player.blocking = false
		_auto_blocking = false
	if _auto_cooldown > 0.0:
		return
	_auto_cooldown = AUTO_COOLDOWN_MIN + _rng.randf() * (AUTO_COOLDOWN_MAX - AUTO_COOLDOWN_MIN)
	_attack(player, &"jab" if _rng.randf() < 0.6 else &"cross")
