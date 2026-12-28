## Contact callbacks of the weapon art objects (shot base slots +0x90 / +0x94, docs/attacks/art/weapon-art-alucard.md rows 7, 9, 19; shared/subweapon-shot.md 3): the base calls +0x90 for a
## touched guard region (region flag 0x10: Axe Knight shield, Final Guard halberd) and +0x94 for a touched hittable region whose object is an enemy (object `+8` bit 2). WeaponCasts.hits
## calls `contacts(atk)` on every live object that has it, after the box walk; the object asks `touch` with its own boxes and ends / bounces as read.
class_name ArtContact

const NONE := 0
const BODY := 1    # +0x94: an enemy hurt region (or, with `shots`, a breakable enemy shot)
const GUARD := 2   # +0x90: a guard region

## What `rects` touch this update: GUARD when any touched region is a guard region, else BODY when an enemy hurt region (or a breakable shot when `shots`) is touched, else NONE.
## Same target filters and room scope as CharacterAttack.hit_targets.
static func touch(atk: Object, rects: Array, shots := false) -> int:
	if rects.is_empty() or atk == null or not atk.has_method("_targets"):
		return NONE
	var qpt: Vector2 = rects[0].get_center() if (rects[0] is Rect2 or rects[0] is HitQuad or rects[0] is HitCircle) else Vector2.ZERO   # the shape centre (AL-I-5: Holy Sword circle)
	var res := NONE
	var in_pass: bool = atk.foe_pass.ready(atk._targets, atk.replayed or atk.skip_pvp) if "foe_pass" in atk else false
	var list: Array = atk.foe_pass.targets if in_pass else atk._targets()
	var span := TargetPass.bounds_of(rects) if in_pass else Rect2()
	for i in list.size():
		if in_pass and not span.intersects(atk.foe_pass.bounds[i], true):
			continue
		var e: Variant = list[i]
		if not is_instance_valid(e) or e.removed or not e.visible or e.hp <= 0.0 or (e.has_method("hittable") and not e.hittable()):
			continue
		var hurt: Array = e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()
		# the enemy box is the query, the art object (its shape centre) the registered region (STAGES.md "Stage values settled")
		var bi := HitCheck.first_hurt_by(hurt, func(hb) -> bool: return HitCheck.any(rects, hb) and atk.in_room_scope(hb.get_center(), qpt))
		if bi < 0:
			continue
		if CharacterSpells._is_guard(e, bi):
			return GUARD
		res = BODY
	if res == NONE and shots and atk.stage != null:
		for b in atk.stage.bones:
			if is_instance_valid(b) and b.has_method("take_player_hit") and not ("dead" in b and b.dead) and atk.in_room_scope(b.position, qpt) and HitCheck.any(rects, b.hurt_rect()):
				return BODY
	return res
