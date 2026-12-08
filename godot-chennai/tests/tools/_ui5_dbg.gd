extends SceneTree
func _init() -> void:
	_go.call_deferred()
func _go() -> void:
	ControlSettings.reset_shared()
	var s := ControlSettings.shared()
	s.path = "user://ui5-dbg.json"
	s.button_size = 2
	var vp := SubViewport.new()
	vp.size = Vector2i(1098, 412)
	root.add_child(vp)
	var hud := MissionHud.new()
	vp.add_child(hud)
	for i in 3: await process_frame
	hud.set_driving(true)
	hud.minimap.set_turn(&"right", "120 m", "Second Avenue")
	for i in 5: await process_frame
	print("mirror_rect ", hud.mirror_rect, " node ", hud.rear_mirror.position, " ", hud.rear_mirror.size, " min ", hud.rear_mirror.get_combined_minimum_size())
	print("corner ", hud.corner_rects())
	quit()
