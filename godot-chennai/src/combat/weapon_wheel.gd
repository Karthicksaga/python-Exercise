class_name WeaponWheel
extends RefCounted
## The weapon wheel's rules (13 Dec 2026, the owner: "holding and switching guns similar to the GTA
## style"). Pure logic: what the wheel shows, in which order, and what the quick switches pick. The
## wheel's picture is `WeaponWheelView` (ui), the input `WeaponSwitch` (app).
##
## - The wheel shows hands free (fists, always slot 0) and only what the player can take out now
##   (`ArmsWiring.drawable`: guns picked up or bought that have rounds, the bat, a street prop held),
##   one sector each, clockwise from the top in slot order: 0 fists, 1 the bat or a prop, 2 one-handed
##   guns, 3 shotguns, 4 the SMG, 5 rifles, 6 the bolt-action rifle.
## - Number keys pick a slot; pressed again they step through the guns in that slot.
## - The mouse wheel, the touch tap and the pad's tap step through the same list as DRAW.

const SLOT_COUNT := 7
## While the wheel is open the game runs at this share of its speed (GTA's slow-down).
const TIME_SCALE := 0.3
## A press held this long (seconds of real time) opens the wheel instead of stepping.
const HOLD_TIME := 0.3
## The pointer must be this far from the wheel's centre (share of its radius) to pick a sector.
const DEAD_ZONE := 0.22


## The wheel's entries: "" (fists) first, then each drawable weapon by slot (stable within a slot).
static func entries(drawable: Array[String]) -> Array[String]:
	var out: Array[String] = [""]
	for slot in range(1, SLOT_COUNT):
		for id in drawable:
			if Weapons.slot_of(id) == slot and not out.has(id):
				out.append(id)
	return out


## The entry `dir` steps (+1 next, -1 back) from `current` round `list`.
static func step(list: Array[String], current: String, dir: int) -> String:
	if list.is_empty():
		return ""
	var at := list.find(current)
	if at < 0:
		return list[0] if dir > 0 else list[list.size() - 1]
	return list[posmod(at + dir, list.size())]


## Number key `slot`: the first weapon in that slot, or the next one there when one of them is out
## already; `current` again when the slot is empty (slot 0 is always hands free).
static func pick_slot(list: Array[String], current: String, slot: int) -> String:
	if slot <= 0:
		return ""
	var in_slot: Array[String] = []
	for id in list:
		if id != "" and Weapons.slot_of(id) == slot:
			in_slot.append(id)
	if in_slot.is_empty():
		return current
	var at := in_slot.find(current)
	return in_slot[(at + 1) % in_slot.size()] if at >= 0 else in_slot[0]


## The sector under a pointer at `offset` from the wheel's centre (screen axes, y down) on a wheel
## of `radius` with `count` sectors, clockwise from the top; -1 inside the dead zone.
static func sector_at(offset: Vector2, radius: float, count: int) -> int:
	if count <= 0 or offset.length() < radius * DEAD_ZONE:
		return -1
	var a := atan2(offset.x, -offset.y)
	var span := TAU / float(count)
	return posmod(roundi(a / span), count)


## The middle of sector `i` of `count`, as a unit direction on screen (y down).
static func sector_dir(i: int, count: int) -> Vector2:
	var a := TAU * float(i) / float(maxi(1, count))
	return Vector2(sin(a), -cos(a))
