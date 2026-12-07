class_name PhoneNotices
extends RefCounted
## What makes the phone pop up (G-1450, Kaipesi part 1). The phone stays off screen; a notice
## slides it in. Pure logic (AGENTS.md: `missions`): the queue, which notice shows, and when one
## may show. The game words and draws them (`PhonePopup`), the app decides what an answer does.
##
## Any system posts with `post(kind, from, title, body, extra)`:
##   "task"  a contact has work: ON MY WAY / LATER (`extra.target` {x, z} for the route).
##   "alert" a warning to read now (the flood, G-1432): OK / MESSAGES.
##   "call"  a contact rings (G-1451): ANSWER / DECLINE, then what they say and ON MY WAY / HANG
##           UP. It rings RING_SECONDS, then counts as missed (`missed`); nobody calls a player
##           the police are after (`step`'s `calls_ok`), the call waits until they are not.
## One notice shows at a time; the rest wait in order (an alert goes before tasks). A notice not
## answered within SHOW_SECONDS slides away by itself: it is not lost, the message stays in the
## phone's MESSAGES. Nothing pops while the game says it is busy (a fight, a dialog, paused).

signal posted(notice: Dictionary)
## A call rang out or was declined: the app says who called (the message stays in MESSAGES).
signal missed(notice: Dictionary)

const KINDS: Array[String] = ["task", "alert", "call"]
## A call rings this long before it is missed; once picked up it stays this long at most.
const RING_SECONDS := 15.0
const TALK_SECONDS := 40.0
## A notice slides away by itself after this many seconds of game time.
const SHOW_SECONDS := 12.0
## At most this many wait; the oldest task goes first when full.
const QUEUE_MAX := 8

var _queue: Array[Dictionary] = []
var _shown: Dictionary = {}
var _shown_for := 0.0
var _count := 0
## Ids of notices already posted (a task per mission message is posted once a game).
var _seen: Dictionary = {}


## Queue a notice; returns its id ("" when the kind is unknown or `key` was posted already).
## `extra`: optional {key: String (a once-only key, e.g. the message id), target: {x, z},
## colour: Color, icon: String}.
func post(kind: String, from: String, title: String, body: String, extra: Dictionary = {}) -> String:
	if not KINDS.has(kind):
		return ""
	var key := str(extra.get("key", ""))
	if key != "":
		if _seen.has(key):
			return ""
		_seen[key] = true
	_count += 1
	var n := {"id": "notice:%d" % _count, "kind": kind, "from": from, "title": title, "body": body,
		"key": key, "target": extra.get("target", {}), "colour": extra.get("colour", Color.WHITE), "icon": str(extra.get("icon", ""))}
	if kind == "alert":
		var at := 0
		while at < _queue.size() and str(_queue[at]["kind"]) == "alert":
			at += 1
		_queue.insert(at, n)
	else:
		_queue.append(n)
	while _queue.size() > QUEUE_MAX:
		var drop := _queue.size() - 1
		for i in _queue.size():
			if str(_queue[i]["kind"]) == "task":
				drop = i
				break
		_queue.remove_at(drop)
	posted.emit(n)
	return str(n["id"])


## Mark keys as already seen without showing them (the messages there at the start of play).
func mark_seen(keys: Array) -> void:
	for k: Variant in keys:
		_seen[str(k)] = true


func was_seen(key: String) -> bool:
	return _seen.has(key)


## Advance by `dt` game seconds. `busy`: the game cannot show the phone now. Returns the notice
## to show when one should appear this step ({} otherwise); `shown()` is then that notice.
## `calls_ok` false: calls wait in the queue (the police are after the player); the rest show.
func step(dt: float, busy: bool, calls_ok: bool = true) -> Dictionary:
	if not _shown.is_empty():
		_shown_for += dt
		if _shown_for >= _limit(_shown):
			if str(_shown["kind"]) == "call" and not bool(_shown.get("picked_up", false)):
				missed.emit(_shown)
			_shown = {}
		return {}
	if busy:
		return {}
	for i in _queue.size():
		if calls_ok or str(_queue[i]["kind"]) != "call":
			_shown = _queue[i]
			_queue.remove_at(i)
			_shown_for = 0.0
			return _shown
	return {}


func _limit(n: Dictionary) -> float:
	if str(n["kind"]) != "call":
		return SHOW_SECONDS
	return TALK_SECONDS if bool(n.get("picked_up", false)) else RING_SECONDS


## The player picked up the call on screen (ANSWER). False when `id` is not a ringing call.
func pick_up(id: String) -> bool:
	if _shown.is_empty() or str(_shown["id"]) != id or str(_shown["kind"]) != "call" or bool(_shown.get("picked_up", false)):
		return false
	_shown["picked_up"] = true
	_shown_for = 0.0
	return true


## The notice on screen now, or {}.
func shown() -> Dictionary:
	return _shown


## The player answered the notice on screen: `accepted` true for ON MY WAY / OK. Returns the
## notice answered ({} when `id` is not the one shown).
func answer(id: String, accepted: bool) -> Dictionary:
	if _shown.is_empty() or str(_shown["id"]) != id:
		return {}
	var n := _shown.duplicate()
	n["accepted"] = accepted
	_shown = {}
	if str(n["kind"]) == "call" and not accepted and not bool(n.get("picked_up", false)):
		missed.emit(n)
	return n


func pending() -> int:
	return _queue.size()


## Forget everything (NEW GAME).
func clear() -> void:
	_queue.clear()
	_shown = {}
	_seen.clear()
