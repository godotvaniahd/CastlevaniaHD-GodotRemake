# Malachi weapon shot ("evil" child, ctor 0x824c85c0, vtable 0x821ebc18, PS3 CShot_Evil): the NIGHTMARE BALL, the same exe class as Charlotte's Nightmare
# (docs/attacks/spell/nightmare.md), here with an enemy owner. The Aux 0x822dd060 makes it at part 0 + (24 toward the facing, 0) (0x821cba90 / 0x821d62b0) and the
# ctor adds 32 more toward the same side (0x821bf808): total +-56. Grow 0.5 s (hit off), fly 80 -> 160 px/s for 2 s, brake with fade, after-images, SE 0x94: all
# inherited from CharlotteNightmare (p_evil frame 44). Damage = the owner's ATK (power / atk).
# Rule 9: NOT breakable (vtable slots +0x7c / 0x80 / 0x84 / 0x88 / 0x94 are the stub 0x825f4170: no reaction to a player attack, evil.md "Shots"); it passes
# through the player and flies on. Only +0x90 0x824c90d0 (the guard region) reacts: while flying, hit off, velocity 0, state 2 (fade out). It is not tracked by the owner
# (outlives the Malachi). The hit flags are the category 8 row 0 builder value (0x82533088, nightmare.md "Hit flags"), the same element bits for every owner (only the side bit differs, CONFIRMED).
class_name MalachiShot extends CharlotteNightmare

const AUX_OFFSET := 24.0                 # 0x821cba90 (right) / 0x821d62b0 (left)
const FLAGS := 0x40021002   # the side bit of its owner

var atk := 0.0
var flags := FLAGS
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 0)

## `part0` = the Malachi's part 0 position, `left` = the exe direction byte (sprite flip clear): the shot flies, and starts, toward that side.
static func launch(part0: Vector2, left: bool, p_atk: float) -> MalachiShot:
	var s := MalachiShot.new()
	s.dir = -1 if left else 1
	s.atk = p_atk
	s.power = p_atk
	s.harmful = false
	s.position = part0 + Vector2((AUX_OFFSET + OFFSET) * s.dir, 0.0)
	s.z_index = DrawOrder.WEAPON
	return s

## SH-G3 (shield.md, CONFIRMED +0x90 0x824c90d0): while flying (state 1) the shot touching Alucard's guard region turns hit off, velocity 0, state 2.
func on_guarded() -> void:
	if state == 1:
		harmful = false
		speed = 0.0
		state = 2
