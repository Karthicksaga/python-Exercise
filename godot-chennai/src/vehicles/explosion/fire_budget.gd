class_name FireBudget
extends RefCounted
## How much fire and explosion the preset may draw (decision G-1324; the phone gate: 30 FPS on Low on
## an Adreno 613, so every count is small and pooled). Read from the quality preset's keys
## (`QualitySettings.TABLE`: "fire_sets", "fire_smoke", "blasts", "blast_sprites", "debris",
## "fire_light") by the composition root and handed to `CrashEffects` and `ExplosionFx`; the
## defaults are High's (tests and tools measure the full game).
##
## | preset | fires drawn | smoke puffs a fire | blasts at once | fireball sprites | debris | light |
## | Low    | 1           | 4                  | 1              | 3                | 6      | none  |
## | Medium | 2           | 8                  | 2              | 4                | 10     | one   |
## | High   | 4           | 12                 | 3              | 6                | 16     | one   |

## Burning vehicles drawn with flames at once (the rest still burn, unseen flames).
var fire_sets: int = 4
## Smoke puffs alive per smoking or burning vehicle.
var fire_smoke: int = 12
## Explosions drawn at once (a newer one takes the oldest's place).
var blasts: int = 3
## Fireball sprites per explosion (3-6).
var blast_sprites: int = 6
## Debris chunks per explosion.
var debris: int = 16
## The one flickering fire light (none on Low).
var fire_light: bool = true
## Embers rising from a fire (none on Low).
var embers: bool = true


static func from_values(v: Dictionary) -> FireBudget:
	var b := FireBudget.new()
	b.fire_sets = clampi(int(v.get("fire_sets", b.fire_sets)), 1, CrashEffects.BURNERS)
	b.fire_smoke = clampi(int(v.get("fire_smoke", b.fire_smoke)), 2, 16)
	b.blasts = clampi(int(v.get("blasts", b.blasts)), 1, ExplosionFx.MAX_BLASTS)
	b.blast_sprites = clampi(int(v.get("blast_sprites", b.blast_sprites)), 3, ExplosionFx.MAX_SPRITES)
	b.debris = clampi(int(v.get("debris", b.debris)), 0, ExplosionFx.MAX_DEBRIS)
	b.fire_light = bool(v.get("fire_light", b.fire_light))
	b.embers = b.fire_light
	return b
