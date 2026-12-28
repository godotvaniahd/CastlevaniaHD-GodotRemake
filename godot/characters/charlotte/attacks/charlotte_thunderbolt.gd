## Charlotte's Thunderbolt (learningset local 13, global 1874). Rebuilt 2026-11-18 from the exe read (docs/attacks/spell/thunderbolt.md "Exe read", TB-1..TB-5;
## object 0x824fd480, init 0x824fd7c0, update 0x824fd988, echoes 0x824fdfd0, contact 0x824fe418; wrapper 0x8248c930: cast point + (35 d, -5)).
## States: setup (frames 1 and 2 run the setup block twice: anim 0 restarted, SE 0x81 each), appear (anim 0 until it ends and > 0.1 s), flight (speed 100 minus
## 100 / (2 dur) per s, dur = 0.5 + 0.1 type, SE 0x7f every 10 frames), end (anim 2, speed x 30 dt per frame, alpha 204 - 960 t, removed after anim 2's 13 ticks and > 0.1 s, TB-1b). Two additive ram05 parts (the second at scale 1.1, alpha 204), up to 6 halo echoes, box 44 x 44 while the ball shows
## frames 7..14 or an echo is visible (also in the end state, TB-4b CONFIRMED). Pierces enemies; a breakable enemy shot ends it (vx x -0.5); tiles never.
class_name CharlotteThunderbolt extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/ram/ram05"
const OFFSET := Vector2(35.0, -5.0)
const SPEED := 100.0               # 0x821c4464
const DUR := 0.5                   # +0x3cc at type 0
const DUR_PER_TYPE := 0.1          # 0x821037d8
const END_FRAMES := 13             # TB-1b: anim 2 plays 13 ticks (CONFIRMED 2026-11-19; was MEASURED 5)
const BOX := Rect2(-22, -22, 44, 44)
const SE_START := 0x81
const SE_LOOP := 0x7f
const ALPHA := 204.0
const BALL_LOOP := 19.0 / 59.94    # one loop of anim 1; the flight also waits for two of them (+0x3ac > 1, 0x824fdcc0)
const ALPHA_RATE := 960.0
const ECHOES := 6
const ECHO_FRAMES := 16
const APPEAR_MIN := 0.1

var state := 0                     # 0 setup (2 frames), 1 appear (anim 0), 3 fly (anim 1), 4 end (anim 2)
var t := 0.0
var dur := DUR
var speed := SPEED
var vx := 0.0
var frames := 0
var parts: Array = []
var echoes: Array = []
var counter := 0
var se_count := 0
var alpha := ALPHA
var mv := 1                        # travel sign (reversed by a breakable shot)

static func make(facing: int, dmg: float, cast_point: Vector2, type: int) -> CharlotteThunderbolt:
	var b := CharlotteThunderbolt.new()
	b.dir = -1 if facing < 0 else 1
	b.mv = b.dir
	b.power = dmg
	b.dur = DUR + DUR_PER_TYPE * type
	b.position = cast_point + Vector2(OFFSET.x * b.dir, OFFSET.y)
	b.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	return b

func _ready() -> void:
	_set_anim(0)
	for i in ECHOES:
		var s := Sprite2D.new()
		s.centered = true
		s.visible = false
		s.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
		add_child(s)
		echoes.append({"spr": s, "running": false, "n": 0, "fr": 7})

func _set_anim(n: int) -> void:
	for p in parts:
		p.spr.queue_free()
	parts = []
	for k in 2:
		var p := make_part(SPR, n, n == 1)
		p.spr.flip_h = dir < 0
		p.spr.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
		p.spr.modulate.a = alpha / 255.0
		if k == 1:
			p.spr.scale = Vector2.ONE * 1.1
		parts.append(p)

func _frame() -> int:
	return int(parts[0].cur) if not parts.is_empty() else -1

func _echo_visible() -> bool:
	for e in echoes:
		if e.running and e.spr.visible:
			return true
	return false

func hit_rects() -> Array:
	if dead or not harmful or state < 3:
		return []
	var f := _frame()
	if (f >= 7 and f <= 14) or _echo_visible():
		return [Rect2(position + BOX.position, BOX.size)]
	return []

## TB-5: only a breakable enemy shot ends it (vx x -0.5, then the end state); enemies are pierced, tiles never end it.
func on_hit(e: Node2D) -> void:
	if state == 3 and e != null and e.has_method("take_player_hit") and not e.has_method("receive_hit"):
		speed *= 0.5   # velocity.x x -0.5
		mv = -mv
		_begin_end()

func _begin_end() -> void:
	state = 4
	t = 0.0
	frames = 0
	_set_anim(2)

func _start_echo(e: Dictionary) -> void:
	var f := _frame()
	e.fr = f if f >= 7 and f <= 14 else 7
	e.running = true
	e.n = 0
	var fr = parts[0].frames[e.fr]
	var spr: Sprite2D = e.spr
	spr.texture = OpdLoader.held(SPR + "/" + fr.png) if fr.png != null else null
	spr.flip_h = dir < 0
	spr.offset = Vector2.ZERO
	var cx := float(fr.ox) + float(fr.w) * 0.5
	spr.position = Vector2(-cx if dir < 0 else cx, float(fr.oy) + float(fr.h) * 0.5)   # centred on the ball
	spr.scale = Vector2.ONE
	spr.visible = true

func _step_echoes() -> void:
	for e in echoes:
		if not e.running:
			continue
		e.n += 1
		var sc := 1.0 + 0.0666 * float(e.n)
		var a := maxf(0.0, 127.5 - 478.2 * float(e.n) / 60.0) / 255.0
		var spr: Sprite2D = e.spr
		spr.scale = Vector2(sc, sc)
		spr.modulate.a = a
		if a <= 0.0:
			e.running = false
			spr.visible = false

func step(dt: float) -> void:
	frames += 1
	t += dt
	for p in parts:
		tick_part(p, dt)
	match state:
		0:
			# frames 1 and 2: the setup block twice (anim 0 restarted, SE 0x81 each frame)
			Player.attack_se(self, SE_START, position)
			se_count += 1
			for p in parts:
				p.t = 0.0
			if frames >= 2:
				state = 1
				t = 0.0
		1:
			if t >= 18.0 / 60.0 and t > APPEAR_MIN:   # anim 0 ends (2+2+2+3+3+3+3 ticks)
				state = 3
				t = 0.0
				frames = 0
				_set_anim(1)
		3:
			vx = speed * mv
			position.x += vx * dt
			speed = maxf(speed - SPEED / (2.0 * dur) * dt, 0.0)
			if frames % 10 == 0:
				Player.attack_se(self, SE_LOOP, position)
			counter += 1
			for i in ECHOES:
				var e: Dictionary = echoes[i]
				if not e.running and 4 * i <= counter:
					_start_echo(e)
			if counter >= 20:
				counter = 0
			if t > dur and t >= 2.0 * BALL_LOOP:
				_begin_end()
		4:
			vx = speed * mv
			position.x += vx * dt
			speed *= 30.0 * dt
			alpha = maxf(0.0, ALPHA - ALPHA_RATE * t)
			for p in parts:
				p.spr.modulate.a = alpha / 255.0
			if frames >= END_FRAMES and t > APPEAR_MIN:
				dead = true
	_step_echoes()
	if dead:
		for e in echoes:
			e.spr.visible = false
