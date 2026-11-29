extends RefCounted
## Jump a session to a mission honestly through the open-world graph (G-591): everything the
## mission needs (`MissionGraph.requires`, the cheapest way there) is written to the save as done,
## then the mission is started at its contact (`MissionSession.start_offer`, inside its hours) or,
## for a prologue mission, simply runs. Tests and tools preload this (no class_name).


## True when `id` is now the mission being played (or the story being told).
static func to(s: MissionSession, id: String, money: int = 0) -> bool:
	var g := s.runner.graph()
	if g == null or g.entry(id) == null:
		return false
	var stages: Array = []
	var extras: Array = []
	var stories: Array = []
	for r in g.requires(id):
		if g.entry(r).kind == MissionGraph.STORY:
			stories.append(r)
		elif s.content.mission(r) != null:
			stages.append(r)
		else:
			extras.append(r)
	s.store.read()
	s.store.set_section(SaveStore.PROGRESS, {"completed": stages, "money": money, "medals": {}, "flags": {}, "extrasDone": extras, "life": {"day": 1, "stories": stories}})
	s.store.write()
	s.reload()
	if g.is_auto(id):
		return s.runner.mission() != null and s.runner.mission().id == id
	var e := g.entry(id)
	var hour := float(e.hours.get("from", 12.0)) + 0.5 if not e.hours.is_empty() else 12.0
	return s.start_offer(id, hour, 1)
