## Funny, blunt things grabbed off the street to fight with (decision G-1600; the owner, 8 Dec 2026:
## "funny, blunt props as weapons ... STRICTLY NO knives, sickles, blades or anything sharp"). Each
## is a melee weapon in `Weapons`' spec shape (so `Weapons.spec`, `Arsenal.melee`, the drops and the
## pickups take it as they take the bat) plus what makes it feel like itself:
##
## - `windup`/`recover`: the swing's timing (a chappal slaps at once, a frying pan is a big slow
##   swing whose wind-up is the tell);
## - `stun`/`knock`/`heavy`: what a hit does to the one struck (`Melee.hit_reaction`); `floors`: a
##   hit knocks a standing fighter off their feet (the pan, the stool); `sweep`: it hits everyone in
##   its arc, not just the nearest (the coconut-leaf broom, the banana stem);
## - `enemy_damage`: what it does to the player in a fighter's hand (fists 6, the bat 10);
## - `uses`: hits before it breaks (0 never: a plastic stool cracks, a banana stem splits, an
##   umbrella folds), `throw`: thrown at someone out of reach (the chappal);
## - `hold`: how it is carried (`WeaponModels.HOLD`), `sound`: the material it hits with
##   (`PropSounds`), `feel`: the blow's feel (`MeleeFeel.blow`).
##
## Nothing here is sharp or pointed: no blade, no spike, no broken glass (the bottle prop of G-433
## was retired for this reason). Names are plain English nouns and no brand. Every number is a
## game-design estimate judged against fists (34 a blow) and the bat (50), not a measurement.
## Pure data; no nodes.
class_name FightProps
extends RefCounted

const IDS: Array[String] = ["broom", "ladle", "pan", "chappal", "umbrella", "racket", "stool", "tiffin", "dried_fish", "banana_stem",
	"coconut", "mop", "cooker_pot", "pillow", "bucket", "chapati_pin"]

## A chappal thrown: metres a second, the furthest it flies, its damage and the reaction it gives.
const THROW_SPEED := 13.0
const THROW_RANGE := 12.0
const THROW_DAMAGE := 8.0
## Metres between a thrown chappal and a body for it to hit.
const THROW_RADIUS := 0.55

const TABLE := {
	# Coconut-leaf broom: long, quick, weak; sweeps everyone in front back a step.
	"broom": {"name": "Broom", "damage": 14.0, "range": 2.45, "interval": 0.4, "windup": 0.14, "recover": 0.22,
		"stun": 0.5, "knock": 0.9, "heavy": false, "floors": false, "sweep": true, "enemy_damage": 3.0, "uses": 0,
		"throw": false, "hold": "shoulder", "sound": "swish",
		"feel": {"knock": 1.6, "react": 1.2, "hit_stop": 0.03, "trauma": 0.14, "fov": 0.0, "puff": 1.3, "weight": 0.2}},
	# Dosa ladle (karandi): short, fast, a metal clink.
	"ladle": {"name": "Ladle", "damage": 22.0, "range": 1.9, "interval": 0.34, "windup": 0.1, "recover": 0.2,
		"stun": 0.32, "knock": 0.25, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 5.0, "uses": 0,
		"throw": false, "hold": "low", "sound": "clink",
		"feel": {"knock": 1.0, "react": 1.1, "hit_stop": 0.035, "trauma": 0.18, "fov": 0.0, "puff": 0.9, "weight": 0.3}},
	# Frying pan: slow and huge; a hit floors a standing fighter with a ringing bong.
	"pan": {"name": "Frying pan", "damage": 46.0, "range": 1.95, "interval": 0.85, "windup": 0.3, "recover": 0.42,
		"stun": 1.1, "knock": 1.2, "heavy": true, "floors": true, "sweep": false, "enemy_damage": 13.0, "uses": 0,
		"throw": false, "hold": "low", "sound": "bong",
		"feel": {"knock": 1.2, "react": 1.65, "hit_stop": 0.085, "trauma": 0.42, "fov": 3.0, "puff": 1.5, "weight": 1.0}},
	# Rubber chappal: a stinging slap at once; thrown at anyone out of reach.
	"chappal": {"name": "Chappal", "damage": 10.0, "range": 1.7, "interval": 0.28, "windup": 0.08, "recover": 0.16,
		"stun": 0.45, "knock": 0.15, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 2.0, "uses": 0,
		"throw": true, "hold": "low", "sound": "slap",
		"feel": {"knock": 0.6, "react": 1.15, "hit_stop": 0.025, "trauma": 0.12, "fov": 0.0, "puff": 0.7, "weight": 0.1}},
	# A long black umbrella, folded, the tip capped: a whippy swing; it folds up after a few hits.
	"umbrella": {"name": "Umbrella", "damage": 26.0, "range": 2.3, "interval": 0.5, "windup": 0.16, "recover": 0.26,
		"stun": 0.4, "knock": 0.5, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 6.0, "uses": 6,
		"throw": false, "hold": "shoulder", "sound": "thwap",
		"feel": {"knock": 1.1, "react": 1.3, "hit_stop": 0.04, "trauma": 0.22, "fov": 1.2, "puff": 1.0, "weight": 0.4}},
	# Badminton racket: light and quick with a twang; the frame bends.
	"racket": {"name": "Racket", "damage": 12.0, "range": 2.0, "interval": 0.32, "windup": 0.1, "recover": 0.2,
		"stun": 0.35, "knock": 0.3, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 3.0, "uses": 5,
		"throw": false, "hold": "shoulder", "sound": "twang",
		"feel": {"knock": 0.8, "react": 1.1, "hit_stop": 0.03, "trauma": 0.14, "fov": 0.0, "puff": 0.8, "weight": 0.15}},
	# Plastic stool held by a leg: a big swing that knocks people over; it cracks after three.
	"stool": {"name": "Plastic stool", "damage": 38.0, "range": 2.0, "interval": 0.8, "windup": 0.28, "recover": 0.4,
		"stun": 0.9, "knock": 1.4, "heavy": true, "floors": true, "sweep": false, "enemy_damage": 11.0, "uses": 3,
		"throw": false, "hold": "low", "sound": "plastic",
		"feel": {"knock": 1.5, "react": 1.6, "hit_stop": 0.07, "trauma": 0.36, "fov": 2.4, "puff": 1.5, "weight": 0.8}},
	# Steel tiffin carrier swung by its handle: a clanking middleweight; it bursts open after four.
	"tiffin": {"name": "Tiffin box", "damage": 30.0, "range": 1.9, "interval": 0.6, "windup": 0.2, "recover": 0.3,
		"stun": 0.6, "knock": 0.7, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 8.0, "uses": 4,
		"throw": false, "hold": "low", "sound": "clank",
		"feel": {"knock": 1.1, "react": 1.4, "hit_stop": 0.05, "trauma": 0.26, "fov": 1.2, "puff": 1.1, "weight": 0.55}},
	# A big dried fish (karuvadu): a floppy slap that leaves them reeling from the smell.
	"dried_fish": {"name": "Dried fish", "damage": 16.0, "range": 1.95, "interval": 0.4, "windup": 0.12, "recover": 0.22,
		"stun": 0.75, "knock": 0.3, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 4.0, "uses": 5,
		"throw": false, "hold": "low", "sound": "slap",
		"feel": {"knock": 0.8, "react": 1.35, "hit_stop": 0.035, "trauma": 0.16, "fov": 0.0, "puff": 1.0, "weight": 0.2}},
	# A thick banana stem (vaazhai thandu): a soft heavy thud that sweeps; it splits after two.
	"banana_stem": {"name": "Banana stem", "damage": 28.0, "range": 2.15, "interval": 0.65, "windup": 0.22, "recover": 0.34,
		"stun": 0.7, "knock": 0.9, "heavy": false, "floors": false, "sweep": true, "enemy_damage": 7.0, "uses": 2,
		"throw": false, "hold": "shoulder", "sound": "thud",
		"feel": {"knock": 1.3, "react": 1.45, "hit_stop": 0.05, "trauma": 0.28, "fov": 1.2, "puff": 1.6, "weight": 0.6}},
	# Whole green tender coconut (elaneer): heavy bonk and chuckable across the street.
	"coconut": {"name": "Coconut", "damage": 24.0, "range": 1.75, "interval": 0.42, "windup": 0.14, "recover": 0.24,
		"stun": 0.9, "knock": 1.1, "heavy": true, "floors": false, "sweep": false, "enemy_damage": 7.0, "uses": 3,
		"throw": true, "hold": "low", "sound": "thud",
		"feel": {"knock": 1.35, "react": 1.4, "hit_stop": 0.055, "trauma": 0.3, "fov": 1.6, "puff": 1.25, "weight": 0.65}},
	# Soggy street mop: wide sloppy sweep that sends a whole group sliding back.
	"mop": {"name": "Wet mop", "damage": 18.0, "range": 2.4, "interval": 0.54, "windup": 0.18, "recover": 0.26,
		"stun": 0.65, "knock": 1.35, "heavy": false, "floors": false, "sweep": true, "enemy_damage": 5.0, "uses": 5,
		"throw": false, "hold": "shoulder", "sound": "splash",
		"feel": {"knock": 1.5, "react": 1.3, "hit_stop": 0.04, "trauma": 0.2, "fov": 1.0, "puff": 1.4, "weight": 0.4}},
	# Giant kitchen cooker pot: colossal metallic gong slam that floors everyone in front.
	"cooker_pot": {"name": "Cooker pot", "damage": 44.0, "range": 2.0, "interval": 0.88, "windup": 0.29, "recover": 0.42,
		"stun": 1.05, "knock": 1.45, "heavy": true, "floors": true, "sweep": false, "enemy_damage": 12.0, "uses": 4,
		"throw": false, "hold": "low", "sound": "bong",
		"feel": {"knock": 1.55, "react": 1.7, "hit_stop": 0.09, "trauma": 0.44, "fov": 3.2, "puff": 1.65, "weight": 1.0}},
	# Hostel bolster pillow: tiny sting, ridiculous comedic flying push and fluff cloud.
	"pillow": {"name": "Bolster pillow", "damage": 11.0, "range": 2.05, "interval": 0.36, "windup": 0.12, "recover": 0.2,
		"stun": 0.8, "knock": 1.75, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 3.0, "uses": 6,
		"throw": false, "hold": "shoulder", "sound": "thwap",
		"feel": {"knock": 1.9, "react": 1.45, "hit_stop": 0.045, "trauma": 0.24, "fov": 1.5, "puff": 2.0, "weight": 0.35}},
	# Plastic hostel bucket: hollow boing knockdown that pops fighters off their feet.
	"bucket": {"name": "Plastic bucket", "damage": 32.0, "range": 1.95, "interval": 0.72, "windup": 0.24, "recover": 0.36,
		"stun": 0.85, "knock": 1.35, "heavy": true, "floors": true, "sweep": false, "enemy_damage": 9.0, "uses": 4,
		"throw": false, "hold": "low", "sound": "boing",
		"feel": {"knock": 1.45, "react": 1.55, "hit_stop": 0.065, "trauma": 0.34, "fov": 2.2, "puff": 1.5, "weight": 0.75}},
	# Wooden chapati rolling pin: rapid comedy kitchen whacks that never break.
	"chapati_pin": {"name": "Chapati pin", "damage": 20.0, "range": 1.8, "interval": 0.26, "windup": 0.08, "recover": 0.16,
		"stun": 0.52, "knock": 0.55, "heavy": false, "floors": false, "sweep": false, "enemy_damage": 5.0, "uses": 0,
		"throw": false, "hold": "low", "sound": "thud",
		"feel": {"knock": 0.9, "react": 1.2, "hit_stop": 0.03, "trauma": 0.15, "fov": 0.0, "puff": 0.9, "weight": 0.25}},
}
## Extra seconds a fighter takes to wind up with each prop on top of the usual 0.4 s, so the
## heavier the prop, the longer the tell (the pan and the stool are the most readable).
const ENEMY_WINDUP := {"broom": 0.0, "ladle": 0.0, "pan": 0.25, "chappal": 0.0, "umbrella": 0.05, "racket": 0.0,
	"stool": 0.22, "tiffin": 0.1, "dried_fish": 0.0, "banana_stem": 0.12,
	"coconut": 0.04, "mop": 0.06, "cooker_pot": 0.24, "pillow": 0.0, "bucket": 0.18, "chapati_pin": 0.0}

static var _specs: Dictionary = {}


static func is_prop(id: Variant) -> bool:
	return (id is String or id is StringName) and TABLE.has(str(id))


## The prop as a `Weapons` spec (the keys every melee weapon has) with its own keys added.
static func spec(id: String) -> Dictionary:
	if not _specs.has(id):
		var row: Dictionary = (TABLE[id] as Dictionary).duplicate(true)
		row["id"] = id
		row["kind"] = "melee"
		row["prop"] = true
		row["pellets"] = 1
		row["spread"] = 0.0
		row["aim_assist"] = 1.25 if bool(row["sweep"]) else 1.2
		row["falloff_from"] = 1.0
		row["falloff_to"] = 1.0
		row["max_ammo"] = 0
		row["clip"] = 0
		row["price"] = 0
		_specs[id] = row
	return _specs[id]


static func windup(id: String) -> float:
	return float((TABLE[id] as Dictionary)["windup"])


static func recover(id: String) -> float:
	return float((TABLE[id] as Dictionary)["recover"])


## {stun, knock, heavy} of a hit with the prop (the `Melee.hit_reaction` shape).
static func reaction(id: String) -> Dictionary:
	var row: Dictionary = TABLE[id]
	return {"stun": row["stun"], "knock": row["knock"], "heavy": row["heavy"]}


## The blow's feel (`MeleeFeel.BLOWS` shape).
static func feel(id: String) -> Dictionary:
	return (TABLE[id] as Dictionary)["feel"]


static func floors(id: String) -> bool:
	return is_prop(id) and bool((TABLE[id] as Dictionary)["floors"])


static func sweeps(id: String) -> bool:
	return is_prop(id) and bool((TABLE[id] as Dictionary)["sweep"])


static func throwable(id: String) -> bool:
	return is_prop(id) and bool((TABLE[id] as Dictionary)["throw"])


## Hits before it breaks; 0 never.
static func uses(id: String) -> int:
	return int((TABLE[id] as Dictionary)["uses"])


static func enemy_damage(id: String) -> float:
	return float((TABLE[id] as Dictionary)["enemy_damage"])


static func enemy_windup(id: String) -> float:
	return float(ENEMY_WINDUP.get(id, 0.0))


static func sound(id: String) -> String:
	return str((TABLE[id] as Dictionary)["sound"])
