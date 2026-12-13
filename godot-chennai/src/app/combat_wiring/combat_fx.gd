class_name CombatFx
extends RefCounted
## The combat wiring's calls into the fight's visuals (`agent/godot-combat-visuals`, G-430…G-435):
## strike, flinch and carry poses on `CombatFigure`s, `HitPuffs`, `WeaponModels` in hand. Only null
## checks here (a figure whose model is not loaded, no puffs in a headless rules test), so the
## wiring reads the same with and without models.


## A blow on a figure: &"jab", &"cross", &"hook" (fists) or &"bat"; `side` 1 the right hand.
## `windup` (seconds, above zero): when the blow lands, e.g. an enemy's telegraphed swing, so the
## fist arrives when the rules land it (G-954; it arrived after the player's 0.12 s before).
static func strike(figure: CombatFigure, kind: StringName, side: int = 1, windup: float = -1.0) -> bool:
	if figure == null or figure.poser == null:
		return false
	# A hook by name stays posed (its first clip read as a lunge, G-628); the combat file's hook
	# clip draws it where the figure has it (G-954).
	var shown := &"mix_hook" if kind == &"hook" and figure.has_action(&"mix_hook") else kind
	figure.play_strike(shown, side, windup)
	return true


## A kick on a figure: &"front_kick" or &"low_kick"; `windup` as `strike` (else the player's).
static func kick(figure: CombatFigure, kind: StringName, side: int = 1, windup: float = -1.0) -> bool:
	if figure == null or figure.poser == null:
		return false
	var w := windup if windup > 0.0 else Strikes.windup(String(kind))
	var r := Strikes.recover(String(kind))
	figure.play_kick(kind, side, w, r)
	return true


## Break off a blow or kick being wound up (an enemy's feint, G-952).
static func feint(figure: CombatFigure) -> void:
	if figure != null:
		figure.cancel_strike()
		figure.cancel_kick()


## Hold or release the raised-forearms guard pose.
static func block(figure: CombatFigure, on: bool) -> void:
	if figure != null:
		figure.set_blocking(on)


## Lean to dodge an incoming strike (`dir_sign`: -1 left, 1 right, or backward when `back` is true).
static func dodge(figure: CombatFigure, dir_sign: float, back: bool = false) -> void:
	if figure != null:
		figure.play_dodge(dir_sign, back)


static func parry(figure: CombatFigure) -> void:
	if figure != null:
		figure.play_block_parry()


## A figure reels from a blow struck from `from` (scene point).
static func flinch(figure: CombatFigure, from: Vector3, strength: float) -> void:
	if figure != null and figure.poser != null:
		figure.play_flinch(from, strength)


## Drop a blow that has not finished (knocked out, into a vehicle).
static func cancel(figure: CombatFigure) -> void:
	if figure != null:
		figure.cancel_strike()


static func striking(figure: CombatFigure) -> bool:
	return figure != null and figure.is_striking()


static func carry(figure: CombatFigure, on: bool, kind: StringName = &"box") -> void:
	if figure != null and figure.poser != null:
		figure.carry(on, kind)


## A puff where a blow lands (`puffs` null: none drawn).
static func puff(puffs: HitPuffs, at: Vector3, normal: Vector3, strength: float) -> void:
	if puffs != null:
		puffs.spawn(at, normal, strength)


## The weapon in a figure's hand (&"" takes it away).
## The guns carried on the body (13 Dec 2026): a one-handed gun on the right hip, a long gun slung
## on the back (&"" none); each shows while it is not the one in the hand.
static func holsters(figure: CombatFigure, hip: StringName, back: StringName) -> void:
	if figure == null or figure.poser == null:
		return
	WeaponModels.set_holstered(figure, &"hip", hip)
	WeaponModels.set_holstered(figure, &"back", back)


static func hold(figure: CombatFigure, weapon: StringName) -> void:
	if figure == null or figure.poser == null:
		return
	if weapon == &"":
		# A gun goes back to its holster along the draw's path (13 Dec 2026); anything else at once.
		WeaponModels.stow(figure)
	elif WeaponModels.held(figure) != weapon:
		WeaponModels.attach(figure, weapon)
