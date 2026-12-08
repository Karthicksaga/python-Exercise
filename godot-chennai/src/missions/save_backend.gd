## Where save slots live (G-1163): a folder of small files addressed by name ("slot_1.json",
## "slot_1.jpg", "index.json"). This is the one interface the slots use, so a cloud store can stand
## in later (a phone and a desktop then share the same files byte for byte; the slot format does not
## change). This implementation is a folder under `user://`.
##
## Every write is atomic: the bytes go to `<name>.tmp`, the current file (if any) becomes
## `<name>.bak`, then the temporary file takes the name. A crash between the steps leaves either the
## old file, or no file and its `.bak`, never half a file; `read_bytes` falls back to the `.bak` when
## asked. Safe to use from a worker thread (only `FileAccess` and `DirAccess`, nothing shared).
class_name SaveBackend
extends RefCounted

const TMP := ".tmp"
const BAK := ".bak"

var root: String


func _init(folder: String = "user://saves") -> void:
	root = folder.trim_suffix("/")


func path_of(file_name: String) -> String:
	return "%s/%s" % [root, file_name]


func exists(file_name: String) -> bool:
	return FileAccess.file_exists(path_of(file_name))


func has_backup(file_name: String) -> bool:
	return FileAccess.file_exists(path_of(file_name) + BAK)


## The file's bytes, or empty when it is missing. `backup`: read `<name>.bak` instead.
func read_bytes(file_name: String, backup: bool = false) -> PackedByteArray:
	var p := path_of(file_name) + (BAK if backup else "")
	if not FileAccess.file_exists(p):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(p)


func read_text(file_name: String, backup: bool = false) -> String:
	return read_bytes(file_name, backup).get_string_from_utf8()


## Write `bytes` as `file_name` atomically (see the class note). Returns OK or the error.
func write_atomic(file_name: String, bytes: PackedByteArray) -> Error:
	var made := DirAccess.make_dir_recursive_absolute(root)
	if made != OK and not DirAccess.dir_exists_absolute(root):
		return made
	var p := path_of(file_name)
	var f := FileAccess.open(p + TMP, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	var wrote := f.get_error()
	f.close()
	if wrote != OK:
		DirAccess.remove_absolute(p + TMP)
		return wrote
	if FileAccess.file_exists(p):
		var kept := DirAccess.rename_absolute(p, p + BAK)
		if kept != OK:
			return kept
	return DirAccess.rename_absolute(p + TMP, p)


## Remove the file, its backup and any temporary file left by a crash. Missing files are not errors.
func remove(file_name: String) -> Error:
	var out := OK
	for suffix: String in ["", BAK, TMP]:
		var p := path_of(file_name) + suffix
		if FileAccess.file_exists(p):
			var e := DirAccess.remove_absolute(p)
			if e != OK:
				out = e
	return out
