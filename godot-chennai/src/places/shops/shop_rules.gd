class_name ShopRules
extends RefCounted
## What buying at an open shop or a petrol bunk does (G-1700, G-1711). Pure rules: the game passes
## the money, the bag (`PlaceShop`, the places' basket, G-553) and a dice roll in, and applies the
## outcome (charge, pay a prize, give health, pour petrol). No nodes.
##
## Outcomes are Dictionaries {ok, reason, cost, health, prize, item, won}: `reason` &"" when bought,
## &"poor", &"full" (the bag holds BASKET_MAX of it) or &"none".


## Buys one of `item_id`. `roll` (0..1) decides a game (`ShopCatalog.plays`): a win pays the prize.
static func buy(catalog: ShopCatalog, bag: PlaceShop, item_id: String, balance: int, roll: float) -> Dictionary:
	var item := catalog.item(item_id)
	var out := bag.buy(item, balance)
	out["prize"] = 0
	out["won"] = false
	if not bool(out["ok"]):
		return out
	var play := catalog.plays.get(item_id, {}) as Dictionary
	if not play.is_empty():
		var won := roll < float(play.get("win", 0.0))
		out["won"] = won
		out["prize"] = int(play.get("prize", 0)) if won else 0
	return out


## Litres of petrol bought for at most `rupees` (0: a full tank) into a tank with `space` litres of
## room, with `balance` rupees in the purse: {litres, cost}. Litres are rounded down to 0.1 L.
static func petrol_quote(space: float, balance: int, rupees: int = 0) -> Dictionary:
	var budget := balance if rupees <= 0 else mini(rupees, balance)
	var litres := minf(space, float(budget) / ShopCatalog.PETROL_PRICE)
	litres = floorf(litres * 10.0) / 10.0
	var cost := ceili(litres * ShopCatalog.PETROL_PRICE)
	if cost > balance:
		litres = maxf(0.0, litres - 0.1)
		cost = ceili(litres * ShopCatalog.PETROL_PRICE)
	return {"litres": litres, "cost": cost if litres > 0.0 else 0}


## Uses one bag item: takes it out of the bag and says what it does ({} when the bag has none or it
## has no use).
static func use(catalog: ShopCatalog, bag: PlaceShop, item_id: String) -> Dictionary:
	var effect := catalog.use_of(item_id)
	if effect.is_empty() or bag.count(item_id) <= 0:
		return {}
	var left := bag.count(item_id) - 1
	if left > 0:
		bag.basket[item_id] = left
	else:
		bag.basket.erase(item_id)
	return effect
