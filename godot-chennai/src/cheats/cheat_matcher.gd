class_name CheatMatcher
extends RefCounted
## Turns what the player types into a code and searches the list. Pure functions.


## "wanted 5", "Wanted-5" and "WANTED5" are the same code: capitals and digits only. Tamil letters
## are kept as they are, so a search in the player's language still works.
static func normalize(text: String) -> String:
	var out := ""
	for ch in text.strip_edges().to_upper():
		var c := ch.unicode_at(0)
		if (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or c >= 0x0B80:
			out += ch
	return out


## The keypad digit of a letter (A-C 2, D-F 3, G-I 4, J-L 5, M-O 6, P-S 7, T-V 8, W-Z 9); digits stay.
const KEYPAD := {"A": "2", "B": "2", "C": "2", "D": "3", "E": "3", "F": "3", "G": "4", "H": "4", "I": "4", "J": "5", "K": "5", "L": "5", "M": "6", "N": "6", "O": "6", "P": "7", "Q": "7", "R": "7", "S": "7", "T": "8", "U": "8", "V": "8", "W": "9", "X": "9", "Y": "9", "Z": "9"}
## The letters printed on a keypad digit.
const LETTERS := {"2": "ABC", "3": "DEF", "4": "GHI", "5": "JKL", "6": "MNO", "7": "PQRS", "8": "TUV", "9": "WXYZ"}


## What dialling the word `code` presses: "WANTED5" is "9268335".
static func keypad_digits(code: String) -> String:
	var out := ""
	for ch in normalize(code):
		out += str(KEYPAD.get(ch, ch))
	return out


## Only the digits of what was dialled ("1-555-0102" is "15550102").
static func digits_of(text: String) -> String:
	var out := ""
	for ch in text:
		if ch >= "0" and ch <= "9":
			out += ch
	return out


## The entries whose code, English name or shown name contains every word of `query` (case and
## spaces ignored), best first: a code that starts with it, then the rest in table order. An
## empty query gives everything. `shown` is the name in the display language (`Callable(entry) -> String`).
static func search(entries: Array[CheatEntry], query: String, shown: Callable = Callable()) -> Array[CheatEntry]:
	var q := normalize(query)
	var out: Array[CheatEntry] = []
	if q == "":
		out.append_array(entries)
		return out
	var starts: Array[CheatEntry] = []
	var rest: Array[CheatEntry] = []
	for e in entries:
		if e.code.begins_with(q):
			starts.append(e)
			continue
		var hay := normalize(e.id + " " + e.code)
		if shown.is_valid():
			hay += normalize(str(shown.call(e)))
		if hay.contains(q):
			rest.append(e)
	out.append_array(starts)
	out.append_array(rest)
	return out
