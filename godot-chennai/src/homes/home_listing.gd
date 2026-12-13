class_name HomeListing
extends RefCounted
## One home for sale in the world: a real OSM building (`osm`, its way id) in a named area, with
## the kind of home it becomes (`type_id`). Which buildings, per area, is the data file
## `data/homes/listings.json`.

var id: String = ""
var osm: int = 0
## The building's centre in world metres (a hint to find its chunk quickly).
var at: Vector2 = Vector2.ZERO
var area_id: String = ""
var area_en: String = ""
var area_ta: String = ""
var type_id: String = ""
## Where the door should be (world metres): the door slides along its wall towards this point
## (the starting home's GO INSIDE spot, G-2500). INF: the middle of the wall.
var door_near: Vector2 = Vector2.INF
## The family home the game starts in: owned from the start, never for sale (G-2500).
var starter: bool = false
