class_name SignageCatalog
extends RefCounted
## The invented street signage of `assets/city/signage.json` (decision G-932): hoarding brands,
## public service messages, shop names and the bus-stop header, each one piece of art with its
## colours. Their words live in the i18n catalogs (`signage.brand.<id>.name` / `.slogan`,
## `signage.psa.<id>`, `signage.shop.<id>`, `signage.stop.header`), Tamil first on every board.
## Plain data, read once and shared (safe from worker threads). The order of `arts` is the order of
## the cells in the baked atlas (`SignageAtlas`).

const PATH := "res://assets/city/signage.json"

## What a piece of art is.
const BRAND := &"brand"
const PSA := &"psa"
const SHOP := &"shop"
const STOP_HEADER := &"stop_header"


class Art:
	extends RefCounted
	var kind: StringName = &""
	var id: String = ""
	var bg: Color = Color.WHITE
	var fg: Color = Color.BLACK
	var accent: Color = Color.WHITE
	var band: Color = Color.WHITE
	var mark: StringName = &""

	## The i18n key of the main line ("signage.brand.x.name", "signage.psa.x", …).
	func title_key() -> String:
		match kind:
			BRAND:
				return "signage.brand.%s.name" % id
			PSA:
				return "signage.psa.%s" % id
			SHOP:
				return "signage.shop.%s" % id
		return "signage.stop.header"

	## The i18n key of the second line (a brand's slogan), "" when the art has none.
	func slogan_key() -> String:
		return "signage.brand.%s.slogan" % id if kind == BRAND else ""


var arts: Array[Art] = []
var brands: PackedInt32Array = PackedInt32Array()
var psas: PackedInt32Array = PackedInt32Array()
var shops: PackedInt32Array = PackedInt32Array()
var stop_header: int = -1
## Art also baked as a compact 2:1 cell (pole kiosks, flyover pillar boards, shelter side panels):
## every brand, then the public service messages, at most COMPACT_MAX (the atlas budget).
var compacts: PackedInt32Array = PackedInt32Array()
var error: String = ""

const COMPACT_MAX := 15

static var _shared: SignageCatalog = null
static var _lock := Mutex.new()


static func shared() -> SignageCatalog:
	_lock.lock()
	if _shared == null:
		_shared = load_file()
	var out := _shared
	_lock.unlock()
	return out


static func load_file(path: String = PATH) -> SignageCatalog:
	var out := SignageCatalog.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		out.error = "%s could not be read." % path
		return out
	var doc := parsed as Dictionary
	for row: Variant in doc.get("brands", []):
		out.brands.append(out._add(BRAND, row as Dictionary))
	for row: Variant in doc.get("psa", []):
		out.psas.append(out._add(PSA, row as Dictionary))
	for row: Variant in doc.get("shops", []):
		out.shops.append(out._add(SHOP, row as Dictionary))
	out.stop_header = out._add(STOP_HEADER, {"id": "stop", "bg": "#1f4e9c", "fg": "#ffffff"})
	for i in out.brands:
		out.compacts.append(i)
	for i in out.psas:
		out.compacts.append(i)
	out.compacts = out.compacts.slice(0, COMPACT_MAX)
	return out


func _add(kind: StringName, row: Dictionary) -> int:
	var a := Art.new()
	a.kind = kind
	a.id = str(row.get("id", ""))
	a.bg = Color.html(str(row.get("bg", "#ffffff")))
	a.fg = Color.html(str(row.get("fg", "#000000")))
	a.accent = Color.html(str(row.get("accent", row.get("fg", "#000000"))))
	a.band = Color.html(str(row.get("band", row.get("bg", "#ffffff"))))
	a.mark = StringName(str(row.get("mark", "")))
	arts.append(a)
	return arts.size() - 1


## A stable pick from a list by a hash in [0, 1).
static func pick(list: PackedInt32Array, unit: float) -> int:
	if list.is_empty():
		return -1
	return list[mini(list.size() - 1, floori(unit * list.size()))]
