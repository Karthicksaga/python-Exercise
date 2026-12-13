class_name GunStats
extends Resource
## One gun's numbers (the owner, 13 Dec 2026: "more guns, holding and switching like GTA", every gun
## data-driven). One `.tres` per gun in `assets/combat/guns/`, listed in order by
## `assets/combat/guns/catalog.tres` (`GunCatalog`); `Weapons` turns each into the spec Dictionary
## the rules have always used, so the rules, the police, the views and the HUD all read the same
## row. Edit a gun in the inspector or as text; `tests/unit/rules/test_gun_catalog.gd` checks every
## row. Every number is a game-design estimate judged against 100-health enemies, not a measured
## real-world figure. Pure data, no nodes (safe on worker threads once loaded).

## Weapon id (the key everywhere: saves, pickups, police mixes, i18n `weapon.<id>`).
@export var id: String = ""
## Plain English name for logs and old saves; the player sees the catalog's `weapon.<id>`.
@export var display_name: String = ""
## Wheel slot (`WeaponWheel.SLOTS`): 2 sidearm, 3 shotgun, 4 SMG, 5 rifle, 6 bolt rifle.
@export_range(2, 6) var slot: int = 2
## How it is held (`AimPose`): &"sidearm" one hand lowered, both aimed; &"long" stock to the shoulder,
## left hand on the fore-end; &"compact" both hands at the chest.
@export var hold: StringName = &"sidearm"
## Hands on it while only held: 1 (the left joins when aiming) or 2.
@export_range(1, 2) var hands: int = 1
## Where it is carried when not in the hand: &"hip" (right hip) or &"back" (slung across the back).
@export var holster: StringName = &"hip"

@export_group("Damage")
## One hit (one pellet) near, health points.
@export var damage: float = 30.0
## Metres it reaches; nothing beyond.
@export var range_m: float = 40.0
## Seconds between shots (the trigger, the pump or the bolt).
@export var interval: float = 0.3
## Pellets per shot (shotguns).
@export var pellets: int = 1
## Each pellet strays up to this either way, radians.
@export var spread: float = 0.0
## The aim assist's cone, radians (`GunAim.pick`).
@export var aim_assist: float = 0.5
## Damage is full to `falloff_from` of the range, then falls to `falloff_to` at the range.
@export var falloff_from: float = 1.0
@export var falloff_to: float = 1.0

@export_group("Ammunition")
## Most rounds carried.
@export var max_ammo: int = 100
## Rounds a pickup or a bought box gives.
@export var clip: int = 12
## Rounds in the magazine (cylinder, tube, barrels) before a reload.
@export var magazine: int = 12
## Seconds a reload takes.
@export var reload_time: float = 1.4
## Rupees at a dealer.
@export var price: int = 1500

@export_group("Feel")
## The view's kick up (radians), its shake (trauma) and the muzzle flash's size.
@export var recoil_view: float = 0.03
@export var trauma: float = 0.1
@export var flash: float = 1.0
## The hands' kick back (metres) and the muzzle's climb (radians) in the pose.
@export var hand_kick: float = 0.04
@export var muzzle_climb: float = 0.15
## The shot's sound: a `Sound` cue, its pitch and its gain.
@export var sound: String = "shot"
@export var sound_pitch: float = 1.0
@export var sound_gain: float = 1.0

@export_group("Model")
## A model file (GLB, grip at the origin, barrel along +Z, up +Y, metres); "" uses the code-built
## mesh in `WeaponModels`.
@export_file("*.glb") var model: String = ""
## Mesh space: the barrel's end (shots, flash, tracer) and where the left palm holds (fore-end).
@export var muzzle: Vector3 = Vector3(0.0, 0.045, 0.16)
@export var foregrip: Vector3 = Vector3.ZERO

@export_group("People")
## In a fighter's or officer's hand: damage to the player per hit, reach, seconds between shots and
## the best chance to hit.
@export var npc_damage: float = 7.0
@export var npc_range: float = 22.0
@export var npc_interval: float = 1.5
@export var npc_accuracy: float = 0.45
## The distance an armed officer keeps with it (`PoliceTactics`), metres.
@export var police_range: float = 10.0
## Rounds it drops with when an officer or gang member falls.
@export var drop_ammo: int = 12
## Mostly police issue (rare on the street; the dealers do not sell it).
@export var police_issue: bool = false
