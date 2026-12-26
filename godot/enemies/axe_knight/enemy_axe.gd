# Axe Knight axe: spawn 0x822f6de0 -> ctor 0x82498ea8 (vtable 0x821ea310, 0x1b4 B; base shot 0x82481d60), docs/enemies/axe_am.md "Shots" (CONFIRMED
# unless tagged). Same interface as EnemyBone for player_damage.gd (harmful, dead, atk, flags, hit_rects()); breakable (rule 9) via take_player_hit.
# Update 0x82499240 (state +0x1b0): 0 launch, 1 fly, 2 removed (+0x17 = 1). Sprite p_ub01 frame 8 (32 x 32, box 24 x 24 centred).
class_name EnemyAxe extends EnemyProjectile
const LIFETIME := 5.0        # 0x821d8700: age > 5 -> +0x178 += 1 (the fade)
const FADE_RATE := 240.0     # 0x82103b5c: +0x17c += 240 dt, colour (255 - v) in all four bytes, removed at 255
const GRAVITY := 588.0       # type 0 (0x821c95c8), vy clamped at 600 (0x821c6d4c)
const MAX_FALL := 600.0
const BASE_G := 9.8          # base shot gravity 0x824822b8 while +0x106: T += dt, vy += 9.8 T per frame (0x821c9b20)
const AHEAD := 40.0          # 0x821f8910: room test point along the velocity
# vel: +0x44
var v0 := 0.0                # +0x198: launch vx
var launch_vx := 0.0
# atk: owner +0xa8
var flags := 0x4002002a   # row (1, 1): slash, throws back; | 8
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SUBWEAPON, 1)
var knock_strong := true     # V-OBSERVED (Xenia 2026-10-18): the knight's axe throws Soma back
var type := 0                # +0x188
var right := true            # +0x164 == 2
var age := 0.0               # +0x168
var n := 0                   # +0x178: contacts / knocks / age-out; > 0 = harmless and fading
var fade := 0.0              # +0x17c
var spin := 0.2              # +0x170 (0x82103d38)
var angle := 0.0             # +0x16c
var grav := false            # +0x106
var g_t := 0.0               # +0x108
var room0 := 0               # +0x174: room id at the launch point
# harmful: +0xc0
# is_solid: stage point probe (StageHit.point), set by the stage spawn hook
var type_at: Callable = Callable()    # tile type at a pixel (0x823c31d8), set by the stage spawn hook
var overlay_at: Callable = Callable()   # AL-I-12: the overlay byte at a pixel (0x823c2230, StageHit.overlay_point)
var stage_hit: StageHit = null           # floor / ceiling probes of the push-out (A-S1), set by the thrower / spawner
var room_of: Callable = Callable()    # room id at a pixel (0x823c3150)
var on_se: Callable = Callable()       # on_se(id, pos), set by the thrower
var enemy_owned := true               # +0x192 (the player's soul / subweapon axe: SomaSoulAxe sets false)
var flag191 := false                   # +0x191 = knight +0xf3e9 != 0 (0x822f6e44): every tile contact bounces
var contacts := 0                      # tests
const SPR_DIR := "res://assets/fx/skill/ub/ub01"
var spr: Sprite2D = null

# State 0: hit on (+0x190, +0xc0), spin 0.2, sprite flip 2 (+0x164 == 2: flip 0, spin x -1), room id, launch velocity by type (0x82499858..0x824999c4):
# type 0 (70, -200) px/s, types 1 / 2 (150, 0), x negated when +0x164 == 0; gravity off; v0 = vx; SE 0x54 SE_EN_A_ARMER_ONO_NAGE (enemy axe +0x192 = 1).
func launch(facing: int, p_type: int) -> void:
	type = p_type
	right = facing > 0
	vel = Vector2(70.0, -200.0) if type == 0 else Vector2(150.0, 0.0)
	if not right:
		vel.x = -vel.x
	v0 = vel.x
	launch_vx = vel.x
	spin = -0.2 if right else 0.2
	room0 = room_of.call(position) if room_of.is_valid() else 0
	spr = ShotSprite.make(SPR_DIR, 8)
	if spr != null:
		spr.flip_h = not right   # flip 2 when +0x164 != 2
		add_child(spr)
	z_index = 5
	_se(0x54 if enemy_owned else 0x1f)   # player axe: SE 0x1f (0x82499c18)

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.enemy_play(self, id, position)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	if dead:
		return
	step(dt)

func step(dt: float) -> void:
	var k := dt * 60.0
	if grav:   # base 0x824822b8
		g_t += dt
		vel.y += BASE_G * g_t * k
	if enemy_owned and n == 0 and int(age * 60.0) % 20 == 0:
		_se(0x53)   # SE_EN_A_ARMER_ONO_KAITEN
	age += dt
	if type == 0:
		g_t += dt
		vel.y = minf(vel.y + GRAVITY * dt, MAX_FALL)
	if n == 0:
		if age >= 1.0 and type != 0:   # 0x824993d0: vx -= v0 / 30 per frame while vx has not reached -v0: the straight axe comes back at its launch speed
			if (right and vel.x > -v0) or (not right and vel.x < -v0):
				vel.x -= v0 / 30.0 * k
				vel.x = maxf(vel.x, -v0) if right else minf(vel.x, -v0)
			vel.y = 0.0
	else:
		harmful = false   # +0x190 / +0xc0 = 0
		fade += FADE_RATE * dt
		var b := maxf(0.0, 255.0 - fade) / 255.0
		modulate = Color(b, b, b, b)
	angle += spin * 1.5 * k if type < 2 else -spin * 1.5 * k   # 0x821c67c8
	if spr:
		spr.rotation = -angle   # part angles are counter-clockwise (FACTS "Sprite angle handedness")
	if age > LIFETIME:
		n += 1
	if fade >= 255.0:
		_end()
		return
	var prev := position
	position += vel * dt   # base move 0x824823a0
	_contact(prev)

func _type(p: Vector2) -> int:   # the shared shot test; tests without a stage give their own bytes
	if is_solid.get_object() is StageHit:
		return ShotTileHit.touch(is_solid, p)
	if type_at.is_valid():
		return int(type_at.call(p))
	return 3 if is_solid.is_valid() and is_solid.call(p) else 0

# Tile contact: the base shot collision calls vt+0x6c 0x82499c30(kind) (not for kinds 1 and 8) with the byte at the axe's own point (no class routine writes the
# probe offset +0x34; the five sample points of before 2026-12-25 were INFERRED and wrong). The axe ignores it when the room 40 px ahead (0x821f8910) is still
# its launch room, +0x191 is clear and the overlay byte at its point (0x823c2230) is 0; else it bounces: gravity on, n += 1, spin / n, wall normal (|n.x| > 1e-5)
# reverses vx: n < 3: vx x 0.4, vy x -0.4 (0x821c06c4, 0x821dfbd0); n >= 3: x 0.33 / n, x -0.33 / n; vy < 0 -> T = 0. The normal is 0x82483d08
# (BelmontShot.normal_at). 0x82483aa0 is a vertical push-out (A-S1, built after the reflection), not a slope factor.
func _contact(prev: Vector2) -> void:
	var kind := _type(position)
	if kind == 0:
		return
	var side := absf(BelmontShot.normal_at(stage_hit, position, vel).x) > 1e-5 if stage_hit != null else _type(Vector2(prev.x, position.y)) == 0 and _type(Vector2(position.x, prev.y)) != 0
	if stage_hit != null and not ShotTilePrecheck.passes(stage_hit, position, vel, room0):
		return   # ctor 0x824990f0 sets shell +0x15e = 1 (SO-P6-2): the contact reaches the axe routine only after the forward room trace (+0x15f = the launch room = room0)
	if fade <= 0.0:   # +0x15b = 0 once it fades (0x82499240)
		ShotTileHit.once(self, position)
	if kind == 1 or kind == 8:
		return
	var ahead := position + (vel.normalized() * AHEAD if vel.length() > 0.0 else Vector2.ZERO)
	var same_room: bool = int(room_of.call(ahead)) == room0 if room_of.is_valid() else true
	if same_room and not flag191 and not (overlay_at.is_valid() and overlay_at.call(position)):
		return
	contacts += 1
	var vy0 := vel.y   # the push-out follows the direction the axe moved into the surface (CONFIRMED: 0x82499e6c calls it before the new speed is stored)
	grav = true
	n += 1
	spin /= float(n)
	var sgn := -1.0 if side else 1.0
	if n < 3:
		vel = Vector2(sgn * 0.4 * vel.x, -0.4 * vel.y)
	else:
		vel = Vector2(sgn * 0.33 / n * vel.x, -0.33 / n * vel.y)
	if vel.y < 0.0:
		g_t = 0.0
	if stage_hit != null:   # 0x82499eec..0x82499fec: ground 16 px ahead in the new direction and none 16 px behind and below (a thin floor, an edge) -> vx x -1
		var ahead_x := 16 if vel.x >= 0.0 else -16
		var cx := int(position.x)
		var cy := int(position.y)
		if stage_hit.floor_ofs(cx + ahead_x, cy, false, true) < 0 and stage_hit.floor_ofs(cx - ahead_x, cy + 16, false, true) >= 0:
			vel.x = -vel.x
	if stage_hit != null and absf(vy0) > 1e-5:   # A-S1: 0x82483aa0 = vertical push-out (floor probe moving down, ceiling probe moving up), y += depth when |depth| < 16
		var px := int(floor(position.x))
		var py := int(floor(position.y))
		var depth := float(stage_hit.floor_ofs(px, py, false, true) if vy0 > 0.0 else stage_hit.ceil_ofs(px, py, true))
		if absf(depth) < 16.0:
			position.y += depth

func hit_rects() -> Array:   # frame 8 box 24 x 24 centred
	return [Rect2(position - Vector2(12, 12), Vector2(24, 24))] if harmful and not dead else []

func hurt_rect() -> Rect2:   # off with +0x190 once knocked / bounced / aged out
	return Rect2(position - Vector2(12, 12), Vector2(24, 24)) if harmful and not dead else Rect2()

# Rule 9: breakable. vt+0x30 0x8249a140 (a region with the attack bit 1 touches the axe, accepted by 0x8224fdd0): velocity from the attacker's push
# vector (normalize(region +0x20) x speed; zero -> the axe's velocity reversed) (CONFIRMED 2026-11-23), then vt+0x84 0x8249a3c0:
# n += 1, +0x190 = 0, gravity on (+0x106), harmless (+0xc0 = 0) -> it falls and fades out (240 / s). The player's body is not an attack region,
# and the axe's own victim callbacks vt+0x7c / +0x80 are stubs (0x8223fb98): it passes through the player it hits.
var hit_vec := Vector2.ZERO    ## HitCheck.mark_attack: the attacking region's vector (shot velocity +0x44; 0x8249a140 reads region +0x20)
var hit_from := Vector2.ZERO   ## HitCheck.mark_attack: attacker box centre (set by the shared walk; the axe no longer uses it)
var hit_knock := 0.0           ## attacker +0x18 (|o08| subweapon, weapon rec+0x0c)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if dead or not harmful:
		return 0.0
	var kv := hit_vec.normalized() * hit_knock   # A-K1 (CONFIRMED 0x8249a140): velocity = the attacker's +0x18 x the region vector (+0x20), not the contact direction
	if kv.length_squared() > 1e-10:
		vel = kv
	else:
		vel = -vel
	hit_knock = 0.0
	hit_vec = Vector2.ZERO
	n += 1
	grav = true
	harmful = false
	return 0.0

func _vanish() -> void:   # SomaSoulAxe.remove()
	_end()

func _end() -> void:
	harmful = false
	dead = true
	visible = false
	queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x8249a140 -> 0x8249a3c0): the shot touched Alucard's guard region.
func on_guarded_second() -> void:   # AL-P3-2: the second route (its own event 1) is the only one this class reacts to
	on_guarded()

func on_guarded() -> void:   # velocity reversed (guard vector 0), harmless, gravity on, drops and fades
	hit_knock = 0.0
	hit_vec = Vector2.ZERO
	take_player_hit(0.0, 0, Vector2.ZERO)
