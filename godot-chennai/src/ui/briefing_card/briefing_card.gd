class_name BriefingCard
extends Control
## The briefing at a contact (G-595, mission redesign 4.7): who is asking (their letter in their
## colour, name, role, the strand and where this mission sits in it), the mission's title, brief,
## pay and hours, and the choices START / WAIT / NOT NOW. Drawn as dashboard plates
## (`PlateBack`, G-575). It holds no rules: the app hands it an offer row from
## `MissionSession.offers()` and listens to `chosen`.

## The player picked an action: "start", "wait", "later".
signal chosen(action: String)

const CARD_WIDTH := 560.0

var badge: LetterBadge
var name_label: Label
var role_label: Label
var title_label: Label
var brief_label: Label
var meta_label: Label
var note_label: Label
var actions: HBoxContainer
var buttons: Dictionary[String, Button] = {}
var offer: Dictionary = {}


## A contact's letter on a round plate in their colour (the map draws the same).
class LetterBadge:
	extends Control
	var letter := "?"
	var colour := Color.WHITE

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c, r, Color(0.05, 0.06, 0.09, 0.9))
		draw_circle(c, r - 2.5, colour)
		var font := UiTheme.font(true)
		var fs := int(r * 1.1)
		var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w / 2.0, fs * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.05, 0.06, 0.09))


func _ready() -> void:
	name = "BriefingCard"
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.09, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var margin := SafeAreaMargin.new()
	margin.gutter = 12
	add_child(margin)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(centre)
	var built := PlateBack.card(16, 20.0)
	var card: PanelContainer = built["card"]
	card.name = "Card"
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	centre.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	(built["body"] as MarginContainer).add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	badge = LetterBadge.new()
	badge.name = "Badge"
	badge.custom_minimum_size = Vector2(44, 44)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(badge)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(who)
	name_label = UiTheme.label("", 17)
	name_label.name = "Name"
	who.add_child(name_label)
	role_label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	role_label.name = "Role"
	who.add_child(role_label)
	title_label = UiTheme.label("", 20, UiTheme.AMBER)
	title_label.name = "Title"
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title_label)
	brief_label = UiTheme.label("", 13)
	brief_label.name = "Brief"
	brief_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief_label.max_lines_visible = 4
	brief_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(brief_label)
	meta_label = UiTheme.label("", 13, Color("#ffd166"))
	meta_label.name = "Meta"
	v.add_child(meta_label)
	note_label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	note_label.name = "Note"
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note_label)
	actions = HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	v.add_child(actions)
	visible = false


## Show an offer row ({name, role, strand_title, index, count, icon, colour, title, brief, reward,
## hours, in_window, wait}) with `trust` (0..5) and the actions [{id, label, go}] to offer.
func show_offer(row: Dictionary, trust: int, choices: Array[Dictionary], note: String = "") -> void:
	offer = row
	badge.letter = str(row.get("icon", "?"))
	badge.colour = row.get("colour", Color.WHITE) as Color
	badge.queue_redraw()
	name_label.text = str(row.get("name", ""))
	var count := int(row.get("count", 0))
	var pos := Tr.line("ow.strand_pos", [str(row.get("strand_title", "")), int(row.get("index", 0)), count]) if count > 1 else str(row.get("strand_title", ""))
	role_label.text = "%s  ·  %s" % [str(row.get("role", "")), pos]
	title_label.text = str(row.get("title", ""))
	brief_label.text = str(row.get("brief", ""))
	var parts := PackedStringArray()
	if int(row.get("reward", 0)) > 0:
		parts.append(Tr.line("ow.pay", [MissionSession.rupees(int(row["reward"]))]))
	var hours: Dictionary = row.get("hours", {})
	if not hours.is_empty():
		parts.append(Tr.line("ow.hours", [Life.clock_text(float(hours.get("from", 0))), Life.clock_text(float(hours.get("to", 24)))]))
	parts.append(Tr.line("ow.trust", ["★".repeat(trust) + "☆".repeat(maxi(0, MissionSession.MAX_TRUST - trust))]))
	meta_label.text = "  ·  ".join(parts)
	note_label.text = note
	note_label.visible = note != ""
	buttons.clear()
	for c in actions.get_children():
		actions.remove_child(c)
		c.queue_free()
	for a in choices:
		var id := str(a["id"])
		var b := PlateBack.button(str(a["label"]), PlateStyle.Tone.GO if bool(a.get("go", false)) else PlateStyle.Tone.NEUTRAL, 16, Vector2(130, 48))
		b.name = "Action_%s" % id
		b.pressed.connect(func() -> void: chosen.emit(id))
		actions.add_child(b)
		buttons[id] = b
	visible = true
	for id in buttons:
		var first := buttons[id]
		(func() -> void:
			if is_instance_valid(first) and first.is_visible_in_tree():
				first.grab_focus()).call_deferred()
		break


func hide_card() -> void:
	visible = false
	offer = {}


func is_open() -> bool:
	return visible


## Press an action by id (tests, keyboard).
func press(id: String) -> bool:
	var b: Button = buttons.get(id)
	if b == null or b.disabled or not visible:
		return false
	b.pressed.emit()
	return true
