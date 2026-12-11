extends SceneTree
## Only the building pack's part of `boot_pack_build.gd` (seconds instead of minutes): run after a
## building of `assets/buildings/pack_100` is rebuilt and imported, then `tests/unit/test_boot_pack.gd`.
##
##     godot --headless --audio-driver Dummy --path . --script res://tools/boot_pack/pack_meshes_build.gd

const BootPackScript := preload("res://src/game_world/boot_pack.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pack := BuildingPack.load_pack(false)
	var err := pack.error
	if err == "":
		err = BootPackScript.write_record(BuildingPack.BAKED_PATH, pack.bake_record(), true)
	if err != "":
		printerr(err)
	print("pack_meshes_build: %d buildings" % pack.asset_ids.size())
	quit(0 if err == "" else 1)
