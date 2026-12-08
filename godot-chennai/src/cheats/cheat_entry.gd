class_name CheatEntry
extends RefCounted
## One cheat of `assets/cheats/cheats.json`: what it is called, how it is typed and which game
## system it drives. Pure data.

var id: String = ""
## The code as the player types it: capitals and digits, no spaces ("WANTED5").
var code: String = ""
## The fictional phone number ("1-555-0102"); the phone dials it, or `code` on the keypad letters.
var number: String = ""
## Translation keys.
var name_key: String = ""
var desc_key: String = ""
var category: String = ""
## The game system it needs (`combat`, `driving`, `clock`...); the wiring says which exist.
var needs: String = ""
## Numbers the handler reads (stars, hour, a vehicle id, a place).
var args: Dictionary = {}


static func from_dict(d: Dictionary) -> CheatEntry:
	var e := CheatEntry.new()
	e.id = str(d.get("id", ""))
	e.code = CheatMatcher.normalize(str(d.get("code", "")))
	e.number = str(d.get("number", ""))
	e.name_key = str(d.get("name", ""))
	e.desc_key = str(d.get("desc", ""))
	e.category = str(d.get("category", ""))
	e.needs = str(d.get("needs", ""))
	var a: Variant = d.get("args", {})
	e.args = a if a is Dictionary else {}
	return e


## Every digit string that reaches this cheat: the number with and without its leading 1, and
## the word on the keypad.
func dial_digits() -> PackedStringArray:
	var n := CheatMatcher.digits_of(number)
	var out := PackedStringArray([CheatMatcher.keypad_digits(code)])
	if n != "":
		out.append(n)
		out.append(n.substr(1))
	return out


func display_name() -> String:
	return Tr.t(name_key)


func description() -> String:
	return Tr.t(desc_key)
