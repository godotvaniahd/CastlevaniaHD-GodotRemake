# Gergoth's rock list after the fall (docs/enemies/gergoth.md "Rock list"; decoded 2026-11-03 from ppcd.py + tools/ghidra/vmx128.mjs listings):
# 32 entries of 0x30 bytes at +0xfab0, drawn by the Draw slot 0x822903b0 with the p_com00 holder +0xf42c (frame id = the entry's frame, angle, depth step 0.01).
# - 0x8229b018 (state 13, when the landing anim 0x16 ends): entries 0..2 are "held": active, +0x25 = 1, frame rand(0, 2), angle frand(-pi/4, pi/4), velocity 0.
#   While held, 0x8229b640 puts them every update at the mouth (joint 16), mouth + 16 x unit(joint 15 - joint 10) and mouth + 16 x unit(joint 15 - joint 16).
# - 0x8229b418 (same moment): entries 3..31 lie on the floor y 1968 (0x821f99c0) at x = (object + joint 10).x + frand(-32, 96) (facing 0) / frand(-96, 32)
#   (facing 1); angle frand(-pi/2, pi/2), weight k frand(40, 80), frame rand(0, 2) (brock00 / 01), spin frand(pi, 2 pi) x (-1 when the offset > 0, else +1),
#   velocity 0; a dust call (0x8229a038) at every 5th entry (index % 5 == 0).
# - state 13 sub 4 (the head anim 0x18), at its step 1: entries 3..31 get v = (frand(500, 1000) / max(|dx|, 5) x sign... (the decompile multiplies by the
#   sign of dx, so vx is always positive: CONFIRMED quirk), frand(-350, -200)), dx = rock x - (object + joint 10).x; a dust call at every 5th one.
#   At its step 4 (and at the state end for any left): entries 0..2 are let go: +0x25 = 0, frame rand(0, 3) + 5 (brock05..07), v = (frand(50, 100) x s,
#   frand(-50, 50)), k frand(40, 80), spin -frand(pi, 2 pi) x s, a dust call each (s = the facing sign).
# - 0x8229b640 every update: a rock with v == (0, 0) does not move or age (0x822b9bc8); else t += dt, the step v x dt is cut to 12 px (0x821bf80c), angle
#   += spin x dt, vy += k x t^2 (per update), gone after 5 s (0x821d8700). No floor or wall test.
class_name GergothRocks extends Node2D
const N := 32
const FLOOR_Y := 1968.0
const STEP_MAX := 12.0
const LIFE := 5.0
const PAL_SHIFT := 0x73   # holder +0xf42c: vt+0x6c(0x73) = sprite +0x54 palette shift (Load 0x8228ed28)

var rocks: Array = []
var _spr: Array = []
var rng := RandomNumberGenerator.new()
var dust_cb: Callable = Callable()   # (point) -> the owner's 0x8229a038

func setup(p_rng: RandomNumberGenerator, p_dust: Callable) -> void:
	rng = p_rng
	dust_cb = p_dust
	pass   # the entries hold positions in the owner's parent space; step() cancels the owner offset (top_level would also drop the stage offset)
	z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000 (0x8228ed28)
	for i in N:
		rocks.append({"on": false, "held": false, "pos": Vector2.ZERO, "v": Vector2.ZERO, "ang": 0.0, "k": 0.0, "t": 0.0, "frame": 0, "spin": 0.0, "thrown": false})
		_spr.append(null)

func _dust(p: Vector2) -> void:
	if dust_cb.is_valid():
		dust_cb.call(p)

# 0x8229b018 + 0x8229b418: head = object + joint 10, s = the facing sign.
func spawn(head: Vector2, facing: int) -> void:
	for i in 3:
		var r: Dictionary = rocks[i]
		r.on = true
		r.held = true
		r.thrown = false
		r.frame = rng.randi_range(0, 1)
		r.ang = rng.randf_range(-PI / 4.0, PI / 4.0)
		r.v = Vector2.ZERO
		r.t = 0.0
	for i in range(3, N):
		var r: Dictionary = rocks[i]
		var off := rng.randf_range(-96.0, 32.0) if facing > 0 else rng.randf_range(-32.0, 96.0)
		r.on = true
		r.held = false
		r.thrown = false
		r.ang = rng.randf_range(-PI / 2.0, PI / 2.0)
		r.pos = Vector2(head.x + off, FLOOR_Y)
		r.k = rng.randf_range(40.0, 80.0)
		r.frame = rng.randi_range(0, 1)
		r.spin = rng.randf_range(PI, TAU) * (-1.0 if off > 0.0 else 1.0)
		r.v = Vector2.ZERO
		r.t = 0.0
		if i % 5 == 0:
			_dust(r.pos)

# state 13 sub 4, head anim step 1: the floor rocks fly.
func launch_floor(head: Vector2) -> void:
	for i in range(3, N):
		var r: Dictionary = rocks[i]
		var dx: float = r.pos.x - head.x
		var s := -1.0 if dx < 0.0 else 1.0
		if absf(dx) < 5.0:
			dx = 5.0
		r.v = Vector2(rng.randf_range(500.0, 1000.0) / dx * s, rng.randf_range(-350.0, -200.0))
		if i % 5 == 0:
			_dust(r.pos)

# step 4 of the head anim, and the state end for any still held: the mouth rocks are let go.
func launch_held(facing: int) -> void:
	for i in 3:
		var r: Dictionary = rocks[i]
		if r.thrown:
			continue
		r.thrown = true
		r.held = false
		r.frame = rng.randi_range(0, 2) + 5
		r.v = Vector2(rng.randf_range(50.0, 100.0) * facing, rng.randf_range(-50.0, 50.0))
		r.k = rng.randf_range(40.0, 80.0)
		r.spin = -rng.randf_range(PI, TAU) * facing
		_dust(r.pos)

# mouth = object + joint 16, a / b = the two 16 px offsets.
func step(dt: float, mouth: Vector2, held_a: Vector2, held_b: Vector2) -> void:
	var o = get_parent()
	if o is Node2D:
		position = -o.position
	for i in N:
		var r: Dictionary = rocks[i]
		if not r.on:
			_show(i, false)
			continue
		if r.held:
			r.pos = mouth if i == 0 else (held_a if i == 1 else held_b)
		elif r.v != Vector2.ZERO:
			r.t += dt
			var d: Vector2 = r.v * dt
			if d.length() > STEP_MAX:
				d = d.normalized() * STEP_MAX
			r.pos += d
			r.ang += r.spin * dt
			r.v.y += r.k * r.t * r.t * dt * 60.0
			if r.t > LIFE:
				r.on = false
				_show(i, false)
				continue
		_show(i, true)

func _show(i: int, on: bool) -> void:
	var r: Dictionary = rocks[i]
	var sp = _spr[i]
	if not on:
		if sp != null:
			sp.visible = false
		return
	if sp == null or sp.get_meta("frame", -1) != r.frame:
		if sp != null:
			sp.queue_free()
		sp = Dust.frame_sprite(self, int(r.frame), r.pos)
		if sp == null:
			return
		sp.set_meta("frame", r.frame)
		sp.z_index = 0
		var pm := Dust.shift_material(PAL_SHIFT)
		if pm != null:
			sp.material = pm
		_spr[i] = sp
	sp.visible = true
	sp.position = r.pos
	sp.rotation = -r.ang   # y-up world (frdm.md): a positive angle turns counter-clockwise on screen

func live() -> int:
	var n := 0
	for r in rocks:
		if r.on:
			n += 1
	return n
