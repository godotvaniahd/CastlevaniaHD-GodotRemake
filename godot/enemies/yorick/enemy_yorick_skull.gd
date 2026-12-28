# Yorick's skull (class 0x824f7a30, vtable 0x821ed4d8, name "succ"), docs/enemies/succ.md "Skull". Made once by Yorick's Init at its spawn.
# Re-read 2026-10-30 from the lane-fixed decompile + ppcd/vmx128 (CONFIRMED unless tagged). One frame = the skull's tick 0x824f8af0:
#   1. wall test before the move: the point (x - 8, y) (0x823c2468) when vx <= 0, else (x + 8, y) (0x823c2720), 8 = 0x821f8980;
#      inside a side-blocking tile -> vx *= -0.7 (0x821f8bf0);
#   2. base shot tick 0x824823a0: pos += v dt (old v), then Think 0x824f7eb8 (gravity 300 px/s^2 0x821d9470, spin, speed test), then the
#      body mover 0x82484eb0 (load 0x824f7cd0 sets +0xb4 = 1; box half 5 x 5, +0x124 / +0x120 = 0x821d8700), which pushes the 5 x 5 box out
#      of walls / ceilings and on a floor contact calls the hit handler vt+0x6c 0x824f9100 with the tile type at the feet:
#      floor slope 0x41 -> vx += 300 dt, 0x45 -> vx -= 300 dt, ceiling-slope bits (0x02 with 0xc0) -> vx = 0; falling (vy > 0): bounces += 1,
#      bounces < 5: SE 0xa9, vx *= 0.7, vy *= -0.7 (0x82103bc8 / 0x821dfb50); else vx *= 0.7, vy = -0.7 vy / bounces. No other friction:
#      a resting skull keeps touching the floor and every contact takes 30 % of vx.
# Launch 0x824f95d8(skull, v, mode): the velocity is replaced (truncated to whole px/s) only when the skull has bounced since the last launch
# (bounces > 0; the ctor starts at 1); bounces = 0, spin = +-0.1 rad/frame by sign(vx), mode stored (+0x164); mode 2: spin +-1, extra gravity reset.
# Hit box (vt+0x78 0x824f8e28): pos +- 3 (0x821be748 x scale +0x1b4 = 1); damage flag bit 0x2 only while mode is 1 or 2 (kick), so a toss
# (mode 0) never hurts; mode drops to 0 when slower than 10 px/s (0x82103b00). Power = +0x110 = owner ATK (0x82533878 returns +0xa8 for an enemy owner).
# Look: one sprite part, OPD frame 19 (0x824838c8(obj, 0x13), pivot (69, 77) = its 6 x 6 box centre), rotated by +0x1bc -= spin per frame
# (vt+0x64 of the part; radians, Godot sign INFERRED: clockwise when rolling right).
# Mover note: 0x82484eb0 (4.3 KB) is ported as box push-out + floor lift (StageHit types, one-way floors landed on from above); its exact
# slope snapping, moving-collider branch and the 823c29c8 "vy = 0" case in the handler (only a mover can return < 0) are approximated.
# Trail (Think 0x824f7eb8 end, read 2026-11-15): while mode is 1 or 2 every Think feeds an edge ribbon 0x82234d08 (EdgeRibbon) the pair
# position -+ 3 x (d.y, -d.x), d = unit velocity (theta = -atan2 of d; 0x82755380 sin / 0x82755460 cos, 3 = 0x821be748); made when the handle
# +0x198 is -1 (every launch sets -1): depth 0.9 (0x821bd4a8), hold = fade = 0.1 s (0x821037d8), colours mode 1 0xa0a0a0a0 / 0xa0a0a000 /
# 0xa0a0a0a0 / 0xa0a0a000 (grey, fading out), mode 2 0xa000a0a0 / 0xa000a000 / 0xff00a0a0 / 0xff00a000. The ribbon outlives the skull until empty.
# Shield contact reaches the same live-state rebound from either query.
# The summoned version uses make_soul and its owner's kick rules.
class_name EnemyYorickSkull extends EnemyProjectile
const SPR := "res://assets/enemies/succ"
const GRAVITY := 300.0        # 0x821d9470
const MOVING := 10.0          # 0x82103b00
const WALL_PROBE := 8.0       # 0x821f8980
const WALL_BOUNCE := -0.7     # 0x821f8bf0
const BOUNCE_X := 0.7         # 0x82103bc8
const BOUNCE_Y := -0.7        # 0x821dfb50
const SLOPE_ACC := 300.0      # 0x821d9470 x dt
const QUIET_AFTER := 5        # bounces >= 5: no SE, vy / bounces
const SPIN_K := 0.003         # 0x821f9a30
const SPIN_CAP := 0.01        # 0x821c8af0 / 0x821e0204
const SPIN_DAMP := 0.96       # 0x821da20c
const SPIN_LAUNCH := 0.1      # 0x821037d8
const G2_MAX := 600.0         # mode 2 extra gravity cap 0x821c6d4c
const BOX := 5.0              # mover box half size +0x124 / +0x120
const HALF := 3.0             # hit box half size
const SE_BOUNCE := 0xa9
const FRAME := 19
const PIVOT := Vector2(69, 77)
const M_TOSS := 0
const M_KICK := 1
# Breakable (traced 2026-10-30): load 0x824f7cd0 sets HP +0x1fc = max +0x1f8 = 10 (0x82103b00) for Yorick's skull. After-hit vt+0x30
# 0x824f9ae0: a player's hit (hit info flags & 8 clear) -> 0x824f97a8: damage by the hit's power (percent flag 0x10000: max x power %),
# damage number 0x825a8088 + hit spark 0x82228d38; HP <= 0 -> vt+0x88 0x824f8c78: SE 0xab, puff 0x8222d4d0, hit boxes off, state 2
# (removed next tick) -> Yorick loses it and goes headless (state 6). A player in DLL state 10 / 0x16 (0x16 = dive kick) first kicks it:
# v = hit direction x 150 (0x821f8fd0), bounces = 0 (state 10 also adds (0, -50), 0x82367e00).
# INFERRED: the damage resolver (0x8245f3c8 / 0x82227b70 / 0x8245f478) taken as CvDamage.player_hits_enemy with DEF 0; hit direction =
# attacker -> skull; not built: the puff 0x8222d4d0 / debris 0x824f93c8, state 10.
const HP_MAX := 10.0
const KICKED_SPEED := 150.0
const SE_BREAK := 0xab

# Player-owned skull (Soma's Yorick soul, SO-E1; ctor flag +0x1e0 = 1, docs/attacks/soul/yorick.md): launch (60 dir, -150) with SE 0x19b on the first Think, hurts while |v| >= 10,
# re-kicked by the owner's slide (DLL state 0xa, v = dir x 150 + (0, -50)) or dive kick (0x16, v = dir x 150), a kicked skull hits for power x 5, removed 5 s after the launch
# (SE 0xab + puff), no HP / not breakable.
const PLAYER_LAUNCH := Vector2(60.0, -150.0)
const PLAYER_LIFE := 5.0      # 0x821d8700
const SE_LAUNCH := 0x19b
const KICK_POWER := 5.0
const SLIDE_LIFT := Vector2(0.0, -50.0)   # 0x82367e00

var player_owner := false
var owner_player: Node2D = null
var launch_dir := 1
var power := 0.0              # the soul host's hit power (atk, x 5 once kicked)
var life_t := 0.0             # +0x1b0
var kicked := false           # +0x1ae

## Enemy skulls carry the blunt element and can be struck.
var flags: int = 0x4000004a
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 20)
var _guard_pending: bool = false

var mode := 0                 # +0x164
var bounces := 1              # +0x1a8
var spin := 0.0               # +0x1c0
var angle := 0.0              # +0x1bc
var g2 := 0.0                 # +0x1d4
var is_moving := false        # +0x1e1
var state := 0                # +0x1a4: 0 init tick, 1 live
var hp := HP_MAX              # +0x1fc
var hit_from := Vector2.INF   # HitCheck.mark_attack: attacker centre
var hit_knock := 0.0          # attacker +0x18
var hit_vec := Vector2.ZERO   # attacking region +0x20
var hit: StageHit = null
# is_solid: tests without a StageHit: solid point = type 3
var spr: Sprite2D = null
var ribbon: EdgeRibbon = null   # handle +0x198

func _init() -> void:
	harmful = false   # until its own code switches it on

func _ready() -> void:
	# Player guard selection must precede motion regardless of spawn order.
	process_physics_priority = 1
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR + "/object.json"))
	var f = data.frames[FRAME]
	spr = Sprite2D.new()
	spr.material = OpdLoader.make_material(SPR)
	spr.centered = false
	spr.texture = load(SPR + "/" + f.png)
	spr.offset = Vector2(f.ox, f.oy) - PIVOT
	add_child(spr)
	z_index = DrawOrder.WEAPON

## Soma's Yorick soul: the skull at the cast point (no offset), power = soul damage.
static func make_soul(facing: int, dmg: float, cast_point: Vector2) -> EnemyYorickSkull:
	var s := EnemyYorickSkull.new()
	s.player_owner = true
	s.launch_dir = -1 if facing < 0 else 1
	s.atk = dmg
	s.power = dmg
	s.flags = 0x80000042
	s.position = cast_point
	return s

func launch(v: Vector2, m := M_TOSS) -> void:   # 0x824f95d8
	if bounces > 0:
		vel = Vector2(float(int(v.x)), float(int(v.y)))
	bounces = 0
	spin = -SPIN_LAUNCH if v.x < 0.0 else SPIN_LAUNCH
	mode = m
	ribbon = null   # +0x198 = -1: the next kicked Think starts a new ribbon
	if m == 2:
		spin = -1.0 if v.x < 0.0 else 1.0
		g2 = 0.0

func moving() -> bool:
	return is_moving

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

func hurt_rect() -> Rect2:   # the same +-3 box is registered as a target (flag 8 of +0xb0)
	return Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)

# A player's attack box touched the skull (0x824f9ae0 -> 0x824f97a8). `from` = attacker position; kick = DLL state 0x16.
var hit_at := Vector2.INF   # contact point of the coming hit (HitCheck.mark_object_contact)
func take_player_hit(power: float, flags: int, from: Vector2, kick := false) -> float:
	if dead:
		return 0.0
	if player_owner:   # not breakable (no HP): only the owner's slide / dive kick re-kicks it
		return _owner_kick(from, kick)
	if kick:
		var d := position - from
		vel = (d.normalized() if d != Vector2.ZERO else Vector2.RIGHT) * KICKED_SPEED
		if (flags & 0x100000) != 0:   # DLL state 0xa (slide)
			vel += SLIDE_LIFT
		bounces = 0
	_apply_knock(from)
	var dmg := float(int(CvDamage.player_hits_enemy(power, flags, 0.0, HP_MAX, [])))
	hp = minf(hp - dmg, HP_MAX)
	var at := hit_at if hit_at.is_finite() else position
	hit_at = Vector2.INF
	if get_parent() != null:
		if dmg != 0.0:
			DamageNumber.spawn_hit(get_parent(), at, int(dmg))
		HitSpark.on_object(self, at, flags)
	if hp <= 0.0:
		destroy()
	return dmg

# ShotScc::SetDamage 0x824f97a8 (PS3-succ-2): v += normalize(attacker region direction +0x20) x attacker knock word +0x18 (FUN_82454930 / FUN_82367e00), before the damage.
# Direction: the region vector when non-zero, else attacker -> skull (INFERRED, as Brauner's stone); both set by HitCheck.mark_attack.
func _apply_knock(from: Vector2) -> void:
	var d := hit_vec if hit_vec != Vector2.ZERO else position - (hit_from if hit_from != Vector2.INF else from)
	if d != Vector2.ZERO and hit_knock > 0.0:
		vel += d.normalized() * hit_knock
	hit_vec = Vector2.ZERO
	hit_from = Vector2.INF
	hit_knock = 0.0

func _owner_kick(from: Vector2, kick: bool) -> float:
	var slide: bool = owner_player != null and is_instance_valid(owner_player) and "slide_t" in owner_player and owner_player.slide_t >= 0.0
	if not kick and not slide:
		return 0.0
	var d := position - from
	vel = (d.normalized() if d != Vector2.ZERO else Vector2.RIGHT) * KICKED_SPEED
	if slide:
		vel += SLIDE_LIFT
	bounces = 0
	kicked = true
	power = atk * KICK_POWER
	return 0.0

func destroy() -> void:   # vt+0x88 0x824f8c78 (enemy-owned skull)
	if dead:
		return
	SePlayer.enemy_play(self, SE_BREAK, position)   # 0x82250ad8(0xab, x, y)
	dead = true
	harmful = false
	var par := get_parent()
	if par != null:   # effect 0x8222d4d0(depth 65535, type 0 = p_com00 ani_fire00) at the skull, velocity (0, -10) (vt+0x1c; 0x821c123c), drawn in front
		var fx := FxSprite.spark(par, 0, position)
		if fx != null:
			fx.vel = Vector2(0, -10)
	_break_puff()
	queue_free()

# Break puff 0x824f93c8: burst emitter 0x82228780 at (x, y + 5), radius 7, 0.1 s, 7 flame blobs 0x824970a0, drift (rand(-1, 1), -rand(1, 1.5)) px per tick, colour 0xFFCC7FCC
# (CONFIRMED 2026-10-31); the blob maker 0x824f94e0 sets only drift +0xa8 and colour +0xb8, so damping +0xb0 / +0xb4 = 1.0 and the fade delay +0xbc = 0
# are the blob ctor's defaults (0x824970a0, read 2026-11-15; the fade delay was an INFERRED 0.2 s).
func _break_puff() -> void:
	var par := get_parent()
	if par == null:
		return
	var r := RandomNumberGenerator.new()
	r.randomize()
	FxBurst.start(par, position + Vector2(0, 5), 7.0, 0.1, 7, func(pt: Vector2) -> void:
		FxBlob.spawn(par, pt, Vector2(r.randf_range(-1.0, 1.0), -r.randf_range(1.0, 1.5)), Vector2.ONE, Color(1.0, 0.8, 127.0 / 255.0), 0.0, 204.0))

func _type(p: Vector2) -> int:
	if hit != null:
		return hit.type_at(floori(p.x) >> 4, floori(p.y) >> 4)
	return 3 if is_solid.is_valid() and is_solid.call(p) else 0

func _solid(p: Vector2) -> bool:
	if hit != null:
		return hit.solid(floori(p.x), floori(p.y))
	return is_solid.is_valid() and is_solid.call(p)

func _wall(p: Vector2) -> bool:   # side-blocking point (0x823c2468 / 0x823c2720: bit 0x02, slopes give 0)
	var t := _type(p)
	return t & 2 != 0 and t & 0xc0 == 0 and _solid(p)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	step(dt)

func step(dt: float) -> void:   # tick 0x824f8af0
	if player_owner and state == 1:
		life_t += dt
		if life_t >= PLAYER_LIFE or owner_player == null or not is_instance_valid(owner_player):   # 5 s after the launch (an owner that left the stage ends it too)
			destroy()
			return
	var side := 1.0 if vel.x > 0.0 else -1.0
	if _wall(position + Vector2(side * WALL_PROBE, 0)):
		vel.x *= WALL_BOUNCE
	position += vel * dt          # base tick 0x824823a0
	_think(dt)
	_mover(dt)
	if _guard_pending:
		_guard_pending = false
		on_guarded()
	if spr != null:
		spr.rotation = -angle

func _think(dt: float) -> void:   # 0x824f7eb8
	if state == 0:
		state = 1
		if player_owner:
			launch(Vector2(PLAYER_LAUNCH.x * launch_dir, PLAYER_LAUNCH.y))
			SePlayer.enemy_play(self, SE_LAUNCH, position)
		return
	if bounces != 0:
		spin = vel.x * SPIN_K
		if spin < -SPIN_CAP or spin > SPIN_CAP:
			spin *= SPIN_DAMP
	angle -= spin
	vel.y += GRAVITY * dt
	is_moving = vel.length() >= MOVING
	if not is_moving:
		mode = 0
	if mode == 2 and bounces == 0:
		g2 = minf(g2 + GRAVITY * dt, G2_MAX)
		vel.y += g2 * dt
	harmful = is_moving if player_owner else (mode == 1 or mode == 2)   # the player-owned box keeps its damage flag while moving (0x824f8e28)
	if harmful and not player_owner:
		_feed_ribbon()

func _feed_ribbon() -> void:   # 0x824f7eb8 tail
	var d := vel.normalized()
	var n := Vector2(d.y, -d.x) * 3.0
	if ribbon == null:   # handle -1: make it
		var cols := [0xa0a0a0a0, 0xa0a0a000, 0xa0a0a0a0, 0xa0a0a000] if mode == 1 else [0xa000a0a0, 0xa000a000, 0xff00a0a0, 0xff00a000]
		ribbon = EdgeRibbon.make(get_parent(), 0.9, cols, 0.1, 0.1)
	elif not is_instance_valid(ribbon) or ribbon.is_queued_for_deletion():   # a stale handle (0x82232ab0 false): no ribbon until the next launch
		return
	ribbon.add(position + n, position - n)

func _mover(dt: float) -> void:   # 0x82484eb0 (shared: ShellMover)
	var r := ShellMover.run(hit, is_solid, position, vel, dt, Vector4(0, BOX, BOX, 0))
	position = r.pos
	if not r.airborne:
		_hit_floor(r.type, dt)

func _hit_floor(t: int, dt: float) -> void:   # vt+0x6c 0x824f9100
	if t & 0xc0 != 0:
		if t & 2 != 0:
			vel.x = 0.0
		elif t & 4 == 0:
			vel.x += SLOPE_ACC * dt
		else:
			vel.x -= SLOPE_ACC * dt
	if vel.y <= 0.0:
		return
	bounces += 1
	if bounces < QUIET_AFTER:
		SePlayer.enemy_play(self, SE_BOUNCE, position)
		vel.x *= BOUNCE_X
		vel.y *= BOUNCE_Y
	else:
		vel.x *= BOUNCE_X
		vel.y = vel.y / float(bounces) * BOUNCE_Y

## The guard and skull can both report the same overlap. Each call changes
## only horizontal velocity and leaves the hit region active.
const guard_keeps_hit: bool = true

func on_guarded() -> void:
	if state == 1 and not dead:
		vel.x *= -0.5

## The skull's own query is independent of which attacker the guard took.
func on_guarded_second() -> void:
	# Keep the registered overlap across movement. Recheck state at dispatch.
	if state == 1 and not dead:
		_guard_pending = true
