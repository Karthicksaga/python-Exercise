class_name ShopCatalog
extends RefCounted
## The shop kinds of the open shop fronts (G-1700): who keeps each kind of shop, what it sells and
## what each thing does (`data/shops/shops.json`). Items reuse `PlaceCatalog.Item` so the bag is the
## places' basket (`PlaceShop`, G-553) and one save holds both. Pure data: worker-thread safe.
##
## Item types: &"food"/&"drink" are eaten or drunk at once (health back); &"produce", &"flower" and
## &"carry" go into the bag; &"play" is done at once (a carrom round, a haircut). A bag item can have
## a later use (`use_of`): health back, or litres of petrol poured into the vehicle.

const PATH := "res://data/shops/shops.json"
## Rupees a litre of petrol costs at a bunk (estimated, Chennai 2026).
const PETROL_PRICE := 105

## A kind of shop: its id, who of the cast can keep it (adults only) and what it sells, in order.
class Kind:
	extends RefCounted
	var id: StringName = &""
	var cast: PackedStringArray = PackedStringArray()
	var items: PackedStringArray = PackedStringArray()


var kinds: Dictionary[StringName, Kind] = {}
var items: Dictionary[String, PlaceCatalog.Item] = {}
## Item id → what using it from the bag does: {"health": n} or {"fuel": litres}.
var uses: Dictionary[String, Dictionary] = {}
## Item id → a game's odds and prize: {"win": 0..1, "prize": rupees}.
var plays: Dictionary[String, Dictionary] = {}
var error: String = ""


static func load_file(path: String = PATH) -> ShopCatalog:
	var out := ShopCatalog.new()
	var json := JSON.new()
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		out.error = "%s could not be read." % path
		return out
	var d: Dictionary = json.data
	var item_rows: Dictionary = d.get("items", {})
	for id: Variant in item_rows:
		var row: Dictionary = item_rows[id]
		var it := PlaceCatalog.Item.new()
		it.id = str(id)
		it.price = int(row.get("price", 0))
		it.unit = str(row.get("unit", "piece"))
		it.type = StringName(str(row.get("type", "carry")))
		it.health = int(row.get("health", 0))
		out.items[it.id] = it
		var use: Variant = row.get("use")
		if use is Dictionary:
			out.uses[it.id] = use as Dictionary
		var play: Variant = row.get("play")
		if play is Dictionary:
			out.plays[it.id] = play as Dictionary
	var kind_rows: Dictionary = d.get("kinds", {})
	for id: Variant in kind_rows:
		var row: Dictionary = kind_rows[id]
		var k := Kind.new()
		k.id = StringName(str(id))
		for c: Variant in row.get("cast", []):
			k.cast.append(str(c))
		for i: Variant in row.get("items", []):
			if out.items.has(str(i)):
				k.items.append(str(i))
			else:
				out.error = "shop kind %s sells unknown item %s" % [id, i]
		out.kinds[k.id] = k
	return out


func kind(id: StringName) -> Kind:
	return kinds.get(id)


func item(id: String) -> PlaceCatalog.Item:
	return items.get(id)


## What using a bag item does ({} when it cannot be used).
func use_of(id: String) -> Dictionary:
	return uses.get(id, {})


## The bag items that give health back when used, best first.
func healing_items() -> PackedStringArray:
	var ids: Array[String] = []
	for id: String in uses:
		if int(uses[id].get("health", 0)) > 0:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return int(uses[a].get("health", 0)) > int(uses[b].get("health", 0)))
	return PackedStringArray(ids)


## The ACTION word for buying an item (`shop.act.*` keys).
static func verb_of(it: PlaceCatalog.Item) -> String:
	match it.type:
		&"food":
			return "eat"
		&"drink":
			return "drink"
		&"play":
			return "play"
	return "buy"
