# Gergoth's leggings coming off (0x8229a6a8 leg A = joint 6, 0x8229a9f8 leg B = joint 14; docs/enemies/gergoth.md "Leg break"): the foot sprite of the joint is
# replaced by OPD frame 0x3d / 0x3e (JntPlayer.frame_override), cue SE_EN_YOROI_SMALL_OUT (0x821e2640), and the 8 parts of that frame fly off through the shared
# part scatter 0x82247d00 (frame parts [1] / [2]). Read from the listing 2026-11-03 (ppcd.py + vmx128.mjs): per piece velocity (frand(-120, 120), frand(-240, -120))
# for leg A, (frand(-120, 120), frand(-120, -60)) for leg B (the std at -0xc of the piece record = 0x82247d00 argument r6), spin frand(-2 pi, 2 pi) (A) /
# frand(-pi / 4, pi / 4) (B) rad/s, restitution 0.25 (`0x82103a2c`, slot +0x274), alpha falls by rand(2, 10) per update (0x8229c1e0); the part integrator
# 0x82247fd0 moves them: pos += v dt, a terrain contact pushes the piece out and reflects that component, then v and spin x 0.25 (or both 0 when 0.25 |v| < 1),
# else v.y += +0xf354 dt with +0xf354 = 250 (`0x821c4440`, written by the leg break), angle += spin dt. The pieces start at the joint point plus their frame
# part offset turned by the joint's angle (0x82247d00 rotates the part rect by the part angle).
class_name GergothLegDebris extends Node2D
const GRAVITY := 250.0     # +0xf354 = 0x821c4440
const BOUNCE := 0.25       # 0x82103a2c
# OPD frame 0x3d and 0x3e parts [ox, oy, w, h] (opdinfo, p_fafni_00.opd): identical lists.
const PARTS := [[0, 3, 16, 16], [-16, 0, 16, 16], [-12, 0, 16, 24], [-20, 4, 16, 16], [-32, 2, 16, 16], [-38, 3, 16, 16], [-36, 1, 16, 16], [-33, -13, 24, 24]]

var _vel: Array = []
var _spin: Array = []
var _fade: Array = []     # alpha units (0..255) lost per update, rand(2, 10)
var _alpha: Array = []
var solid: Callable = Callable()
var hit: StageHit = null        # the stage's hit map: the shared push-out (EnemyParts.push_out); without it (tests) `solid`

# tex: baked frame PNG (frames/061.png), frame_off: the frame's (ox, oy) in object.json, mirror: facing flip, angle: the joint's world angle (rad), leg: 0 = A, 1 = B.
func setup(tex: Texture2D, frame_off: Vector2, mat: Material, mirror: bool, rng: RandomNumberGenerator, angle := 0.0, leg := 0, p_solid: Callable = Callable()) -> void:
	z_index = DrawOrder.ENEMY + 1
	solid = p_solid
	for p in PARTS:
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(p[0] - frame_off.x, p[1] - frame_off.y, p[2], p[3])
		s.texture = at
		s.material = mat
		s.centered = true
		var c := Vector2(p[0] + p[2] * 0.5, p[1] + p[3] * 0.5)
		if mirror:
			c.x = -c.x
		s.position = c.rotated(angle)
		s.rotation = angle
		s.flip_h = mirror
		add_child(s)
		var vx := rng.randf_range(-120.0, 120.0)
		var vy := rng.randf_range(-240.0, -120.0) if leg == 0 else rng.randf_range(-120.0, -60.0)
		_vel.append(Vector2(vx, vy))
		_spin.append(rng.randf_range(-TAU, TAU) if leg == 0 else rng.randf_range(-PI / 4.0, PI / 4.0))
		_fade.append(float(rng.randi_range(2, 9)))
		_alpha.append(255.0)

func _solid(p: Vector2) -> bool:
	return solid.is_valid() and solid.call(p)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	var alive := 0
	for i in get_child_count():
		var s: Sprite2D = get_child(i)
		var v: Vector2 = _vel[i]
		var q := s.position + v * dt
		if hit != null and hit.floor_ofs(int(global_position.x + q.x), int(global_position.y + q.y), false, true) != 0:
			var c := EnemyParts.push_out(hit, global_position + q, v)
			q = c[0] - global_position
			v = c[1]
			if BOUNCE * v.length() < 1.0:
				v = Vector2.ZERO
				_spin[i] = 0.0
			else:
				v *= BOUNCE
				_spin[i] *= BOUNCE
		elif hit == null and _solid(global_position + q):
			if v.y > 0.0:   # floor: push out upward (stand-in without a hit map)
				var n := 0
				while _solid(global_position + q) and n < 32:
					q.y -= 1.0
					n += 1
				v.y = -v.y
			else:
				q.x = s.position.x
				v.x = -v.x
			if BOUNCE * v.length() < 1.0:
				v = Vector2.ZERO
				_spin[i] = 0.0
			else:
				v *= BOUNCE
				_spin[i] *= BOUNCE
		else:
			v.y += GRAVITY * dt
		s.position = q
		s.rotation += _spin[i] * dt
		_vel[i] = v
		_alpha[i] = maxf(_alpha[i] - _fade[i] * dt * 60.0, 0.0)
		s.modulate.a = _alpha[i] / 255.0
		if _alpha[i] > 0.0:
			alive += 1
	if alive == 0:
		queue_free()
