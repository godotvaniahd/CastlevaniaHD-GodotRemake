# light (00_05 x9, 00_09 x1; create 0x823955c0, vtable 0x821e6768, Init 0x82395758, Update 0x82395968, message handler 0x82395d28, beam points 0x82395d88,
# side message 0x82396088, Draw 0x82395c38; docs/gimmicks/light.md "RE"). The swinging lamp that says which painting (warpFrame) is active.
# - Init 0x82395758: lamp point = (x, y - 8); p0 -> two-way; p0 != 0: angle = p1 (f32) deg, start side = (p2 != 0), tilt = +angle (side 1) / -angle (side 0);
#   p0 == 0: angle 0, side 0.
# - Load: beam point P = lamp + (-74 sin a, -74 cos a) (message 0x206 {P} to the first child; two-way: P mirrored in x about the lamp to the second child),
#   then the side message 0x20a (byte = side) to the children.
# - Messages: 0x209 (lever toggle) -> target = !side; 0x20a byte -> target = byte; the sender is remembered (+0x134).
# - Update: 0 -> 1 at once; 1: target != side -> 0x20b to the sender (lever lock), -> 2; 2: swing 0.4 s, tilt = (t x 5 - 1) x angle (mirrored going to side 0);
#   3: 0.1 s, side = target, side message to the children, 0x20c to the sender (unlock) -> 1.
# - No collision, hit, sound or save. Draw 0x82395c38: three quads (wpicture00_01 / _02 / _03), the first two rotated by the tilt, the third not,
#   the first additive. Quad helper 0x823961a0 (read 2026-11-14, docs "RE pass 2"): the cone is centred 59 px above the lamp point (oy = 5 - h / 2), _02 / _03 centred on it, the
#   quads turn about the lamp point by +tilt, layer 3 depths 5065.536 / 5131.072 / 5196.608 (behind the actors). The first quad's blend `0x82931b60` = 0x00010106 (additive); the quad offsets default to (0, 0) (`0x82931ac0`); rotation sign CONFIRMED (0x8228e288 roll = FACTS Sprite angle handedness; docs light.md Pass 3).
class_name GimmickLight extends Node2D

const DIR := "res://assets/gimmicks/wpicture00/"
const LAMP_UP := 8.0            # lamp point = (x, y - 8)
const BEAM_LEN := 74.0          # 0x821f92a0 = -74
const SWING_T := 0.4            # state 2 (t x 2.5 x 2 - 1 = t x 5 - 1)
const SETTLE_T := 0.1           # state 3

var two_way := false            # +0x120
var angle := 0.0                # +0x128 radians
var side := false               # +0x130
var target := false             # +0x131
var tilt := 0.0                 # +0x12c
var state := 0                  # +0x12? update state (0..3)
var t := 0.0
var sender: Object = null       # +0x134 (the lever)
var children_frames: Array = [] # warpFrame children in set.dat order
var swings := 0                 # tests: finished swings
var body: Node2D = null
var cone: Node2D = null

static func f32(v) -> float:
	if v is float:
		return v
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, int(v) & 0xffffffff)
	return b.decode_float(0)

static func add_to(so: Node, o: Dictionary) -> GimmickLight:
	var g := GimmickLight.new()
	var p: Array = o.params
	g.two_way = int(p[0]) != 0 if p.size() > 0 else false
	g.position = Vector2(int(o.x), int(o.y))
	if g.two_way:
		g.angle = deg_to_rad(f32(p[1] if p.size() > 1 else 0.0))
		g.side = (int(p[2]) != 0) if p.size() > 2 else false
		g.tilt = g.angle if g.side else -g.angle
	g.target = g.side
	so.add_child(g)
	g.build()
	return g

func lamp() -> Vector2:
	return position + Vector2(0, -LAMP_UP)

# beam end of the first child (0x82395d88): lamp + M(-angle) x (0, -74), world = (lx cos a + ly sin a, -lx sin a + ly cos a)
func beam_point(second := false) -> Vector2:
	var p := Vector2(-BEAM_LEN * sin(angle), -BEAM_LEN * cos(angle))
	if second:
		p.x = -p.x   # mirrored in x about the lamp
	return lamp() + p

# World position of the cone's tip (tip = true: 123 px above the lamp point at tilt 0) or foot (5 px below), turned about the lamp point by the tilt (0x823961a0).
func cone_end(tip: bool) -> Vector2:
	var h: float = cone.tex.get_size().y if cone != null and cone.tex != null else 128.0
	var local := Vector2(0.0, -(h - 5.0)) if tip else Vector2(0.0, 5.0)
	return lamp() + local.rotated(tilt)

func build() -> void:
	body = Node2D.new()
	body.position = Vector2(0, -LAMP_UP)
	add_child(body)
	cone = LampLayer.new()
	cone.owner_light = self
	cone.z_index = DrawOrder.layer_depth(3, 5065.536)
	cone.z_as_relative = false   # an absolute layer (the host's own z is not added)
	cone.tex = load(DIR + "wpicture00_01.png")
	cone.material = OpdLoader.blend_material(OpdLoader.BLEND_ADD)
	body.add_child(cone)
	var shade := LampLayer.new()
	shade.owner_light = self
	shade.layer = 1
	shade.z_index = DrawOrder.layer_depth(3, 5131.072)
	shade.z_as_relative = false   # an absolute layer (the host's own z is not added)
	shade.tex = load(DIR + "wpicture00_02.png")
	body.add_child(shade)
	var fixed := LampLayer.new()
	fixed.owner_light = self
	fixed.layer = 2
	fixed.z_index = DrawOrder.layer_depth(3, 5196.608)
	fixed.z_as_relative = false   # an absolute layer (the host's own z is not added)
	fixed.tex = load(DIR + "wpicture00_03.png")
	body.add_child(fixed)
	_apply_tilt()

class LampLayer extends Node2D:
	var owner_light: GimmickLight
	var layer := 0   # 0 = wpicture00_01 (cone, additive), 1 = _02 (rotated), 2 = _03 (fixed)
	var tex: Texture2D = null   # loaded in build(): a first load inside _draw draws the placeholder
	func _draw() -> void:
		if tex == null:
			return
		var sz := tex.get_size()
		# 0x823961a0: quad centred at (-ox, +oy) from the lamp point; quad 0's oy = 5 - h / 2 = -59 (centre 59 px above, foot 5 px below the point), the others on the point
		var c := Vector2(0.0, -(sz.y * 0.5 - 5.0)) if layer == 0 else Vector2.ZERO
		var r := Rect2(c - sz * 0.5, sz)
		draw_texture_rect(tex, r, false)

func _apply_tilt() -> void:   # quads 1 and 2 turn by the tilt about the lamp point, quad 3 does not; rotation = +tilt (y-up z-roll by -tilt, sign CONFIRMED, docs light.md Pass 3)
	if body == null:
		return
	var kids := body.get_children()
	for i in kids.size():
		kids[i].rotation = tilt if i < 2 else 0.0

# attach a warpFrame child (set.dat order: the first child is the +x... side-0 one) and send it its load messages
func attach(ch: Node) -> void:
	children_frames.append(ch)
	_send_points()
	_send_side()

func _send_points() -> void:   # 0x82395d88
	for i in children_frames.size():
		if i == 0 or (i == 1 and two_way):
			if children_frames[i].has_method("message_point"):
				children_frames[i].message_point(beam_point(i == 1))

func _send_side() -> void:   # 0x82396088: 0x20a byte = current side to the first child and (two-way) the second
	for i in children_frames.size():
		if i == 0 or (i == 1 and two_way):
			if children_frames[i].has_method("message"):
				children_frames[i].message(side)

# 0x209 (b == null) / 0x20a (byte); from = the sending lever (remembered, locked / unlocked while the lamp swings)
func message(b = null, from: Object = null) -> void:
	if from != null:
		sender = from
	target = (not side) if b == null else bool(b)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	match state:
		0:   # 0x82395968 state 0: textures loaded -> 1
			state = 1
		1:   # idle: the target side differs -> lock the lever (0x20b), swing
			if target != side:
				if sender != null and is_instance_valid(sender) and sender.has_method("lock"):
					sender.lock()
				state = 2
				t = 0.0
		2:   # swing 0.4 s: tilt from -angle to +angle (going to side 1) / +angle to -angle (going to side 0)
			t += dt
			var f := minf(t / SWING_T, 1.0)
			var s := f * 2.0 - 1.0
			tilt = s * angle if target else -s * angle
			_apply_tilt()
			if t >= SWING_T:
				tilt = angle if target else -angle
				_apply_tilt()
				state = 3
				t = 0.0
		3:   # 0.1 s, then the new side goes to the children and the lever unlocks (0x20c)
			t += dt
			if t >= SETTLE_T:
				side = target
				_send_side()
				if sender != null and is_instance_valid(sender) and sender.has_method("unlock"):
					sender.unlock()
				swings += 1
				state = 1
				t = 0.0
