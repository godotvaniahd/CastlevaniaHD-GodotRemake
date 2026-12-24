# Shared bits of the walking / flying DLC soul shots of souls batch 2 Part B, second half (SO-B2-27 .. 41): a life limit with the stop-once rule (a guard region or the
# life ends it: v = 0, hit off), the feet settle (INFERRED shell mover, as SomaSoulHunchback), the wall probe "ahead" and the Fuma vanish puff (p_fumacom anim 5 at the
# point - (0, 8), depth 25000, layer 5 -- DLL_hellmont.md: it outlives the shot) (the target search is `shell_search` of SomaDllShot, SO-G4).
class_name SomaDllLife extends SomaDllShot
const FUMACOM := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
var life := 3.0
var stopped := false

func _stop() -> void:
	if not stopped:
		stopped = true
		vel = Vector2.ZERO
		box_on = false

func _on_solid() -> void:   # guard region (vt+0x40)
	_stop()

func _settle() -> void:
	if stage_hit != null:
		var o := stage_hit.floor_ofs(int(position.x), int(position.y), false, true)
		if o < 0:
			position.y += float(o)

func wall_ahead(px: float, py: float) -> bool:   # the probe on the move side: right when dir >= 0, else left
	return probe_right(Vector2(px, py)) if dir >= 0 else probe_left(Vector2(-px, py))

## Fuma vanish: v = 0, part hidden, probes off; one effect p_fumacom anim 5 at position - (0, 8) that plays on its own.
func fuma_vanish() -> void:
	vel = Vector2.ZERO
	shown = false
	box_on = false
	var host := get_parent()
	if host != null:
		SomaDllShot.puff(host, position + Vector2(0, -8), 5, FUMACOM)

func target_valid(e) -> bool:
	return e != null and is_instance_valid(e) and not e.removed and e.visible and e.hp > 0.0
