class_name CheatResult
extends RefCounted
## What typing a code did.

enum Status { ACTIVATED, UNKNOWN, DISABLED, UNAVAILABLE, FAILED }

var status: Status = Status.UNKNOWN
var entry: CheatEntry = null
## Translation key of the message to show (the toast's text or the reason).
var message_key: String = "cheat.unknown"
## Extra text for the message: the toggle's state, for example.
var detail: String = ""


static func make(s: Status, e: CheatEntry, key: String, extra: String = "") -> CheatResult:
	var r := CheatResult.new()
	r.status = s
	r.entry = e
	r.message_key = key
	r.detail = extra
	return r


func ok() -> bool:
	return status == Status.ACTIVATED
