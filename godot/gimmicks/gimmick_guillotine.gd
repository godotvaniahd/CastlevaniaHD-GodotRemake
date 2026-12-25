# guillotine (vtable 0x821e7158, create 0x823a07e8, Init 0x823a0a20, Update 0x823a0d68, region slot 0x823a0c20, pose 0x823a1690), docs/gimmicks/guillotine.md. Exe 0.0.2.4.
# CONFIRMED: Init words p0..p4: pivot x, y (p0 == 0 -> snapCeil(x, y, 64)), p1 = length, p2 (f32) = amplitude deg, p3 (f32, in [-1, 1]) = start phase x pi/2
# (outside: 0), p4 (f32) = period s (negative = other direction; speed 2 pi / p4 when p4 != 0 and amplitude > 0). Update: phase += speed dt (wrapped to [0, 2 pi)),
# angle = sin(phase) x amplitude; SE 0x103 at the blade when |angle| passes inward through 5 deg (twice a period). Three neutral regions, flags 0x30021, power 10 percent
# = 10 % of max HP, re-hit 0.5 s. Not breakable (rule 9). No messages, always swinging.
# Pass 2 (guillotine.md "RE pass 2", fix list 5-8): frame world = pivot + (lx cos a + ly sin a, -lx sin a + ly cos a): angle > 0 = blade right (CONFIRMED, the sign of pass 1 held);
# regions 0x823a1690 = three axis-aligned boxes: A +-5 around M(-18, L + 32), B +-10 around M(0, L + 36), C +-5 around M(18, L + 32) (the boxes stay axis-aligned, only their
# centres move); draw 0x823a0f50: rope gilotin00_00 (5 x 16 tiled, x -3..2, from 8 px above the pivot to L, v 1 - (L + 8) / 16 .. 1, skipped when L == 0) and blade gilotin00_01
# (48 x 48, x -24..24, L..L + 48) rotated by the angle about the pivot, layer 2 (the exe depth 20393.216 + (index % 10) x 6.5536 is one z band here: INFERRED draw order by index);
# ctor default length 64 (+0xf4) when p1 == 0.
class_name GimmickGuillotine extends Node2D
const SE_SWING := 0x103
const REHIT := 0.5
const SIDE := 5.0 * 0.0174533      # 0.0872665, 0x82...: SE gate
const ALONG0 := 32.0
const ALONG1 := 36.0
const HALF_W := 18.0
const DIR := "res://assets/gimmicks/gilotine/"
var tex_rope: Texture2D = null   # gilotin00_00 (5 x 16)
var tex_blade: Texture2D = null  # gilotin00_01 (48 x 48)

var length := 64.0
var amp := 0.0                     # rad, +0xfc
var phase := 0.0                   # +0x104
var speed := 0.0                   # +0x108
var angle := 0.0                   # +0x100
var state := 1                     # 0 load, 1 wait, 2 swing
var pivot := Vector2.ZERO
var rehit_t := 0.0
var atk := 10.0
var flags := 0x30021
var player_rehit := 0.5   # 0x823a0d4c
var harmful := true
var dead := false
var se_count := 0

static func add_to(so: Node, o: Dictionary) -> GimmickGuillotine:
	var p: Array = o.params
	var g := GimmickGuillotine.new()
	var x := int(o.x)
	var y := int(o.y)
	if int(p[0]) == 0 and so.hit != null:
		y = so.snap_ceil(x, y)
	g.pivot = Vector2(x, y)
	g.position = g.pivot
	var len := int(p[1]) & 0xffffffff
	g.length = float(len) if len != 0 else 64.0
	g.amp = GimmickPendulum._f32(p[2]) * 0.0174533
	var ph := GimmickPendulum._f32(p[3])
	var period := GimmickPendulum._f32(p[4])
	if period != 0.0 and g.amp > 0.0:
		g.speed = TAU / period
	if ph >= -1.0 and ph <= 1.0:
		g.phase = ph * PI / 2.0
		g.angle = sin(g.phase) * g.amp
	g.z_index = DrawOrder.layer_depth(2, 20393.216 + float((int(o.index) if o.has("index") else 0) % 10) * 6.5536)
	if ResourceLoader.exists(DIR + "gilotin00_00.png"):
		g.tex_rope = load(DIR + "gilotin00_00.png")
		g.tex_blade = load(DIR + "gilotin00_01.png")
		g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	g.state = 1
	so.add_child(g)
	if "bones" in so:
		so.bones.append(g)
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)   # Update state 1 waits for vt+0x50 (the regions are on from the load)
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0: state 1 -> 2 (the swing runs while the speed != 0)
	state = 2

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
	queue_redraw()

func step(dt: float) -> void:   # 0x823a0d68 state 2
	rehit_t = maxf(rehit_t - dt, 0.0)
	if state != 2 or speed == 0.0:
		return
	var old := angle
	phase = fposmod(phase + speed * dt, TAU)
	angle = sin(phase) * amp
	if (absf(old) - SIDE) * (absf(angle) - SIDE) < 0.0 and absf(angle) < absf(old):
		se_count += 1
		SePlayer.play(SE_SWING, blade_centre())

func _m(lx: float, ly: float) -> Vector2:   # world offset of a local point: (lx cos a + ly sin a, -lx sin a + ly cos a)
	return Vector2(lx * cos(angle) + ly * sin(angle), -lx * sin(angle) + ly * cos(angle))

func boxes() -> Array:   # the three axis-aligned region boxes (0x823a1690): A +-5, B +-10, C +-5
	var a := pivot + _m(-HALF_W, length + ALONG0)
	var b := pivot + _m(0.0, length + ALONG1)
	var c := pivot + _m(HALF_W, length + ALONG0)
	return [Rect2(a - Vector2(5, 5), Vector2(10, 10)), Rect2(b - Vector2(10, 10), Vector2(20, 20)), Rect2(c - Vector2(5, 5), Vector2(10, 10))]

func blade_centre() -> Vector2:   # the blade's lower edge centre (box B): where the swing SE plays
	return pivot + _m(0.0, length + ALONG1)

func hit_rects() -> Array:
	return []

func hits_rect(r: Rect2) -> bool:
	if rehit_t > 0.0:
		return false
	for b in boxes():
		if b.intersects(r):
			return true
	return false

func on_player_hit() -> void:
	rehit_t = REHIT

func _draw() -> void:   # 0x823a0f50: rope, then blade, both rotated by the angle about the pivot (Godot rotation = -angle)
	draw_set_transform(Vector2.ZERO, -angle, Vector2.ONE)
	if tex_rope != null and length != 0.0:   # x -3..2 (-w/2 - 0.5), 8 px above the pivot to L, v 1 - (L + 8) / 16 .. 1
		var v0 := 1.0 - (length + 8.0) / 16.0
		var pts := PackedVector2Array([Vector2(-3, -8), Vector2(2, -8), Vector2(2, length), Vector2(-3, length)])
		var uvs := PackedVector2Array([Vector2(0, v0), Vector2(1, v0), Vector2(1, 1), Vector2(0, 1)])
		draw_colored_polygon(pts, Color.WHITE, uvs, tex_rope)
	if tex_blade != null:   # x -24..24, L..L + 48
		draw_texture_rect(tex_blade, Rect2(-24.0, length, 48.0, 48.0), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
