# Brauner's wall painting: draw parts +0xf8[1..3] (Load 0x82268c80: `0x82242c88(this, 1 / 0 / 2)` = frames of p_okunoe.opd, loaded into +0x34 just before),
# drawn by the Draw 0x82269628 with `0x823d2648(sprite, frame, x, y, ...)` and moved by 0x82271420 every Think. CONFIRMED from the decompile + PE floats:
# - position (3568, 544) (`0x8291f514` = 480 x 0.5 + 3328, `0x8291f518` = 160 x 0.5 + 464) + the part offset; parts 1 / 2 bob (0, 5 sin(1.5 t)), t = +0xf548 (+= dt
#   every Think; 0x82755380 = sin, 0x821c67c8 = 1.5, 0x821d8700 = 5).
# - part 1 = okunoe frame 1 (the empty picture frame, depth 0x8291f53c = 10131), part 2 = okunoe frame 0 (the gallery panorama, depth 10000) with its texture and
#   its quad cropped to u 0.22 .. 0.78 (`_UNK_821e0230` / `0x821dd6ac`), part 3 = okunoe frame +0xf554 + 1 (the red stroke pattern of the painted variant:
#   frame 2 = X, 3 = triangle, 4 = line; depth 10065.5) at offset (dx, bob), dx = (target x +0xf558 - 3568) x 128 / 480 (`0x821c0708` / `0x828f6084`); its window
#   u0 .. u1 = 0 .. 1 - 2 s (s = dx / 128 >= 0) or -2 s .. 1 (s < 0), mirrored when the body part is flipped, the quad trimmed by the same fractions.
# - part 3 colour cycle (+0xf550): 0 alpha 0 until +0xf554 != 0 -> frame set, shown; 1 alpha += 400 dt (0x821eb7e0) to 255; 2 hold 4.0 s (0x821c070c);
#   3 alpha -= 400 dt to 0 -> +0xf554 = 0, state 0.
# - the whole draw is skipped until +0xf491 (set when the boss stood on the floor in state 0).
class_name BraunerWall extends Node2D

const DIR := "res://assets/enemies/okunoe"
const POS := Vector2(3568.0, 544.0)

var frame_spr := Sprite2D.new()     # +0xf8[1]
var pano := Sprite2D.new()          # +0xf8[2]
var strokes := Sprite2D.new()       # +0xf8[3]
var t := 0.0                        # +0xf548
var pattern := 0                    # +0xf554 (variant + 1, 0 = none)
var cycle := 0                      # +0xf550
var hold := 0.0                     # +0xf54c
var alpha := 0.0
var target_x := 3568.0              # +0xf558
var flipped := false
var _data: Dictionary = {}

func _ready() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var mat := OpdLoader.make_material(DIR)
	for s in [pano, strokes, frame_spr]:
		s.material = mat
		s.centered = false
		add_child(s)
	pano.z_index = DrawOrder.ENEMY - 4
	strokes.z_index = DrawOrder.ENEMY - 3
	frame_spr.z_index = DrawOrder.ENEMY - 2
	for s in [pano, strokes, frame_spr]:
		s.z_as_relative = false
	_use(frame_spr, 1)
	_use(pano, 0)
	var f0 = _data.frames[0]
	pano.region_enabled = true
	pano.region_rect = Rect2(0.22 * float(f0.w), 0.0, 0.56 * float(f0.w), float(f0.h))
	pano.offset = Vector2(float(f0.ox) + 0.22 * float(f0.w), float(f0.oy))
	_use(strokes, 1)
	strokes.modulate.a = 0.0
	strokes.visible = false

func _use(s: Sprite2D, frame: int) -> void:
	var f = _data.frames[frame]
	s.texture = load(DIR + "/" + f.png)
	s.offset = Vector2(f.ox, f.oy)
	s.region_enabled = false

func step(dt: float) -> void:   # 0x82271420 (called from the boss Think)
	t += dt
	if get_parent() is Node2D:   # fixed in the world at POS (child of the boss for its lifetime)
		position = POS - (get_parent() as Node2D).position
	var bob := sin(t * 1.5) * 5.0
	frame_spr.position = Vector2(0.0, bob)
	pano.position = Vector2(0.0, bob)
	var dx := (target_x - POS.x) * (128.0 / 480.0)
	strokes.position = Vector2(dx, bob)
	_window(dx / 128.0)
	match cycle:
		0:
			alpha = 0.0
			strokes.visible = false
			if pattern != 0:
				cycle = 1
				_use(strokes, pattern + 1)
				strokes.visible = true
				_window(dx / 128.0)
		1:
			hold = 0.0
			alpha = float(int(alpha + dt * 400.0))   # the alpha byte: whole steps
			if alpha >= 255.0:
				alpha = 255.0
				cycle = 2
		2:
			hold += dt
			if hold > 4.0:
				cycle = 3
				hold = 0.0
		3:
			hold = 0.0
			alpha = float(int(alpha - dt * 400.0))
			if alpha <= 0.0:
				alpha = 0.0
				cycle = 0
				pattern = 0
				strokes.visible = false
	strokes.modulate.a = alpha / 255.0

func _window(s: float) -> void:   # 0x82269628 part 3: u window and the trimmed quad
	if strokes.texture == null:
		return
	var w := float(strokes.texture.get_width())
	var h := float(strokes.texture.get_height())
	var u0 := 0.0
	var u1 := 1.0
	if s >= 0.0:
		u1 = 1.0 - s * 2.0
	else:
		u0 = -s * 2.0
	u0 = clampf(u0, 0.0, 1.0)
	u1 = clampf(u1, u0, 1.0)
	var tu0 := u0
	var tu1 := u1
	if flipped:
		tu0 = 1.0 - u1
		tu1 = 1.0 - u0
	strokes.region_enabled = true
	strokes.region_rect = Rect2(tu0 * w, 0.0, (tu1 - tu0) * w, h)
	strokes.flip_h = flipped
	var f = _data.frames[clampi(pattern + 1, 0, _data.frames.size() - 1)]
	strokes.offset = Vector2(float(f.ox) + u0 * w, float(f.oy))
