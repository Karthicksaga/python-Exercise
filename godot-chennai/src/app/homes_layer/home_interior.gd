class_name HomeInterior
extends Node3D
## The inside of a home (G-235): a room shell sized by the home type plus its extensions, a back
## wall and a left wall with windows, a door frame and a door that opens, the floor, the
## furniture (two merged meshes), a doorstep with the kolam, day and night light from the game's
## clock, and the camera. A separate scene made on entering and freed on leaving; it is not the
## OSM building's volume and it never touches the city.
##
## Room coordinates are metres, x right along the back wall, z towards the camera, y up; the
## door is in the right wall (x = width) near the front. The cast model walks in on a route
## (`HomeWalker`) over the grid, round the furniture. Lighting reads `Lighting.at(hour)`: sun and
## sky by day; at night the room's own warm light comes on, the lamps and the window glow, and
## nothing else is a real light.
##
## Live pieces (G-2502): the clocks' hands follow the game clock (one small mesh for every clock in
## the room, redrawn when the minute changes), each calendar's pad shows the game's date (a
## `Label3D`), and the TVs' screens (one mesh) can be switched on (`set_tv`).

signal floor_tapped(point: Vector2)
signal arrived

## The calendar's month names (written out so the i18n test sees every key used).
const MONTH_KEYS: Array[String] = [
	"home.month_1", "home.month_2", "home.month_3", "home.month_4", "home.month_5", "home.month_6",
	"home.month_7", "home.month_8", "home.month_9", "home.month_10", "home.month_11", "home.month_12",
]
const FLOOR_A := "#b59b69"
const FLOOR_B := "#ab9160"
const FRAME := "#7a5436"
const VERANDAH := "#cfc4ad"
const FOV := 40.0
const TAP_SLOP := 10.0

var data: HomeData
var home: OwnedHome
var room: HomeRoom
var editor: HomeEditor
var walker: HomeWalker = HomeWalker.new()
var camera: Camera3D
var actor: Node3D
var figure: HumanFigure = null
var furniture: FurnitureMesh = FurnitureMesh.new()
## False while a dialog or the fade is up: taps are ignored.
var input_enabled: bool = true
var hour: float = 12.0
## 0 to 1: how far the room is pushed to the left to leave the right side for the furnish panel.
var view_shift: float = 0.0
var door_open: float = 0.0
var door_want: float = 0.0
## Triangles in the room as last built (the report's number).
var triangles: int = 0

var _env: Environment
var _sun: DirectionalLight3D
var _lamp: OmniLight3D
var _shell: MeshInstance3D
var _glass: MeshInstance3D
var _glass_mat: StandardMaterial3D
var _solid_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _shell_mat: StandardMaterial3D
var _solid: MeshInstance3D
var _glow: MeshInstance3D
var _leaf: Node3D
var _kolam: MeshInstance3D
var _select: MeshInstance3D
var _ground: MeshInstance3D
var _shift_now: float = 0.0
## The approved models' pieces (`_build_real_furniture`) and the fans' spinning blades.
var _real: Node3D = null
var fan_blades: Array[Node3D] = []
## A ceiling fan's turn, radians a second (about 4 turns a second, a fan on its middle speed).
const FAN_SPIN := 25.0
var _look_clock: float = 99.0
var _down: Vector2 = Vector2(-1, -1)
var _walking_in: bool = false
## The clocks' hands (one mesh), the calendars' dates and the TV screens (G-2502).
var _hands: MeshInstance3D
var _calendars: Node3D
var _screens: MeshInstance3D
var _screen_mat: StandardMaterial3D
## [placement, face centre, reach] of every clock in the room.
var _clocks: Array[Array] = []
## The minute of the day the hands show now (-1: not drawn yet).
var hands_minute: int = -1
## The hour the hands were last drawn for.
var hands_hour: float = 0.0
## The game's date the calendars show: (day of the month, month 1-12).
var date: Vector2i = Vector2i(1, 11)
## TV screens switched on.
var tv_on: bool = false
var _tv_clock: float = 0.0
## What is on the screen: a slow cycle of colours (a programme, no picture), metres of nothing else.
const PROGRAMME: Array[Color] = [Color("#3a7bd5"), Color("#e2a62c"), Color("#2f9a5a"), Color("#c0392b"), Color("#8e6bbf")]
const SCREEN_OFF := Color("#0d0f12")


func setup(d: HomeData, h: OwnedHome, e: HomeEditor) -> void:
	data = d
	home = h
	editor = e
	room = e.room
	_make_nodes()
	rebuild()


func _make_nodes() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = false
	add_child(_sun)
	_lamp = OmniLight3D.new()
	_lamp.omni_attenuation = 1.2
	_lamp.light_color = Color("#ffd08a")
	add_child(_lamp)
	camera = Camera3D.new()
	camera.name = "InteriorCamera"
	camera.fov = FOV
	camera.near = 0.1
	camera.far = 120.0
	# The camera's own environment wins over the city's WorldEnvironment (suspended anyway).
	camera.environment = _env
	add_child(camera)
	_shell_mat = _vertex_material()
	_solid_mat = _vertex_material()
	_glow_mat = _vertex_material()
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color("#9fc9e6")
	_glass_mat.emission = Color("#6a86b8")
	_shell = MeshInstance3D.new()
	_shell.name = "Shell"
	add_child(_shell)
	_glass = MeshInstance3D.new()
	_glass.name = "Windows"
	add_child(_glass)
	_ground = MeshInstance3D.new()
	_ground.name = "Ground"
	add_child(_ground)
	_solid = MeshInstance3D.new()
	_solid.name = "Furniture"
	add_child(_solid)
	_glow = MeshInstance3D.new()
	_glow.name = "FurnitureGlow"
	add_child(_glow)
	_hands = MeshInstance3D.new()
	_hands.name = "ClockHands"
	add_child(_hands)
	_calendars = Node3D.new()
	_calendars.name = "Calendars"
	add_child(_calendars)
	_screens = MeshInstance3D.new()
	_screens.name = "TvScreens"
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.roughness = 0.3
	_screens.material_override = _screen_mat
	add_child(_screens)
	_leaf = Node3D.new()
	_leaf.name = "DoorLeaf"
	add_child(_leaf)
	_kolam = MeshInstance3D.new()
	_kolam.name = "Kolam"
	add_child(_kolam)
	_select = MeshInstance3D.new()
	_select.name = "Selection"
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 0.72, 0.05, 0.38)
	sm.no_depth_test = false
	_select.material_override = sm
	_select.visible = false
	add_child(_select)
	actor = Node3D.new()
	actor.name = "Actor"
	add_child(actor)


static func _vertex_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.9
	return m


## Rebuilds the shell, the door, the kolam and the furniture (after the home changed).
func rebuild() -> void:
	room = editor.room
	_build_shell()
	_build_door()
	_build_kolam()
	rebuild_furniture()
	set_hour(hour)


func rebuild_furniture() -> void:
	furniture.skip_solid.clear()
	for prop_id: String in RealHomeProps.HOME_PROPS:
		if RealHomeProps.find(RealHomeProps.HOME_PROPS[prop_id]) != null:
			furniture.skip_solid[prop_id] = true
	furniture.build(home.items, data.props)
	var m := furniture.meshes(_solid_mat, _glow_mat)
	_solid.mesh = m[0]
	_glow.mesh = m[1]
	triangles = furniture.triangles + _shell_triangles + _build_real_furniture() + _build_live_pieces()


## The clocks, calendars and TV screens of the layout (G-2502). Returns their triangles.
func _build_live_pieces() -> int:
	_clocks.clear()
	for c in _calendars.get_children():
		_calendars.remove_child(c)
		c.queue_free()
	var screens := MeshBuilder.new()
	for it in home.items:
		var def := data.props.get_prop(it.k)
		if def == null:
			continue
		var xf := FurnitureMesh.transform_of(def, it)
		if def.has_clock():
			_clocks.append([xf, def.clock_centre, def.clock_reach])
		if def.has_calendar():
			_calendars.add_child(_calendar_label(xf, def))
		if def.has_screen():
			var one := MeshBuilder.new()
			var at := def.screen_centre
			PropMesh.add_part(one, {"t": "box", "a": [def.screen_size.x, def.screen_size.y, 0.004], "c": "#ffffff", "p": [at.x, at.y, at.z]})
			screens.append(one, xf)
	_screens.mesh = null if screens.is_empty() else screens.commit(null)
	hands_minute = -1
	_draw_hands(hour)
	_show_date()
	_show_screens(0.0)
	return screens.triangle_count() + _clocks.size() * 36


## The approved cot, ceiling fan and brass lamp (G-682) in place of their scripted solids: the
## model's LOD 0 scene per piece (a room is seen up close). Returns their triangles.
func _build_real_furniture() -> int:
	if _real == null:
		_real = Node3D.new()
		_real.name = "RealFurniture"
		add_child(_real)
	for c in _real.get_children():
		_real.remove_child(c)
		c.queue_free()
	fan_blades.clear()
	var tris := 0
	for it in home.items:
		var def := data.props.get_prop(it.k)
		if def == null or not furniture.skip_solid.has(def.id):
			continue
		var model := RealHomeProps.find(RealHomeProps.HOME_PROPS[def.id])
		var piece := model.scene.instantiate() as Node3D
		var xf := FurnitureMesh.transform_of(def, it)
		if def.kind == PropDef.CEILING:
			# The canopy's top is the ceiling (the manifest's mount note).
			xf.origin.y = HomeRoom.HEIGHT - model.size.y
		piece.transform = xf
		_real.add_child(piece)
		var blades := piece.find_child("Blades", true, false) as Node3D
		if blades != null:
			fan_blades.append(blades)
		tris += model.triangles[0]
	return tris


## Redraws the clocks' hands for a game hour when the minute they show has changed.
func _draw_hands(h: float) -> void:
	var minute := ClockHands.minute_of(h)
	if minute == hands_minute:
		return
	hands_minute = minute
	hands_hour = h
	if _clocks.is_empty():
		_hands.mesh = null
		return
	var b := MeshBuilder.new()
	for c in _clocks:
		ClockHands.add(b, c[0] as Transform3D, c[1] as Vector3, float(c[2]), h)
	_hands.mesh = b.commit(_solid_mat)


## The number of clocks in the room (the report's and the tests' count).
func clock_count() -> int:
	return _clocks.size()


## The game's date on every calendar: `day` of the month and `month` 1 to 12.
func set_date(day: int, month: int) -> void:
	var d := Vector2i(clampi(day, 1, 31), clampi(month, 1, 12))
	if d == date and _calendars.get_child_count() > 0 and (_calendars.get_child(0) as Label3D).text != "":
		return
	date = d
	_show_date()


func _show_date() -> void:
	for c in _calendars.get_children():
		var l := c as Label3D
		l.text = calendar_text(date)
		_fit_label(l)


## What a calendar's pad reads: the day, then the month in the display language.
static func calendar_text(d: Vector2i) -> String:
	return "%d\n%s" % [d.x, Tr.t(MONTH_KEYS[clampi(d.y, 1, 12) - 1])]


func _calendar_label(xf: Transform3D, def: PropDef) -> Label3D:
	var l := Label3D.new()
	l.name = "Date"
	l.font = TitleFonts.display(true, 1.0)
	l.modulate = Color("#9b1b1b")
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.transform = xf * Transform3D(Basis.IDENTITY, def.calendar_centre + Vector3(0.0, 0.0, 0.004))
	l.set_meta(&"size", def.calendar_size)
	return l


## Sizes a calendar's text to its pad: every line fits the width and all of them the height.
func _fit_label(l: Label3D) -> void:
	var size: Vector2 = l.get_meta(&"size", Vector2(0.3, 0.25))
	var lines := l.text.split("\n")
	var widest := 1
	for line in lines:
		widest = maxi(widest, line.length())
	l.font_size = 64
	var by_height := size.y * 0.9 / (float(lines.size()) * 64.0 * 1.25)
	var by_width := size.x * 0.9 / (float(widest) * 64.0 * 0.62)
	l.pixel_size = minf(by_height, by_width)


## Switches the TV screens on or off.
func set_tv(on: bool) -> void:
	tv_on = on
	_show_screens(0.0)


func has_tv() -> bool:
	return _screens.mesh != null


func _show_screens(dt: float) -> void:
	if not tv_on:
		_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_screen_mat.albedo_color = SCREEN_OFF
		return
	_tv_clock += dt
	var step := _tv_clock / 2.5
	var i := floori(step) % PROGRAMME.size()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_screen_mat.albedo_color = PROGRAMME[i].lerp(PROGRAMME[(i + 1) % PROGRAMME.size()], smoothstep(0.7, 1.0, step - floorf(step))).lerp(Color.WHITE, 0.15)


var _shell_triangles: int = 0


func _build_shell() -> void:
	var w := float(room.width)
	var d := float(room.depth)
	var h := HomeRoom.HEIGHT
	var wall := home.wall
	var b := MeshBuilder.new()
	# The floor, a tile to the metre in two tones.
	for x in room.width:
		for z in room.depth:
			PropMesh.add_part(b, {"t": "box", "a": [1.0, 0.2, 1.0], "c": FLOOR_A if (x + z) % 2 == 0 else FLOOR_B, "p": [x + 0.5, -0.1, z + 0.5]})
	_box(b, Vector3(3.0, 0.14, d), Vector3(w + 1.5, -0.07, d * 0.5), VERANDAH)
	_box(b, Vector3(w, h, 0.2), Vector3(w * 0.5, h * 0.5, -0.1), wall)
	_box(b, Vector3(0.2, h, d), Vector3(-0.1, h * 0.5, d * 0.5), wall)
	# A skirting and a darker top rail make the walls read as walls.
	_box(b, Vector3(w, 0.12, 0.05), Vector3(w * 0.5, 0.06, 0.03), FRAME)
	_box(b, Vector3(0.05, 0.12, d), Vector3(0.03, 0.06, d * 0.5), FRAME)
	# Window frames (the glass is a second mesh so it can glow).
	# The windows' middles are on whole metres so a two-slot curtain hangs centred on them (G-2502).
	var wx := minf(w - 2.0, 3.0)
	_box(b, Vector3(1.6, 1.3, 0.1), Vector3(wx, 1.8, 0.02), FRAME)
	var wz := minf(d - 2.0, 3.0)
	_box(b, Vector3(0.1, 1.3, 1.6), Vector3(0.02, 1.8, wz), FRAME)
	# The door frame in the right wall.
	var dz := d - HomeRoom.DOOR_FROM_FRONT
	_box(b, Vector3(0.16, 2.3, 0.14), Vector3(w + 0.04, 1.15, dz - 0.66), FRAME)
	_box(b, Vector3(0.16, 2.3, 0.14), Vector3(w + 0.04, 1.15, dz + 0.66), FRAME)
	_box(b, Vector3(0.16, 0.14, 1.46), Vector3(w + 0.04, 2.3, dz), FRAME)
	_shell.mesh = b.commit(_shell_mat)
	_shell_triangles = b.triangle_count()
	var g := MeshBuilder.new()
	_box(g, Vector3(1.4, 1.1, 0.06), Vector3(wx, 1.8, 0.07), "#9fc9e6")
	_box(g, Vector3(0.06, 1.1, 1.4), Vector3(0.07, 1.8, wz), "#9fc9e6")
	_glass.mesh = g.commit(_glass_mat)
	var gb := MeshBuilder.new()
	_box(gb, Vector3(60.0, 0.1, 60.0), Vector3(w * 0.5, -0.25, d * 0.5), "#6d7459")
	# A tall skirt well beyond the room, all the way round (owner, 30 Nov 2026, the captured
	# footage showing the live street through the room's open sides): whatever is behind those
	# open sides and the missing ceiling must never be anything but this, not the real city, in
	# case the world is ever still drawn while the player is inside. Double-sided so it reads
	# from the camera sitting inside it.
	var sx := w * 0.5
	var sz := d * 0.5
	var skirt_h := 20.0
	var skirt_y := skirt_h * 0.5 - 0.3
	_box(gb, Vector3(0.4, skirt_h, 60.0), Vector3(sx - 30.0, skirt_y, sz), "#6d7459")
	_box(gb, Vector3(0.4, skirt_h, 60.0), Vector3(sx + 30.0, skirt_y, sz), "#6d7459")
	_box(gb, Vector3(60.0, skirt_h, 0.4), Vector3(sx, skirt_y, sz - 30.0), "#6d7459")
	_box(gb, Vector3(60.0, skirt_h, 0.4), Vector3(sx, skirt_y, sz + 30.0), "#6d7459")
	var gm := _vertex_material()
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground.mesh = gb.commit(gm)


func _build_door() -> void:
	var w := float(room.width)
	var dz := float(room.depth) - HomeRoom.DOOR_FROM_FRONT
	for c in _leaf.get_children():
		c.queue_free()
	_leaf.position = Vector3(w + 0.04, 0.0, dz + HomeRoom.DOOR_WIDTH * 0.5 - 0.02)
	var b := MeshBuilder.new()
	_box(b, Vector3(0.07, 2.15, HomeRoom.DOOR_WIDTH - 0.04), Vector3(0.0, 1.08, -(HomeRoom.DOOR_WIDTH - 0.04) * 0.5), "#7a4a2e")
	_box(b, Vector3(0.02, 0.8, 0.8), Vector3(-0.045, 1.5, -0.55), "#5e3822")
	_box(b, Vector3(0.02, 0.8, 0.8), Vector3(-0.045, 0.62, -0.55), "#5e3822")
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(_vertex_material())
	_leaf.add_child(mi)
	_apply_door()


func _apply_door() -> void:
	# Hinged on the front post, swinging out of the room (+x).
	_leaf.rotation.y = -1.75 * door_open


func _build_kolam() -> void:
	if not home.kolam:
		_kolam.visible = false
		return
	var w := float(room.width)
	var dz := float(room.depth) - HomeRoom.DOOR_FROM_FRONT
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.4, 2.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(HomeKolam.make())
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	plane.material = mat
	_kolam.mesh = plane
	_kolam.position = Vector3(w + 1.7, 0.02, dz)
	_kolam.visible = true


static func _box(b: MeshBuilder, size: Vector3, at: Vector3, hex: String) -> void:
	PropMesh.add_part(b, {"t": "box", "a": [size.x, size.y, size.z], "c": hex, "p": [at.x, at.y, at.z]})


# --- light --------------------------------------------------------------------------------

## The light and sky for an hour (0 to 24): the city's own look by day, the room's lamp at night.
func set_hour(h: float) -> void:
	hour = h
	if _env == null:
		return
	_draw_hands(h)
	var look := Lighting.at(h)
	var night := look.night
	_env.background_color = look.zenith.lerp(look.horizon, 0.45)
	_env.ambient_light_color = look.hemi_sky.lerp(Color("#ffe2b0"), 0.25)
	_env.ambient_light_energy = lerpf(0.55, 0.4, night)
	_env.tonemap_exposure = clampf(look.exposure * 0.85, 0.7, 1.2)
	_sun.light_color = look.light_color
	_sun.light_energy = look.light_intensity * 0.5
	_sun.look_at_from_position(Vector3.ZERO, -look.light)
	_sun.visible = night < 0.95
	_lamp.position = Vector3(float(room.width) * 0.5, HomeRoom.HEIGHT - 0.35, float(room.depth) * 0.5)
	_lamp.omni_range = maxf(float(room.width), float(room.depth)) * 1.6
	_lamp.light_energy = lerpf(0.0, 2.2, night)
	_lamp.visible = night > 0.02
	# The lamps and the window glow once it is dark.
	var lit := night > 0.5
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if lit else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_glass_mat.emission_enabled = lit
	_glass_mat.emission_energy_multiplier = 0.9 * night
	_glass_mat.albedo_color = Color("#9fc9e6").lerp(Color("#27324a"), night)


# --- the person ---------------------------------------------------------------------------

## Takes the cast model into the room (the player's own, with its clips).
func attach_figure(f: HumanFigure) -> void:
	figure = f
	figure.reparent(actor, false)
	figure.position = Vector3.ZERO
	_sync_actor()


## Hands the model back; the caller puts it on the player's body again.
func detach_figure() -> HumanFigure:
	var f := figure
	figure = null
	return f


func place_walker(at: Vector2, yaw: float) -> void:
	walker.place(at, yaw)
	_sync_actor()


## The person comes through the open door and a few steps into the room.
func walk_in() -> void:
	var w := float(room.width)
	var dz := float(room.depth) - HomeRoom.DOOR_FROM_FRONT
	place_walker(Vector2(w + 1.1, dz), PI * 0.5)
	var route := PackedVector2Array([walker.position, Vector2(w - 0.5, dz)])
	var inside := Vector2(w - 1.6, dz)
	if editor.walkable(room.cell_at(inside)):
		route.append(inside)
	walker.go(route)
	_walking_in = true


## Walks to a floor point round the furniture; false when it cannot be reached.
func walk_to(point: Vector2) -> bool:
	var route := editor.path(walker.position, point)
	if route.is_empty():
		return false
	walker.go(route)
	return true


## The person's way out: to the door and beyond.
func walk_out() -> void:
	var w := float(room.width)
	var dz := float(room.depth) - HomeRoom.DOOR_FROM_FRONT
	var route := editor.path(walker.position, Vector2(w - 0.5, dz))
	if route.is_empty():
		route = PackedVector2Array([walker.position, Vector2(w - 0.5, dz)])
	route.append(Vector2(w + 1.2, dz))
	walker.go(route)


func near_door(distance: float = 1.8) -> bool:
	return walker.position.distance_to(room.door_point()) <= distance


func _sync_actor() -> void:
	actor.position = Vector3(walker.position.x, 0.0, walker.position.y)
	if figure != null:
		figure.rotation.y = walker.yaw


# --- selection ----------------------------------------------------------------------------

func show_selection(it: PlacedProp) -> void:
	if it == null:
		_select.visible = false
		return
	var def := data.props.get_prop(it.k)
	if def == null:
		_select.visible = false
		return
	var box := BoxMesh.new()
	var at := Vector3.ZERO
	match def.kind:
		PropDef.CEILING:
			box.size = Vector3(0.9, 0.5, 0.9)
			at = Vector3(float(it.x) + 0.5, HomeRoom.HEIGHT - 0.3, float(it.z) + 0.5)
		PropDef.WALL:
			var t := FurnitureMesh.transform_of(def, it)
			box.size = Vector3(float(def.w) * 0.95, 0.9, 0.3) if it.wall == "b" else Vector3(0.3, 0.9, float(def.w) * 0.95)
			at = t.origin
		_:
			var size := def.size_at(it.r)
			box.size = Vector3(float(size.x) * 0.96, 0.08, float(size.y) * 0.96)
			at = Vector3(float(it.x) + float(size.x) * 0.5, 0.05, float(it.z) + float(size.y) * 0.5)
	_select.mesh = box
	_select.position = at
	_select.visible = true


# --- camera and taps ----------------------------------------------------------------------

func _fit_camera(dt: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var aspect := maxf(0.5, vp.x / maxf(vp.y, 1.0))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var w := float(room.width) + 2.0
	var d := float(room.depth)
	var centre := Vector3(float(room.width) * 0.5 + 0.6, 0.7, d * 0.5)
	var radius := 0.5 * sqrt(w * w + d * d + 9.0) * 0.8
	var half_v := deg_to_rad(FOV) * 0.5
	var half_h := atan(tan(half_v) * aspect)
	var dist := radius / sin(minf(half_v, half_h))
	var dir := Vector3(0.62, 0.72, 1.0).normalized()
	_shift_now = lerpf(_shift_now, view_shift, 1.0 - exp(-dt * 8.0))
	var right := (-dir).cross(Vector3.UP).normalized()
	# Pushing the room left leaves the right third of the screen for the panel.
	var shift := _shift_now * dist * tan(half_h) * 0.62
	camera.global_position = centre + dir * dist + right * shift
	camera.look_at(centre + right * shift, Vector3.UP)


## The floor point (x, z in metres) under a screen position, or null when the ray misses.
func floor_point_at(screen: Vector2) -> Variant:
	var o := camera.project_ray_origin(screen)
	var n := camera.project_ray_normal(screen)
	if absf(n.y) < 0.0001:
		return null
	var t := -o.y / n.y
	if t < 0.0:
		return null
	var p := o + n * t
	return Vector2(p.x, p.z)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not is_inside_tree() or not camera.current:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_down = mb.position
	elif _down.x >= 0.0:
		var moved := mb.position.distance_to(_down)
		_down = Vector2(-1, -1)
		if moved <= TAP_SLOP:
			var p: Variant = floor_point_at(mb.position)
			if p is Vector2:
				floor_tapped.emit(p)


func _process(dt: float) -> void:
	if camera == null or room == null:
		return
	_fit_camera(dt)
	for blades in fan_blades:
		blades.rotate_y(-FAN_SPIN * dt)
	if tv_on:
		_show_screens(dt)
	door_open = move_toward(door_open, door_want, dt * 2.0)
	_apply_door()
	var was := walker.arrived()
	walker.step(dt)
	_sync_actor()
	if figure != null:
		figure.advance(dt, walker.speed, true)
	if not was and walker.arrived() and _walking_in:
		_walking_in = false
		arrived.emit()
	_look_clock += dt
	if _look_clock >= 0.5:
		_look_clock = 0.0
		set_hour(GameLoop.clock.hour)
