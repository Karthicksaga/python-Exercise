class_name AtcTaxiGraph
extends RefCounted
## The tower's own taxi router (decision G-2203), used when the wiring gives it no router
## (`Tower.set_router`, normally `AirportData.route`). Built from the airport's taxiway
## centrelines `[{points: [Vector2], ...}]`: vertices closer than `JOIN` become one node, and a
## vertex lying on another taxiway's segment splits that segment (a T junction), so taxiways that
## meet are joined even when the data only shares a point on one side. Shortest paths by Dijkstra.
## Pure; world metres on the ground plane.

const JOIN := 4.0

var nodes: Array[Vector2] = []
## Neighbours of each node: node index -> PackedInt32Array.
var _adj: Array[PackedInt32Array] = []


static func from_taxiways(taxiways: Array) -> AtcTaxiGraph:
	var g := AtcTaxiGraph.new()
	var lines: Array[PackedInt32Array] = []
	for tw: Variant in taxiways:
		if not tw is Dictionary:
			continue
		var pts: Array = (tw as Dictionary).get("points", []) as Array
		var line := PackedInt32Array()
		for p: Variant in pts:
			if p is Vector2:
				var i := g._node_at(p as Vector2)
				if line.is_empty() or line[line.size() - 1] != i:
					line.append(i)
		if line.size() >= 2:
			lines.append(line)
	g._adj.resize(g.nodes.size())
	for i in g.nodes.size():
		g._adj[i] = PackedInt32Array()
	for line in lines:
		for k in line.size() - 1:
			g._link_split(line[k], line[k + 1])
	return g


func _node_at(p: Vector2) -> int:
	for i in nodes.size():
		if nodes[i].distance_to(p) <= JOIN:
			return i
	nodes.append(p)
	return nodes.size() - 1


## Links u-v, passing through every other node that lies on the segment (T junctions).
func _link_split(u: int, v: int) -> void:
	var pu := nodes[u]
	var pv := nodes[v]
	var seg := pv - pu
	var len2 := seg.length_squared()
	var on: Array[Vector2] = []
	for i in nodes.size():
		if i == u or i == v or len2 < 1.0:
			continue
		var t := (nodes[i] - pu).dot(seg) / len2
		if t <= 0.0 or t >= 1.0:
			continue
		if nodes[i].distance_to(pu + seg * t) <= JOIN:
			on.append(Vector2(t, float(i)))
	on.sort()
	var prev := u
	for o in on:
		_link(prev, int(o.y))
		prev = int(o.y)
	_link(prev, v)


func _link(u: int, v: int) -> void:
	if u == v:
		return
	if not _adj[u].has(v):
		_adj[u].append(v)
	if not _adj[v].has(u):
		_adj[v].append(u)


func nearest(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in nodes.size():
		var d := nodes[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


## The path from `from` to `to` along taxiway centrelines, both ends included. Straight line when
## the graph is empty or the two are not connected.
func route(from: Vector2, to: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = [from]
	var s := nearest(from)
	var t := nearest(to)
	if s < 0 or t < 0:
		out.append(to)
		return out
	var path := _dijkstra(s, t)
	for i in path:
		if out[out.size() - 1].distance_to(nodes[i]) > 0.5:
			out.append(nodes[i])
	if out[out.size() - 1].distance_to(to) > 0.5:
		out.append(to)
	return out


func _dijkstra(s: int, t: int) -> PackedInt32Array:
	var n := nodes.size()
	var dist := PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	dist[s] = 0.0
	# A plain O(n^2) search: airport graphs are a few hundred nodes and routes are asked rarely.
	for _k in n:
		var u := -1
		var best := INF
		for i in n:
			if done[i] == 0 and dist[i] < best:
				best = dist[i]
				u = i
		if u < 0 or u == t:
			break
		done[u] = 1
		for v in _adj[u]:
			var nd := dist[u] + nodes[u].distance_to(nodes[v])
			if nd < dist[v]:
				dist[v] = nd
				prev[v] = u
	var path := PackedInt32Array()
	if dist[t] == INF:
		return path
	var c := t
	while c >= 0:
		path.append(c)
		c = prev[c]
	path.reverse()
	return path
