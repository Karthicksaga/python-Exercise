class_name ViewPointRules
extends RefCounted
## Kurinji Hill's view (G-895), pure: how far the haze opens as a visitor climbs. On the plain the
## haze hides the streaming edge at the usual distance; near the hill it thins a little, and up the
## ghat road it opens with height, so from the view point at the top the whole hill, its bends and
## the plain below can be seen (the owner: "from the top I can see the entire visual like a view point").

## Reach on the hill's own ground (low on its slopes).
const NEAR := 1.4
## Reach at the top (the haze about 8 times further away, some 2.7 km).
const TOP := 8.0
## How far outside the hill's box (metres) the reach fades back to the streets' 1.
const FADE := 1500.0


## The haze reach for a visitor `height` metres above the hill's foot, `outside` metres outside its
## box (negative inside) on a hill `top` metres high.
static func reach(height: float, outside: float, top: float) -> float:
	var near := clampf(1.0 - maxf(outside, 0.0) / FADE, 0.0, 1.0)
	var up := clampf(height / top, 0.0, 1.0) if top > 0.0 else 0.0
	return 1.0 + near * (NEAR - 1.0 + up * (TOP - NEAR))
