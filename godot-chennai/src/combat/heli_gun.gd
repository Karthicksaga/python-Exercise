## The helicopter's nose gun (decision G-1920): a fixed forward machine gun for the flyable
## helicopter. Pure rules, like `Arsenal`: rounds, the trigger's cooldown and what a round does at a
## distance; the aim, tracer and damage delivery are `FlightWiring`'s. Game-design estimates: about
## ten rounds a second of 12, so a fighter on the ground goes down in about a second of a steady
## burst, and rounds fade to half over the range. The belt is full on every boarding (the helicopter
## is rearmed on its pad) and does not refill in the air.
class_name HeliGun
extends RefCounted

const MAX_AMMO := 300
## Seconds between rounds (10 a second).
const INTERVAL := 0.1
const DAMAGE := 12.0
const RANGE := 110.0
## Full damage out to this share of the range, down to FALLOFF_TO at the range.
const FALLOFF_FROM := 0.35
const FALLOFF_TO := 0.5
## A round wounds people within this of where it lands, metres (full within CORE).
const SPLASH := 2.4
const CORE := 1.0
## The gun points this far below the nose, radians (about 9 degrees: it hits the ground ahead).
const DEPRESSION := 0.157

var ammo := MAX_AMMO
var _cooldown := 0.0


func tick(dt: float) -> void:
	_cooldown = maxf(0.0, _cooldown - dt)


func ready() -> bool:
	return _cooldown <= 0.0 and ammo > 0


## One round if the trigger is ready and the belt is not empty.
func try_fire() -> bool:
	if not ready():
		return false
	ammo -= 1
	_cooldown = INTERVAL
	return true


func rearm() -> void:
	ammo = MAX_AMMO
	_cooldown = 0.0


## Damage of a round that lands `distance` metres from the muzzle (0 past the range).
static func damage_at_range(distance: float) -> float:
	if distance > RANGE:
		return 0.0
	var full := RANGE * FALLOFF_FROM
	if distance <= full:
		return DAMAGE
	return DAMAGE * lerpf(1.0, FALLOFF_TO, (distance - full) / (RANGE - full))


## What a round of `base` damage does to someone `from_impact` metres from where it landed.
static func splash(base: float, from_impact: float) -> float:
	if from_impact >= SPLASH:
		return 0.0
	if from_impact <= CORE:
		return base
	return base * (1.0 - (from_impact - CORE) / (SPLASH - CORE)) * 0.6
