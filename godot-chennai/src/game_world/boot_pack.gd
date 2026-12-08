class_name BootPack
extends RefCounted
## Data the tools compute at build time so the phone reads it instead of working it out at load
## (G-1480; code of 7 Dec says G-1340, a number combat also took; the suggestion's N4: "load = read"). Every item has a runtime path that computes the same
## thing (used when the packed file is missing or stale, and by the tests that check packed ==
## computed); `tools/boot_pack/boot_pack_build.gd` writes them all. Each file is one `store_var`
## record read with one `get_var` (native decode, no per-item GDScript).
##
## Items:
## - `world/tiles/<x>_<z>/fusion_index.bin`: where each square's record starts in the tile's
##   `fusion.bin` (`FusionTile.scan_index`), so a chunk decodes only its own square's added buildings.
## - `assets/buildings/pack_100/baked_meshes.bin`: the 100-building pack's LOD meshes as surface arrays
##   (`BuildingPack.bake_record`), so the GLB scenes are not loaded and walked vertex by vertex.

const VERSION := 1
const FUSION_INDEX := "fusion_index.bin"
## "GCPF", the header of a file written with `FileAccess.open_compressed`.
const COMPRESSED_MAGIC := 0x46504347


## The stored fusion index of a tile, or empty (missing, another version or unreadable).
static func fusion_index(dir: String, tile: Vector2i) -> PackedInt32Array:
	var d := read_record(dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, FUSION_INDEX]))
	var index: Variant = d.get("index")
	if index is PackedInt32Array:
		return index as PackedInt32Array
	return PackedInt32Array()


## A tile's decoded roads (`RegionalWorldSource.decode_tile_roads`: pieces, deck heights, fork ramps)
## from `roads_packed.bin`, or null when it is missing or was made from other `roads.bin`/`infra.bin`
## files (their sizes are kept in the record).
static func tile_roads(dir: String, tile: Vector2i, roads_path: String, infra_path: String) -> RoadNetwork:
	var d := read_record(dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, ROADS_PACKED]))
	if d.is_empty() or int(d.get("src", -1)) != file_size(roads_path) or int(d.get("infra", -1)) != file_size(infra_path) or int(d.get("road_fields", 1)) != ROAD_FIELDS:
		return null
	return unpack_roads(d)


const ROADS_PACKED := "roads_packed.bin"
## The road fields a roads record carries: 2 adds the roundabout flag (G-1900). A record of an older
## set is stale (computed again at load until the pack is rebuilt).
const ROAD_FIELDS := 2


## Size of a file in bytes, -1 when missing (or no path).
static func file_size(path: String) -> int:
	if path == "" or not FileAccess.file_exists(path):
		return -1
	var f := FileAccess.open(path, FileAccess.READ)
	return -1 if f == null else f.get_length()


## A road network as one record of packed arrays (every field `Road` has, in order).
static func pack_roads(net: RoadNetwork) -> Dictionary:
	var n := net.roads.size()
	var ids := PackedInt64Array()
	var piece := PackedInt32Array()
	var kind := PackedByteArray()
	var highway := PackedByteArray()
	var flags := PackedByteArray()
	var layer := PackedInt32Array()
	var lanes := PackedInt32Array()
	var width := PackedFloat64Array()
	var offset := PackedFloat64Array()
	var total := PackedFloat64Array()
	var step := PackedFloat64Array()
	var names := PackedInt32Array()
	var refs := PackedInt32Array()
	var strings := PackedStringArray()
	var string_at: Dictionary[String, int] = {}
	var pts := PackedVector2Array()
	var pt_at := PackedInt32Array([0])
	var hs := PackedFloat32Array()
	var h_at := PackedInt32Array([0])
	var al := PackedFloat32Array()
	var al_at := PackedInt32Array([0])
	for r in net.roads:
		ids.append(r.id)
		piece.append(r.piece)
		kind.append(WorldCodecV2.ROAD_KINDS.find(r.kind))
		highway.append(WorldCodecV2.HIGHWAY_CLASSES.find(r.highway))
		flags.append((1 if r.oneway else 0) | (2 if r.bridge else 0) | (4 if r.tunnel else 0) | (8 if r.roundabout else 0))
		layer.append(r.layer)
		lanes.append(r.lanes)
		width.append(r.width)
		offset.append(r.offset_along)
		total.append(r.total_length)
		step.append(r.height_step)
		for text: String in [r.name, r.ref]:
			if not string_at.has(text):
				string_at[text] = strings.size()
				strings.append(text)
		names.append(string_at[r.name])
		refs.append(string_at[r.ref])
		pts.append_array(r.points)
		pt_at.append(pts.size())
		hs.append_array(r.heights)
		h_at.append(hs.size())
		al.append_array(r.along)
		al_at.append(al.size())
	return {"road_fields": ROAD_FIELDS, "n": n, "format": net.format, "error": net.error, "id": ids, "piece": piece, "kind": kind, "highway": highway, "flags": flags,
		"layer": layer, "lanes": lanes, "width": width, "offset": offset, "total": total, "step": step, "name": names, "ref": refs,
		"strings": strings, "pts": pts, "pt_at": pt_at, "h": hs, "h_at": h_at, "al": al, "al_at": al_at}


## The road network of a `pack_roads` record (fresh objects, the same values).
static func unpack_roads(d: Dictionary) -> RoadNetwork:
	var net := RoadNetwork.new()
	net.format = int(d.get("format", WorldCodecV2.FORMAT))
	net.error = str(d.get("error", ""))
	var n := int(d.get("n", 0))
	var ids: PackedInt64Array = d["id"]
	var piece: PackedInt32Array = d["piece"]
	var kind: PackedByteArray = d["kind"]
	var highway: PackedByteArray = d["highway"]
	var flags: PackedByteArray = d["flags"]
	var layer: PackedInt32Array = d["layer"]
	var lanes: PackedInt32Array = d["lanes"]
	var width: PackedFloat64Array = d["width"]
	var offset: PackedFloat64Array = d["offset"]
	var total: PackedFloat64Array = d["total"]
	var step: PackedFloat64Array = d["step"]
	var names: PackedInt32Array = d["name"]
	var refs: PackedInt32Array = d["ref"]
	var strings: PackedStringArray = d["strings"]
	var pts: PackedVector2Array = d["pts"]
	var pt_at: PackedInt32Array = d["pt_at"]
	var hs: PackedFloat32Array = d["h"]
	var h_at: PackedInt32Array = d["h_at"]
	var al: PackedFloat32Array = d["al"]
	var al_at: PackedInt32Array = d["al_at"]
	net.roads.resize(n)
	for i in n:
		var r := Road.new()
		r.id = ids[i]
		r.piece = piece[i]
		r.kind = WorldCodecV2.ROAD_KINDS[kind[i]]
		r.highway = WorldCodecV2.HIGHWAY_CLASSES[highway[i]]
		var f := flags[i]
		r.oneway = (f & 1) != 0
		r.bridge = (f & 2) != 0
		r.tunnel = (f & 4) != 0
		r.roundabout = (f & 8) != 0
		r.layer = layer[i]
		r.lanes = lanes[i]
		r.width = width[i]
		r.offset_along = offset[i]
		r.total_length = total[i]
		r.height_step = step[i]
		r.name = strings[names[i]]
		r.ref = strings[refs[i]]
		r.points = pts.slice(pt_at[i], pt_at[i + 1])
		if h_at[i + 1] > h_at[i]:
			r.heights = hs.slice(h_at[i], h_at[i + 1])
		if al_at[i + 1] > al_at[i]:
			r.along = al.slice(al_at[i], al_at[i + 1])
		net.roads[i] = r
	return net


## One packed record: a Dictionary with "version" == VERSION, or {} when the file is missing or of
## another version.
static func read_record(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	# Big records are stored zstd-compressed (`write_record(..., true)`); the rest plain.
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	if f.get_length() >= 4 and f.get_32() == COMPRESSED_MAGIC:
		f.close()
		f = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if f == null:
			return {}
	else:
		f.seek(0)
	var v: Variant = f.get_var(false)
	if not (v is Dictionary):
		return {}
	var d: Dictionary = v
	return d if int(d.get("version", 0)) == VERSION else {}


## Writes one packed record (build tools only); "" or what went wrong.
static func write_record(path: String, record: Dictionary, compressed: bool = false) -> String:
	record["version"] = VERSION
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD) if compressed else FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write %s (%s)" % [path, error_string(FileAccess.get_open_error())]
	f.store_var(record, false)
	f.close()
	return ""
