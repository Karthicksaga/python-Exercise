class_name PlateBack
extends Control
## The "dashboard plate" (`PlateStyle`, G-575) behind an ordinary Control (G-595): a child that
## fills its parent and draws behind it (`show_behind_parent`), so a Button keeps its text, focus,
## keyboard and signals, and a panel keeps its layout, while looking like the touch plates. When
## the parent is a button the plate sinks and glows while it is held or switched on.
##
## `PlateBack.button("TALK", PlateStyle.Tone.GO)` builds such a button; `PlateBack.card()` a panel.

var tone: int = PlateStyle.Tone.NEUTRAL
## Corner radius in pixels; < 0: half the height (a pill).
var radius := 14.0
var _button: BaseButton = null


func _init() -> void:
	show_behind_parent = true


func _ready() -> void:
	name = "Plate"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_button = get_parent() as BaseButton
	if _button != null:
		UiTheme.wire_button_sounds(_button)
		_button.button_down.connect(queue_redraw)
		_button.button_up.connect(queue_redraw)
		_button.toggled.connect(func(_on: bool) -> void: queue_redraw())
		_button.focus_entered.connect(queue_redraw)
		_button.focus_exited.connect(queue_redraw)
	resized.connect(queue_redraw)


func _draw() -> void:
	var r := minf(size.y * 0.5, radius) if radius >= 0.0 else size.y * 0.5
	var held := _button != null and (_button.is_pressed() or _button.has_focus())
	var dim := _button != null and _button.disabled
	PlateStyle.draw_plate(self, Rect2(Vector2.ZERO, size), Vector4.ONE * r, tone, held and not dim)
	if dim:
		draw_colored_polygon(PlateStyle.outline(Rect2(Vector2.ZERO, size), Vector4.ONE * r), Color(0, 0, 0, 0.4))


## A button drawn as a plate: `text` as written (already translated), `tone` amber rim for "go".
static func button(text: String, tone_: int = PlateStyle.Tone.NEUTRAL, font_size: int = 16, min_size: Vector2 = Vector2(120, 48)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_size.x, maxf(min_size.y, UiTheme.MIN_TARGET))
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font_size)
	for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(c, UiTheme.AMBER if tone_ == PlateStyle.Tone.GO else UiTheme.TEXT)
	b.add_theme_color_override(&"font_disabled_color", Color(1, 1, 1, 0.6))
	for st: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled", &"hover_pressed"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 16
		empty.content_margin_right = 16
		b.add_theme_stylebox_override(st, empty)
	var plate := PlateBack.new()
	plate.tone = tone_
	plate.radius = -1.0
	b.add_child(plate)
	return b


## A card: a panel whose plate and margin box share its rect (a container lays both out the same),
## so the card is as large as its content. Returns {card: PanelContainer, body: MarginContainer}.
static func card(margin: int = 14, corner: float = 18.0) -> Dictionary:
	var c := PanelContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var plate := PlateBack.new()
	plate.radius = corner
	plate.show_behind_parent = false
	c.add_child(plate)
	var body := MarginContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, margin)
	c.add_child(body)
	return {"card": c, "body": body}
