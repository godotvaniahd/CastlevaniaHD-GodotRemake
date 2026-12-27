# Flame blob 0x824970a0 (vtable 0x821ea218, update 0x82497288, draw 0x824975d0): a drifting 1 x 1 px point with 5 sub-points (CONFIRMED draw + values, read for
# Hellfire in characters/alucard/attacks/alucard_hellfire.gd, class Puff; the same values are used there). The factory fills +0xa8 = drift (px per tick), +0xb0 = damping
# per tick per axis, +0xb8 = colour, +0xbc = seconds before the fade starts (Hellfire 0.2). Rise 0.5 px per tick (flag +0xc8, constant DAT_821d89e8), alpha 153, then
# fade rand[8, 16] per tick, a 0.3 px per tick wobble across the drift (phase rand(0, 360) deg, rate frand(-5, 5)); gone at alpha 0 or once its age passes +0xbc + 3 s (0x82497288, DAT_821be748 = 3). Runs itself and frees itself.
class_name FxBlob extends Node2D

const ALPHA := 153.0
const HALF := 0.5
var vel := Vector2.ZERO          # px per tick
var damp := Vector2.ONE
const COLOR := Color(1.0, 0.8, 127.0 / 255.0)   # 0xFFCC7F99 (global 0x828f70a4)
var color := COLOR
var fade_after := 0.2
var rise := -0.5                 # px per tick; 0 when the factory clears the flag +0xc8 (Sickle Moon contact spark, `0x824dfff0`)
var t := 0.0
var fade := 0.0
var alpha := ALPHA               # start alpha = colour byte +0xbb (update 0x82497288 draws byte +0xbb - fade); 153 for 0xFFCC7F99, 204 for the Ectoplasm's 0xFFCC7FCC
var wob_phase := 0.0             # +0xc0 = rand(0, 360) deg (ctor 0x824970a0, x 0x821df6a4 = pi / 180)
var wob_rate := 0.0              # +0xc4 = frand(-5, 5) (0x821d8f54 / 0x821d8700)
var subs: Array = []             # [offset, velocity (px per tick)]
const NET_RUNS := true           # online: sent when it starts, then every console runs its own (NetVisuals)
const NET_SKIP := ["subs", "_rng"]
var net_subs: PackedFloat32Array:   # subs for NetVisuals
	get:
		var out := PackedFloat32Array()
		for s in subs:
			out.append_array([s[0].x, s[0].y, s[1].x, s[1].y])
		return out
	set(v):
		subs.clear()
		for i in v.size() / 4:
			subs.append([Vector2(v[i * 4], v[i * 4 + 1]), Vector2(v[i * 4 + 2], v[i * 4 + 3])])
var _rng := RandomNumberGenerator.new()

static func spawn(parent: Node, at: Vector2, drift: Vector2, damping: Vector2, col: Color, fade_start: float, start_alpha := ALPHA, rises := true) -> FxBlob:
	if parent == null:
		return null
	var p := FxBlob.new()
	p.rise = -0.5 if rises else 0.0
	p._rng.randomize()
	p.position = at
	p.vel = drift
	p.damp = damping
	p.color = col
	p.fade_after = fade_start
	p.alpha = start_alpha
	p.wob_phase = deg_to_rad(float(p._rng.randi_range(0, 359)))
	p.wob_rate = p._rng.randf_range(-5.0, 5.0)
	for k in 5:
		var b := deg_to_rad(p._rng.randf_range(200.0, 340.0))
		p.subs.append([Vector2(p._rng.randf_range(-8.0, 8.0), p._rng.randf_range(-8.0, 8.0)), Vector2(cos(b), sin(b)) * p._rng.randf_range(2.0, 3.0)])
	p.z_index = DrawOrder.EFFECT_ORTHO   # layer 3: every emitter that makes them but the Sniper's and the Brauner stone's
	parent.add_child(p)
	return p

# Fire trail of the fireball class "honeb" (Bone Pillar's EnemyFireball, Charlotte's Fireball; CONFIRMED 2026-10-31): update 0x824da3b0 state 1 calls
# 0x824d9eb0(shot - (20 x dir, 0)) every 0.1 s; that starts a burst emitter 0x82228780 at (x, y + 2) (0x821f8940), radius 10 (0x82103b00), 0.1 s
# (0x821037d8), 2 objects, factory 0x824d9db8 = flame blob: drift (rand(-0.2, 0.2), rand(-1, -0.5)) px per tick, damping rand(0.85, 0.95) per axis,
# colour 0xFFCC7F99 (0x828ffc84), fade after 1.2 s (0x821c0710). `at` = the point 20 px behind the shot.
static func fire_trail(parent: Node, at: Vector2, attack := false) -> FxBurst:   # attack: a player's (AttackFx.fire_trail)
	if parent == null:
		return null
	return FxBurst.start(parent, at + Vector2(0.0, 2.0), 10.0, 0.1, 2, func(p: Vector2) -> void:
		var b := FxBlob.spawn(parent, p, Vector2(randf_range(-0.2, 0.2), randf_range(-1.0, -0.5)), Vector2(randf_range(0.85, 0.95), randf_range(0.85, 0.95)), COLOR, 1.2)
		if attack:
			AttackFx.tag(b))

func _physics_process(dt: float) -> void:
	var k := dt * 60.0
	t += dt
	# Wobble (update 0x82497288, CONFIRMED 2026-11-07): n = normalize(drift) (0x82454930, before the damping); per update two fresh frand(0.5, 1)
	# (0x82103838 / 0x82102fdc) give w_i = cos(age x frand x rate + phase); the step adds 0.3 (0x821f8a30) x (-n.y w1, n.x w2): a sideways
	# shimmer across the drift direction. Was not built.
	var n := vel.normalized()
	var w1 := cos(t * _rng.randf_range(0.5, 1.0) * wob_rate + wob_phase)
	var w2 := cos(t * _rng.randf_range(0.5, 1.0) * wob_rate + wob_phase)
	position += (vel + Vector2(-n.y * w1, n.x * w2) * 0.3 + Vector2(0.0, rise)) * k
	vel *= Vector2(pow(damp.x, k), pow(damp.y, k))
	for s in subs:
		s[0] += s[1] * k
		s[1] *= pow(0.8, k)
	if t > fade_after:
		fade += _rng.randf_range(8.0, 16.0) * k
	if fade >= alpha or t > fade_after + 3.0:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var c := color
	c.a = (alpha - fade) / 255.0
	draw_rect(Rect2(Vector2(-HALF, -HALF), Vector2(HALF, HALF) * 2.0), c)
	for s in subs:
		draw_rect(Rect2(s[0] - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0), c)
