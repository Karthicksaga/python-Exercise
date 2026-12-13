class_name HomeListings
extends RefCounted
## The homes for sale, two to three real OSM buildings in each of Anna Nagar, Besant Nagar,
## Velachery and Mylapore (G-233), from `data/homes/listings.json`. The area ids, Tamil names and
## boundaries are those of `data/areas/areas.json` (a test checks each home lies inside its area).

const PATH := "res://data/homes/listings.json"

var listings: Array[HomeListing] = []
## The family home the game starts in (G-2500; `starter` in the data): not in `listings`, which
## are the homes for sale. Null when the data has none.
var starter: HomeListing = null
var error: String = ""
var _by_id: Dictionary[String, HomeListing] = {}


static func load_file(path: String = PATH) -> HomeListings:
	var l := HomeListings.new()
	var d := HomeJson.read(path)
	if d.is_empty():
		l.error = "cannot read %s" % path
		return l
	for a: Variant in HomeJson.array_of(d, "areas"):
		if not (a is Dictionary):
			continue
		var ad: Dictionary = a
		for b: Variant in HomeJson.array_of(ad, "buildings"):
			if not (b is Dictionary):
				continue
			var bd: Dictionary = b
			var at := HomeJson.array_of(bd, "at")
			var item := HomeListing.new()
			item.id = HomeJson.text_of(bd, "id")
			item.osm = HomeJson.int_of(bd, "osm")
			item.at = Vector2(float(at[0]), float(at[1])) if at.size() >= 2 else Vector2.ZERO
			item.area_id = HomeJson.text_of(ad, "id")
			item.area_en = HomeJson.text_of(ad, "en")
			item.area_ta = HomeJson.text_of(ad, "ta")
			item.type_id = HomeJson.text_of(ad, "type")
			if item.id != "" and item.osm != 0 and not l._by_id.has(item.id):
				l.listings.append(item)
				l._by_id[item.id] = item
	var st := HomeJson.dict_of(d, "starter")
	if not st.is_empty():
		var at := HomeJson.array_of(st, "at")
		var near := HomeJson.array_of(st, "door_near")
		var item := HomeListing.new()
		item.id = HomeJson.text_of(st, "id")
		item.osm = HomeJson.int_of(st, "osm")
		item.at = Vector2(float(at[0]), float(at[1])) if at.size() >= 2 else Vector2.ZERO
		item.door_near = Vector2(float(near[0]), float(near[1])) if near.size() >= 2 else Vector2.INF
		item.area_id = "home"
		item.area_en = HomeJson.text_of(st, "en")
		item.area_ta = HomeJson.text_of(st, "ta")
		item.type_id = HomeJson.text_of(st, "type")
		item.starter = true
		if item.id != "" and item.osm != 0 and not l._by_id.has(item.id):
			l.starter = item
			l._by_id[item.id] = item
	return l


## The starting home's listing id ("" when the data has none).
func starter_id() -> String:
	return starter.id if starter != null else ""


## Every home the player can have: the ones for sale and the starting home.
func all() -> Array[HomeListing]:
	var out: Array[HomeListing] = listings.duplicate()
	if starter != null:
		out.append(starter)
	return out


func get_listing(id: String) -> HomeListing:
	return _by_id.get(id)


## The OSM ids of every listed building and of the starting home (the city draws these from their own footprint, never as a
## building-pack model: the door and the board are on that wall, G-2480).
static func osm_ids(path: String = PATH) -> Dictionary[int, bool]:
	var out: Dictionary[int, bool] = {}
	for l in load_file(path).all():
		out[l.osm] = true
	return out
