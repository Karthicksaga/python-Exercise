class_name GunCatalog
extends Resource
## Every gun in the game, in wheel order (`assets/combat/guns/catalog.tres`). Add a gun: make its
## `GunStats` `.tres` beside the others, list it here, add `weapon.<id>` and `weapon_short.<id>` to
## both i18n catalogs. `Weapons` reads it once.

const PATH := "res://assets/combat/guns/catalog.tres"

@export var guns: Array[GunStats] = []
