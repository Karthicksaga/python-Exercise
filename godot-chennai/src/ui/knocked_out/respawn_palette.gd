class_name RespawnPalette
extends RefCounted
## The colours of the knocked-out, busted and wake-up screens: the Kerb Stripe tokens of `UiTheme`
## (G-1200: ink, jasmine, sandstone, amber, chilli). The one colour the theme has no token for is
## the police light bar's blue: `UiTheme.SIREN_BLUE` is used once the theme has it, the prototype's
## blue until then (asked of the theme's owner).

## Blue of the police light bar while `UiTheme` has no `SIREN_BLUE` (the prototype's #3d7bff).
const SIREN_BLUE_FALLBACK := Color(0.239, 0.482, 1.0)


static func ink() -> Color:
	return UiTheme.INK


static func jasmine() -> Color:
	return UiTheme.JASMINE


static func dim() -> Color:
	return UiTheme.SANDSTONE


static func amber() -> Color:
	return UiTheme.AMBER


static func chilli() -> Color:
	return UiTheme.CHILLI


static func panel() -> Color:
	return UiTheme.PANEL


static func siren_red() -> Color:
	return UiTheme.CHILLI


static func siren_blue() -> Color:
	var v: Variant = (UiTheme as Script).get_script_constant_map().get("SIREN_BLUE", null)
	return v as Color if v is Color else SIREN_BLUE_FALLBACK


## The arrest's flash: jasmine at full strength.
static func flash() -> Color:
	return Color(UiTheme.JASMINE, 1.0)
