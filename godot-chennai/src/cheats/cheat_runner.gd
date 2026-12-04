class_name CheatRunner
extends RefCounted
## Types a code in, runs the cheat. Pure logic: the handlers (one `Callable` per cheat id) are
## registered by the composition root, `CheatsWiring`, from the game's real systems; a cheat
## without a handler answers "not available" and changes nothing.
##
## A handler is `func(entry: CheatEntry) -> String`: "" when it worked, `UNAVAILABLE` when the
## system it needs is not there (yet), any other string is the translation key of what stopped it.
## `detail` (set by a toggle handler) is shown after the message.

const UNAVAILABLE := "cheat.unavailable"

var table: CheatTable
var state: CheatState
var _handlers: Dictionary[String, Callable] = {}
## Extra text a handler leaves for the toast ("on" / "off" of a toggle).
var detail: String = ""


func _init(cheats: CheatTable = null, settings: CheatState = null) -> void:
	table = cheats if cheats != null else CheatTable.load_file()
	state = settings if settings != null else CheatState.shared()


func handle(id: String, handler: Callable) -> void:
	_handlers[id] = handler


func has_handler(id: String) -> bool:
	return _handlers.has(id)


## True when the cheat has a handler and that handler's system is there now.
func available(e: CheatEntry) -> bool:
	return _handlers.has(e.id)


## Ids with no handler: what is not wired.
func unwired() -> Array[String]:
	var out: Array[String] = []
	for e in table.entries:
		if not _handlers.has(e.id):
			out.append(e.id)
	return out


## Runs what was typed. Unknown text and a disabled master switch change nothing, and do not
## mark the save.
func execute(text: String) -> CheatResult:
	var e := table.find(text)
	if e == null:
		return CheatResult.make(CheatResult.Status.UNKNOWN, null, "cheat.unknown")
	return run(e)


## What the phone does when a number is called: the cheat it reaches runs; a number that reaches
## none is "not in service" and changes nothing.
func dial(digits: String) -> CheatResult:
	var e := table.find_dialed(digits)
	if e == null:
		return CheatResult.make(CheatResult.Status.UNKNOWN, null, "cheat.unknown")
	return run(e)


func run(e: CheatEntry) -> CheatResult:
	if not state.enabled:
		return CheatResult.make(CheatResult.Status.DISABLED, e, "cheat.disabled")
	if not _handlers.has(e.id):
		return CheatResult.make(CheatResult.Status.UNAVAILABLE, e, UNAVAILABLE)
	detail = ""
	var outcome := str((_handlers[e.id] as Callable).call(e))
	if outcome == UNAVAILABLE:
		return CheatResult.make(CheatResult.Status.UNAVAILABLE, e, UNAVAILABLE)
	if outcome != "":
		return CheatResult.make(CheatResult.Status.FAILED, e, outcome)
	state.mark_used(e.id)
	return CheatResult.make(CheatResult.Status.ACTIVATED, e, "cheat.activated", detail)
