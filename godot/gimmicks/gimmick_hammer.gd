# hammer (vtable 0x821e7e58, create 0x823b90c8, Init 0x823b9348, Update 0x823b9668, message 0x823bbcf8), docs/gimmicks/hammer.md. Exe 0.0.2.4, CONFIRMED unless tagged.
# Giant pendulum hammer of the Menace arena (00_02). Parent = the lever (0x20a byte != 0 = pull), child = the attackSwitch gear (0x209 = one hit).
# States: 0 load, 1 ready (raised, A0 = -pi/2), 2 release 0.2 s, 3 swing (angular speed += -2.5 sin a dt) to A1 = 1.0996, 4 rebound 0.4 s, 5 settle 0.2 s,
# 6 down (waits for a gear hit), 7 crank one step R / p0 in 1.0 s, 8 reset done (0x20c to the lever) -> 1. p0 = gear hits per reset (127 Normal / 255 Hard).
# Regions: strike quad (state 3 only, enemy-side attack, power 100 percent, re-hit 1 s) and head quad (always, players, 30 % max HP, re-hit 1 s, flags 0x30081).
# Pass 2 (hammer.md "RE pass 2", fix list 6-11): frame world = pivot + (lx cos a + ly sin a, -lx sin a + ly cos a) (= Godot rotated(-a); rest: heavy end left, spike right),
# exact corners: strike (272, 864)..(320, 976), spike (-16, -272)..(23, -208); draw = the 8 items of 0x823b9ce0 from hummer00 (layer 2 depth 20000, submission order = draw order,
# INFERRED: std::sort is not stable); gear spins 5.655 / 2.513 / -3.770 rad/s while cranking (clock <= 0.8); the lever is locked (0x20b / 0x20c) from the release to the reset.
# Latch slide k (+0x100): 1 - 5 t in the release (0 at its end), 5 t in the settle (state 5), then 1 (0x823b9910).
# Menace takes the strike through EnemyMenace.hammer_hit(head, part) on a weak-region overlap (part 0 = face = head).
class_name GimmickHammer extends Node2D
const A0 := -1.5707963          # 0x82923fdc
const A1 := 1.0995574           # 0.7 x pi/2, 0x82923fe0
const R := A1 - A0              # 0x82923fe4
const SE_LATCH := 0x120
const SE_SWING := 0x121
const SE_HIT := 0x11e
const SE_HOOK := 0x11f
const SE_GEAR := 0xf7
const LATCH_AT := Vector2(1648, 480)
const GEAR_OFF := Vector2(528.95, -55.0)   # (x + 288.39 + 240.496 + 0.06, y + 166.5 - 201.5 - 20)
const STRIKE_LOCAL := Rect2(272, 864, 48, 112)   # (272, 864) (272, 976) (320, 976) (320, 864): the ribcage drum at the heavy end (pass 2)
const SPIKE_LOCAL := Rect2(-16, -272, 39, 64)    # (-16, -272) (-16, -208) (23, -208) (23, -272): the spiked tip above the pivot (pass 2; was "head")
const DIR := "res://assets/gimmicks/hammer"
const P1 := Vector2(288.39, 166.5)               # 333 px from the pivot, 30 deg below the horizontal (0x82923fe8 / 0x82923fec)
const P2 := Vector2(528.886, -35.0)              # P1 + (240.496, -201.5)
const LEVER_KEY := Vector2(1540, 432)            # the lever switch 1 (hard-coded in the draw)
const SPIN_GOLD := 5.655                         # +0x110: 2 pi x 0.9
const SPIN_DARK_A := 2.513                       # +0x114: 2 pi x 0.4
const SPIN_DARK_B := -3.770                      # +0x118: 2 pi x -0.6
const REHIT := 1.0

signal lever_message(code: int)   # 0x20b / 0x20c to the parent lever
var lever: Node = null
var steps_total := 1             # +0xf4 = p0 (0 -> 1)
var state := 0
var clock := 0.0
var angle := A0
var speed := 0.0
var trigger := false             # +0x104
var hits := 0                    # +0x108
var done := 0                    # +0x10c
var strike_on := false           # +0x130
var enemies_fn: Callable = Callable()   # () -> Array of enemies (the stage's all_enemies)
var harmful := true
var dead := false
var atk := 30.0                  # head quad: percent attack power 30
var flags := 0x30081
var player_rehit := REHIT   # 0x823b965c
var strike_hit := {}             # enemy -> re-hit time left
var knock_strong := true
var gear_gold := 0.0             # +0x110
var gear_dark_a := 0.0           # +0x114
var gear_dark_b := 0.0           # +0x118
var latch_k := 1.0               # +0x100
var tex: Texture2D = null

static func add_to(so: Node, o: Dictionary) -> GimmickHammer:
	var h := GimmickHammer.new()
	h.position = Vector2(int(o.x), int(o.y))
	h.steps_total = int(o.params[0]) if o.params.size() > 0 and int(o.params[0]) > 0 else 1
	h.z_index = DrawOrder.layer_depth(2, 20000.0)   # layer 2, depth 20000
	if ResourceLoader.exists(DIR + "/hummer00.png"):
		h.tex = load(DIR + "/hummer00.png")
	if so.has_method("all_enemies"):
		h.enemies_fn = Callable(so, "all_enemies")
	so.add_child(h)
	if "bones" in so:
		so.bones.append(h)
	return h

# ---- messages ----
func message(on = null) -> void:   # 0x20a(byte) from the lever
	if on != null and bool(on):
		trigger = true

func hit_gear() -> void:   # 0x209 from the attackSwitch: one hit pending at most
	if hits == done:
		hits += 1

# ---- geometry (0x823bbd48): world = pivot + (lx cos a + ly sin a, -lx sin a + ly cos a) = pivot + local.rotated(-a)
func _quad(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for i in 4:
		pts[i] = position + pts[i].rotated(-angle)
	return pts

func spike_quad() -> PackedVector2Array:
	return _quad(SPIKE_LOCAL)

func strike_quad() -> PackedVector2Array:
	return _quad(STRIKE_LOCAL)

func _centre(q: PackedVector2Array) -> Vector2:
	return (q[0] + q[2]) * 0.5

static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

func hit_rects() -> Array:
	return []   # exact polygon test below

func hits_rect(r: Rect2) -> bool:   # spike quad vs a player rect
	if state == 0:
		return false
	return not Geometry2D.intersect_polygons(spike_quad(), _rect_poly(r)).is_empty()

# ---- tick ----
func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
	queue_redraw()

static func _tri(k: float) -> float:
	return k if k <= 0.5 else 1.0 - k

func step(dt: float) -> void:   # 0x823b9668
	for e in strike_hit.keys():
		strike_hit[e] = float(strike_hit[e]) - dt
	match state:
		0:
			state = 1
		1:
			if trigger:
				lever_message.emit(0x20b)
				if lever != null and lever.has_method("lock"):
					lever.lock()   # 0x20b: the lever is locked (no prompt, no pull) until the full reset
				clock = 0.0
				trigger = false
				hits = 0
				done = 0
				SePlayer.play(SE_LATCH, LATCH_AT)
				state = 2
		2:
			clock += dt
			latch_k = 1.0 - 5.0 * clock
			if 5.0 * clock >= 1.0:
				latch_k = 0.0
				speed = 0.0
				clock = 0.0
				strike_on = true
				strike_hit.clear()
				SePlayer.play(SE_SWING, _centre(strike_quad()))
				state = 3
		3:
			speed += -2.5 * sin(angle) * dt
			angle += speed * dt
			_strike()
			if angle > A1:
				angle = A1
				clock = 0.0
				strike_on = false
				SePlayer.play(SE_HIT, _centre(strike_quad()))
				state = 4
		4:
			clock += dt
			var k := 2.5 * clock
			angle = A1 - _tri(k) * 0.05236
			if k >= 1.0:
				angle = A1
				clock = 0.0
				SePlayer.play(SE_HOOK, position)
				state = 5
		5:
			clock += dt
			latch_k = 5.0 * clock   # the latch slides back
			if 5.0 * clock >= 1.0:
				latch_k = 1.0
				clock = 0.0
				state = 6
		6:
			if hits != done:
				done += 1
				clock = 0.0
				SePlayer.play(SE_GEAR, position + GEAR_OFF)
				state = 7
		7:
			clock += dt
			var step_a := R / float(steps_total)
			var from := A1 - float(done - 1) * step_a
			if clock <= 0.8:
				angle = from - 1.25 * clock * step_a
				gear_gold = fposmod(gear_gold + SPIN_GOLD * dt, TAU)   # the gears spin while cranking
				gear_dark_a = fposmod(gear_dark_a + SPIN_DARK_A * dt, TAU)
				gear_dark_b = fposmod(gear_dark_b + SPIN_DARK_B * dt, TAU)
			elif clock < 1.0:
				angle = from - step_a - _tri(5.0 * (clock - 0.8)) * 2.0 * 0.015
			if clock >= 1.0:
				if done < steps_total:
					angle = from - step_a
					clock = 0.0
					SePlayer.play(SE_LATCH, position)
					state = 6
				else:
					lever_message_byte0()
					angle = A0
					clock = 0.0
					SePlayer.play(SE_HOOK, position)
					state = 8
		8:
			lever_message.emit(0x20c)
			if lever != null and lever.has_method("unlock"):
				lever.unlock()
			clock = 0.0
			state = 1

func lever_message_byte0() -> void:   # 0x20a byte 0: flips the lever back
	if lever != null and lever.has_method("message"):
		lever.message(false)

# The strike quad is an attack of the player side (flags 0x80030044) at enemy-side targets: Menace's weak regions (hammer.md, last.md states 0x12 / 0x13).
func _strike() -> void:
	if not enemies_fn.is_valid():
		return
	var q := strike_quad()
	for e in enemies_fn.call():
		if not is_instance_valid(e) or not e.has_method("hammer_hit") or float(strike_hit.get(e, 0.0)) > 0.0:
			continue
		var boxes: Array = e.hurt_boxes()
		for i in mini(3, boxes.size()):
			var b = boxes[i]
			var rect: Rect2 = b if b is Rect2 else b.bounds()
			if not Geometry2D.intersect_polygons(q, _rect_poly(rect)).is_empty():
				e.hammer_hit(i == 0, i)
				strike_hit[e] = REHIT
				break

func _item(src: Rect2, centre: Vector2, rot: float) -> void:   # a centred quad of hummer00 rotated by rot (Godot rotation), centre relative to the pivot
	draw_set_transform(centre, rot, Vector2.ONE)
	draw_texture_rect_region(tex, Rect2(-src.size * 0.5, src.size), src)

func _draw() -> void:   # Draw 0x823b9ce0: 8 items, submission order = draw order (INFERRED); render y up -> Godot rotation = -angle for "+angle"
	if tex == null:
		return
	var a := angle
	_item(Rect2(464, 352, 320, 320), P2, -(1.2 * a + 0.13308))        # 1 ring gear
	_item(Rect2(464, 0, 352, 352), P1, a + 0.06545)                    # 2 big gear (-angle - half a tooth)
	_item(Rect2(464, 0, 352, 352), Vector2.ZERO, -a)                   # 3 hub gear
	_item(Rect2(560, 688, 64, 64), P2 + Vector2(-20, 5), -gear_dark_a) # 4 small dark gear
	_item(Rect2(560, 688, 64, 64), P2 + Vector2(10, -20), -gear_dark_b)  # 5 small dark gear
	_item(Rect2(464, 688, 96, 96), P2 + Vector2(24, 8), -gear_gold)    # 6 gold gear
	var k := to_local(LEVER_KEY)   # 7 lever key (hard-coded world point), unrotated: the shaft and the sliding latch head
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_texture_rect_region(tex, Rect2(k, Vector2(160, 16)), Rect2(624, 736, 160, 16))
	draw_texture_rect_region(tex, Rect2(k + Vector2(108.0 + 16.0 * latch_k, -48.0), Vector2(32, 64)), Rect2(752, 688, 32, 48))
	draw_set_transform(Vector2.ZERO, -a, Vector2.ONE)                  # 8 arm (spine): x -144..320, y -336..1024 about the pivot
	draw_texture_rect_region(tex, Rect2(-144, -336, 464, 1360), Rect2(0, 0, 464, 1360))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
