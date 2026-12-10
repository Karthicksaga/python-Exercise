## The street's hard cases (decision G-1601; the owner, 8 Dec 2026: "some adult NPCs (not all) have
## the nerve and strength to fight back or start trouble: gangs with props, a tough vendor, an auto
## driver. Different toughness and styles; they chase, surround, block, get knocked down, get up,
## give up and run"). A profile is the kind of fighter a `Combat.Enemy` is (`Combat.apply_profile`):
##
## - `health`, `hit_mult` (their blows), `stun_mult` (how long a hit rocks them: tough ones shake
##   it off sooner), `guard` (the chance a light blow from the front is blocked; two in a row and
##   the guard drops, a heavy blow, a kick or a counter always goes through);
## - `give_up_below` (the share of health under which they give up and run), `floors_to_quit`
##   (knock-downs they take before they run), `morale` (once half their group is down or gone the
##   rest run from this share);
## - `styles` (`Melee.STYLES`), `props` with `prop_share` (how many carry one), `throws` (chappals
##   thrown from out of reach), `surround` (waiting fighters spread round the player instead of
##   bunching), `taunt` (seconds squaring up, shouting, before the first blow: the player can walk
##   away);
## - `cash` [min, max] rupees one drops when knocked down (`cash_of`; owner: "worth less than honest
##   job pay"; a test holds a whole group's most under the smallest job payout).
##
## Children are never in a profile: profiles go only on grown men lent by the street (who are
## checked against the cast's minors twice, `CastPicker.is_minor`, `NpcRules.courage_of`) or on
## the gangs' adult crews. Every number is a game-design estimate. Pure data; no nodes.
class_name StreetToughs
extends RefCounted

const PROFILES := {
	# A street rowdy picking a fight with a passer-by: quick, aggressive, runs once it goes badly.
	"rowdy": {"health": 78.0, "hit_mult": 1.0, "stun_mult": 1.0, "guard": 0.12, "give_up_below": 0.38,
		"floors_to_quit": 2, "morale": 0.65, "styles": ["brawler", "flanker", "feinter"],
		"props": ["stool", "umbrella", "banana_stem", "tiffin", "racket", "mop", "pillow", "bucket", "coconut"], "prop_share": 0.72, "throws": 0,
		"surround": true, "taunt": 1.2, "cash": [10, 35]},
	# A gang crew member (`content.crews`): harder, guards more, stays longer.
	"gang": {"health": 75.0, "hit_mult": 1.1, "stun_mult": 0.9, "guard": 0.2, "give_up_below": 0.2,
		"floors_to_quit": 2, "morale": 0.5, "styles": ["brawler", "flanker", "feinter"],
		"props": ["stool", "banana_stem", "umbrella", "tiffin", "bucket", "cooker_pot", "coconut"], "prop_share": 1.0, "throws": 0,
		"surround": true, "taunt": 0.0, "cash": [15, 40]},
	# A tough vendor defending the stall: the toughest single fighter, ladle or pan in hand.
	"vendor": {"health": 85.0, "hit_mult": 1.15, "stun_mult": 0.8, "guard": 0.22, "give_up_below": 0.3,
		"floors_to_quit": 1, "morale": 0.6, "styles": ["brawler"],
		"props": ["ladle", "pan", "dried_fish", "broom", "cooker_pot", "chapati_pin", "coconut"], "prop_share": 1.0, "throws": 0,
		"surround": false, "taunt": 0.0, "cash": [0, 0]},
	# An auto driver who takes offence: quick hands and feints, a chappal thrown first.
	"auto_driver": {"health": 68.0, "hit_mult": 1.0, "stun_mult": 0.95, "guard": 0.15, "give_up_below": 0.35,
		"floors_to_quit": 1, "morale": 0.6, "styles": ["feinter"],
		"props": ["chappal"], "prop_share": 1.0, "throws": 1,
		"surround": false, "taunt": 1.0, "cash": [20, 45]},
}
## Who a street person is when they fight (by cast id): vendors and shopkeepers defend like the
## vendor, auto drivers argue like one; anyone else who starts trouble is a rowdy.
const PROFILE_BY_PERSON := {
	"tea-vendor": "vendor", "fruit-vendor": "vendor", "vegetable-vendor": "vendor", "flower-vendor": "vendor",
	"shopkeeper-m": "vendor", "street-shop-owner": "vendor", "baker": "vendor",
	"auto-driver": "auto_driver", "cab-driver": "auto_driver",
}
## The people who may start trouble (grown men of these kinds; courage still decides who). Never a
## minor: the sports student is a teen and is not here (a test checks every id against the cast).
const TROUBLE_CAST: Array[String] = ["young-man", "construction-worker", "auto-driver", "delivery-rider",
	"electrician", "plumber", "middle-aged-man", "cab-driver"]
## Seconds a fighter who gave up runs before they are gone, metres off at which they are gone
## sooner, and how fast they run.
const FLEE_FOR := 7.0
const FLEE_GONE := 22.0
const FLEE_SPEED := 4.4
## Squaring up: how close they come, how far the player may walk away before they let it go.
const TAUNT_DISTANCE := 2.4
const TAUNT_LEAVE := 15.0
## How fast he walks up while squaring up (m/s): faster than the player walks (1.4), slower than a
## jog (2.8), so walking off does not shake him and jogging off does.
const TAUNT_WALK := 2.2
## A light blow blocked does this share of its damage; two blocks in a row and the guard drops.
const GUARD_SHARE := 0.25
const GUARD_STREAK := 2
const GUARD_ARC := 1.2
## A chappal throw: the tell's seconds and the distances it is thrown from.
const THROW_WINDUP := 0.65
const THROW_FROM := 4.0
const THROW_TO := 11.0
## Seconds a knocked-out tough (emptied by blows, not a gun) lies before getting up to run.
const KO_FOR := 2.4
## At most this many hard cases in one group (a test holds their cash under a job's pay).
const GROUP_MAX := 3
## Cash on the ground: seconds it stays, how many at once, the pickup reach.
const CASH_STAY := 60.0
const CASH_MAX := 6
const CASH_RADIUS := 1.4


static func has(profile: String) -> bool:
	return PROFILES.has(profile)


static func profile_of(person: String) -> String:
	return str(PROFILE_BY_PERSON.get(person, "rowdy"))


## A stable roll in [0, 1) for fighter `key` (the same fighter decides the same way every time).
static func roll(key: int, salt: int) -> float:
	return NpcRules.roll(key, 600 + salt)


## The prop fighter `key` of `profile` carries, "" for fists.
static func prop_for(profile: String, key: int) -> String:
	var p: Dictionary = PROFILES[profile]
	var props: Array = p["props"]
	if props.is_empty() or roll(key, 1) >= float(p["prop_share"]):
		return ""
	return str(props[clampi(int(roll(key, 2) * props.size()), 0, props.size() - 1)])


static func style_for(profile: String, key: int) -> String:
	var styles: Array = (PROFILES[profile] as Dictionary)["styles"]
	return str(styles[clampi(int(roll(key, 3) * styles.size()), 0, styles.size() - 1)])


## Rupees fighter `key` of `profile` drops when knocked down (0 none).
static func cash_of(profile: String, key: int) -> int:
	var c: Array = (PROFILES[profile] as Dictionary)["cash"]
	return int(c[0]) + int(roll(key, 4) * float(int(c[1]) - int(c[0]) + 1))


## The most one group of hard cases can drop in all (for the pay check).
static func most_cash_per_group() -> int:
	var most := 0
	for k: String in PROFILES:
		most = maxi(most, int(((PROFILES[k] as Dictionary)["cash"] as Array)[1]))
	return most * GROUP_MAX
