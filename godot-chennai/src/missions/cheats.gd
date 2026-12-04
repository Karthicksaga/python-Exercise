class_name Cheats
extends RefCounted
## The cheat codes dialled on the Kaipesi phone (G-952, part 3). Pure logic (AGENTS.md: `missions`):
## which code turns on which power and for how long. The app applies the powers to the systems
## that own them (run speed and gravity on the player, damage in `Combat`, stars in `Wanted`,
## health, rain, money). Codes and names are invented.

## {code, id, key (Tr name), detail (Tr line), seconds (0: happens once)}.
const TABLE: Array[Dictionary] = [
	{"code": "2580", "id": "kaapi", "key": "cheat.kaapi", "detail": "cheat.kaapi_detail", "seconds": 60.0},
	{"code": "7777", "id": "kolam", "key": "cheat.kolam", "detail": "cheat.kolam_detail", "seconds": 60.0},
	{"code": "5050", "id": "moon", "key": "cheat.moon", "detail": "cheat.moon_detail", "seconds": 45.0},
	{"code": "0000", "id": "lielow", "key": "cheat.lielow", "detail": "cheat.lielow_detail", "seconds": 0.0},
	{"code": "1100", "id": "uyir", "key": "cheat.uyir", "detail": "cheat.uyir_detail", "seconds": 0.0},
	{"code": "4321", "id": "monsoon", "key": "cheat.monsoon", "detail": "cheat.monsoon_detail", "seconds": 0.0},
	{"code": "1234", "id": "kaasu", "key": "cheat.kaasu", "detail": "cheat.kaasu_detail", "seconds": 0.0},
]
## Kaapi Rush: the top running speed times this. Moon Jump: gravity times this.
const RUN_SCALE := 2.0
const MOON_GRAVITY := 0.35
## Money Lucky Kaasu adds.
const KAASU := 5000.0
## Digits a code may have.
const MAX_DIGITS := 6

## The timed powers on now: {id: seconds left}.
var active: Dictionary[String, float] = {}
## Codes dialled this game that worked (the app may show that cheats were used).
var used := 0


## Dial `code` (digits only). Returns {ok, id, key, seconds}; ok false for an unknown code. A timed
## power dialled again starts its full time again.
func enter(code: String) -> Dictionary:
	for c in TABLE:
		if str(c["code"]) == code:
			used += 1
			var secs := float(c["seconds"])
			if secs > 0.0:
				active[str(c["id"])] = secs
			return {"ok": true, "id": str(c["id"]), "key": str(c["key"]), "detail": str(c["detail"]), "seconds": secs}
	return {"ok": false, "id": "", "key": "", "detail": "", "seconds": 0.0}


## Count the timed powers down by `dt` game seconds; returns the ids that ran out this step.
func step(dt: float) -> Array[String]:
	var ended: Array[String] = []
	for id: String in active.keys():
		active[id] -= dt
		if active[id] <= 0.0:
			active.erase(id)
			ended.append(id)
	return ended


func is_on(id: String) -> bool:
	return active.has(id)


## The player's run-speed multiplier and gravity multiplier from the powers on now.
func run_scale() -> float:
	return RUN_SCALE if is_on("kaapi") else 1.0


func gravity_scale() -> float:
	return MOON_GRAVITY if is_on("moon") else 1.0


## The Tr key of a power's name, by id ("" when unknown).
static func key_of(id: String) -> String:
	for c in TABLE:
		if str(c["id"]) == id:
			return str(c["key"])
	return ""


func clear() -> void:
	active.clear()
	used = 0
