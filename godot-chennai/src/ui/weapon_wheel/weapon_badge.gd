class_name WeaponBadge
extends Control
## The weapon in hand on the HUD (13 Dec 2026): its silhouette (`WeaponIcon`) and, for a gun, the
## rounds in the magazine over the rounds carried besides ("12 | 36"), or RELOAD with a bar while
## reloading. Hidden with the hands free. Redrawn only when something it shows changes.

const SIZE := Vector2(132, 30)

var weapon: String = ""
## The weapon's short name (shown for a club or prop).
var label: String = ""
var loaded: int = 0
var reserve: int = 0
var gun: bool = false
## 1 when not reloading, else how far the reload has got.
var reload: float = 1.0


func _init() -> void:
	name = "WeaponBadge"
	custom_minimum_size = SIZE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## What is in hand: "" hides the badge.
func show_weapon(id: String, short_name: String, is_gun: bool, in_mag: int, carried: int, reload_share: float) -> void:
	var share := snappedf(reload_share, 0.05)
	label = short_name
	if id == weapon and is_gun == gun and in_mag == loaded and carried == reserve and share == reload and visible == (id != ""):
		return
	weapon = id
	gun = is_gun
	loaded = in_mag
	reserve = carried
	reload = share
	visible = id != ""
	queue_redraw()


## The text beside the icon.
func text() -> String:
	if not gun:
		return label
	if reload < 1.0:
		return Tr.t("hud.reload")
	return "%d | %d" % [loaded, reserve]


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, UiTheme.GLASS_FILL)
	var icon := Rect2(Vector2(4, 4), Vector2(size.y * 1.9, size.y - 8))
	WeaponIcon.draw(self, StringName(weapon), icon, UiTheme.JASMINE)
	var font := UiTheme.font(true)
	var fs := 14
	var x := icon.end.x + 6.0
	var colour := UiTheme.CHILLI if gun and loaded == 0 and reload >= 1.0 else UiTheme.JASMINE
	draw_string(font, Vector2(x, size.y * 0.5 + fs * 0.35), text(), HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 4.0, fs, colour)
	if gun and reload < 1.0:
		draw_rect(Rect2(x, size.y - 5.0, (size.x - x - 4.0) * reload, 3.0), UiTheme.AMBER)
