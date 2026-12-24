# Hit spark (docs/COMBAT.md "Hit spark"). Hit effect 0x82228d38 spawns the generic effect object 0x8222d6d0
# (p_com00.opd, 0x90 bytes) at the hit position; its effect type picks the anim from the ctor table at 0x8222d758:
# type 0 -> anim 0x3f "hit", 1 -> 0x0e hit_ice, 2 -> 0x0f hit_inazuma, 3 -> 0x10 hit_noroi, 4 -> 0x11 hit_hikari, 5 -> 0x3e guard (CONFIRMED).
# Element -> type from table 0x821de560 (SePlayer.HIT_TABLE order). Type 6 (0x82228938): slash / spear on an enemy with blood (EnemyParam o4a >= 0) is the
# blood emitter 0x822287d8 (BloodEffect, CONFIRMED), without blood the generic spark type 0 (value 0xd5) = anim 0x3f; fire = flame class 0x82228780, NOT traced:
# stand-in anim 0x0d hit_fire (INFERRED).
# Played once at 60 ticks/s, then freed. Draw order above the enemy (z) INFERRED; the +0x58 value 0xd5 is not decoded.
class_name HitSpark extends StepSprite
const DIR := "res://assets/fx/common/com00"
const TYPE_ANIM := [0x3f, 0x0e, 0x0f, 0x10, 0x11, 0x3e]
const ELEMENT_TYPE := [[0x1000, 3], [0x800, 4], [0x400, 2], [0x200, 1], [0x100, 6], [0x20, 6], [0x80, 6], [0x40, 0]]
const FIRE_ANIM := 0x0d   # INFERRED stand-in for the fire class 0x82228780

static var _sf: SpriteFrames = null
static var _mat: ShaderMaterial = null

static func anim_for(flags: int) -> int:
	for e in ELEMENT_TYPE:
		if flags & int(e[0]):
			var t: int = e[1]
			if t == 6:
				return FIRE_ANIM if e[0] == 0x100 else TYPE_ANIM[0]
			return TYPE_ANIM[t]
	return TYPE_ANIM[0]

static func spawn(parent: Node, pos: Vector2, flags := 0) -> HitSpark:
	if parent == null or not FileAccess.file_exists(DIR + "/object.json"):
		return null
	if _sf == null:
		_sf = OpdLoader.load_object(DIR)
		_mat = OpdLoader.make_material(DIR)
	var s := HitSpark.new()
	s.sprite_frames = _sf
	s.material = _mat
	s.centered = false
	s.position = pos
	s.z_index = DrawOrder.EFFECT
	var n := "a%03d" % anim_for(flags)
	_sf.set_animation_loop(n, false)
	parent.add_child(s)
	s.frame_changed.connect(s._place)
	s.animation_finished.connect(s.queue_free)
	s.play(n)
	s._place()
	return s

## The hit effect 0x82228d38 of a damaging hit: `look` = the shown element flags (CvDamage.hit_look); without an element the generic spark takes palette row 0xd5.
const NEUTRAL_ROW := 0xd5
static func spawn_hit(parent: Node, pos: Vector2, look: int) -> HitSpark:
	var s := spawn(parent, pos, look)
	if s != null and look & 0x1fe0 == 0:
		s.material = Dust.shift_material(NEUTRAL_ROW)
	return s

func _place() -> void:
	offset = sprite_frames.get_meta("offsets")[animation][frame]
