# The Imp's cast: Charlotte's Sickle Moon object (ctor 0x824de900, CHARLOTTE.md 3c, docs/enemies/imp.md "Shots") owned by the enemy, so it hurts players
# through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()). Imp vt+0x6c 0x8232a948..0x8232ab04: ctor(owner = the imp, point,
# part 0 facing flag, type 0, 0), then +0x9e = 0 (type 0: scale 1.0 from 0x821c6778) and heading +0x188 = the aim. Ctor: the ride offset is only applied
# for a player owner (owner +8 bit 1), so this one spins where it was cast; damage +0x110 = 0x82533878(8, 0x16, owner) = the owner's ATK; flags +0xb0 =
# 0x82533088(8, 0x16, owner): row 22 o0c 1 -> 0x20 (slash), o08 -200 -> 0x20000; no routine of the class ORs bit 8 in, so player attacks pass through it
# (not breakable, rule 9; SHOT_FLAGS.md). Contacts: tile (vt+0x6c), guard box (vt+0x7c) and hurt box (vt+0x80) all end it (0x824dfd88). Learning id
# +0x118 = 0x75b (1883) for Charlotte's Bound Spells, caster = the imp (+0xa4 owner handle).
class_name EnemySickleMoon extends CharlotteSickleMoon

const LEARN_ID := 1883   # +0x118 = 0x75b
const FLAGS := 0x40020022   # learning row 22; no target bit 8 (SHOT_FLAGS.md)

var atk := 0.0
var flags := FLAGS
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 22)

static func make_enemy(at: Vector2, aim: Vector2, power: float, caster: Node, solid := Callable()) -> EnemySickleMoon:
	var s := EnemySickleMoon.new()
	s.heading = aim if aim != Vector2.ZERO else Vector2.RIGHT
	s.dir = -1 if s.heading.x < 0.0 else 1
	s.power = power
	s.atk = power
	s.scale_max = scale_for(0)
	s.position = at
	s.base_angle = base_angle_of(s.heading)
	s.is_solid = solid
	s.z_index = DrawOrder.FRONT   # 0x824dee50: layer 5, depth 25000
	s.set_meta("learn_spell", LEARN_ID)
	if caster != null:
		s.set_meta("caster", caster)
	return s

func on_player_hit() -> void:   # vt+0x80: a player hurt box contact ends it
	contact()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824dfd88): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
