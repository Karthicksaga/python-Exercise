class_name RespawnHaptics
extends RefCounted
## What the phone and the pad feel in the respawn flow (G-1170, the approved Feedback spec): a hit
## taken a strong 40 ms, a knock-out one long 300 ms, an arrest strong twice, walking out and a new
## wanted star a light tap. Plans in `HapticsPlan`'s shape; `play` goes through `HapticsPlan.play`,
## so the Haptics setting (`ControlSettings.haptics`) and the last device used apply.

## A gap between the arrest's two buzzes, seconds.
const TWICE_GAP := 0.22


static func hit() -> Dictionary:
	return {"ms": 40, "amp": 1.0, "weak": 0.5, "strong": 0.9, "seconds": 0.08}


static func knocked_out() -> Dictionary:
	return {"ms": 300, "amp": 1.0, "weak": 0.7, "strong": 1.0, "seconds": 0.5}


## One of the arrest's two buzzes.
static func busted() -> Dictionary:
	return {"ms": 90, "amp": 1.0, "weak": 0.6, "strong": 1.0, "seconds": 0.12}


static func tap() -> Dictionary:
	return HapticsPlan.tick()


static func play(plan: Dictionary) -> void:
	HapticsPlan.play(plan, ControlSettings.shared(), DeviceTracker.shared().current)
