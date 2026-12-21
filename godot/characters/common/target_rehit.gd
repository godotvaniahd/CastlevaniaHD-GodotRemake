## Re-hit timing shared by every player attack: a target hit by a key (weapon hand, spell slot) ignores that key until its entry
## runs out. Entry time = the attack record's re-hit frames / 59.94, clamped (ATTACK_AND_CANDLES.md 1c, SOULS.md "Hits of soul shots").
class_name TargetRehit extends RefCounted

const FRAME_S := 0.01668335   ## one game frame in seconds (1 / 59.94)

## Enemy timer update 0x8224ae70 uses fsubs and stores single precision.
## Vector2 components round both inputs and the result to float32 in standard Godot.
static func remaining(seconds: float, dt: float) -> float:
	return (Vector2(seconds, 0) - Vector2(dt, 0)).x

## Clamp of a re-hit time (branch order of the game): below 0 -> 0.25 s, below 2 s kept, above 2 s -> 2 s, exactly 2 s -> 0.25 s.
static func clamp_time(t: float) -> float:
	if t < 0.0:
		return 0.25
	if t < 2.0:
		return t
	return 2.0 if t > 2.0 else 0.25
