# Brauner's serpent sweeper (class 0x824a0160, vtable 0x821ea720, 0x864 bytes; Load 0x824a0350, Init 0x824a0400, update 0x824a0730, segments 0x824a1600, boxes
# 0x824a19a0, hit 0x824a1ba0, box free 0x824a0638). docs/enemies/brau.md Stage D3 / D4, CONFIRMED from the listing; made by BraunerPicture (0x8249f1b0).
# Parts: heads c8[0..2] = brau00 frames 0x9a / 0x9b / 0x9c (the serpent head and two neck pieces; no boxes), segments = brau00 frame 0x9d (24 x 24 sprite),
# one every 12 px of the run, left fixed in the world; only the segments hurt: 16 x 16 box centred on each (flags = enemy-owner 0x40000002 | 0x21000, power ATK).
# Sub 0 SE 0x141; 1 fade-in alpha 720 t, heads rotated to the direction; 2 run (speed += 20 per frame up to 500, necks lag at x 0.85 until head 1 is 120 / 200 px
# from the start, sparkle every 0.01 s, SE 0x138 when int(60 t) % 8 == 0) until the run distance; 3 `done` = 1 (the picture may spawn sweeper 1), speed x 0.8 per
# frame, heads fade 600 / s; 4 hold (100 s); 5 fade (heads 200 / s, segments 320 / s), removed after t2 > 2 s. Boxes are off in sub 5.
# Rule 9 (D11): NOT breakable (no flag bit 3); the exe's hit callback 0x824a1ba0 pops a struck segment only for a player-owned picture, never for Brauner: not built.
class_name BraunerSweeper extends Node2D

const BRAU := "res://assets/enemies/brau00"
const FLAGS := 0x40021002        # 0x40000002 (base enemy-owner) | 0x21000 (0x20000 strong + 0x1000 dark element)
const SEG_MAX := 60

var start := Vector2.ZERO        # +0x80c
var dir := Vector2.DOWN          # +0x844
var run := 300.0                 # +0x85c
var atk := 0.0                   # +0x110
var flags := FLAGS
var harmful := true
var dead := false
var done := false                # +0x860: the run is finished
var sub := 0                     # +0x7f4
var t := 0.0                     # +0x824
var t2 := 0.0                    # +0x828
var tick := 0.0                  # +0x82c
var speed := 0.0                 # +0x834
var count := 0                   # +0x840
var vel := Vector2.ZERO
var head_a := 0.0                # head colour channel (a, a, a, a) 0..255
var segs: Array = []             # {pos, spr}
var h2 := Vector2.ZERO           # +0x814 head 2
var h3 := Vector2.ZERO           # +0x81c head 3
var rng := RandomNumberGenerator.new()
var _heads: Array = []
var _data: Dictionary = {}
var _mat: ShaderMaterial = null
var _fade_seg := 255.0

func _ready() -> void:
	position = start
	h2 = start
	h3 = start
	_data = JSON.parse_string(FileAccess.get_file_as_string(BRAU + "/object.json"))
	_mat = OpdLoader.make_material(BRAU)
	var frames := [0x9a, 0x9b, 0x9c]
	for i in 3:
		var sp := _frame_sprite(frames[i])
		sp.visible = false
		sp.z_index = DrawOrder.FRONT + 8 - i   # depth + 65.536 x {5, 4, 3}: the head on top
		add_child(sp)
		_heads.append(sp)

func _frame_sprite(frame: int) -> Sprite2D:
	var fr = _data.frames[frame]
	var sp := Sprite2D.new()
	sp.texture = load(BRAU + "/" + fr.png)
	sp.material = _mat
	sp.centered = false
	sp.offset = Vector2(float(fr.ox), float(fr.oy))
	return sp

func hit_rects() -> Array:
	var out := []
	if dead or sub == 5 or not harmful:
		return out
	for s in segs:
		out.append(Rect2(s.pos - Vector2(8.0, 8.0), Vector2(16.0, 16.0)))   # 0x821f8980 = 8 on all four lanes
	return out

func fade() -> void:   # picture: both sweepers -> sub 5
	if sub != 5:
		sub = 5
		t2 = 0.0

func _col(a: float) -> Color:
	var v := clampf(a, 0.0, 255.0) / 255.0
	return Color(v, v, v, v)

func _heads_colour(a: float) -> void:
	head_a = a
	for h in _heads:
		h.modulate = _col(a)

func _dist() -> float:
	return position.distance_to(start)

func _physics_process(dt: float) -> void:
	var f := dt * 60.0   # per-frame steps of the exe (60 Hz)
	match sub:
		0:
			SePlayer.enemy_play(self, 0x141, position)
			_heads_colour(0.0)
			sub = 1
		1:
			var rot := atan2(dir.y, dir.x)   # exe: -atan2 (y-up rotation); Godot rotation runs the other way
			for h in _heads:
				h.rotation = rot
				h.visible = true
			var a := 720.0 * t
			if a >= 255.0:
				_heads_colour(255.0)
				sub = 2
			else:
				_heads_colour(a)
			t += dt
		2:
			speed = minf(speed + 20.0 * f, 500.0)
			vel = dir * speed
			tick += dt
			if tick >= 0.01:
				tick -= 0.01
				_sparkle()
				if int(60.0 * t) % 8 == 0:
					SePlayer.enemy_play(self, 0x138, position)
			var d := _dist()
			h2 += dir * speed * (0.85 if d < 120.0 else 1.0) * dt
			h3 += dir * speed * (0.85 if d < 200.0 else 1.0) * dt
			count = mini(int(d * 0.0833333358168602), SEG_MAX)   # 0x821df750 = 1 / 12
			t += dt
			if d >= run:
				t = 0.0
				sub = 3
		3:
			done = true
			speed *= pow(0.8, f)
			vel = dir * speed
			var a3 := 255.0 - 600.0 * t
			if a3 <= 0.0:
				_heads_colour(0.0)
				t = 0.0
				sub = 4
			else:
				_heads_colour(a3)
				t += dt
		4:
			vel = Vector2.ZERO
			t += dt
			if t > 100.0:
				sub = 5
				t2 = 0.0
		5:
			vel = Vector2.ZERO
			if head_a > 0.0:
				_heads_colour(head_a - 200.0 * dt)
				if head_a <= 0.0:
					for h in _heads:
						h.visible = false
			t2 += dt
			_fade_seg = 255.0 - 320.0 * t2
			if t2 > 2.0:
				dead = true
				harmful = false
				queue_free()
				return
	position += vel * dt
	_segments()
	_place()

func _sparkle() -> void:
	var par := get_parent()
	if par == null:
		return
	par.add_child(BraunerSparkle.make(position, vel, rng))

func _segments() -> void:   # 0x824a1600 for i < count: state 0 builds the frame part (placed at the head's current position, left in the world)
	while segs.size() < count:
		var sp := _frame_sprite(0x9d + rng.randi_range(0, 0))   # 0x9d + rand(0, 1): rand excludes the upper bound
		sp.rotation = rng.randf_range(0.0, PI)                     # frand(0, pi) (0x828ff124)
		sp.z_index = DrawOrder.FRONT + 1
		add_child(sp)
		segs.append({"pos": position, "spr": sp})
	if sub == 5:
		var c := _col(_fade_seg)
		for s in segs:
			s.spr.modulate = c
			s.spr.visible = _fade_seg > 0.0

func _place() -> void:   # offsets = world point - sweeper position
	_heads[0].position = Vector2.ZERO
	_heads[1].position = h2 - position
	_heads[2].position = h3 - position
	for s in segs:
		s.spr.position = s.pos - position
