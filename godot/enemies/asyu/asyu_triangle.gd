# Astarte's triangle bolt: the exe builds Charlotte's Delta Spark spawner 0x82501960 (vtable 0x821edab0) from her aux update (flag +0xf492) at her
# point + (facing x 31, -12), heading (cos 20 deg x facing, sin 20 deg) (0x828f6028), type 0 = 1 bolt (table 0x821c4ff0[0]); see CharlotteDeltaSpark for the
# bolt itself (fly 50 px in 0.3 s, hold 0.05 s, fade 0.3 s, pierces enemies, square half size 15 x scale). Owned by an enemy: power = the owner's ATK
# (0x82533878 returns owner +0xa8 for an enemy owner), flags 0x40000002 | the Delta Spark row's element bits (0x82533088, element bits INFERRED 0).
# Hurts players through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()). Rule 9: not breakable (no flag bit 3, its
# vt+0x80 / +0x84 are stubs: it pierces; docs/enemies/asyu.md).
class_name AsyuTriangle extends CharlotteDeltaSpark

const FLAGS := 0x40000002
const ANGLE := 0.34906587       # 0x828f6028
const FWD := 31.0               # 0x821dd6f4
const UP := -12.0               # 0x821f9070

var atk := 0.0
var flags := FLAGS

# One bolt from the boss point (owner_atk = her ATK, facing = +-1).
static func make(boss_pos: Vector2, facing: int, owner_atk: float) -> AsyuTriangle:
	var b := AsyuTriangle.new()
	b.dir = facing
	b.power = owner_atk
	b.atk = owner_atk
	b.position = boss_pos + Vector2(FWD * facing, UP)
	b.heading = Vector2(cos(ANGLE) * facing, sin(ANGLE))
	b.delay = 0.0
	b.z_index = DrawOrder.FRONT   # 0x82502290: layer 5, depth 25000 / 25001
	return b

func on_player_hit() -> void:   # the bolt pierces: it stays after a hit (CharlotteDeltaSpark; re-hit gate is the player's own invincibility)
	pass
