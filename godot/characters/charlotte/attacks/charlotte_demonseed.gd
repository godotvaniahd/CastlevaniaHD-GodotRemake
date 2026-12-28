## Charlotte's Demonseed (learningset local 10, global 1871), CHARLOTTE.md 3c: the exe's Man-eating Plant soul class. CONFIRMED from the exe (Ghidra 2026-10-29):
## - wrappers 0x8248cb80 -> 0x8248c1b8: spawner 0x824f9d60 (vtable 0x821ed568) at cast point + (20 dir, 8) + (17 dir, -14) = + (37 dir, -6); damage (0, 0x16) =
##   soulset row 22 Man-eating Plant (5 / 20, re-hit o2e 1 f: the same numbers as learningset row 10); init 0x824f9f30: n seeds from 0x821c59c8 by type =
##   3 4 5 6 6 7 7 8 8, cue 0x6a; then 0x824f9fa0 makes the n seeds at once and the spawner ends;
## - seed (vtable 0x821ed620, sprite data/opd/enemy/fu_he/p_fu_he.opd anim 3, 0x824fa158): vx = 15 dir (0x824fa1b0), vy = rand(-80, 80) (0x821d64d0), accel a = rand(2, 22);
##   per frame (0x824fa2b8): vx += a x dir x dt, |vx| capped at 60 (0x821c3000), vy -= 2 x vy x dt (0x821f8940); hit region (0x824fa5b8): square 6 x 6 centred (+-3);
##   any contact (tile vt+0x6c, guard vt+0x7c, hurt box vt+0x80 / +0x84 = 0x824fa588 -> 0x824fa478): burst effect, cue 0xab, removed.
## Gone after the shared 60 s shot age.
class_name CharlotteDemonseed extends CharlotteSpellObj

const SPR := "res://assets/enemies/fu_he"
const ANIM := 3
const OFFSET := Vector2(37.0, -6.0)
const COUNT := [3, 4, 5, 6, 6, 7, 7, 8, 8]   # 0x821c59c8
const VX0 := 15.0                           # 0x821c4528
const VY_RANGE := 80.0                      # 0x821d64d0
const VX_MAX := 60.0                        # 0x821c3000
const DRAG := 2.0                           # 0x821f8940
const HALF := 3.0                           # 0x821f8a40
const PROBE := 6.0                          # tile probe +0x34 = unit(v) x 6 (0x824fa2b8)
const CULL := 60.0   # DS-C1: the shared 60 s shot age (the INFERRED 10 s cull is gone)
const SE_SPAWN := 0x6a
const SE_BURST := 0xab

var vel := Vector2.ZERO
var cull := CULL   # the enemy seeds (EnemyDemonseed) turned it off until 2026-12-25: they burst on a room change instead (0x82482ac0)
var accel := 2.0
var part: Dictionary = {}
var is_solid := Callable()                  # tile test, set by CharacterSpells._add_shot

static func make_cast(facing: int, dmg: float, cast_point: Vector2, type: int, cls: GDScript = null, who: Node = null) -> Array:   # cls: subclass (Man-eating Plant: EnemyDemonseed)
	var d := -1 if facing < 0 else 1
	var at := cast_point + Vector2(OFFSET.x * d, OFFSET.y)
	var out := []
	for i in COUNT[clampi(type, 0, 8)]:
		var s: CharlotteDemonseed = cls.new() if cls != null else CharlotteDemonseed.new()
		s.dir = d
		s.power = dmg
		s.position = at
		s.vel = Vector2(VX0 * d, randf_range(-VY_RANGE, VY_RANGE))
		s.accel = randf_range(2.0, 22.0)
		s.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
		out.append(s)
	Player.attack_se(who, SE_SPAWN, at) if who != null else SePlayer.play(SE_SPAWN, at)
	return out

func _ready() -> void:
	part = make_part(SPR, ANIM)
	part.spr.flip_h = dir < 0
	part.spr.centered = false

func _show(p: Dictionary, tt: float) -> void:
	super._show(p, tt)
	var fr = p.frames[p.cur] if p.cur >= 0 and p.cur < p.frames.size() else null   # drawn about the OPD pivot (frames 9 / 10: (8, 7); fu_he re-baked with px / py 2026-11-02)
	if fr != null:
		p.spr.offset = Vector2.ZERO
		var ox := float(fr.ox) - float(fr.get("px", 0))
		p.spr.position = Vector2(-ox - float(fr.w) if dir < 0 else ox, float(fr.oy) - float(fr.get("py", 0)))

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

func on_hit(_e: Node2D) -> void:
	_burst()

func _burst() -> void:
	if dead:
		return
	harmful = false
	dead = true
	Player.attack_se(self, SE_BURST, position)
	AttackFx.spark_back(get_parent(), 0, position)   # 0x824fa478: p_com00 effect ctor 0x8222d4d0 type 0 (anim 0) at the seed + cue 0xab (read 2026-11-02; was a HitSpark stand-in)
	queue_free()   # 0x824fa478 sets +0x17 (removed); a burst from outside step() (player hit) used to leave the dead seed in the scene (CharlotteSpellObj only frees after step())

func step(dt: float) -> void:
	tick_part(part, dt)
	vel.x += accel * dir * dt   # the launching update accelerates and brakes already; the next base move uses that speed (code run 2026-12-28)
	if absf(vel.x) > VX_MAX:
		vel.x = dir * VX_MAX
	vel.y -= DRAG * vel.y * dt
	position += vel * dt
	age += dt
	var tip := position + vel.normalized() * PROBE
	if ShotTileHit.touch(is_solid, tip) != 0:
		ShotTileHit.once(self, tip)
		_burst()
	elif age > cull:
		dead = true
