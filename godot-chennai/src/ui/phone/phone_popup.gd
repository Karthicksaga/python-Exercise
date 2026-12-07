class_name PhonePopup
extends Control
## The Kaipesi phone sliding in from the right edge (G-1450, part 1): off screen until a notice
## (`PhoneNotices`) arrives, then a phone-shaped dashboard plate with who sent it, its title and
## text and two answers (a task: ON MY WAY / LATER; an alert: OK / MESSAGES). It never holds the
## game: the city keeps running behind it and only the plate takes touches. No rules here: the
## app calls `show_notice` and listens to `answered`.

## The player answered notice `id`: `accepted` true for ON MY WAY / OK.
signal answered(id: String, accepted: bool)
## The player picked up a ringing call (ANSWER, G-1451): the plate now shows what the caller says.
signal picked_up(id: String)

const CARD_SIZE := Vector2(330, 0)
## Seconds the slide in or out takes.
const SLIDE := 0.25
## Gap to the right edge (inside the safe area) when shown.
const EDGE := 18.0

var card: PanelContainer
var badge: BriefingCard.LetterBadge
var app_label: Label
var from_label: Label
var title_label: Label
var body_label: Label
var yes_button: Button
var no_button: Button
var notice: Dictionary = {}
var _tween: Tween = null
## A call is ringing (ANSWER / DECLINE); false once picked up or for any other notice.
var ringing := false
var _margin: SafeAreaMargin


func _ready() -> void:
	name = "PhonePopup"
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_margin = SafeAreaMargin.new()
	_margin.gutter = 12
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(holder)
	var built := PlateBack.card(14, 26.0)
	card = built["card"]
	card.name = "Phone"
	card.custom_minimum_size = CARD_SIZE
	holder.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	(built["body"] as MarginContainer).add_child(v)
	app_label = UiTheme.label("", 12, UiTheme.AMBER)
	app_label.name = "App"
	v.add_child(app_label)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	badge = BriefingCard.LetterBadge.new()
	badge.name = "Badge"
	badge.custom_minimum_size = Vector2(40, 40)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(badge)
	from_label = UiTheme.label("", 16)
	from_label.name = "From"
	from_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	from_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(from_label)
	title_label = UiTheme.label("", 15, UiTheme.AMBER)
	title_label.name = "Title"
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title_label)
	body_label = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	body_label.name = "Body"
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.max_lines_visible = 6
	body_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(body_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	yes_button = PlateBack.button("", PlateStyle.Tone.GO, 14, Vector2(140, 48))
	yes_button.name = "Yes"
	yes_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes_button.pressed.connect(func() -> void: press(true))
	row.add_child(yes_button)
	no_button = PlateBack.button("", PlateStyle.Tone.NEUTRAL, 14, Vector2(120, 48))
	no_button.name = "No"
	no_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no_button.pressed.connect(func() -> void: press(false))
	row.add_child(no_button)
	resized.connect(_place)
	visible = false


## Slide in with notice `n` (a `PhoneNotices` notice: kind, from, title, body, colour, icon).
func show_notice(n: Dictionary) -> void:
	notice = n
	var kind := str(n.get("kind", ""))
	var task := kind == "task"
	ringing = kind == "call"
	app_label.text = Tr.line("phone.incoming_call") if ringing else Tr.line("phone.app_name")
	from_label.text = str(n.get("from", ""))
	title_label.text = str(n.get("title", ""))
	title_label.visible = title_label.text != ""
	body_label.text = str(n.get("body", ""))
	badge.letter = str(n.get("icon", "")) if str(n.get("icon", "")) != "" else "!"
	badge.colour = n.get("colour", Color.WHITE) as Color
	badge.queue_redraw()
	yes_button.text = Tr.line("phone.on_my_way") if task else Tr.line("phone.ok")
	no_button.text = Tr.line("phone.later") if task else Tr.line("phone.messages_button")
	yes_button.visible = true
	if ringing:
		yes_button.text = Tr.line("phone.answer")
		no_button.text = Tr.line("phone.decline")
		title_label.visible = false
		body_label.visible = false
	else:
		body_label.visible = true
	visible = true
	_place()
	_slide(true)


## Slide away (the notice's time ran out, or it was answered).
func hide_notice() -> void:
	if not visible:
		return
	notice = {}
	ringing = false
	_slide(false)


func is_showing() -> bool:
	return visible and not notice.is_empty()


## Answer the notice on screen (the buttons; tests call it too).
func press(accepted: bool) -> void:
	if notice.is_empty():
		return
	var id := str(notice["id"])
	if ringing and accepted:
		_talk()
		picked_up.emit(id)
		return
	ringing = false
	hide_notice()
	answered.emit(id, accepted)


## After ANSWER: what the caller says, then ON MY WAY (when they have a place) / HANG UP.
func _talk() -> void:
	ringing = false
	app_label.text = Tr.line("phone.on_call")
	title_label.visible = title_label.text != ""
	body_label.visible = true
	var t: Variant = notice.get("target", {})
	yes_button.visible = t is Dictionary and not (t as Dictionary).is_empty()
	yes_button.text = Tr.line("phone.on_my_way")
	no_button.text = Tr.line("phone.hang_up")
	_place()


## The card's x when shown and when away, in the holder's frame.
func _xs() -> Vector2:
	var w := _margin.size.x
	var shown_x := w - card.size.x - EDGE
	return Vector2(shown_x, w + 8.0)


func _place() -> void:
	if card == null:
		return
	card.reset_size()
	var xs := _xs()
	card.position = Vector2(xs.x if is_showing() else xs.y, maxf(8.0, (_margin.size.y - card.size.y) * 0.5))


func _slide(into: bool) -> void:
	if _tween != null:
		_tween.kill()
	var xs := _xs()
	if into:
		card.position.x = xs.y
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_property(card, "position:x", xs.x if into else xs.y, SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not into:
		_tween.tween_callback(func() -> void: visible = false)
