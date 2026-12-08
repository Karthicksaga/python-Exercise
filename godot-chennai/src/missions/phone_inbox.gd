class_name PhoneInbox
extends RefCounted
## What the phone shows (G-596, mission redesign 4.7), as plain rows from the graph and the done
## set; the session words them. Pure logic (AGENTS.md: `missions`).
##
## A message is "there is work": one per open strand whose next mission is available, from its
## contact, with the id "<contact>.<mission>". Read ids are kept in the save (`madras-world-v1`);
## a message stays until its mission is done, and the next one in the strand is a new message.


## [{id, contact, entry, strand, unread}] in strand order.
static func messages(g: MissionGraph, done: Dictionary, read: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if g == null:
		return out
	for s in g.strands:
		if s.auto or s.contact == "" or not g.strand_open(s, done):
			continue
		var next := g.next_in(s.id, done)
		if next == "" or not g.is_available(next, done):
			continue
		var id := "%s.%s" % [s.contact, next]
		out.append({"id": id, "contact": s.contact, "entry": next, "strand": s.id, "unread": not read.has(id)})
	return out


static func unread(g: MissionGraph, done: Dictionary, read: Array) -> int:
	var n := 0
	for m in messages(g, done, read):
		n += 1 if bool(m["unread"]) else 0
	return n


## Each strand's progress: [{strand, contact, character, open, done, count, entries: [{id, done}]}].
static func progress(g: MissionGraph, done: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if g == null:
		return out
	for s in g.strands:
		var list: Array[Dictionary] = []
		var n := 0
		for e in s.entries:
			var d := done.has(e.id)
			n += 1 if d else 0
			list.append({"id": e.id, "done": d, "kind": e.kind})
		out.append({"strand": s.id, "contact": s.contact, "character": s.character, "open": g.strand_open(s, done), "done": n, "count": s.entries.size(), "entries": list})
	return out


## The 100 % checklist so far (phase 2 stub, G-596): the weights come from the overlay's
## `completion`; only strands and characters are counted yet (work, collectibles, property and
## trials arrive with phases 3 to 7 and count 0). {parts: [{id, weight, done, count, percent}],
## percent}; `percent` is the weighted sum, 0..100.
static func checklist(g: MissionGraph, done: Dictionary) -> Dictionary:
	var parts: Array[Dictionary] = []
	if g == null:
		return {"parts": parts, "percent": 0.0}
	var counts := {"strands": [0, 0], "characters": [0, 0]}
	for s in g.strands:
		var key := "characters" if s.character else "strands"
		for e in s.entries:
			(counts[key] as Array)[1] = int((counts[key] as Array)[1]) + 1
			if done.has(e.id):
				(counts[key] as Array)[0] = int((counts[key] as Array)[0]) + 1
	var total := 0.0
	for id: Variant in g.completion:
		var weight := float(g.completion[id])
		var pair: Array = counts.get(str(id), [0, 0])
		var have := int(pair[0])
		var of := int(pair[1])
		var share := weight * (float(have) / float(of)) if of > 0 else 0.0
		total += share
		parts.append({"id": str(id), "weight": weight, "done": have, "count": of, "percent": share})
	return {"parts": parts, "percent": total}
