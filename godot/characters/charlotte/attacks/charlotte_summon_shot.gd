## The shots of Charlotte's summons (CharlotteSummon, CHARLOTTE.md 3c). CONFIRMED from the exe (Ghidra 2026-10-29):
## - Gunman bullet (vtable 0x821ec258; damage (8, 1) = learningset row 1 Summon Gunman, setup 0x824d63f8): update 0x824d65d8: at + (16 s, -10) (0x821bdd38,
##   0x821f89d0) from its spawn point, vx = 750 s (0x821ecd38), no sprite in flight; box 6 x 6 centred (+-3, 0x824d68b8); a tile contact (0x824d6ab0, kinds 1 / 8
##   excluded) or an enemy hit (0x824d6b40): stopped, hit off, the impact part (sprite `com00` anim 12) shown until its anim ends; 10 s cull (0x82103b00);
## - Skeleton bone (vtable 0x821f2988; data/opd/skill/mg/p_mg14.opd static frame 20; damage (8, 3) = learningset row 3 Summon Skeleton, 0x82577d78):
##   gravity flag on, vy += 9.8 x T (base 0x824822b8, T += dt); spin rand(0.05, 0.2) rad per frame (0x82577e10), negated for a right throw; bounces (0x82577fc0,
##   the enemy bone rule, ENEMY_AI.md): count 1-2 v x 0.3 (x sign by the wall), count >= 3 vx = 0, vy x -0.33 / count, spin / count, ends when both are ~0;
##   after the first bounce harmless and alpha -2 per frame; a guard region / another object's attack region ends it (0x82578360, SO-G18): p_com00 anim 0, removed next update; enemy bodies do not; 10 s life.
## INFERRED: the bone box = frame 20's 10 x 10 box, unrotated; the bounce normal (wall vs floor) from the host's wall_hit probe; impact anim length.
class_name CharlotteSummonShot extends CharlotteSpellObj

const COM_SPR := "res://assets/fx/common/com00"
const BONE_SPR := "res://assets/fx/skill/mg/mg14"
const BULLET_OFFSET := Vector2(16.0, -10.0)
const BULLET_V := 750.0             # 0x821ecd38
const BULLET_HALF := 3.0            # 0x821f8a40
const PROBE := 10.0                 # bullet tile probe +0x34 = unit(v) x 10 (0x824d65d8)
const LIFE := 10.0                  # 0x82103b00
const BONE_V := Vector2(50.0, -160.0)
const BONE_BOX := Rect2(-5, -5, 10, 10)
const GRAV := 9.8

var bone := false
var vel := Vector2.ZERO
var state := 1                      # bullet: 1 fly, 2 impact; bone: 1 fly, 2 gone
var t_fall := 0.0
var spin := 0.0
var bounces := 0
var alpha := 255.0
var part: Dictionary = {}
var is_solid := Callable()
var wall_hit := Callable()
var room_of := Callable()          # AL-I-14: room id at a pixel (set by CharacterSpells._add_shot)
var overlay_at := Callable()       # AL-I-14: the overlay byte at a pixel (0x823c2230)
var launch_room := -1               # PC-O2: shell +0x15f, the room under the spawn point on the first bone step
var room0 := -999                  # the bone's launch room (0x82577e10), set at its first step
const BONE_AHEAD := 40.0           # 0x821f8910
var stage_hit: StageHit = null     # SK-N1: the shared shot contact normal (set by CharacterSpells._add_shot)

static func make_bullet(facing: int, dmg: float, at: Vector2) -> CharlotteSummonShot:
	var s := CharlotteSummonShot.new()
	s.dir = -1 if facing < 0 else 1
	s.power = dmg
	s.position = at + Vector2(BULLET_OFFSET.x * s.dir, BULLET_OFFSET.y)
	s.vel = Vector2(BULLET_V * s.dir, 0.0)
	s.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	return s

static func make_bone(facing: int, dmg: float, at: Vector2) -> CharlotteSummonShot:
	var s := CharlotteSummonShot.new()
	s.bone = true
	s.dir = -1 if facing < 0 else 1
	s.power = dmg
	s.position = at
	s.vel = Vector2(BONE_V.x * s.dir, BONE_V.y)
	s.spin = randf_range(0.05, 0.2) * (-1.0 if s.dir > 0 else 1.0)
	s.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	return s

func _ready() -> void:
	if bone:
		part = make_part(BONE_SPR, 0)
		part.steps = [{"frame": 20, "dur": 1}]
		part.cur = -1
		_show(part, 0.0)
		var fr = part.frames[20] if part.frames.size() > 20 else null
		if fr != null:
			part.spr.offset = Vector2(fr.ox - fr.get("px", 0), fr.oy - fr.get("py", 0))
	else:
		part = make_part(COM_SPR, 12, false)
		part.spr.material = OpdLoader.make_material(COM_SPR, OpdLoader.BLEND_ADD)   # load 0x824d63f8
		part.spr.visible = false

func hit_rects() -> Array:
	if dead or not harmful or state != 1:
		return []
	if bone:
		return [bone_quad().bounds()]
	return [Rect2(position - Vector2(BULLET_HALF, BULLET_HALF), Vector2(BULLET_HALF, BULLET_HALF) * 2.0)]

## SK-B1: frame 20 box 10 x 10 turned with the bone spin, a quad about the part point.
func bone_quad() -> HitQuad:
	var r: float = part.spr.rotation if not part.is_empty() else 0.0
	var pts := PackedVector2Array()
	for c in [BONE_BOX.position, Vector2(BONE_BOX.end.x, BONE_BOX.position.y), BONE_BOX.end, Vector2(BONE_BOX.position.x, BONE_BOX.end.y)]:
		pts.append(position + (c as Vector2).rotated(r))
	return HitQuad.new(pts)

func overlaps(rs: Array) -> bool:
	if bone:
		var q := bone_quad()
		for r in rs:
			if HitCheck.overlap(q, r):
				return true
		return false
	for r in rs:
		if HitCheck.overlap(Rect2(position - Vector2(BULLET_HALF, BULLET_HALF), Vector2(BULLET_HALF, BULLET_HALF) * 2.0), r):
			return true
	return false

func on_hit(_e: Node2D) -> void:
	if bone:
		return   # SO-G18: an enemy body / breakable shot (flags 0x18) does not end the bone (0x8224fdd0 argument 4 = 1): it damages and flies on
	_impact()

## SO-G18: the bone's contact slot vt+0x30 -> vt+0x84 0x82578360 accepts only a guard region (flag 0x10) or an attack region of another object: one p_com00 anim-0 effect at the
## bone point, hidden with its boxes off, removed on the next update.
func _on_solid() -> void:
	if not bone or state != 1:
		return
	state = 2
	harmful = false
	if not part.is_empty():
		part.spr.visible = false
	if get_parent() != null:
		AttackFx.spark_back(get_parent(), 0, position)   # 0x82578360: the 0x8222d4d0 effect at depth 1

func _impact() -> void:
	if state != 1:
		return
	state = 2
	harmful = false
	vel = Vector2.ZERO
	part.spr.visible = true

func step(dt: float) -> void:
	age += dt
	if age > LIFE:
		dead = true
		return
	if not bone:
		if state == 1:
			position += vel * dt
			var tip := position + vel.normalized() * PROBE
			var tile := ShotTileHit.touch(is_solid, tip)
			if tile != 0:
				ShotTileHit.once(self, tip)
			if tile != 0 and tile != 1 and tile != 8:
				_impact()   # 0x824d6ab0
		else:
			tick_part(part, dt)
			var n := 0.0
			for st in part.steps:
				n += float(st.dur)
			if part.t >= maxf(n - 1.0, 0.0):
				dead = true
		return
	if state == 2:
		dead = true   # update 0x82577e10 state 2: the remove byte
		return
	if launch_room < 0 and stage_hit != null:
		launch_room = stage_hit.room_px(position)
	if room0 == -999 and room_of.is_valid():
		room0 = int(room_of.call(position))
	t_fall += dt
	vel.y += GRAV * t_fall
	position += vel * dt
	part.spr.rotation -= spin * dt * 60.0   # part angles are counter-clockwise
	if bounces > 0:
		harmful = false
		alpha -= 2.0 * dt * 60.0
		if alpha <= 0.0:
			dead = true
			return
		part.spr.modulate.a = alpha / 255.0
	if ShotTileHit.touch(is_solid, position) != 0 and (stage_hit == null or ShotTilePrecheck.passes(stage_hit, position, vel, launch_room)):
		ShotTileHit.once(self, position)
		if _bounce_gate():
			_bounce()

## AL-I-14 (0x82577fc0): the enemy bone's gate (R = 40; no room map: always).
func _bounce_gate() -> bool:
	if not room_of.is_valid():
		return true
	return int(room_of.call(position + vel.normalized() * BONE_AHEAD)) != room0 or (overlay_at.is_valid() and overlay_at.call(position))

## 0x82577fc0: the enemy bone's bounce rule.
func _bounce() -> void:
	bounces += 1
	spin /= bounces
	var wall: bool
	if stage_hit != null:   # SK-N1: the contact normal of the shared shot update (x axis = a wall)
		wall = absf(BelmontShot.normal_at(stage_hit, position, vel).x) > 0.5
	else:
		wall = wall_hit.is_valid() and wall_hit.call(position)
	if bounces < 3:
		vel.x *= -0.3 if wall else 0.3
		vel.y *= -0.3
	else:
		vel.x = 0.0
		vel.y *= -0.33 / bounces
	if vel.y < 0.0:
		t_fall = 0.0
	position -= Vector2(0.0, 1.0)   # out of the floor (the base push-out +0x15b)
	if absf(vel.x) <= 1e-5 or absf(vel.y) <= 1e-5:
		dead = true   # +0x184 = 2: the bone ends
