class_name StartPlaces
extends RefCounted
## Where a new game can begin (owner, 10 Dec 2026: "start the game anywhere ... 8 to 10 starts"). The
## original start (`CityWorld.SPAWN_NEAR`) and up to MAX_STARTS - 1 more in the dense core of the
## world: the places `HeliPadSites.core_sites` gives (police station points at least 3 km apart,
## nearest the middle first), so each is real street with a station and a helicopter pad close by.
## `CityWorld` snaps the pick to the nearest drivable road. A new game picks one at random.

const MAX_STARTS := 10


## Every start, the original first. `source` null: only the original.
static func all(source: WorldSource, original: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array([original])
	if source == null:
		return out
	for p in HeliPadSites.core_sites(source, MAX_STARTS - 1):
		if p.distance_to(original) > HeliPadSites.MIN_GAP * 0.5:
			out.append(p)
	return out


## One start at random (`rng` null: a fresh one).
static func choose(source: WorldSource, original: Vector2, rng: RandomNumberGenerator = null) -> Vector2:
	var list := all(source, original)
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	return list[r.randi_range(0, list.size() - 1)]
