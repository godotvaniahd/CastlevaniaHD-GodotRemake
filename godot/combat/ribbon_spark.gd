# Ribbon spark: one strip of the exe's ribbon particle class 0x82236468 (vtable 0x821e0f78; emitters Buer 0x822cba88, Disc Armor 0x824b0438). Read 2026-11-09 from
# ctor 0x82236468, update 0x82236818 (emission), strip spawn 0x822368e0, strip update 0x82236be8, vertex builder / draw 0x82237158 (vt+0x10), tile response 0x82237550.
# Parameter block (0x44 B copied to +0x4c): position, direction, cone, speed +- var, life +- var, strips per emission, emissions per second, max emissions (0 = no end),
# samples (segments), sample step (clamped to <= 0.1), colour head, colour tail, tile-collision byte. Acceleration varies by emitter.
# Per strip: speed = max(frand(-var, var) + speed, 0) along the unit direction turned by frand(-cone, cone), life = frand(-var, var) + life; every update the head
# moves by v x k x dt with k = clamp(1.5 - age / life, 0, 1) and then v += acceleration x dt. The trail is resampled from the head history at step 1/60 s (6 samples,
# 5 segments) and drawn as a LINE LIST (one pixel lines, 80 B per segment = two 40 B vertices) with the colour lerped head -> tail along the samples, the last 20 % of
# the life fading alpha, the first sample at 0.6 alpha. The strip is freed at its life (the object when no strip is left).
class_name RibbonSpark extends Node2D

const ACCEL := Vector2(0.0, 5000.0)   # 0x821dc4f8
const K_BASE := 1.5                   # 0x821c67c8
const FADE_PART := 0.2                # 0x82103d38
const HEAD_ALPHA := 0.6               # 0x821c5144
const SAMPLE_STEP := 1.0 / 60.0              # 0x821de448: the sample step (clamped to 0.1 at most)
const SAMPLES := 5                    # segments (ctor +0x7c)
const MAX_HISTORY := 11               # +0x9c = (1 - int(step x -60)) x segments + 1

var vel: Vector2 = Vector2.ZERO
## Applied after the head moves. Emitters without a gravity setting use zero.
var acceleration: Vector2 = ACCEL
var age := 0.0
var life := 0.1
var hist: Array = []                  # [world position, age] newest first
var samples: Array = []               # world positions, head first
var head_col := Color(1.0, 1.0, 0.5, 1.0)    # 0xffff80ff
var tail_col := Color(0.773, 0.251, 0.0, 1.0)  # 0xc54000ff
var collide: Callable = Callable()    # optional (pos, vel) -> {pos, vel} tile response (0x82237550)

# One strip: pos, unit direction, cone, speed / variance, life / variance.
static func spawn_strip(parent: Node, at: Vector2, dir: Vector2, cone: float, speed: float, speed_var: float, life: float, life_var: float, r: RandomNumberGenerator, cls: Script = null, z := DrawOrder.EFFECT) -> RibbonSpark:
	if parent == null:
		return null
	var s: RibbonSpark = cls.new() if cls != null else RibbonSpark.new()
	var sp := maxf(r.randf_range(-speed_var, speed_var) + speed, 0.0)
	s.vel = dir.normalized().rotated(r.randf_range(-cone, cone)) * sp
	s.life = r.randf_range(-life_var, life_var) + life
	s.position = Vector2.ZERO
	s.z_index = z   # the effect render layer (vt+0x38 0x822337c0) with the ctor depth 65535 -> the caller passes DrawOrder.layer_depth(layer, 65535.0)
	s.hist = [[at, 0.0]]
	s.samples = [at]
	parent.add_child(s)   # the node stays at the parent origin: hist / samples are parent-local positions
	return s

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	age += dt
	if age >= life:
		queue_free()
		return
	var k := clampf(K_BASE - age / life, 0.0, 1.0)
	var head: Vector2 = hist[0][0] + vel * k * dt
	if collide.is_valid():
		var res: Dictionary = collide.call(head, vel)
		if not res.is_empty():
			head = res.pos
			vel = res.vel
	hist.push_front([head, 0.0])
	if hist.size() > MAX_HISTORY:
		hist.pop_back()
	vel += acceleration * dt
	samples = [head]
	var idx := 1
	for j in range(1, hist.size()):
		hist[j][1] += dt
		var t_s := SAMPLE_STEP * float(idx)
		if t_s <= float(hist[j][1]):
			var u := t_s / float(hist[j][1])
			samples.append(head * (1.0 - u) + (hist[j][0] as Vector2) * u)
			idx += 1
			if idx >= SAMPLES + 1:
				break
	queue_redraw()

func _draw() -> void:
	var n := samples.size()
	if n < 2:
		return
	var rem := life - age
	var fade := 1.0
	if rem <= life * FADE_PART:
		fade = clampf(rem / (life * FADE_PART), 0.0, 1.0)
	for j in n - 1:
		var t0 := float(j) / float(n - 1)
		var t1 := float(j + 1) / float(n - 1)
		var c0 := head_col.lerp(tail_col, t0)
		var c1 := head_col.lerp(tail_col, t1)
		c0.a = (HEAD_ALPHA if j == 0 else c0.a) * fade
		c1.a *= fade
		draw_polyline_colors(PackedVector2Array([samples[j], samples[j + 1]]), PackedColorArray([c0, c1]), 1.0)
