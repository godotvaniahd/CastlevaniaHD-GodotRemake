# Hit spark (docs/COMBAT.md "Hit spark"). Hit effect 0x82228d38 spawns the generic effect object 0x8222d6d0
# (p_com00.opd, 0x90 bytes) at the hit position; its effect type picks the anim from the ctor table at 0x8222d758:
# type 0 -> anim 0x3f "hit", 1 -> 0x0e hit_ice, 2 -> 0x0f hit_inazuma, 3 -> 0x10 hit_noroi, 4 -> 0x11 hit_hikari, 5 -> 0x3e guard (CONFIRMED).
# Element -> type from table 0x821de560 (SePlayer.HIT_TABLE order). Type 6 (0x82228938): slash / spear on an enemy with blood (EnemyParam o4a >= 0) is the
# blood emitter 0x822287d8 (BloodEffect, CONFIRMED), without blood the generic spark type 0 in palette row 0xd5 with SE 0x2a (`CvDamage.hit_look`); fire = emitter 0x82228780: 3 objects over 0.1 s in
# an 8 px disc, each (factory 0x822288a0) the additive explosion 0x8222d4d0 of type rand(0, 3) (CONFIRMED 2026-12-25; before, the made-up anim 0x0d).
# Played once at 60 ticks/s, then freed. Drawn on layer 5 at depth 29934; +0x58 = the palette row.
class_name HitSpark extends StepSprite
const DIR := "res://assets/fx/common/com00"
const TYPE_ANIM := [0x3f, 0x0e, 0x0f, 0x10, 0x11, 0x3e]
const ELEMENT_TYPE := [[0x1000, 3], [0x800, 4], [0x400, 2], [0x200, 1], [0x100, 6], [0x20, 6], [0x80, 6], [0x40, 0]]
const FIRE_RADIUS := 8.0
const FIRE_TIME := 0.1
const FIRE_COUNT := 3

static var _sf: SpriteFrames = null
static var _mat: ShaderMaterial = null

static func anim_for(flags: int) -> int:
	for e in ELEMENT_TYPE:
		if flags & int(e[0]):
			var t: int = e[1]
			if t == 6:
				return -1 if e[0] == 0x100 else TYPE_ANIM[0]   # -1 = the fire emitter
			return TYPE_ANIM[t]
	return TYPE_ANIM[0]

## null for a fire hit: that one is a burst of FxSprites.
static func spawn(parent: Node, pos: Vector2, flags := 0) -> HitSpark:
	if parent == null or not FileAccess.file_exists(DIR + "/object.json"):
		return null
	if anim_for(flags) < 0:
		AttackFx.tag(FxBurst.start(parent, pos, FIRE_RADIUS, FIRE_TIME, FIRE_COUNT, func(q: Vector2) -> void: FxSprite.spark(parent, randi() % 3, q, 5)))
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

## 0x82228d38(at, flags, 0, mode 0, blood -1): a player's hit on something without blood that is no enemy: a shot with HP (shot base 0x82484918, Brauner's stone 0x824aa358, Yorick's skull
## 0x824f97a8), an attack switch (0x823b8e88), a weak doll of Puppet (0x822aeea8). Spark and hit sound at the contact point; slash, spear or no element = row 0xd5 + SE 0x2a.
static func on_object(n: Node, at: Vector2, flags: int) -> HitSpark:
	var look := CvDamage.hit_look(flags, [], -1)
	SePlayer.enemy_play_cue(n, SePlayer.hit_cue(look), at)
	return spawn_hit(n.get_parent(), at, look)

func _place() -> void:
	offset = sprite_frames.get_meta("offsets")[animation][frame]
