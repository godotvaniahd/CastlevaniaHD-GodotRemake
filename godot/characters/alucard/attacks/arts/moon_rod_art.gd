## Weapon art row 7, Moon Rod five crescents (docs/attacks/art/weapon-art-alucard.md "Row 7", ctor 0x8256ce70, update 0x8256d3c0, end 0x8256eaa0, box 0x8256e528; WA-AL07). One object holds the chain of
## five crescents (the exe makes five objects). All start at the cast point; formation offsets (-16, 0), (-24, -16), (-24, 16), (-32, -32), (-32, 32) x f, start delays 0.2 / 0.1 / 0.1 / 0 / 0 s.
## State 0 wait; state 1 (0.5 s) v0 = 4 (formation - pos), a = -2 v0, scale t, spin 2 pi f, SE 0x1e; state 2 (0.5 s) hold, spin -> 17.453; at its end SE 7 and a = 500 toward the FIXED point
## cast + (192 f, 0); state 3 speed cap 500, scale 0.5 -> 1 over 1 s; state 4 (0.2 s) shrink + fade. Frame 60 of P_ARSW07 (additive), palette row 0..7 every 0.05 s, trail (0.2, 0.9, 0.05),
## sparkles every 0.2 s (p_com00 frame 0x23, 0x23 + rand % 3 in state 3, life 0.5 s) and a 12-sparkle end burst with SE 0x31. Box = square of half 25 x scale, re-hit every frame.
## Ends (state 3, CONFIRMED 0x8256e748 / 0x8256d3c0): a non-zero overlay byte (0x823c2230) at position + 35 x unit velocity (no wall-flag gate); once past the cast x and moving,
## the room here differs from the launch room (wall flag set) or from the room 40 px ahead (wall flag clear); 30 s. The wall flag clears once the grid tile at the probe is 0. WA-AL07b (pass 3): a crescent also ends on its first contact with an enemy body (+0x94: object `+8` bit 2; breakable enemy shots not, their object flags are unread) and on
## any guard region (+0x90), through `contacts` (ArtContact). Sparkles fade alpha 1 -> 0 over their 0.5 s life. Frees itself when its owner is removed.
class_name MoonRodArt extends AlucardCastObject

const FORM := [Vector2(-16, 0), Vector2(-24, -16), Vector2(-24, 16), Vector2(-32, -32), Vector2(-32, 32)]
const DELAY := [0.2, 0.1, 0.1, 0.0, 0.0]
const SPIN_HI := 17.453
const MAX_SPEED := 500.0
const LIFE := 30.0
const PROBE := 25.0          # 0x821f89c0: tile probe ahead

var terrain: StageHit = null
var cast := Vector2.ZERO
var launch := Vector2.ZERO
## Per crescent: pos, vel, acc, state (5 = gone), t, scale, ang (the exe sprite angle), row, row_t, spark_t, part, form, delay, wall, passed, room0, hit, first.
var moons: Array = []

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point)
	free_with_owner = true
	cast = cast_point
	launch = cast_point + Vector2(192.0 * dir, 0.0)
	for i in 5:
		var fo: Vector2 = FORM[i]
		moons.append({"pos": cast_point, "vel": Vector2.ZERO, "acc": Vector2.ZERO, "state": 0, "t": 0.0, "scale": 0.0, "ang": 0.0, "row": 0, "row_t": 0.0,
			"spark_t": 0.0, "part": null, "form": cast_point + Vector2(fo.x * dir, fo.y), "delay": float(DELAY[i]), "wall": true, "passed": false,
			"room0": 0, "hit": true, "first": false})

func _ready() -> void:
	for m in moons:
		var pt := WeaponArtPart.new()
		pt.blend = OpdLoader.BLEND_ADD
		if pt.play_frame(self, WeaponArtPart.AR, "arsw07", 60, dir):
			pt.pivot.visible = false
			pt.pivot.top_level = true
		m.part = pt

func _tile(p: Vector2) -> int:
	return terrain.type_at(floori(p.x / 16.0), floori(p.y / 16.0)) if terrain != null else 0

func _room(p: Vector2) -> int:
	return terrain.room_px(p) if terrain != null else 0

func _update(dt: float) -> void:
	var live := 0
	for m in moons:
		if m.state < 5:
			live += 1
			_step_moon(m, dt)
	if live == 0:
		finish()

func _sparkle(at: Vector2, frame: int, v := Vector2.ZERO) -> void:
	var s := ArtSparkle.new()
	s.setup_cast(dir, Callable(), at)
	s.frame = frame
	s.vel0 = v
	s.life = 0.5
	s.fade = true
	var w: Node = get_parent() if get_parent() != null else self
	w.add_child(s)

func _step_moon(m: Dictionary, dt: float) -> void:
	var pt: WeaponArtPart = m.part
	var f := float(dir)
	m.pos += m.vel * dt   # base 0x824823a0 moves first, the update accelerates after it
	m.t += dt
	match m.state:
		0:
			if m.t >= m.delay:
				m.vel = (m.form - m.pos) * 4.0
				m.acc = -2.0 * m.vel
				m.state = 1
				m.t = 0.0
				m.first = true
				if pt.pivot != null:
					pt.trail_on(self, 0.2, 0.9, 0.05, Color8(0, 0, 0xff), true)   # 0x8256d3c0
		1:
			if m.first:
				m.first = false
				Player.attack_se(self, 0x1e, m.pos)
			m.vel += m.acc * dt
			m.scale = m.t
			m.ang += f * TAU * dt
			if m.t >= 0.5:
				m.vel = Vector2.ZERO
				m.scale = 0.5
				m.state = 2
				m.t = 0.0
		2:
			var k := clampf(m.t * 2.0, 0.0, 1.0)
			m.ang += f * ((1.0 - k) * TAU + k * SPIN_HI) * dt
			if m.t >= 0.5:
				Player.attack_se(self, 7, m.pos)
				m.acc = (launch - m.pos).normalized() * 500.0
				m.state = 3
				m.t = 0.0
				m.room0 = _room(m.pos)
		3:
			m.vel += m.acc * dt
			if m.vel.length() > MAX_SPEED:
				m.vel = m.vel.normalized() * MAX_SPEED
			m.scale = lerpf(0.5, 1.0, clampf(m.t, 0.0, 1.0))
			m.ang += f * SPIN_HI * dt
			if (cast.x - m.pos.x) * f < 0.0:
				m.passed = true
			var probe := Vector2.ZERO
			if m.vel != Vector2.ZERO:
				probe = m.vel.normalized() * PROBE
			if m.wall and _tile(m.pos + probe) == 0:
				m.wall = false
			if _check_end(m, probe):
				_end_moon(m)
		4:
			var k := clampf(5.0 * m.t, 0.0, 1.0)
			m.scale = 1.0 - k
			m.ang += f * SPIN_HI * dt
			if m.t >= 0.2:
				m.scale = 0.0
				m.state = 5
				pt.trail_stop()
				pt.free_part()
				return
	if m.state >= 1 and m.state <= 3:
		if m.row_t < 0.05 - CLOCK_EPS:   # 0x8256dff4: counts up to 0.05 s, the update after that starts it at 0: 4 updates a row
			m.row_t += dt
		else:
			m.row_t = 0.0
			m.row = (m.row + 1) % 8
			pt.set_row(m.row)
		m.spark_t += dt
		while m.spark_t >= 0.2:
			m.spark_t -= 0.2
			var r: float = m.scale * 25.0 + 16.0
			_sparkle(m.pos + Vector2(randf_range(-r, r), randf_range(-r, r)), 0x23 + (randi() % 3 if m.state == 3 else 0))
	if pt.pivot != null:
		pt.pivot.visible = m.state >= 1 and m.state <= 4
		pt.pivot.global_position = m.pos
		pt.pivot.scale = Vector2.ONE * maxf(m.scale, 0.0)
		pt.pivot.rotation = -m.ang
		pt.pivot.modulate.a = (1.0 - clampf(5.0 * m.t, 0.0, 1.0)) if m.state == 4 else 1.0
		pt.trail_record()

func _check_end(m: Dictionary, probe: Vector2) -> bool:
	if age >= LIFE:
		return true
	if terrain != null and terrain.overlay_px(int((m.pos + probe).x), int((m.pos + probe).y)) != 0:
		return true   # AL-I-3 (0x8256e748): the overlay byte (0x823c2230) ends it, with no wall-flag gate
	if m.passed and m.vel != Vector2.ZERO:
		var here := _room(m.pos)
		var other: int = m.room0 if m.wall else _room(m.pos + m.vel.normalized() * 40.0)
		if here != other:
			return true
	return false

func _end_moon(m: Dictionary) -> void:
	m.state = 4
	m.t = 0.0
	m.vel = Vector2.ZERO
	for i in 12:
		var a := randf_range(0.0, PI / 2.0) + float(i / 3) * PI / 2.0
		var sp := randf_range(100.0, 200.0)
		_sparkle(m.pos, 0x23 + randi() % 3, Vector2(cos(a), sin(a)) * sp)
	Player.attack_se(self, 0x31, m.pos)

## +0x90 / +0x94 (`0x8256e9d8` / `0x8256e9f8`): a guard region or an enemy body touched by a crescent's box ends that crescent (states 1..3, hit on).
func contacts(atk: Object) -> void:
	for m in moons:
		if m.state >= 1 and m.state <= 3 and m.scale > 0.0:
			var h: float = m.scale * 25.0
			if ArtContact.touch(atk, [Rect2(m.pos - Vector2(h, h), Vector2(h, h) * 2.0)]) != ArtContact.NONE:
				_end_moon(m)

func hit_rects() -> Array:
	var out := []
	if dead:
		return out
	for m in moons:
		if m.state >= 1 and m.state <= 3 and m.scale > 0.0:
			var h: float = m.scale * 25.0
			out.append(Rect2(m.pos - Vector2(h, h), Vector2(h, h) * 2.0))
	return out

func finish() -> void:
	for m in moons:
		if m.part != null:
			m.part.trail_stop()
			m.part.free_part()
	super.finish()
