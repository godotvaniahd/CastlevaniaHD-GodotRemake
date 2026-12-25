# shutterV (set.dat class 27, vtable 0x821e74d0), docs/gimmicks/shutterV.md. Child of a `switch` (gimmick_lever.gd).
# Decoded (exe 0.0.2.4, CONFIRMED unless tagged): init 0x823a5270(x, y, params), update 0x823a55b0, message 0x823a5ce0, finish 0x823a5d10,
# collider 0x823a5db0. p0 = type 0..2 (>= 4 -> 0; 3 = decoration without collider), p1 = signed dy (open y = y + p1), p2 = seconds (<= 0 -> 0.05),
# p3 = height cap of type 3. Table 0x821d5a54 per type {u0, v0, w, h} = strip of shutter0.dds: 0: 0,0,16,192 | 1: 16,0,16,112 | 2: 32,0,16,96.
# Message 0x20a(byte b): b != direction (+0xf8, starts 0) -> request. Update: idle -> request: 0x20b to the sender, direction flipped, sound 0xef;
# move t / p2 linear (direction 1: closed y -> open y, 0: back); end: sounds 0xee, 0x20c to the sender (sent twice: state 2 end and state 3).
# Collider: one solid (type 3) box x .. x+15, y+1 .. y+h-33 (corner pairs 0x11c/0x124, INFERRED as min/max corners); not for type 3 (0x823a5450).
# End hurt boxes (0x823a5450, every update while the object is active): top (x+4, y-8) .. (x+12, y) for types 0 and 1 only, bottom (x+4, y+h-32) .. (x+12, y+h-24)
# for types 0..2; neutral flags 0x30081, power 10 (= 10 % max HP), re-hit 0.5 s (as shutterH), registered as bones (players only). Height h = +0x104 = the
# table height, for type 3 min(p3, 192) (p3 = 0 -> 192; 0x823a5270). SE 0xef at each move start, 0xee at its end (0x823a55b0), at the shutter's position.
# Draw (0x823a57d8; quad x extent x .. x + 16 = table byte 2, CONFIRMED 2026-11-16): types 0..2 in layer 5 FRONT, quad (x, y - 16) .. (x + 16, y + h - 16) of the strip; type 3 in layer 2 BG, quad from y down h px, the strip
# read upward (v 0 -> -h / 192: row 0, then 191, 190, ...).
class_name GimmickShutter extends StageMover
signal started      # 0x20b to the sender
signal finished     # 0x20c to the sender
const TEX := "res://assets/gimmicks/shutter/shutter0.png"
const TABLE := [[0, 192], [16, 112], [32, 96], [48, 192]]   # {u0, h} (bytes 0 and 3 of the 0x821d5a54 rows)
var type := 0
var y_closed := 0.0        # +0xfc (y)
var y_open := 0.0          # +0x100 (y + p1)
var dur := 0.05            # +0x108
var tex_h := 0.0           # +0x104
var dir := false           # +0xf8: true = opened (moving / moved to y_open)
var requested := false     # +0x10c
var state := 1             # +0xe4: 1 idle, 2 moving, 3 finish frame
var t := 0.0               # +0xe8
var spr: Sprite2D = null
var sx := 0.0
var y := 0.0               # +0xf4 current y
var ends: Array = []       # the end hurt regions (EndBox), registered in so.bones
const SE_START := 0xef
const SE_END := 0xee
const POWER := 10.0
const FLAGS := 0x30081
const REHIT := 0.5

class EndBox extends RefCounted:   # a neutral hurt region registered every update (0x823c4c40(0.5 s, shape, 0x30081, ..., power 10))
	var owner_: GimmickShutter
	var top := true
	var rehit_t := 0.0
	var atk := GimmickShutter.POWER
	var flags := GimmickShutter.FLAGS
	var player_rehit := 0.5   # 0x823a5560
	var harmful := true
	var dead := false
	var knock_strong := true
	var region_room := 0   # registered in room 0: every query sees it
	var position: Vector2:   # the box's centre: the point the player is knocked away from
		get: return box().get_center()
	func box() -> Rect2:   # top (x + 4, y - 8) .. (x + 12, y); bottom (x + 4, y + h - 32) .. (x + 12, y + h - 24)
		return Rect2(owner_.sx + 4.0, owner_.y - 8.0 if top else owner_.y + owner_.tex_h - 32.0, 8.0, 8.0)
	func hit_rects() -> Array:
		return []
	func hits_rect(r: Rect2) -> bool:
		return rehit_t <= 0.0 and box().intersects(r)
	func on_player_hit() -> void:
		rehit_t = GimmickShutter.REHIT

static func _s32(v: int) -> int:
	return v - 0x100000000 if v >= 0x80000000 else v

static func _f32(bits: int) -> float:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, bits)
	return b.decode_float(0)

static func add_to(so: Node, o: Dictionary) -> GimmickShutter:
	var s := GimmickShutter.new()
	var p: Array = o.params
	var typ := int(p[0]) if p.size() > 0 else 0
	s.type = typ if typ < 4 else 0
	s.sx = float(o.x)
	s.y_closed = float(o.y)
	s.y_open = s.y_closed + (_s32(int(p[1])) if p.size() > 1 else 0)
	var d := _f32(int(p[2])) if p.size() > 2 else 0.0
	s.dur = d if d > 0.0 else 0.05
	s.tex_h = float(TABLE[s.type][1])
	if s.type == 3 and p.size() > 3 and int(p[3]) != 0:
		s.tex_h = minf(float(int(p[3])), s.tex_h)   # p3 > 192 (the 00_01 pair: 288) -> 192 (0x823a5270, unsigned byte compare)
	if s.type != 3:   # 0x823a5450: top box for types 0 / 1, bottom box for types 0..2
		for k in 2:
			if k == 0 and s.type > 1:
				continue
			var e := EndBox.new()
			e.owner_ = s
			e.top = k == 0
			s.ends.append(e)
			if "bones" in so:
				so.bones.append(e)
	s.z_index = DrawOrder.FRONT if s.type != 3 else DrawOrder.BG_OBJECT   # layer 5 / layer 2, depth [0x82923428] = 20393.217 (read 2026-11-16: in front of the characters of its layer)
	s.y = s.y_closed
	s.position = Vector2(s.sx, s.y)
	s.solid = true
	so.add_child(s)
	if so.hit:
		so.hit.movers.append(s)
	so.movers.append(s)
	s.build()
	return s

func build() -> void:
	if not FileAccess.file_exists(TEX):
		return
	if type == 3:
		tex3 = load(TEX)   # drawn by _draw: the strip read upward
		queue_redraw()
		return
	spr = Sprite2D.new()
	spr.centered = false
	spr.texture = load(TEX)
	spr.region_enabled = true
	spr.region_rect = Rect2(TABLE[type][0], 0, 16, tex_h)
	spr.position = Vector2(0, -16)   # the quad starts 16 px above the position (0x821bdd38)
	add_child(spr)

var tex3: Texture2D = null

func _draw() -> void:   # type 3 (layer 2): rows d = 0 .. h - 1 below y; v goes 0 -> -h / 192, so row 0 first, then 191, 190, ... (wrapping)
	if tex3 == null:
		return
	for d in int(tex_h):
		draw_texture_rect_region(tex3, Rect2(0, d, 16, 1), Rect2(48, (192 - d) % 192, 16, 1))

func rect() -> Rect2:   # collider 0x823a5db0: corners (x, y+1) .. (x+15, y+h-33)
	return Rect2(sx, y + 1.0, 15.0, tex_h - 34.0)

func active() -> bool:
	return type != 3

func message(on = null) -> void:   # 0x20a(byte); 0x209 goes to the base handler (ignored)
	if on == null:
		return
	if bool(on) != dir:
		requested = true

func update(dt: float, _players: Array) -> void:   # no rider carry
	step(dt)

func step(dt: float) -> void:
	for e in ends:
		e.rehit_t = maxf(e.rehit_t - dt, 0.0)
	match state:
		1:
			if requested:
				started.emit()
				requested = false
				state = 2
				dir = not dir
				t = 0.0
				SePlayer.play(SE_START, rect().get_center())   # 0xef at the collider centre (fix 5)
		2:
			t += dt
			var k := t / dur
			if k >= 1.0:
				finished.emit()
				state = 3
				t = 0.0
				k = 1.0
				SePlayer.play(SE_END, rect().get_center())   # 0xee at the collider centre, last frame's box (y is updated below; fix 5)
			if not dir:
				k = 1.0 - k
			y = y_closed + (y_open - y_closed) * k
		3:
			finished.emit()
			state = 1
			t = 0.0
	position = Vector2(sx, y)
