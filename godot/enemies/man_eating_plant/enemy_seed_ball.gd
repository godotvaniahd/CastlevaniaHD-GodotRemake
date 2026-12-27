# Man-eating Plant seed ball (class 0x824fa768, vtable 0x821ed6b0), docs/enemies/syoku.md "Shots". CONFIRMED from the exe:
# - sprite p_fu_he.opd frame 43 (0x824fa890), drawn about its OPD pivot (7, 7) at the integer position, turned by the spin +0x18c = 4 pi rad/s (2 x 2 pi, static
#   init 0x82840630; x 0.6 on each bounce) x the facing sign (+0x16c) per second (0x824faa08 end: angle -= spin x sign x dt in the exe's y-up angles);
# - launch (0x824faa08, first update, +0x180): angle +0x184 = -pi / 6 (2 pi x -1 / 12, static init 0x82840608; the older reading "angle 0" was wrong), speed +0x188
#   (the plant sets frand(20, 80)): vx = cos(angle) x sign x speed, vy = sin(angle) x speed (up and out at 30 degrees), SE 0x67;
# - flight 0x824faa08 is slot +0x68: the base tick 0x824823a0 has already moved the ball by vel x dt; it adds vy += 250 x dt (0x821c4440) and moves the ball
#   by vel x dt AGAIN, so the ball covers twice its speed (the first update has no speed for the base move yet);
# - tile contact vt+0x6c 0x824fae18: SE 0x68, the first two bounces vx x 0.6, vy x -0.6, spin x 0.6 (0x821f9980, 0x821f8920, 0x821c5144);
#   the third plays SE 0x68 too and changes the state: burst 0x824fad08 (effect 0x8222d4d0, SE 0x69) in the next update, removed;
# - hit region 0x824faf40: square +-3 around the position, power +0x110 = owner ATK, flags +0xb0.
# Burst 0x824fad08 = p_com00 effect ctor 0x8222d4d0 type 0 (anim 0) at the ball + SE 0x69 (read 2026-11-02; was a HitSpark stand-in).
# Tile contact = the shared shot test (ShotTileHit.touch) at position + unit(v) x 8. Another room is no contact by itself: 0x824823a0 calls the check 0x82482ac0 only
# for a tile or a room object at the probe, and this class leaves +0x15e at 0 (corrected 2026-12-25).
class_name EnemySeedBall extends EnemyProjectile
const SPR := "res://assets/enemies/fu_he"
const FRAME := 43
const GRAVITY := 250.0
const BOUNCE := Vector2(0.6, -0.6)
const BOUNCES := 2
const HALF := 3.0
const PROBE := 8.0                # tile probe +0x34 = unit(v) x 8 (0x824faa08)
const LAUNCH_ANGLE := -PI / 6.0   # +0x184 = 2 pi x -1 / 12 (0x82840608)
const SPIN := 4.0 * PI            # +0x18c
const CULL := 60.0                # the shared shot age
const SE_LAUNCH := 0x67   # SE_EN_SHOKUJINBANA_HAKU
const SE_BOUNCE := 0x68   # SE_EN_SHOKUJINBANA_HANE
const SE_BURST := 0x69    # SE_EN_SHOKUJINBANA_ENJYOU

var flags := 0x4000000a
var hits := 0              # +0x178
var spin := 4.0 * PI       # +0x18c
var face := 1.0            # +0x16c
var started := false       # the first update launches it
var vis: Node2D = null
var age := 0.0

static func make(at: Vector2, facing: int, speed: float, atk_: float) -> EnemySeedBall:
	var s := EnemySeedBall.new()
	s.position = at
	s.face = 1.0 if facing >= 0 else -1.0
	s.vel = Vector2(cos(LAUNCH_ANGLE) * s.face * speed, sin(LAUNCH_ANGLE) * speed)
	s.atk = atk_
	SePlayer.play(SE_LAUNCH, at)
	return s

func _ready() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR + "/object.json"))
	if data != null:
		var f = data.frames[FRAME]
		var sp := Sprite2D.new()
		sp.texture = load(SPR + "/" + f.png)
		sp.material = OpdLoader.make_material(SPR)
		sp.centered = false
		sp.position = Vector2(float(f.ox) - float(f.get("px", 0)), float(f.oy) - float(f.get("py", 0)))   # about the OPD pivot (7, 7)
		vis = Node2D.new()
		vis.add_child(sp)
		add_child(vis)
	z_index = DrawOrder.ENEMY   # 0x824fa8e8: layer 3, depth 10000 (over the 5 of the ctor): behind the players and the plant

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

func on_hit(_e: Node2D) -> void:
	_burst()

# Breakable by the player's attacks (V 2026-10-30; the hit box carries flag 8 = can be hit, as the skull's 0x40000009): the same +-3 box is a target.
func hurt_rect() -> Rect2:
	return Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_burst()
	return 0.0

func _burst() -> void:
	if dead:
		return
	dead = true
	harmful = false
	SePlayer.enemy_play(self, SE_BURST, position)
	FxSprite.spark_back(get_parent(), 0, position)   # burst 0x824fad08: p_com00 effect ctor 0x8222d4d0 type 0 (anim 0) at the ball position + SE 0x69, then removed
	queue_free()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if started:
		position += vel * dt   # base move, before the ball's own update
	started = true
	if hits > BOUNCES:
		_burst()
		return
	vel.y += GRAVITY * dt
	position += vel * dt       # its own move on top
	age += dt
	if vis != null:
		vis.rotation += spin * face * dt   # Godot rotation is clockwise-positive: exe angle -= spin x sign x dt (y-up)
		vis.position = Vector2(float(int(position.x)), float(int(position.y))) - position   # drawn at the integer point (0x8225ba80)
	if ShotTileHit.touch(is_solid, position + vel.normalized() * PROBE) != 0:   # every update with a contact counts (0x824fae18)
		hits += 1
		SePlayer.enemy_play(self, SE_BOUNCE, position)
		if hits <= BOUNCES:
			vel = Vector2(vel.x * BOUNCE.x, vel.y * BOUNCE.y)
			spin *= 0.6
	if age > CULL:
		dead = true
		queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824fb130): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x824fb0d8 -> 0x824fb130): it bursts.
func on_player_hit() -> void:
	on_guarded()
