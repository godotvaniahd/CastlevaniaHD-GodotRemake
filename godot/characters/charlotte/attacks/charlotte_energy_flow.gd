## Charlotte's Energy Flow (learningset local 20, global 1881), CHARLOTTE.md 3c: the exe's witch (`majo`) orb class. CONFIRMED from the exe (Ghidra 2026-10-29):
## - factory case 20: 0x82507830(8, 0x14, ..) (vtable 0x821edd38) at the cast point, damage (8, 0x14) = its row; sprite data/opd/enemy/majo/p_majo.opd frame 0 on two
##   parts (0x82507d30) that turn at +-2 pi x 1.2 rad/s (0x821c0710) from random angles; cue 0x7b at the start (0x82507e80); life 2 s (0x821d8f38, slot 5 0x82508050);
## - update 0x82508138: state 0: heading angle a from 3 pi / 2 (0x82900654 x 3), a -= pi x dt, v = (f cos a, sin a) x 60 (0x821c3000), f = +1 facing right
##   (x = 0x82755460 = cos, y = 0x82755380 = sin; swapped until 2026-12-25): it first rises, then curls back and down behind the caster; at a < pi / 2 x 1.6 (0x821ca718): picks a target (0x82533fa0: an enemy within 256 px, 0x82534460) and state 1;
##   state 1: speed += 100 / s (0x821c4464) up to 160 (0x821be488); while the weight w (from 0.1, += 0.2 / s, 0x82103d38) < 0.3 (0x821c1240) the heading is steered
##   to the target's centre (0x82534650: normalize(lerp(heading, to target, w)), 0x82507da8); v = heading x speed; a trail image every 0.1 s (0x82508510, cosmetic);
## - hit region 0x82507ee8: the frame box (16 x 16) and a 16 x 16 square (+-8) centred; no tile push-out (+0x15b = 0) and the contact callbacks are stubs: it passes
##   through walls and enemies.
## EF-T1 target point (0x82507da8, CONFIRMED 2026-11-19): the enemy's aim point = (enemy x, enemy y + the middle of box 0 of its first part frame), or the class's own aim_point().
## EF-T2 trail (0x82508510): every 0.1 s a p_majo frame 1 / 2 spark (8 x 8, toggling every 0.08 s, additive, life 0.2..0.6 s, drifting 5..10 px/s along the heading, slowing 20 % / s).
## Target pick (0x82533fa0 + 0x82534460): the first hurt box the growing circles meet (EF-P1).
class_name CharlotteEnergyFlow extends CharlotteSpellObj

const SPR := "res://assets/enemies/majo"
const LIFE := 2.0
const V0 := 60.0                   # 0x821c3000
const ACC := 100.0                 # 0x821c4464
const VMAX := 160.0                # 0x821be488
const A0 := 3.0 * PI / 2.0
const A_END := PI / 2.0 * 1.6      # 0x821ca718
const W0 := 0.1
const W_RATE := 0.2                # 0x82103d38
const W_MAX := 0.3                 # 0x821c1240
const RANGE := 256.0               # 0x100
const TURN := TAU * 1.2            # 0x821c0710
const HALF := 8.0                  # 0x821f8980
const SE := 0x7b
const TRAIL_GAP := 0.1             # 0x821037d8
const SPARK_TOGGLE := 0.08         # 0x821c5f20

var state := 0
var angle := A0
var speed := V0
var w := W0
var heading := Vector2.UP
var target: Node2D = null
var targets: Callable = Callable()   # () -> Array of enemies (CharacterSpells._targets)
var parts: Array = []
var trail_t := 0.0
var sparks_made := 0               # EF-T2 (tests)

static func make(facing: int, dmg: float, cast_point: Vector2, targets_cb: Callable) -> CharlotteEnergyFlow:
	var e := CharlotteEnergyFlow.new()
	e.dir = -1 if facing < 0 else 1
	e.power = dmg
	e.position = cast_point
	e.targets = targets_cb
	e.z_index = DrawOrder.FRONT   # layer 5 (0x82507e80)
	return e

func _ready() -> void:
	for k in 2:
		var p := make_part(SPR, 0)
		p.steps = [{"frame": 0, "dur": 1}]
		p.cur = -1
		_show(p, 0.0)
		p.spr.rotation = randf_range(0.0, TAU)
		parts.append(p)
	Player.attack_se(self, SE, position)

func hit_rects() -> Array:
	if dead or state == 2:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

## EF-T1: the enemy aim point (+0xf37c): x = the enemy position x, y = position y + mid-y of box 0; a class with its own aim_point() (DLL_Ryukotsu) uses it.
static func centre_of(e: Node2D) -> Vector2:
	return EnemyAimPoint.of(e)

## EF-P1: circles of radius 16, 32, ... 256 about the orb in order; the first enemy whose hurt box overlaps the smallest circle that has one.
func _pick() -> void:
	if not targets.is_valid():
		return
	var list: Array = targets.call()
	var r := 16.0
	while r <= RANGE:
		for e in list:
			if not is_instance_valid(e) or ("hp" in e and e.hp <= 0.0) or ("removed" in e and e.removed):
				continue
			for hb in (e.hurt_shapes() if e.has_method("hurt_shapes") else (e.hurt_boxes() if e.has_method("hurt_boxes") else [])):
				var rc: Rect2 = hb.bounds() if hb is HitQuad else hb
				var cp := Vector2(clampf(position.x, rc.position.x, rc.end.x), clampf(position.y, rc.position.y, rc.end.y))
				if cp.distance_to(position) <= r:
					target = e
					return
		r += 16.0

## 0x82534650: the heading turned toward the target by weight w (lerp of unit vectors, renormalised).
static func steer(h: Vector2, pos: Vector2, goal: Vector2, weight: float) -> Vector2:
	var to := (goal - pos).normalized()
	var k := clampf(weight, 0.0, 1.0)
	var r := h.normalized() * (1.0 - k) + to * k
	return r.normalized() if r.length() > 0.0 else h

## CC-CH-2 (orb vtable 0x821edd38: +0x90 = +0x94 = 0x82508500): the first flag-8 contact (enemy body, candle, breakable shot) or guard region ends it: state 2, box off at once, removed on the next update (+0x17 = 1 in 0x82508138), no fade.
func on_hit(_e: Node2D) -> void:
	if state != 2:
		state = 2

func _on_solid() -> void:
	on_hit(null)

func step(dt: float) -> void:
	if state == 2:
		dead = true
		return
	age += dt
	if age > LIFE:
		dead = true
		return
	parts[0].spr.rotation -= TURN * dt   # part 0 angle +, part 1 -: counter-clockwise
	parts[1].spr.rotation += TURN * dt
	match state:
		0:
			angle -= PI * dt
			if angle < A_END:
				state = 1
				_pick()
			else:
				heading = Vector2(dir * cos(angle), sin(angle))   # 0x82508138: x = 0x82755460 = cos (x dir), y = 0x82755380 = sin: up, then back over the caster
		1:
			if speed < VMAX:
				speed += ACC * dt
			if target != null and is_instance_valid(target) and w < W_MAX:
				w += W_RATE * dt
				heading = steer(heading, position, centre_of(target), w)
	position += heading.normalized() * speed * dt
	trail_t += dt
	while trail_t >= TRAIL_GAP:
		trail_t -= TRAIL_GAP
		_spark()

## EF-T2: the trail effect at the orb point with the orb's heading at the spawn.
func _spark() -> void:
	if get_parent() == null:
		return
	sparks_made += 1
	var sp := TrailSpark.make(position, heading.normalized() * randf_range(5.0, 10.0))
	get_parent().add_child(sp)

class TrailSpark extends Sprite2D:
	var vel := Vector2.ZERO
	var life := 0.0
	var age := 0.0
	var fr := 1
	var tog := 0.0
	var tex_a: Texture2D
	var tex_b: Texture2D
	var s0 := 0.0
	static func make(at: Vector2, v: Vector2) -> TrailSpark:
		var sp := TrailSpark.new()
		sp.vel = v
		sp.s0 = v.length()
		sp.life = randf_range(0.2, 0.6)
		sp.fr = 1 + randi() % 2
		sp.centered = false
		sp.offset = Vector2(-4.0, -4.0)
		sp.position = at
		sp.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
		sp.z_index = DrawOrder.FRONT - 1   # layer 5, under the orb
		sp.tex_a = load(SPR + "/frames/001.png")
		sp.tex_b = load(SPR + "/frames/002.png")
		sp.texture = sp.tex_a if sp.fr == 1 else sp.tex_b
		return sp

	func _physics_process(dt: float) -> void:
		age += dt
		if age >= life:
			queue_free()
			return
		tog += dt
		if tog >= SPARK_TOGGLE:
			tog -= SPARK_TOGGLE
			fr = 3 - fr
			texture = tex_a if fr == 1 else tex_b
		var sl := vel.length()
		if sl > 0.0:
			vel = vel.normalized() * maxf(sl - 0.2 * s0 * dt, 0.0)   # speed -= 0.2 s0 per s
		position += vel * dt
