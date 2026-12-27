# Soul Steal sparkle (class 0x821efd00, ctor 0x8253d748, update 0x8253e038, after-hit 0x8253e6b0; CONFIRMED from default.xex unless tagged):
# one per target hit by the Soul Steal field (alucard_soul_steal.gd), born at the target, flies to the caster and vanishes when it touches a player.
# - ctor: speed +0x184 = 100 (0x821c4464), spiral angle +0x188 = 0, turn factor +0x19c = 0.1 (0x821037d8), pulse +0x190 = 1 with rate +0x194 = -1,
#   side flag +0x199 from the horizontal offset to the caster (CONFIRMED 2026-11-27): -1 when at.x - goal.x <= 0, else +1; the goal is taken once at the ctor.
# - Update: anim frame +0x178 = next of 8 every 0.05 s (0x821bfa40); pulse += rate x dt, bounced at 0.5 and 1 (rate x -1); speed += 100 x dt up to 300 (0x821d9470).
#   State 0 (spiral): angle += pi x dt while <= 3pi/4 (0x821df744, so 0.75 s), v = (cos a x speed x s, -sin a x speed);
#   then state 1 (homing): v = steer(v, pos, caster centre, k) (0x82534650, like the spirit), k += 0.05 x dt up to 0.8 (0x821c497c).
# - Touch: its 8 x 8 box (+-4, 0x8253de08) is registered as an attack on players (flags | 0x40000000) with power **-1** and no re-hit time: the player it meets, whoever that is, heals 1 HP
#   (0x8244bf10: power < 0 -> 0x8244e268(1), Blessed Ankh included; only on that player's own console), and the sparkle is removed (0x8253e6b0). Read 2026-12-25; older notes said 0 power, no heal.
# - Look (docs/attacks/spell/soul-steal.md "Sparkle look", CONFIRMED 2026-11-27): star = kirakira0.dds cell (4 x 2 grid, row-major) as an axis-aligned square of 32 x scale
#   (scale rand[0.8, 1.0) once), no spin, no pulse, normal alpha, layer 6; halo = two additive 12-segment rings (128, 255, 255) breathing with the pulse, layer 5;
#   trail = one "+" particle per update behind the players (layer 3, depth 10000) that outlives the sparkle by up to 1 s.
class_name AlucardSoulParticle extends Node2D
const TEX := "res://assets/fx/common/kirakira0.png"
const SPEED0 := 100.0
const SPEED_RATE := 100.0
const SPEED_MAX := 300.0
const SPIRAL_RATE := PI
const SPIRAL_END := 0.75 * PI
const TURN0 := 0.1
const TURN_RATE := 0.05
const TURN_MAX := 0.8
const FRAME_T := 0.05
const HALO_COL := Color8(128, 255, 255)
const HALO_STEPS := 12
const TIP_ALPHA := 64.0 / 255.0
const HEAL := 1

## A child canvas item that draws through a callable (star, halo and trail sit in different z bands).
class Layer extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)

class Mote:   # one trail cross
	var pos := Vector2.ZERO
	var d := Vector2.ZERO
	var life := 1.0
	var decay := 1.0

var caster: Node2D = null
var vel := Vector2.ZERO
var speed := SPEED0
var angle := 0.0
var turn := TURN0
var side := 1.0
var state := 0
var pulse := 1.0
var pulse_rate := -1.0
var star_scale := 1.0
var frame := 0
var frame_t := 0.0
var dead := false
var trail: Array[Mote] = []
var tex: Texture2D = null
var star: Layer = null
var halo: Layer = null
var trail_layer: Layer = null

func setup(at: Vector2, p: Node2D) -> void:
	position = at
	caster = p
	star_scale = randf_range(0.8, 1.0)
	side = -1.0 if at.x - _goal().x <= 0.0 else 1.0   # side flag +0x199 (CONFIRMED 2026-11-27)

func _ready() -> void:
	if ResourceLoader.exists(TEX) or FileAccess.file_exists(TEX):
		tex = load(TEX)
	trail_layer = _layer(DrawOrder.layer_depth(3, 10000.0), false, _draw_trail)
	halo = _layer(DrawOrder.FRONT, true, _draw_halo)
	star = _layer(DrawOrder.EFFECT + 1, false, _draw_star)   # layer 6 (0x8253e738, packet +0x1c8)

func _layer(z: int, additive: bool, fn: Callable) -> Layer:
	var l := Layer.new()
	l.fn = fn
	l.z_index = z
	l.z_as_relative = false
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		l.material = m
	add_child(l)
	return l

func _goal() -> Vector2:
	if caster != null and caster.has_method("body_rect"):
		return (caster.body_rect() as Rect2).get_center()
	return caster.position if caster != null else position

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	_update_trail(dt)
	if dead:
		if trail.is_empty():
			queue_free()
		return
	if not is_instance_valid(caster):
		_end()
		return
	frame_t += dt
	if frame_t >= FRAME_T:
		frame_t = 0.0
		frame = (frame + 1) % 8
	pulse += pulse_rate * dt
	if pulse <= 0.5:
		pulse = 0.5
		pulse_rate = -pulse_rate
	if pulse >= 1.0:
		pulse = 1.0
		pulse_rate = -pulse_rate
	if speed < SPEED_MAX:
		speed = minf(speed + SPEED_RATE * dt, SPEED_MAX)
	if state == 0:
		angle += SPIRAL_RATE * dt
		if angle <= SPIRAL_END:
			vel = Vector2(cos(angle) * speed * side, -sin(angle) * speed)
		else:
			state = 1
	if state == 1:
		vel = AlucardSpirit.steer(vel, position, _goal(), turn).normalized() * speed
		if turn < TURN_MAX:
			turn = minf(turn + TURN_RATE * dt, TURN_MAX)
	position += vel * dt
	var m := Mote.new()   # trail 0x8253fd48: one particle per sparkle update
	m.pos = position + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
	var n := vel.normalized()
	m.d = Vector2(n.x - randf_range(1.0, 2.0), n.y - randf_range(1.0, 2.0))
	m.life = randf_range(0.8, 1.0)
	m.decay = randf_range(1.0, 2.0)
	trail.append(m)
	star.queue_redraw()
	halo.queue_redraw()
	for p in _players():
		if is_instance_valid(p) and p.has_method("body_rect") and p.get("dead") != true and HitCheck.overlap(p.body_rect() as Rect2, Rect2(position - Vector2(4, 4), Vector2(8, 8))):
			if p is Player and (p as Player)._is_local():
				(p as Player).heal_int(HEAL)
			_end()
			return

func _players() -> Array:   # everybody in the stage, the caster first
	var out: Array = [caster]
	if caster is Player and (caster as Player).attack != null and (caster as Player).attack.stage != null:
		for p in (caster as Player).attack.stage.players:
			if p != caster:
				out.append(p)
	return out

func _update_trail(dt: float) -> void:   # 0x8253fee0
	for m in trail:
		m.life -= m.decay * dt
		if m.life > 0.0:
			m.pos -= m.d * dt
	trail = trail.filter(func(t: Mote) -> bool: return t.life > 0.0)
	if trail_layer != null:
		trail_layer.queue_redraw()

func _end() -> void:   # the sparkle is gone; the node stays (invisible) until the last cross has faded
	dead = true
	if star != null:
		star.visible = false
		halo.visible = false
	if trail.is_empty():
		queue_free()

func _draw_trail(l: Node2D) -> void:
	for m in trail:
		var p := m.pos - position
		var c := Color(HALO_COL, m.life)
		var tip := Color(HALO_COL, TIP_ALPHA * m.life)
		for off in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
			l.draw_polyline_colors(PackedVector2Array([p, p + off]), PackedColorArray([c, tip]))

func _draw_halo(l: Node2D) -> void:
	var a := Color(HALO_COL, pulse)
	var z := Color(HALO_COL, 0.0)
	for i in HALO_STEPS:
		var d0 := Vector2.from_angle(TAU * i / HALO_STEPS)
		var d1 := Vector2.from_angle(TAU * (i + 1) / HALO_STEPS)
		l.draw_polygon(PackedVector2Array([d0 * 5.0 * star_scale, d0 * 8.0 * star_scale, d1 * 8.0 * star_scale, d1 * 5.0 * star_scale]), PackedColorArray([z, a, a, z]))
		l.draw_polygon(PackedVector2Array([d0 * 7.0 * star_scale, d0 * 10.0 * star_scale, d1 * 10.0 * star_scale, d1 * 7.0 * star_scale]), PackedColorArray([a, z, z, a]))

func _draw_star(l: Node2D) -> void:
	if tex == null:
		l.draw_circle(Vector2.ZERO, 16.0 * star_scale, Color(1, 1, 1, 0.9))
		return
	var fw := float(tex.get_width()) / 4.0   # 128 x 64 = 4 x 2 cells
	var fh := float(tex.get_height()) / 2.0
	var src := Rect2(fw * (frame % 4), fh * (frame / 4), fw, fh)
	var h := 16.0 * star_scale
	l.draw_texture_rect_region(tex, Rect2(-h, -h, 2.0 * h, 2.0 * h), src)
