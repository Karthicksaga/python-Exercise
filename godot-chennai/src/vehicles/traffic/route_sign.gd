class_name RouteSign
extends Node3D
## A city bus's destination sign (decision G-214): a dark board over the windscreen with the
## route number and the destination in Tamil above English, in amber (the LED boards Chennai's
## buses carry), and a smaller copy by the front door on the kerb side. Plain text only: no
## operator name, livery or logo (TD-18). Drawn only near the camera (`REACH`).

const REACH := 70.0
const AMBER := Color("#ffb703")
const BOARD := Color(0.05, 0.05, 0.06)
const PIXEL := 0.004
## Longer destinations are cut (the board is about 2.7 m wide).
const MAX_CHARS := 20
## The board stands this far off the body, metres.
const CLEAR := 0.03

var _ref_labels: Array[Label3D] = []
var _dest_labels: Array[Label3D] = []
## The destination label's pages (G-1326): the destination, then each via place, in route order.
## One page: static. More: `_process` flips the text when `RouteBoard.page_at` changes (every
## `PAGE_SECONDS` of game time, the same page on every bus of a route), never redrawn otherwise.
var _pages: Array[String] = []
var _page := -1
var reduced_motion: bool = false


## `half_extents`: half the body's width and length, and in y the height of the roof above the
## view's origin.
static func make(half_extents: Vector3, font: Font) -> RouteSign:
	var s := RouteSign.new()
	s.name = "RouteSign"
	var width := half_extents.x * 2.0 - 0.5
	# Front, over the windscreen (the bus faces -Z), and on the kerb side (left, -X) by the front door.
	s._board(Transform3D(Basis(Vector3.UP, PI), Vector3(0, half_extents.y - 0.32, -half_extents.z - 0.04)), Vector2(width, 0.46), font, 1.0)
	s._board(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-half_extents.x - 0.04, half_extents.y - 0.42, -half_extents.z + 2.2)), Vector2(1.7, 0.34), font, 0.72)
	return s


func _board(at: Transform3D, size: Vector2, font: Font, scale_by: float) -> void:
	var root := Node3D.new()
	root.transform = at
	add_child(root)
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = BOARD
	quad.material_override = mat
	quad.visibility_range_end = REACH
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(quad)
	var ref := _label(font, roundi(96 * scale_by))
	ref.position = Vector3(-size.x / 2.0 + 0.06, 0, 0.01)
	ref.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(ref)
	_ref_labels.append(ref)
	var dest := _label(font, roundi(44 * scale_by))
	dest.position = Vector3(size.x / 2.0 - 0.06, 0, 0.01)
	dest.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dest.line_spacing = -6.0
	root.add_child(dest)
	_dest_labels.append(dest)


func _label(font: Font, size: int) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.pixel_size = PIXEL
	l.modulate = AMBER
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = REACH
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l


## Route number and destination (Tamil above English; either may be empty).
func show_route(ref: String, english: String, tamil: String, pages: Array[String] = [], reduced: bool = false) -> void:
	show_raw(ref, compose(english, tamil))
	if pages.size() > 1:
		set_pages(pages, reduced)


## Sets the board's text as already composed (a route's `show_route` passes through `compose`;
## a sign copied from another one, or a fixed message such as OUT OF SERVICE, sets it directly).
func show_raw(ref: String, destination: String) -> void:
	for l in _ref_labels:
		l.text = ref
	_pages = [destination]
	_page = 0
	_set_dest(destination)
	set_process(false)


func _set_dest(text: String) -> void:
	for l in _dest_labels:
		l.text = text


## The route's board pages (see `RouteBoard.pages`): shown in order, cycling; with reduced
## motion (or one page) the first page stays up.
func set_pages(pages: Array[String], reduced: bool = false) -> void:
	_pages = pages.duplicate()
	reduced_motion = reduced
	_page = -1
	_apply_page()
	set_process(_pages.size() > 1 and not reduced_motion and is_visible_in_tree())


func pages() -> Array[String]:
	return _pages.duplicate()


## The page showing now (index), -1 before any.
func page() -> int:
	return _page


func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)
	set_process(_pages.size() > 1 and not reduced_motion and is_visible_in_tree())


func _on_visibility_changed() -> void:
	set_process(_pages.size() > 1 and not reduced_motion and is_visible_in_tree())
	if is_visible_in_tree():
		_apply_page()  # shown again: the current page at once, not the one it was hidden on


func _process(_dt: float) -> void:
	_apply_page()


func _apply_page() -> void:
	if _pages.is_empty():
		return
	var p := RouteBoard.page_at(_pages.size(), GameLoop.game_seconds, reduced_motion)
	if p != _page:
		_page = p
		_set_dest(_pages[p])


## Tamil above English, trimmed to the board's width; either may be empty.
static func compose(english: String, tamil: String) -> String:
	english = english if english.length() <= MAX_CHARS else english.left(MAX_CHARS - 1) + "."
	tamil = tamil if tamil.length() <= MAX_CHARS else tamil.left(MAX_CHARS - 1) + "."
	return tamil + ("\n" if tamil != "" and english != "" else "") + english


func ref_text() -> String:
	return _ref_labels[0].text if not _ref_labels.is_empty() else ""


## The page that is up now (G-1915): a sign outside the visible tree stops paging, so its labels
## can lag the board clock; bring them to the current page before reading them.
func destination_text() -> String:
	_apply_page()
	return _dest_labels[0].text if not _dest_labels.is_empty() else ""


## The destination page's text whatever page is up (for a copy to another sign).
func first_page() -> String:
	return _pages[0] if not _pages.is_empty() else destination_text()


## A sign sized and placed for any vehicle body (a drivable `Vehicle` or an AI `TrafficVehicleView`):
## both share the same frame, origin at the chassis centre and `model.position.y` the ground height
## below it, so the board's size and height above the roof come from the variant's manifest body
## size the same way for either.
static func for_vehicle(variant: VehicleCatalog.VariantInfo, model: VehicleModel, font: Font) -> RouteSign:
	var half := variant.type.spec.half_extents
	var top := half.y
	var m := VehicleCatalog.manifest_for(variant.type)
	if m != null:
		var size: Dictionary = m.data.get("body_size_m", m.data.get("size_m", {}))
		if not size.is_empty():
			# Width from the chassis box (the manifest's width counts the mirrors).
			half = Vector3(half.x + 0.05, half.y, float(size.get("length", half.z * 2.0)) / 2.0)
			top = model.position.y + float(size.get("height", half.y * 2.0))
	var sign_board := RouteSign.make(Vector3(half.x, top, half.z), font)
	# The model's own sign panels say where its front and kerb side are (G-1971): a bus's origin is
	# between its axles, so half its length ahead of that hung the board 0.6-0.8 m off the windscreen.
	var front := model.find_child("dest_front*", true, false) as MeshInstance3D
	if front != null:
		(sign_board.get_child(0) as Node3D).position.z = _box_in(model, front).position.z - CLEAR
	var side := model.find_child("dest_side*", true, false) as MeshInstance3D
	if side != null:
		(sign_board.get_child(1) as Node3D).position.x = _box_in(model, side).position.x - CLEAR
	return sign_board


## `mesh`'s box in the frame `model` stands in (its parent's).
static func _box_in(model: Node3D, mesh: MeshInstance3D) -> AABB:
	var xf := mesh.transform
	var up := mesh.get_parent() as Node3D
	while up != null and up != model:
		xf = up.transform * xf
		up = up.get_parent() as Node3D
	return (model.transform * xf) * mesh.get_aabb()
