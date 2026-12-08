class_name ShopsWiring
extends RefCounted
## Wires the open shops and petrol (G-1700, G-1711) into the game, the way `Main._add_places` wires
## the places: the purse is the mission session's (`MissionRunner.charge`/`earn`), the health the
## fight rules', the bag the places' basket, the toasts the mission HUD's, the ACTION button the
## walking controls'. Kept out of `main.gd` so the composition root's edit is one call.


## Adds `ShopsLayer` and `FuelWiring` to the world. "" or what went wrong.
static func add(main: Main) -> String:
	if main.world == null or main.rig == null or main.life == null:
		return ""
	var shops := ShopsLayer.make(main.world, main.rig.body, main.life.pool)
	var body := main.rig.body
	var drive := main.play_wiring.driving if main.play_wiring != null else null
	shops.on_foot = func() -> bool: return body.is_on_foot() and not body.swimming and (drive == null or drive.mode() == &"foot")
	main.rig.controls.action_context.add_source(shops.offer)
	var places := main.places
	if places != null:
		shops.bag_of = func() -> PlaceShop: return places.shop
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null:
		shops.money_of = func() -> int: return layer.session.runner.balance() if layer.session != null else 0
		shops.charge = func(rupees: int) -> void:
			if layer.session != null:
				layer.session.runner.charge(rupees)
				layer.session.save()
		shops.earn = func(rupees: int) -> void:
			if layer.session != null:
				layer.session.runner.earn(rupees)
				layer.session.save()
		shops.toast = func(title: String, detail: String, seconds: float) -> void:
			if layer.hud != null:
				layer.hud.toast(title, detail, seconds)
	if main.combat != null and main.combat.combat != null:
		var fight := main.combat.combat
		shops.heal = func(amount: float) -> void: fight.health = minf(Combat.PLAYER_MAX_HEALTH, fight.health + amount)
		shops.health_of = func() -> float: return fight.health
	main.world.add_child(shops)
	shops.active = main.state == &"play"
	main.state_changed.connect(func(s: StringName) -> void: shops.active = s == &"play")
	main.title.new_game_requested.connect(shops.new_game)
	var error := await shops.prepare()
	if error != "":
		return error
	if drive != null:
		var fuel := FuelWiring.make(drive, main.play_wiring.controls, shops, shops.bunks)
		fuel.bag_of = shops.the_bag
		main.world.add_child(fuel)
		fuel.active = main.state == &"play"
		main.state_changed.connect(func(s: StringName) -> void: fuel.active = s == &"play")
		main.rig.controls.action_context.add_source(fuel.offer)
	return ""
