class_name FusionTile
extends RefCounted
## One tile's `fusion.bin` (format 2.3, `docs/world-format.md` §3.9, decisions G-220…G-226),
## decoded on a worker thread: buildings that Overture Maps, Google Open Buildings and
## Microsoft ML footprints add where OpenStreetMap has none, and the heights those datasets give
## OSM buildings whose height was estimated. Format 2.4 (minor 4, G-770) adds `TRIM`: OSM buildings
## that stand in a road whose width is tagged, cut back to the kerb (chunks.bin is never rewritten).
## A port of `tools/geo/chennai_geo/fusion_codec.py`.
##
## The added buildings are ordinary `Building` objects: the chunk builder draws them through the
## same building path (same mesh builder, palettes and roof rules as any estimated building).

const MAGIC := 0x46574f43
const FORMAT := 2
const HGHT := 0x54484748
const BLDG := 0x47444c42
const TRIM := 0x4d495254
## `source` bits of a record, append only (FUSION_SOURCES in Python).
const SOURCES: Array[StringName] = [&"osm", &"overture", &"google", &"microsoft"]
const ORIGINS: Array[StringName] = [&"", &"google", &"microsoft", &"other"]
## Provenance dataset index (`world.json datasets`) of each source.
const DATASET_OF: Array[int] = [0, 3, 4, 6]
const H_POLYGON := 16
const H_APARTMENTS := 32
const H_HEIGHT := 64
const H_FROM := 128
const FLOOR_HEIGHT := 3.1
const PARAPET := 0.9

var tile: Vector2i = Vector2i.ZERO
var minor: int = 0
## Cell -> the buildings added in that square. A tile opened with `open` (the game's way, G-1340)
## decodes its squares one at a time when a chunk asks (`buildings_in`); reading `cells` decodes
## them all, as `decode` does.
var cells: Dictionary[Vector2i, Array]:
	get:
		if _lazy and not _all_decoded:
			_decode_all()
		return _cells
	set(value):
		_cells = value
## OSM building id -> Vector3(height, floors, heightFrom index).
var heights: Dictionary[int, Vector3] = {}
## Format 2.4 (G-770): cell -> {OSM building id -> Array of `TrimPiece`}. The first piece replaces
## the building's outline and courtyards, each further one is a copy of the building.
var trims: Dictionary[Vector2i, Dictionary] = {}
var trimmed: int = 0
var buildings: int = 0
var error: String = ""

var _cells: Dictionary[Vector2i, Array] = {}
## Lazy tiles (`open`): the file's bytes and where each square's record starts (G-1340).
var _lazy: bool = false
var _all_decoded: bool = false
var _bytes := PackedByteArray()
var _at: Dictionary[Vector2i, int] = {}
var _grid_origin := Vector2.ZERO
var _chunk_size: float = 250.0
var _mutex := Mutex.new()


## One piece of a trimmed OSM building: outline anticlockwise from above, courtyards clockwise.
class TrimPiece:
	extends RefCounted
	var outline: PackedVector2Array = PackedVector2Array()
	var holes: Array[PackedVector2Array] = []


func ok() -> bool:
	return error == ""


## Applies this tile's records to one decoded chunk: height fixes on its OSM buildings, the OSM
## buildings trimmed back from tagged-width roads (G-770), then the added buildings of the square
## appended (ids from 0xC0000000, never an OSM id). The chunk's OSM buildings are its own (decoded
## for this read); the cached pieces and added buildings are never written.
func apply(chunk: ChunkData, cell: Vector2i) -> void:
	if not heights.is_empty():
		for b in chunk.buildings:
			if heights.has(b.id) and b.height_from == &"estimated":
				var h: Vector3 = heights[b.id]
				b.height = h.x
				b.floors = int(h.y)
				b.height_from = WorldCodecV2._pick(WorldCodecV2.HEIGHT_FROM, int(h.z))
	var trim: Dictionary = trims.get(cell, {})
	if not trim.is_empty():
		var extra: Array[Building] = []
		for b in chunk.buildings:
			if b.id >= 0xC0000000 or not trim.has(b.id):
				continue
			var pieces: Array = trim[b.id]
			for k in pieces.size():
				var piece: TrimPiece = pieces[k]
				var target := b if k == 0 else copy_building(b)
				target.outline = piece.outline.duplicate()
				target.holes = piece.holes.duplicate()
				if k > 0:
					extra.append(target)
		chunk.buildings.append_array(extra)
	var added: Array = buildings_in(cell)
	for b: Building in added:
		chunk.buildings.append(b)


## The buildings added in one square. A lazy tile decodes that square's record now (fresh objects
## each time, so a chunk's edits never reach the next build of it); a decoded tile hands out its own.
func buildings_in(cell: Vector2i) -> Array:
	if not _lazy or _all_decoded:
		return _cells.get(cell, [])
	if not _at.has(cell):
		return []
	var r := WorldCodec.ByteReader.new(_bytes)
	r.at = _at[cell]
	return _cell_record(r, _grid_origin, _chunk_size)[1]


## The game's way in (G-1340): the header, the height fixes and where each square's record starts
## are read now; the added buildings of a square only when a chunk asks for them (`buildings_in`).
## A tile's whole BLDG section decoded at once made ~107k `Building` objects (the start tile's first
## chunk took most of the first ring's time and a few hundred MB on the phone). `index` is the
## build-time table of `scan_index` (`tools/boot_pack/`); empty or stale, the scan runs here.
static func open(bytes: PackedByteArray, grid_origin: Vector2, chunk_size: float, index: PackedInt32Array = PackedInt32Array()) -> FusionTile:
	var out := FusionTile.new()
	out._lazy = true
	out._bytes = bytes
	out._grid_origin = grid_origin
	out._chunk_size = chunk_size
	var r := WorldCodec.ByteReader.new(bytes)
	if r.u32() != MAGIC:
		out.error = "Not a fusion file."
		return out
	var fmt := r.u16()
	if fmt != FORMAT:
		out.error = "Fusion file format %d, expected %d." % [fmt, FORMAT]
		return out
	out.minor = r.u16()
	out.tile = Vector2i(r.i16(), r.i16())
	var sections := r.u16()
	for s in sections:
		var tag := r.u32()
		var length := r.u32()
		var end := r.at + length
		if r.overrun or end > bytes.size():
			out.error = "Fusion file is truncated."
			return out
		if tag == HGHT:
			_read_heights(r, out)
		if r.overrun:
			out.error = "Fusion file is truncated."
			return out
		r.at = end
	if r.at != bytes.size():
		out.error = "Trailing bytes in the fusion file."
		return out
	if not _index_fits(bytes, index):
		index = scan_index(bytes)
	for k in range(0, index.size(), 4):
		out._at[Vector2i(index[k], index[k + 1])] = index[k + 2]
		out.buildings += index[k + 3]
	return out


## Where every square's record of the BLDG section starts: [col, row, byte offset, buildings] per
## square, walking the records without making objects. The build-time pack stores this table.
static func scan_index(bytes: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	if bytes.size() < 14 or bytes.decode_u32(0) != MAGIC:
		return out
	var at := 12
	var sections := bytes.decode_u16(at)
	at += 2
	for s in sections:
		if at + 8 > bytes.size():
			return PackedInt32Array()
		var tag := bytes.decode_u32(at)
		var end := at + 8 + bytes.decode_u32(at + 4)
		at += 8
		if tag == BLDG:
			var count := bytes.decode_u32(at)
			at += 4
			for k in count:
				var start := at
				var col := bytes.decode_s16(at)
				var row := bytes.decode_s16(at + 2)
				var n := bytes.decode_u16(at + 9)
				at += 11
				for i in n:
					var head := bytes[at]
					at += 4 + (1 if head & H_FROM else 0) + (2 if head & H_HEIGHT else 0)
					while bytes[at] & 0x80:
						at += 1
					at += 1
					at += 1 + 4 * bytes[at] if head & H_POLYGON else 7
				out.append_array(PackedInt32Array([col, row, start, n]))
		at = end
	return out


## True when a stored index fits these bytes: every listed record starts where it says, with its
## square's coordinates and count, and the last one ends at its section's end.
static func _index_fits(bytes: PackedByteArray, index: PackedInt32Array) -> bool:
	if index.is_empty() or index.size() % 4 != 0:
		return false
	for k in range(0, index.size(), 4):
		var at := index[k + 2]
		if at < 0 or at + 11 > bytes.size():
			return false
		if bytes.decode_s16(at) != index[k] or bytes.decode_s16(at + 2) != index[k + 1] or bytes.decode_u16(at + 9) != index[k + 3]:
			return false
	return true


static func _read_heights(r: WorldCodec.ByteReader, out: FusionTile) -> void:
	for k in r.u32():
		var id := r.u32()
		var h := r.u16() / 10.0
		var floors := r.u8()
		var from := r.u8()
		r.u8()  # source
		out.heights[id] = Vector3(h, floors, from)


## One square's record at the reader: [cell, Array[Building]].
static func _cell_record(r: WorldCodec.ByteReader, grid_origin: Vector2, chunk_size: float) -> Array:
	var cell := Vector2i(r.i16(), r.i16())
	r.u8()  # ring
	var first := r.u32()
	var n := r.u16()
	var centre := WorldCodec.chunk_centre(Rect2(grid_origin, Vector2.ONE), chunk_size, cell.x, cell.y)
	var list: Array[Building] = []
	var last: Array[int] = [0, 0, 0, 0]
	for i in n:
		list.append(_building(r, centre, first + i, last))
		if r.overrun:
			break
	return [cell, list]


func _decode_all() -> void:
	_mutex.lock()
	if not _all_decoded:
		var r := WorldCodec.ByteReader.new(_bytes)
		for cell: Vector2i in _at:
			r.at = _at[cell]
			_cells[cell] = _cell_record(r, _grid_origin, _chunk_size)[1]
		_all_decoded = true
	_mutex.unlock()


static func decode(bytes: PackedByteArray, grid_origin: Vector2, chunk_size: float) -> FusionTile:
	var out := FusionTile.new()
	var r := WorldCodec.ByteReader.new(bytes)
	if r.u32() != MAGIC:
		out.error = "Not a fusion file."
		return out
	var fmt := r.u16()
	if fmt != FORMAT:
		out.error = "Fusion file format %d, expected %d." % [fmt, FORMAT]
		return out
	out.minor = r.u16()
	out.tile = Vector2i(r.i16(), r.i16())
	var sections := r.u16()
	for s in sections:
		var tag := r.u32()
		var length := r.u32()
		var end := r.at + length
		if r.overrun or end > bytes.size():
			out.error = "Fusion file is truncated."
			return out
		match tag:
			HGHT:
				_read_heights(r, out)
			BLDG:
				for k in r.u32():
					var rec := _cell_record(r, grid_origin, chunk_size)
					var list: Array = rec[1]
					out._cells[rec[0] as Vector2i] = list
					out.buildings += list.size()
		if r.overrun:
			out.error = "Fusion file is truncated."
			return out
		r.at = end
	if r.at != bytes.size():
		out.error = "Trailing bytes in the fusion file."
	return out


## A copy of a building with every field (the further pieces of a trimmed one).
static func copy_building(b: Building) -> Building:
	var n := Building.new()
	for p in b.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			n.set(str(p["name"]), b.get(str(p["name"])))
	n.outline = b.outline.duplicate()
	n.holes = b.holes.duplicate()
	return n


## u8 n, n × {i16 dx, i16 dz} in 5 cm steps from the chunk centre.
static func _ring(r: WorldCodec.ByteReader, centre: Vector2) -> PackedVector2Array:
	var n := r.u8()
	var pts := PackedVector2Array()
	pts.resize(n)
	for k in n:
		pts[k] = Vector2(WorldCodec._round2(centre.x + r.i16() / WorldCodecV2.Q), WorldCodec._round2(centre.y + r.i16() / WorldCodecV2.Q))
	return pts


## Zigzag LEB128 (the source index delta).
static func _varint(r: WorldCodec.ByteReader) -> int:
	var z := 0
	var shift := 0
	while true:
		var b := r.u8()
		z |= (b & 0x7f) << shift
		shift += 7
		if (b & 0x80) == 0 or r.overrun or shift > 63:
			break
	return (z >> 1) if (z & 1) == 0 else -((z + 1) >> 1)


static func _building(r: WorldCodec.ByteReader, centre: Vector2, id: int, last: Array[int]) -> Building:
	var b := Building.new()
	b.id = id
	var head := r.u8()
	var source := head & 3
	b.fusion_source = SOURCES[source]
	b.fusion_origin = ORIGINS[(head >> 2) & 3]
	b.dataset = DATASET_OF[source]
	b.height_from = WorldCodecV2._pick(WorldCodecV2.HEIGHT_FROM, r.u8()) if head & H_FROM else &"estimated"
	b.floors = r.u8()
	b.height = r.u16() / 10.0 if head & H_HEIGHT else snappedf(b.floors * FLOOR_HEIGHT + PARAPET, 0.1)
	var colour := r.u8()
	b.color_hex = WorldCodec.WALL_COLORS[colour] if colour < WorldCodec.WALL_COLORS.size() else WorldCodec.WALL_COLORS[0]
	var conf := r.u8()
	b.confidence = -1.0 if conf == 255 else conf / 200.0
	last[source] += _varint(r)
	b.source_id = last[source]
	b.kind = &"apartments" if head & H_APARTMENTS else &"house"
	if head & H_POLYGON:
		var n := r.u8()
		var pts := PackedVector2Array()
		pts.resize(n)
		for k in n:
			pts[k] = Vector2(WorldCodec._round2(centre.x + r.i16() / WorldCodecV2.Q), WorldCodec._round2(centre.y + r.i16() / WorldCodecV2.Q))
		b.outline = pts
	else:
		var c := Vector2(centre.x + r.i16() / WorldCodecV2.Q, centre.y + r.i16() / WorldCodecV2.Q)
		var length := r.u8() / 10.0
		var width := r.u8() / 10.0
		var angle := r.u8() * PI / 256.0
		var u := Vector2(cos(angle), sin(angle)) * (length / 2.0)
		var v := Vector2(-sin(angle), cos(angle)) * (width / 2.0)
		b.outline = PackedVector2Array([_r2(c - u - v), _r2(c + u - v), _r2(c + u + v), _r2(c - u + v)])
	return b


static func _r2(p: Vector2) -> Vector2:
	return Vector2(WorldCodec._round2(p.x), WorldCodec._round2(p.y))
