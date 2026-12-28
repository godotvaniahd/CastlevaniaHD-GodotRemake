# Succubus death petal (class 0x8234c5f0, ctor 0x8234c5f0, init vt+0x40 0x8234c6b0, update 0x8234c908): a sprite effect built from HER OWN OPD
# (string 0x821e4c90) showing frame 0x20 + n, n = 0..3 ("hanabira"), n stepping every 0.2 s (0x82103d38). Death state 0x8234a620 spawns 3 every
# 0.0429 s (0x828f6fb8) for 1.5 s (0x821c67c8) at (x, y - 5), start delay (+0x90) rand(1.2, 1.8) - t.
# Read from the listing with the VMX overlay 2026-11-09 (CONFIRMED; the decompile only showed byte merges):
# - init: angle (+0x80) = rand(-pi, pi) mod 2 pi, angular speed (+0x84) = rand(18.85, 43.98) (statics 0x82921020 = 2 pi x 5, 0x82921024 = 2 pi x 2),
#   radius (+0x64) = rand(25, 35), radial speed (+0x68) = -60, offset vector (+0x70) = (r sin a, -5, r cos a) (a 3D ring: x on screen, z = depth),
#   position = base + (r sin a, -5), rise acceleration (+0x88) = rand(-140, -80), fall target (+0x98) = delay x rand(5, 15) + 5, fade (+0xa4) = delay + 2.
# - update (after the base move pos += v dt, v += accel dt): while age < delay: angle += w dt, radial speed += 85.714 dt (0x828f6fbc), r += radial
#   speed x dt, offset = (r sin a, 0, r cos a) and the position moves by the offset change (so the -5 of the init goes after one frame), scale =
#   1 + 0.2 z / r (0x821f8970), colour (c, c, c, 255) with c = (int(100 z / r) - 101) & 0xff = 155 + 100 cos a (0x821f8f10), depth 10000 when
#   z < 0 (behind her) else 25000 (0x82920f78 / 0x82920f84, static inits 0x827e1890 / 0x827e18f0), acceleration (0, rise).
#   From the delay on: once, velocity x = w cos a x r + sin a x radial speed (y keeps the rise); then age2 += dt; vy < -4: accel = (-22 vx,
#   fall target - 15 vy) (0x821daf38, 0x821c4528); else (vy <= 0 snaps to 10) accel = (-22 vx, fall target); alpha = 255 - int(255 age2 / fade),
#   removed when age2 >= fade or the position is on a tile (0x823c31d8 != 0).
class_name SuccubusPetal extends Sprite2D

const FRAME0 := 32
const STEP_T := 0.2
const RDDOT := 85.71428680419922
const DRAG := -22.0
const BRAKE := 15.0
var frames: Array = []
var delay := 1.5           # +0x90
var theta := 0.0           # +0x80
var omega := 30.0          # +0x84
var radius := 30.0         # +0x64
var rdot := -60.0          # +0x68
var rise := -100.0         # +0x88
var fall_target := 5.0     # +0x98
var fade := 3.5            # +0xa4
var offset3 := Vector3.ZERO   # +0x70
var age := 0.0             # +0x94
var age2 := 0.0            # +0xa0
var step_t := 0.0
var step_i := 0
var vel := Vector2.ZERO
var accel := Vector2.ZERO
var launched := false
var bright := 255
var is_solid: Callable = Callable()

static func spawn(parent: Node, sf: SpriteFrames, mat: Material, asset_dir: String, at: Vector2, p_delay: float, rng: RandomNumberGenerator, solid: Callable = Callable()) -> SuccubusPetal:
	if parent == null:
		return null
	var p := SuccubusPetal.new()
	var fr: Array = sf.get_meta("frames")
	for i in 4:
		var f = fr[FRAME0 + i]
		p.frames.append([OpdLoader.held(asset_dir + "/" + f.png), Vector2(f.ox, f.oy)])
	p.material = mat
	p.centered = false
	p.is_solid = solid
	p.delay = p_delay
	p.theta = fposmod(rng.randf_range(-PI, PI), TAU)
	p.omega = rng.randf_range(TAU * 5.0 - TAU * 2.0, TAU * 5.0 + TAU * 2.0)
	p.radius = rng.randf_range(25.0, 35.0)
	p.rdot = -60.0
	p.offset3 = Vector3(sin(p.theta) * p.radius, -5.0, cos(p.theta) * p.radius)
	p.position = at + Vector2(p.offset3.x, p.offset3.y)
	p.rise = rng.randf_range(-140.0, -80.0)
	p.fall_target = p.delay * rng.randf_range(5.0, 15.0) + 5.0
	p.fade = p.delay + 2.0
	p._apply_depth()
	parent.add_child(p)
	p._show()
	return p

func _show() -> void:
	var f: Array = frames[step_i]
	texture = f[0]
	offset = f[1]

func _apply_depth() -> void:
	var z := offset3.z
	var k := z / radius if absf(radius) > 0.0001 else 0.0
	scale = Vector2.ONE * (1.0 + 0.2 * k)
	bright = ((int(100.0 * k) - 101) % 256 + 256) % 256
	modulate = Color8(bright, bright, bright, 255)
	z_index = DrawOrder.layer_depth(3, 10000.0 if z < 0.0 else 25000.0)

func _physics_process(dt: float) -> void:
	position += vel * dt   # base update 0x822285a8
	vel += accel * dt
	step_t += dt
	if step_t > STEP_T:
		step_t -= STEP_T
		step_i = (step_i + 1) % 4
		_show()
	age += dt
	if age < delay:
		theta = fposmod(theta + omega * dt, TAU)
		rdot += RDDOT * dt
		radius += rdot * dt
		var o := Vector3(sin(theta) * radius, 0.0, cos(theta) * radius)
		position += Vector2(o.x - offset3.x, o.y - offset3.y)
		offset3 = o
		_apply_depth()
		accel = Vector2(0.0, rise)
		return
	if not launched:
		launched = true
		vel.x = omega * cos(theta) * radius + sin(theta) * rdot
	age2 += dt
	if vel.y < -4.0:
		accel = Vector2(DRAG * vel.x, fall_target - BRAKE * vel.y)
	else:
		if vel.y <= 0.0:
			vel.y = 10.0
		accel = Vector2(DRAG * vel.x, fall_target)
	if age2 >= fade or (is_solid.is_valid() and is_solid.call(position)):
		queue_free()
		return
	modulate = Color8(bright, bright, bright, 255 - int(255.0 * age2 / fade))
