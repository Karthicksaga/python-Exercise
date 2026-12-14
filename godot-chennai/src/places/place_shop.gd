class_name PlaceShop
extends RefCounted
## Buying at the places (decision G-553): the rules and what the player carries home.
##
## Food and drink are eaten on the spot and give health back; vegetables, fruit and flowers go
## into the basket (counted per item, kept in the save). This only decides: the game takes the
## money from the mission session's purse and gives the health to the fight rules.
##
## Outcomes are Dictionaries {ok, reason, cost, health, item}: `reason` is &"" when bought,
## &"poor" with too little money, &"full" when the basket holds `BASKET_MAX` of that item already.

## The save file's section (`SaveStore.section`).
const SECTION := "chennai-places-v1"
## The most of one item the basket holds.
const BASKET_MAX := 20

var basket: Dictionary[String, int] = {}
## Rupees spent at the places and things eaten or drunk, for the journal of a later day and tests.
var spent: int = 0
var eaten: int = 0


func _init(saved: Variant = null) -> void:
	if saved is Dictionary:
		var d: Dictionary = saved
		var b: Variant = d.get("basket")
		if b is Dictionary:
			for key: Variant in b as Dictionary:
				var n := int((b as Dictionary)[key])
				if n > 0:
					basket[str(key)] = mini(n, BASKET_MAX)
		spent = maxi(0, int(d.get("spent", 0)))
		eaten = maxi(0, int(d.get("eaten", 0)))


static func load_from(store: SaveStore) -> PlaceShop:
	return PlaceShop.new(store.section(SECTION))


func to_save() -> Dictionary:
	return {"basket": basket.duplicate(), "spent": spent, "eaten": eaten}


## Writes the section: the file is read again first, so nothing else in it is lost.
func save(path: String = SaveStore.DEFAULT_PATH) -> Error:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, to_save())
	return store.write()


## Whether `balance` rupees buy one unit of the item now.
func can_buy(item: PlaceCatalog.Item, balance: int) -> bool:
	return item != null and balance >= item.price and (item.consumed() or count(item.id) < BASKET_MAX)


## Buys one unit: the outcome; the basket and the counters change only when `ok`.
func buy(item: PlaceCatalog.Item, balance: int) -> Dictionary:
	var out := {"ok": false, "reason": &"", "cost": 0, "health": 0, "item": item.id if item != null else ""}
	if item == null:
		out["reason"] = &"none"
		return out
	if balance < item.price:
		out["reason"] = &"poor"
		return out
	if not item.consumed() and count(item.id) >= BASKET_MAX:
		out["reason"] = &"full"
		return out
	out["ok"] = true
	out["cost"] = item.price
	spent += item.price
	if item.consumed():
		out["health"] = item.health
		eaten += 1
	else:
		basket[item.id] = count(item.id) + 1
	return out


func count(item_id: String) -> int:
	return int(basket.get(item_id, 0))


## Everything in the basket, counted.
func total() -> int:
	var n := 0
	for id: String in basket:
		n += basket[id]
	return n


## NEW GAME: an empty basket.
func clear() -> void:
	basket.clear()
	spent = 0
	eaten = 0
