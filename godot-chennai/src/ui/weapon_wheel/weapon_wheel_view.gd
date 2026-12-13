class_name WeaponWheelView
extends Control
## The weapon wheel on screen (13 Dec 2026, GTA-style): a ring of sectors round the middle of the
## screen, one per weapon the player can take out (`WeaponWheel.entries`: fists first, then by
## slot), each with the weapon's silhouette (`WeaponIcon`); the sector under the pointer is lit and
## its name and rounds show in the middle. Drawn only while open; it takes no input itself (the
## pointer comes from `WeaponSwitch`: the finger on the weapon pill, the mouse, the right stick).
## Sized from the viewport so every sector stays a touch target of at least `UiTheme.MIN_TARGET`.

## The ring's outer radius as a share of the screen's shorter side, and its hole.
const RADIUS := 0.4
const HOLE := 0.42

var entries: Array[String] = []
## The lit sector (-1 none) and the line in the middle: {name, ammo}.
var lit: int = -1
var title: String = ""
var detail: String = ""


func _init() -> void:
	name = "WeaponWheel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open(list: Array[String], selected: int) -> void:
	entries = list.duplicate()
	lit = selected
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func set_lit(i: int, name_text: String, detail_text: String) -> void:
	if i == lit and name_text == title and detail_text == detail:
		return
	lit = i
	title = name_text
	detail = detail_text
	queue_redraw()


## The ring's centre and outer radius on screen.
func centre() -> Vector2:
	return get_global_rect().get_center()


func radius() -> float:
	var s := get_global_rect().size
	return minf(s.x, s.y) * RADIUS


## Sector `i`'s middle on screen (where its icon is), for tests and the pointer.
func sector_point(i: int) -> Vector2:
	var r := radius() * (1.0 + HOLE) * 0.5
	return centre() + WeaponWheel.sector_dir(i, entries.size()) * r


func _draw() -> void:
	var n := entries.size()
	if n == 0:
		return
	var c := size * 0.5
	var r := radius()
	var hole := r * HOLE
	draw_circle(c, r + 6.0, Color(UiTheme.INK, 0.55))
	var span := TAU / float(n)
	for i in n:
		var a0 := TAU * float(i) / float(n) - span * 0.5 - PI * 0.5
		var pts := PackedVector2Array()
		var steps := maxi(4, int(24.0 / float(n)) + 3)
		for k in steps + 1:
			var a := a0 + span * float(k) / float(steps)
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 2.0))
		for k in range(steps, -1, -1):
			var a := a0 + span * float(k) / float(steps)
			pts.append(c + Vector2(cos(a), sin(a)) * (hole + 2.0))
		var fill := Color(UiTheme.AMBER, 0.85) if i == lit else Color(UiTheme.NIGHT, 0.82)
		draw_colored_polygon(pts, fill)
		var mid := c + WeaponWheel.sector_dir(i, n) * (r + hole) * 0.5
		var box := minf((r - hole) * 0.62, span * (r + hole) * 0.5 * 0.7)
		var ink := UiTheme.INK if i == lit else UiTheme.JASMINE
		var icon_size := Vector2(box * 1.6, box * 0.8)
		WeaponIcon.draw(self, StringName(entries[i]), Rect2(mid - icon_size * 0.5, icon_size), ink)
	draw_circle(c, hole - 2.0, Color(UiTheme.INK, 0.9))
	var font := UiTheme.font(true)
	var fs := clampi(int(hole * 0.24), 14, 26)
	# Long names shrink to fit the hole, never below 12 px.
	while fs > 12 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > hole * 1.8:
		fs -= 1
	draw_string(font, c + Vector2(-hole * 0.9, -fs * 0.1), title, HORIZONTAL_ALIGNMENT_CENTER, hole * 1.8, fs, UiTheme.JASMINE)
	var ds := maxi(12, fs - 4)
	draw_string(font, c + Vector2(-hole * 0.9, fs * 1.1), detail, HORIZONTAL_ALIGNMENT_CENTER, hole * 1.8, ds, UiTheme.SANDSTONE)
