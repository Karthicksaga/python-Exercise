extends TestCase
## Clothes stay on the people wearing them (`ClothFit`; the owner, 12 Dec 2026: "walking animation and character
## shapes always collide"): a saree, a veshti, a lungi, a kurta over leggings, the constable's uniform and a belted
## office outfit, walking, running and sprinting. Everyone through every action is `tests/tools/cloth_fit.gd`
## (too long for the suite).

const ACTIONS: Array[StringName] = [&"walk", &"run", &"sprint"]
## Per person, the most at any moment looked at in any of the gaits: points of skin or inner cloth out of their
## clothes, cloth edges pulled over `ClothFit.STRETCH` times their length, the longest edge as a share of its
## length, and the share of rays round a posed limb finding no surface. Measured on 13 Dec 2026 after
## `tools/characters/cloth_weights.py`, with only a little to spare, so that any step back fails (before it a
## saree's or veshti's hem was pulled to 8-14 times its length between the feet). Lower them as clothes are
## mended; never raise them to let a change through. Under a saree, veshti or kurta the legs are hidden (no
## skin there), so the rays from the thigh bones find nothing once the thigh swings out of the cloth: those
## shares (15-32 %) are not holes one sees, and are held only so they do not grow.
const LIMITS: Dictionary[String, Array] = {
	"homemaker": [44, 211, 6.4, 0.167],
	"shopkeeper-m": [12, 238, 3.8, 0.189],
	"tea-vendor": [17, 348, 8.8, 0.181],
	"working-professional-f": [43, 99, 5.5, 0.35],
	"police-constable": [21, 101, 6.8, 0.039],
	"it-professional-f": [21, 138, 5.1, 0.031],
	"hero": [85, 324, 8.9, 0.067],
}


func test_clothes_stay_on_in_the_gaits() -> bool:
	var cast := PlayerCast.load_cast()
	for c in cast.choices:
		if not LIMITS.has(c.id):
			continue
		var f := HumanFigure.new()
		f.gentle_run = c.gentle
		root.add_child(f)
		var error := await f.load_model(c.path, c.height)
		if check(error == "", "%s loads (%s)" % [c.id, error]):
			var checks := CharacterChecks.new(f)
			checks._rest()
			var fit := ClothFit.make(f, f.skeleton)
			check(fit._covered.size() > 50, "%s: the cloth covers something at rest (%d)" % [c.id, fit._covered.size()])
			for action in ACTIONS:
				var worst := {"out": 0, "stretch": 0, "tear": 0, "most": 0.0, "holes": 0.0}
				var look := func() -> void:
					fit.pose()
					var m := fit.faults()
					for k: String in ["out", "stretch", "tear"]:
						worst[k] = maxi(int(worst[k]), int(m[k]))
					worst["most"] = maxf(float(worst["most"]), float(m["most"]))
					worst["holes"] = maxf(float(worst["holes"]), float(fit.holes()["worst"]))
				ClothFit.play(f, checks, action, look)
				var most: Array = LIMITS[c.id]
				var why := PackedStringArray()
				if int(worst["out"]) > int(most[0]):
					why.append("%d points out of the clothes" % int(worst["out"]))
				if int(worst["stretch"]) > int(most[1]):
					why.append("%d cloth edges pulled long" % int(worst["stretch"]))
				if float(worst["most"]) > float(most[2]):
					why.append("an edge %.1f times its length" % float(worst["most"]))
				if int(worst["tear"]) > 0:
					why.append("%d seam points apart" % int(worst["tear"]))
				if float(worst["holes"]) > float(most[3]):
					why.append("holes %.0f%%" % (float(worst["holes"]) * 100.0))
				check(why.is_empty(), "%s %s: %s" % [c.id, action, ", ".join(why)])
		f.queue_free()
		await wait_frames(1)
	return true


## The check sees a fault: a point the cloth covers pushed out through it, and a cloth edge pulled long.
func test_the_check_finds_skin_out_and_torn_cloth() -> bool:
	var f := HumanFigure.new()
	root.add_child(f)
	var c: PlayerCast.Choice = null
	for x in PlayerCast.load_cast().choices:
		if x.id == "police-constable":
			c = x
	if not check(c != null, "the constable is in the cast"):
		return true
	await f.load_model(c.path, c.height)
	var checks := CharacterChecks.new(f)
	checks._rest()
	var fit := ClothFit.make(f, f.skeleton)
	fit.pose()
	var before := fit.faults()
	# Five covered points 4 cm out along their cloth's normal, spread over the body (neighbours pushed out together
	# could meet another garment, a collar or a belt, and so not be out of everything).
	var step := fit._covered.size() / 6
	for k in 5:
		var p := fit._covered[(k + 1) * step]
		var tri := fit._bound[(k + 1) * step]
		var n := (fit._normal[fit._tris[tri * 3]] + fit._normal[fit._tris[tri * 3 + 1]] + fit._normal[fit._tris[tri * 3 + 2]]).normalized()
		fit._at[p] += n * (0.04 - float(fit._against(p, tri)["d"]))
	# One cloth edge pulled to three times its length.
	var e := fit._edge_rest.size() / 2
	var a := fit._weld_point[fit._edges[e * 2]]
	var b := fit._weld_point[fit._edges[e * 2 + 1]]
	fit._at[b] = fit._at[a] + (fit._at[b] - fit._at[a]) * 3.0 + Vector3(0, 0, 0.01)
	var after := fit.faults()
	check(int(after["out"]) >= int(before["out"]) + 4, "points pushed out are seen (%d after %d)" % [int(after["out"]), int(before["out"])])
	check(int(after["stretch"]) > int(before["stretch"]), "an edge pulled long is seen (%d after %d)" % [int(after["stretch"]), int(before["stretch"])])
	f.queue_free()
	await wait_frames(1)
	return true
