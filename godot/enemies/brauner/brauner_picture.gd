# Brauner's picture object (class 0x8249f1b0, vtable 0x821ea680, 0x190 bytes; update 0x8249f430 = vt+0x64 spawns, 0x8249fde8 = vt+0x68 phases; setters vt+0x94 pos,
# vt+0x98 side `+0x180`, vt+0x9c variant `+0x17c`). docs/enemies/brau.md Stage D2, CONFIRMED from the listing. Made once in Load (0x82268c80), lives with the boss;
# no sprite parts and no boxes of its own (the paint frame 0x92 + variant is Brauner's own part): it only spawns the two serpent sweepers (BraunerSweeper).
# Brauner's aux update: paint state 3 sub 0 -> `reset` (+0x171) + variant + power + position (target x clamped to 3264.85 .. 3712.15, Brauner's y) + side;
# sub 2 when the stroke anim has ended -> `fire` (+0x170); state 7 sub 0 -> `reset`.
# Phases (every update): reset -> both sweepers sub 5 (fade), fire = 0, phase 0. While fire: phase 0 (sweeper 0 exists) -> 1; phase 1 when sweeper 0's `done`
# (+0x860) -> 2, timer 0; phase 2 (sweeper 1 exists) -> 3; phase 3 timer += dt, after 30 s both fade, handles cleared, fire = 0, phase 0.
# Spawns (while fire): phase 0 without sweeper 0 -> sweeper 0; phase 2 without sweeper 1 -> sweeper 1 (power copied).
# Rule 9 (D11): the picture has bit 3 in its ctor flags but no boxes and no parts: nothing to hit.
class_name BraunerPicture extends Node2D

const A0 := 0.6108652551968893   # 0x821dff90, a double (lfd): 35 degrees down, across the picture
const A1 := 2.7925268809000654   # 0x821dff98, a double: 160 degrees, 20 below the horizontal the other way
const HOLD := 30.0      # 0x821bfa84

var variant := 0        # +0x17c
var side := -1          # +0x180: +1 when the body part is flipped, else -1
var power := 0.0        # +0x110
var fire := false       # +0x170
var reset := false      # +0x171
var phase := 0          # +0x164
var timer := 0.0        # +0x174
var latched := false    # +0x18c
var sw0: BraunerSweeper = null   # +0x184
var sw1: BraunerSweeper = null   # +0x188
var spawn: Callable = Callable()   # adds a sweeper to the stage (and the damage list); unset = next to the picture

func configure(p_variant: int, p_power: float, p_pos: Vector2, p_side: int) -> void:   # vt+0x9c / +0x110 / vt+0x94 / vt+0x98
	variant = p_variant
	power = p_power
	position = p_pos
	side = p_side

func _make(start: Vector2, d: Vector2, run: float) -> BraunerSweeper:
	var s := BraunerSweeper.new()
	s.start = start
	s.dir = d
	s.run = run
	s.atk = power
	if spawn.is_valid():
		spawn.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)
	else:
		add_child(s)
	return s

func _spawn0() -> BraunerSweeper:   # table of D2: sweeper 0 per variant
	var p := position
	var s := float(side)
	match variant:
		0: return _make(Vector2(p.x - 130.0 * s, p.y - 170.0), Vector2(s * cos(A0), sin(A0)), 300.0)
		1: return _make(Vector2(p.x + 130.0 * s, p.y - 170.0), Vector2(s * cos(A1), sin(A1)), 260.0)
		_: return _make(Vector2(p.x - 140.0 * s, p.y - 140.0), Vector2(s, 0.0), 260.0)

func _spawn1() -> BraunerSweeper:   # sweeper 1 per variant (mirrored side)
	var p := position
	var s := float(side)
	match variant:
		0: return _make(Vector2(p.x + 130.0 * s, p.y - 170.0), Vector2(-s * cos(A0), sin(A0)), 300.0)
		1: return _make(Vector2(p.x - 130.0 * s, p.y - 80.0), Vector2(-s * cos(A1), sin(A1)), 260.0)
		_: return _make(Vector2(p.x + 140.0 * s, p.y - 20.0), Vector2(-s, 0.0), 260.0)

func _alive(n) -> bool:   # untyped: the handle may point at a freed sweeper
	return n != null and is_instance_valid(n) and not n.dead

func _fade_both() -> void:
	for n in [sw0, sw1]:
		if _alive(n):
			n.fade()

func _exit_tree() -> void:   # the trails die with the boss (owner removed)
	for n in [sw0, sw1]:
		if n != null and is_instance_valid(n):
			n.queue_free()

func _physics_process(dt: float) -> void:
	if fire:   # 0x8249f430: spawns while the fire flag is set
		if phase == 0 and not _alive(sw0):
			sw0 = _spawn0()
		elif phase == 2 and not _alive(sw1):
			sw1 = _spawn1()
	if reset:   # 0x8249fde8
		_fade_both()
		fire = false
		phase = 0
		reset = false
	latched = _alive(sw0) and sw0.done   # +0x18c copies sweeper 0's +0x860 (0 once the handle is gone)
	if not fire:
		return
	match phase:
		0:
			if _alive(sw0):
				phase = 1
		1:
			if latched:
				phase = 2
				timer = 0.0
		2:
			if _alive(sw1):
				phase = 3
		3:
			timer += dt
			if timer > HOLD:
				_fade_both()
				sw0 = null
				sw1 = null
				fire = false
				phase = 0
				latched = false
