## Alucard Sword sparkle (AS-S1; docs/attacks/cast-object/alucard-sword-sparkle.md, rows 0x10 / 0x87; ctor 0x8257eb60, update 0x8257ef98, particle class 0x8224ff80): cosmetic, no hit box.
## Once per swing: N = 32 (24 crouching) soft glow dots at cast + (-5 f, -13) + (2 i f, rand(-4, 4)); each lives rand(0.15, 0.4) s, moves at (-s f, -0.5 s), s = rand(60, 90) px/s,
## its radius grows from 1 px at a speed 5 px/s that gains 5 px/s^2; alpha = 1 - f with f = 1 - t / (0.1 life) while t < 0.1 life, else t / (0.9 life) (clamped 0..1, as read).
## Drawn as a radial-gradient disc: centre 0xBBBBFF x alpha, rim 0x0000FF with alpha 0. The weapon-offset +29 in y (DLL vt+0x3e0) is not wired (Alucard's value is not documented).
class_name AlucardSwordSparkle extends Node2D

const SEGS := 12
var dir := 1
var dots: Array = []   # {p, v, life, t, r, spd}

func setup_sparkle(facing: int, at: Vector2, crouching: bool) -> void:
	dir = -1 if facing < 0 else 1
	var n := 24 if crouching else 32
	position = Vector2.ZERO
	z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000 (0x8257f050, vt+0x38(3))
	for i in n:
		var s := randf_range(60.0, 90.0)
		dots.append({
			"p": at + Vector2(-5.0 * dir + 2.0 * i * dir, -13.0 + randf_range(-4.0, 4.0)),
			"v": Vector2(-s * dir, -0.5 * s),
			"life": randf_range(0.15, 0.4), "t": 0.0, "r": 1.0, "spd": 5.0})

static func alpha_of(t: float, life: float) -> float:
	var f := 1.0 - t / (0.1 * life) if t < 0.1 * life else t / (0.9 * life)
	return 1.0 - clampf(f, 0.0, 1.0)

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	var live := false
	for d in dots:
		if d.t >= d.life:
			continue
		d.t += dt
		d.p += d.v * dt
		d.spd += 5.0 * dt
		d.r += d.spd * dt
		if d.t < d.life:
			live = true
	queue_redraw()
	if not live:
		queue_free()

func _draw() -> void:
	for d in dots:
		if d.t >= d.life:
			continue
		var a := alpha_of(d.t, d.life)
		var pts := PackedVector2Array([d.p])
		var cols := PackedColorArray([Color8(0xBB, 0xBB, 0xFF, int(round(255.0 * a)))])
		for k in SEGS + 1:
			var ang := TAU * float(k) / float(SEGS)
			pts.append(d.p + Vector2(cos(ang), sin(ang)) * d.r)
			cols.append(Color8(0, 0, 0xFF, 0))
		var idx := PackedInt32Array()
		for k in SEGS:
			idx.append_array([0, k + 1, k + 2])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)
