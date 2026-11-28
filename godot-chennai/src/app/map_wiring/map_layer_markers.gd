class_name MapLayerMarkers
extends RefCounted
## The full map's Homes for sale and Jams layers (G-611, the owner's Marina prototype's chips):
## markers built from the homes on the market and from the traffic round the player. Only the full
## map shows them (`MissionsLayer.full_map_markers`), never the minimap or a beacon.
##
## A jam is honest about what the game knows: traffic is simulated only round the player, so a
## jam is a cluster of vehicles that have stood still for `JAM_STILL` seconds or more, now.

## Vehicles standing this long count (a red light's queue moves within a cycle).
const JAM_STILL := 20.0
## Cluster cells, metres; a cell with this many standing vehicles is a jam.
const JAM_CELL := 50.0
const JAM_MIN := 3


## Adds both layers to the missions layer's full-map markers. The homes and the traffic are read
## when the map opens (they come later than the missions layer, and the traffic can be rebuilt).
static func wire(missions: MissionsLayer, homes: Callable, traffic: Callable) -> void:
	if missions == null:
		return
	missions.full_map_markers.append(func() -> Array[Dictionary]:
		return homes_for_sale(homes.call() as HomesLayer))
	missions.full_map_markers.append(func() -> Array[Dictionary]:
		var t: AgentSystem = traffic.call() as AgentSystem
		return jams(standing_vehicles(t)) if t != null else ([] as Array[Dictionary]))


## A marker on each home still for sale (owned ones are the player's, not on the market).
static func homes_for_sale(layer: HomesLayer) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if layer == null or layer.data == null or layer.data.listings == null:
		return out
	for l in layer.data.listings.listings:
		if layer.state != null and layer.state.owns(l.id):
			continue
		out.append({"x": l.at.x, "z": l.at.y, "radius": 0.0, "kind": MarkerKind.HOME, "label": MarkerKind.label_of(MarkerKind.HOME), "primary": false, "id": l.id})
	return out


## Where vehicles have stood still for JAM_STILL seconds or more (world metres).
static func standing_vehicles(t: AgentSystem) -> PackedVector2Array:
	return standing_of(t.agents, t.kinds)


static func standing_of(agents: Array[AgentSystem.Agent], kinds: Array[AgentPresets.Kind]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for a in agents:
		if not a.active or a.still < JAM_STILL:
			continue
		if a.kind < kinds.size() and kinds[a.kind].group == &"person":
			continue
		out.append(a.pos)
	return out


## One jam marker per cell with JAM_MIN or more standing vehicles, at their middle.
static func jams(standing: PackedVector2Array) -> Array[Dictionary]:
	var cells: Dictionary[Vector2i, PackedVector2Array] = {}
	for p in standing:
		var c := Vector2i(floori(p.x / JAM_CELL), floori(p.y / JAM_CELL))
		if not cells.has(c):
			cells[c] = PackedVector2Array()
		cells[c].append(p)
	var out: Array[Dictionary] = []
	for c: Vector2i in cells:
		var pts := cells[c]
		if pts.size() < JAM_MIN:
			continue
		var mid := Vector2.ZERO
		for p in pts:
			mid += p
		mid /= float(pts.size())
		out.append({"x": mid.x, "z": mid.y, "radius": 0.0, "kind": MarkerKind.JAM, "label": MarkerKind.label_of(MarkerKind.JAM), "primary": false, "count": pts.size()})
	return out
