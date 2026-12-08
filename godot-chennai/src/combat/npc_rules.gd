class_name NpcRules
extends RefCounted
## Who can take how much, who fights back and how long a body stays (decision G-1010): the data the
## death rules read, in one table so they are tuned here and nowhere else. Street walkers, crowd
## adults, platform passengers (`NpcReactions`, `StreetReactions`, `Railway`), the fighters' bodies
## (`Fighters`) and the defenders (`CivilianDefenders`) all read it, so a person is the same person
## in the street and at a station. Pure data and lookups; no nodes, safe on worker threads.
##
## A person is a cast entry (`assets/people/people.json`: id, sex, age, child). Children and teens
## are never hurt and never fight (`FightSafety`, AGENTS.md): their courage is 0 and nothing that
## hurts reaches them; the lookups below say so as well, so no caller can get it wrong by data.
## Every number is a game-design estimate, not a measurement.

## Health against blows, bullets and vehicles, by the person's age; a person listed in BY_PERSON
## takes their own number (labourers and guards are harder to put down). The default is the
## Three.js `civilian_health` (`Melee.COMBAT_FEEL`).
const HEALTH := 60.0
const HEALTH_BY_AGE := {"young": 60.0, "middle": 60.0, "elderly": 45.0}
const HEALTH_BY_PERSON := {
	"construction-worker": 80.0, "security-guard": 80.0, "sports-student": 70.0, "jogger": 70.0,
	"electrician": 70.0, "plumber": 70.0, "auto-driver": 70.0, "bus-conductor": 65.0,
	"shopkeeper-m": 70.0, "street-shop-owner": 70.0, "young-man": 70.0, "delivery-rider": 65.0,
	"police-constable": 100.0, "police-inspector": 100.0, "traffic-police": 100.0,
}
## After being knocked down a person gets up with this share of their health and stays that hurt
## for DOWN_MEMORY s: the next beating that empties it kills them. A gun or a fast vehicle that
## empties it kills at once.
const DOWN_RECOVER_SHARE := 0.4
const DOWN_MEMORY := 90.0

## Courage (0..1): the chance that a grown person struck on their feet fights back instead of
## running, and how likely a bystander is to step in. By sex for adults, by person for those whose
## work makes them stand their ground (shopkeepers defend their shop, guards their post).
const COURAGE_BY_SEX := {"male": 0.18, "female": 0.03}
const COURAGE_BY_AGE := {"elderly": 0.0, "teen": 0.0, "child": 0.0}
const COURAGE_BY_PERSON := {
	"shopkeeper-m": 0.65, "street-shop-owner": 0.6, "security-guard": 0.8, "construction-worker": 0.55,
	"auto-driver": 0.45, "cab-driver": 0.35, "bus-conductor": 0.4, "tea-vendor": 0.4,
	"fruit-vendor": 0.35, "vegetable-vendor": 0.3, "electrician": 0.4, "plumber": 0.35,
	"sports-student": 0.45, "jogger": 0.35, "young-man": 0.45, "middle-aged-man": 0.3,
	"delivery-rider": 0.3, "father": 0.3, "baker": 0.3,
}
## What a defender grabs to fight with: a bat from the post or the site, or what is at hand at the
## stall (G-1600: a shopkeeper's broom, a ladle, a pan, a banana stem; nothing sharp); "" fists.
const FIGHT_WEAPON := {
	"shopkeeper-m": "broom", "street-shop-owner": "pan", "security-guard": "bat",
	"construction-worker": "bat", "fruit-vendor": "banana_stem", "vegetable-vendor": "ladle",
	"tea-vendor": "ladle", "baker": "pan",
}
## Against a gun in the player's hand courage is this share (few step up to a gun).
const COURAGE_VS_GUN := 0.25
## Courage at least this high: a bystander may step in for someone struck near by.
const INTERVENE_FROM := 0.55
## Defenders out at once (phone budget: each is a fighter's figure) and when they give up: the
## player this far off, or this long without a blow either way.
const DEFENDERS_MAX := 2
const GIVE_UP_BEYOND := 28.0
const GIVE_UP_AFTER := 25.0

## Bodies (G-1160, the owner's play test of 6 Dec 2026: "they die, but after some time they are
## coming back"): on the street and in a fight a body lies where it fell for as long as the player
## is near; it is cleared (faded over BODY_FADE, out of sight) only once the player is further than
## BODY_GONE_BEYOND from it. At most BODIES_MAX are kept per owner: past it the one furthest from the
## player goes first. Non-graphic: a person lying still, then gone. BODY_STAY is the platform
## passengers' stay (`Railway`, a station's own clean-up), no longer the street's.
const BODY_STAY := 45.0
const BODY_FADE := 2.5
const BODIES_MAX := 10
## The body is posed for this long after the fall; then its skeleton is held (no update cost).
const BODY_SETTLE := 3.0
## A body is cleared only once the player (the camera) is further than this from it, metres:
## beyond the people's drawn reach (`CityLife.PEOPLE_REACH`, 85 m), so nobody sees it go.
const BODY_GONE_BEYOND := 90.0
# A crowd spot whose person died stays empty for the rest of the session (G-1160: before, after
# 600 s the same person stood on the same spot again); `StreetReactions` keeps its key.


static func _is_minor(entry: Dictionary) -> bool:
	return bool(entry.get("child", false)) or str(entry.get("age", "")) in ["child", "teen"]


## Health of a person (`id` the cast id, `entry` their cast data, may be {}).
static func health_of(id: String, entry: Dictionary = {}) -> float:
	if HEALTH_BY_PERSON.has(id):
		return float(HEALTH_BY_PERSON[id])
	return float(HEALTH_BY_AGE.get(str(entry.get("age", "")), HEALTH))


## Courage of a person, 0 for any minor whatever the table says, and 0 without their cast data
## (nobody whose age is unknown is ever lent to a fight).
static func courage_of(id: String, entry: Dictionary = {}) -> float:
	if _is_minor(entry) or FightSafety.protected(id, entry):
		return 0.0
	var age := str(entry.get("age", ""))
	if COURAGE_BY_AGE.has(age):
		return float(COURAGE_BY_AGE[age])
	if COURAGE_BY_PERSON.has(id):
		return float(COURAGE_BY_PERSON[id])
	return float(COURAGE_BY_SEX.get(str(entry.get("sex", "")), 0.0))


## The weapon a defender fights with: "bat", a street prop (`FightProps`) or "fists".
static func weapon_of(id: String) -> String:
	return str(FIGHT_WEAPON.get(id, "fists"))


## A stable roll in [0, 1) for person `key` (the same person decides the same way every time).
static func roll(key: int, salt: int = 0) -> float:
	var h := hash(Vector2i(key, salt))
	return float(posmod(h, 10007)) / 10007.0


## Whether person `key` (cast `id`, `entry`) fights back when struck on their feet by the player;
## `player_armed`: a gun in the player's hand. Deterministic per person.
static func fights_back(key: int, id: String, entry: Dictionary, player_armed: bool) -> bool:
	var c := courage_of(id, entry)
	if player_armed:
		c *= COURAGE_VS_GUN
	return c > 0.0 and roll(key, 1) < c


## Whether a bystander (cast `id`) steps in for someone struck near them.
static func intervenes(key: int, id: String, entry: Dictionary, player_armed: bool) -> bool:
	var c := courage_of(id, entry)
	if c < INTERVENE_FROM or player_armed:
		return false
	return roll(key, 2) < c
