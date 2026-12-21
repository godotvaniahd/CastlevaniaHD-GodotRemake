# A set of hit regions replayed on the copy of the attacking player (docs/SURVIVAL.md RP-1, REGION record): the held whip's rope links and the Alucard shield's bash box. The
# owner's console sends the world boxes relative to its body, about every other frame while they are live (AttackReplay.record_region); the copy keeps the latest set at ITS body
# and frees itself when no newer one arrives within TIMEOUT (the rope let go, the shield lowered). Args = [tag, [Rect2 relative to the owner's position], power, flags, re-hit].
class_name ReplayRegion extends Node2D   # a child of the copy: its position is the copy's (the victim walk's knock source)
const TIMEOUT := 0.12
var copy: Player = null
var tag := 0
var rel: Array = []
var corners := PackedVector2Array()
var victim: ReplayVictim = null
var _idle := 0.0

func update(a: Array) -> void:
	rel = a[1]
	corners = a[5] if tag == AttackReplay.Region.MAIL and a.size() > 5 and a[5] is PackedVector2Array and a[5].size() == 4 else PackedVector2Array()
	if victim != null:
		victim.power = float(a[2])
		victim.flags = int(a[3])
		victim.rehit = TargetRehit.clamp_time(float(a[4]))
	_idle = 0.0

func boxes() -> Array:   # world regions at the copy's body
	var out := []
	if not is_instance_valid(copy):
		return out
	if not corners.is_empty():
		var world := PackedVector2Array()
		for pt in corners:
			world.append(copy.position + pt)
		return [HitQuad.new(world)]
	for r in rel:
		out.append(Rect2(copy.position + (r as Rect2).position, (r as Rect2).size))
	return out

func _physics_process(dt: float) -> void:
	_idle += minf(dt, Player.DT_MAX)
	if _idle > TIMEOUT or not is_instance_valid(copy):
		queue_free()
