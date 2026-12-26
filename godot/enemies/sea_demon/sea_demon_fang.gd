# Sea Demon ice shot (docs/enemies/sedm.md "Shots"): the exe makes the same object as Charlotte's Ice Fang (ctor 0x82503558, vtable 0x821edbd0, p_ram02) with level 5 at
# the demon's body point + (4 facing, 0) and, one state later (aux update 0x8234d9f0, flag +0xf45d), writes the fang's launch vector (+0x13d4) and start (+0x13dc) from the
# floor point under the player. Owned by the enemy: it hurts players through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()).
# Exe contract (update 0x82503b08, read 2026-11-07): an enemy owner (+0x1508 = 1, owner +8 bit 2) waits in state 0 with the go flag +0x1509 = 1; the
# demon's release sets state 1, which places it at +0x13dc and flies it along normalize(+0x13d4) x 200 (0x821f8c40, all lanes 200) with SE 0x50; the
# later states are the shared Ice Fang code (Charlotte's build, docs/attacks/spell/ice-fang.md). Rule 9: NOT breakable: the base 0x82481d60 gives an
# enemy owner +0xb0 = 0x40000002 and the region 0x825058b8 registers exactly that for it (no bit 3).
class_name SeaDemonFang extends CharlotteIceFang

var atk := 0.0
var flags := 0x40020222   # learning row 12, built in the load slot 0x82503790 for every owner: ice, slash, throws back
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 12)

static func launch(from: Vector2, to: Vector2, damage: float) -> SeaDemonFang:
	var f := SeaDemonFang.new()
	f.dir = 1 if to.x >= from.x else -1
	f.power = damage
	f.atk = damage
	f.heading = (to - from).normalized() if to != from else Vector2(float(f.dir), 1.0).normalized()
	f.position = from
	f.z_index = DrawOrder.FRONT   # layer 5 (0x82503880)
	return f

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x82506100): the shot touched Alucard's guard region.
func on_guarded() -> void:   # state 2 only: state 7 (IF-G1 fade)
	_on_solid()
