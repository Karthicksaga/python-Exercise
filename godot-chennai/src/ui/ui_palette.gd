class_name UiPalette
extends Resource
## The colour and type tokens of one UI look (G-1200). The owner chose "Kerb Stripe" (7 Dec 2026,
## the playable prototype `Play.dc.html`): ink ground, night-blue panels, amber for the primary
## action, focus and money, Marina teal for "on" and progress, chilli for danger and health,
## jasmine text, sandstone secondary text, plates with an amber edge (rectangles since G-1209), a yellow-black kerb
## stripe under headings and a condensed italic display face.
##
## Kept as data so another look (the prototype's Cinema Poster or Neon Night) is one more
## `UiPalette` given to `UiTheme.use_palette`, not a second theme. Only Kerb Stripe ships.

@export var id: StringName = &"kerb_stripe"
## The ground behind full-screen pages.
@export var ink: Color = Color("#0B0F1A")
## Panels and plates.
@export var night: Color = Color("#141B2D")
## The primary action, focus and money.
@export var amber: Color = Color("#FFB703")
## "On" and progress (a selected switch, a slider's filled part).
@export var teal: Color = Color("#19D3C5")
## Danger and health.
@export var chilli: Color = Color("#FF4D3D")
## The police light bar's blue (BUSTED).
@export var siren_blue: Color = Color("#3D7BFF")
## Text.
@export var jasmine: Color = Color("#FFF6E5")
## Secondary text.
@export var sandstone: Color = Color("#B9B2A3")
## How opaque a plate is over the 3D view (the prototype's rgba(20,27,45,.94)).
@export_range(0.0, 1.0) var plate_alpha: float = 0.94
## Panel opacity over the city.
@export_range(0.0, 1.0) var panel_alpha: float = 0.9
## Corner radius of plates, chips and panels (rectangles: the owner turned slanted plates down).
@export var radius: int = 6
## The amber edge on the left of a plate, in UI units.
@export var edge: int = 5
## The focus ring, in UI units (always the accent).
@export var focus_width: int = 3
## The display face (headings, plates, tabs): condensed, heavy, italic, upper case.
@export_file("*.ttf", "*.otf", "*.woff2") var display_font: String = "res://assets/fonts/ui/BarlowCondensed-ExtraBoldItalic.ttf"


## The shipped look.
static func kerb_stripe() -> UiPalette:
	return UiPalette.new()
