# drawBridge (set.dat class 45, vtable 0x821e79b0), docs/gimmicks/drawBridge.md. Child of a `switch` (gimmick_lever.gd).
# Hinge hard-coded (0x567, 0x4a8) = (1383, 1192); raise amount +0xec: 1 = up, 0 = down; starts raised. Collider = one solid quad built by 0x823b0f48
# from the angle amount * pi/2 around the hinge: the hinge-tip segment, tip T = hinge - 96 (cos a, sin a) (0x821d0cc4), widened by 8 px to each side (0x821f8980)
# with a 10 px term at the ends (0x821f89d0). Corners c0..c3 = H + 122 n + 8 p, H + 122 n - 4 p, H - 10 n - 4 p, H - 10 n + 8 p (0x823b0f48, CONFIRMED).
# Lower (Update 0x823b0188): state 3 0.4 s jerk 0.977 + 0.023 (1 - t), 4 0.05 s pause then SE 0xfc loop, 5 0.6 s 0.977 cos(t pi/2) -> stop loop, SE 0xfb,
# 6 0.25 s bounce 0.08 x tri(f) (tri peaks 0.5 at f = 0.5); raise: state 2, 1.3 s linear, SE 0xfc loop. Any switch message while idle requests the other end;
# 0x20b to the sender at the move start, 0x20c at the end (signals started / finished -> lever lock / unlock, wired in StageObjects._link_children).
# Draw 0x823b0530 (all layer 3): chain links frames 2 / 3 (depth 5000 odd / 5065.536 even), deck frame 0 (5131.072), hinge cap frame 4 + pulley frame 1 (5196.608).
class_name GimmickDrawBridge extends StageMover
const HINGE := Vector2(1383, 1192)
const PULLEY := Vector2(1423, 1054)      # 0x58f, 0x41e
const CHAIN_A := Vector2(1399, 1078)
const DIR := "res://assets/gimmicks/bridge"
const LEN := 96.0                        # 0x821d0cc4
const AHEAD := 122.0                     # 0x821f9100: solid reach along the axis
const BEHIND := 10.0                     # 0x821f89d0
const SIDE_A := 8.0                      # 0x821f8980 (p side)
const SIDE_B := 4.0                      # 0x821f8ae0
const LINK_STEP := 11.3137084989848      # 0x821d5370 = 8 sqrt 2
const MAX_LINKS := 17
const SE_FALL := 0xfc
const SE_LAND := 0xfb
var amount := 1.0          # +0xec
var at_end := 2            # +0xf0: 2 = up, 1 = down
var phase := 0             # 0 idle, 2 raise, 3..6 lower
var t := 0.0
var deck: Sprite2D = null
var cap: Sprite2D = null
var pulley: Sprite2D = null
var links: Array = []      # 17 Sprite2D pool (instances 3..19)
var link_count := 0
var sender_set := false    # +0xf8 != 0: the move came from a lever
var loop_h = null          # +0x100 loop SE handle
var _f: Array = []
signal started             # 0x20b to the sender
signal finished            # 0x20c to the sender

static func add_to(so: Node, _o: Dictionary) -> GimmickDrawBridge:
	var b := GimmickDrawBridge.new()
	b.position = HINGE
	b.solid = true
	so.add_child(b)
	if so.hit:
		so.hit.movers.append(b)
	so.movers.append(b)
	b.build()
	return b

func _spr(i: int, mat: Material, depth: float) -> Sprite2D:
	var f = _f[i]
	var s := Sprite2D.new()
	s.centered = false
	s.texture = load(DIR + "/" + f.png)
	s.material = mat
	s.offset = Vector2(f.ox, f.oy)
	s.z_index = DrawOrder.layer_depth(3, depth)
	s.z_as_relative = false   # absolute z (StageObjects gives a z 0 gimmick GIMMICK)
	return s

# Same-z sprites draw in child order, so add them by ascending depth: odd links 5000, even links 5065.536, deck 5131.072, cap + pulley 5196.608.
func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	_f = d.frames
	var mat := OpdLoader.make_material(DIR)
	links.resize(MAX_LINKS)
	for i in MAX_LINKS:
		if i & 1:
			links[i] = _spr(3, mat, 5000.0)
	for i in MAX_LINKS:
		if not (i & 1):
			links[i] = _spr(2, mat, 5065.536)
	for i in MAX_LINKS:
		links[i].top_level = true   # world position (the bridge node sits at the hinge)
	for parity in [1, 0]:   # child order = depth order: odd (5000) before even (5065.536)
		for i in MAX_LINKS:
			if (i & 1) == parity:
				add_child(links[i])
	deck = _spr(0, mat, 5131.072)
	add_child(deck)
	cap = _spr(4, mat, 5196.608)
	add_child(cap)
	pulley = _spr(1, mat, 5196.608)
	pulley.top_level = true
	pulley.position = PULLEY
	add_child(pulley)
	_apply()

func angle() -> float:   # 0 = deck pointing left (down), pi/2 = pointing up (raised)
	return amount * PI / 2.0

func tip() -> Vector2:   # T (0x823b0f48)
	var a := angle()
	return HINGE + Vector2(-cos(a), -sin(a)) * LEN

func _axis() -> Vector2:   # n = normalize(T - H) (0x823b0f48)
	var a := angle()
	return Vector2(-cos(a), -sin(a))

func corners() -> Array:   # c0..c3 = H + 122 n + 8 p, H + 122 n - 4 p, H - 10 n - 4 p, H - 10 n + 8 p (p = (-n.y, n.x))
	var n := _axis()
	var p := Vector2(-n.y, n.x)
	return [HINGE + n * AHEAD + p * SIDE_A, HINGE + n * AHEAD - p * SIDE_B,
			HINGE - n * BEHIND - p * SIDE_B, HINGE - n * BEHIND + p * SIDE_A]

func contains(p: Vector2) -> bool:
	var n := _axis()
	var v := p - HINGE
	var u := v.dot(n)
	var w := v.dot(Vector2(-n.y, n.x))
	return u >= -BEHIND and u <= AHEAD and w >= -SIDE_B and w <= SIDE_A

func rect() -> Rect2:   # AABB of the four corners
	var c := corners()
	var r := Rect2(c[0], Vector2.ZERO)
	for i in range(1, 4):
		r = r.expand(c[i])
	return r

func message(_on = null) -> void:   # 0x209 / 0x20a while idle: the other end
	if phase != 0:
		return
	sender_set = true
	t = 0.0
	phase = 3 if at_end == 2 else 2
	if phase == 2:
		loop_h = SePlayer.play_loop(SE_FALL, HINGE)   # raise: loop 0xfc at the hinge
	if sender_set:
		started.emit()

func step(dt: float) -> void:
	if phase == 0:
		return
	t += dt
	match phase:
		2:
			var k := minf(t / 1.3, 1.0)
			amount = k
			if k >= 1.0:
				SePlayer.stop(loop_h)
				loop_h = null
				_done(2)
		3:
			var k := minf(t / 0.4, 1.0)
			amount = 0.977 + 0.023 * (1.0 - k)
			if k >= 1.0: phase = 4; t = 0.0
		4:
			if t >= 0.05:
				phase = 5; t = 0.0
				loop_h = SePlayer.play_loop(SE_FALL, HINGE)   # SE_GM_HANEBASHI_FALL 0xfc
		5:
			var k := minf(t / 0.6, 1.0)
			amount = 0.977 * cos(k * PI / 2.0)
			if k >= 1.0:
				phase = 6; t = 0.0
				SePlayer.stop(loop_h)
				loop_h = null
				SePlayer.play(SE_LAND, HINGE)   # SE_GM_HANEBASHI_CHAKUTI 0xfb
		6:
			var k := minf(t / 0.25, 1.0)
			amount = 0.08 * (k if k <= 0.5 else 1.0 - k)   # 0x823b0188 state 6: peak 0.04
			if k >= 1.0: _done(1)
	_apply()

func _done(end: int) -> void:   # done-notify 0x823b0ea8
	at_end = end
	amount = 1.0 if end == 2 else 0.0
	phase = 0
	if sender_set:
		finished.emit()   # 0x20c
		sender_set = false

# Chain (0x823b0530): from T toward A = (1399, 1078), then from A toward B = the pulley (1423, 1054), one link every 8 sqrt 2 px while length remains
# (the link at each segment start is drawn: 0x823b0530 breaks when |segment| <= d before the draw, CONFIRMED 2026-12-06), at most 17; link i = frame 2 + (i & 1), rotation = atan2(segment) + pi/4 in Godot's y-down sense.
func chain() -> Array:
	var out := []
	var ends := [CHAIN_A, PULLEY]
	var pt: Vector2 = tip()
	for sgi in 2:
		var seg: Vector2 = ends[sgi] - pt   # segment 2 starts at the overshoot point of segment 1
		var len := seg.length()
		var dir := seg / len
		var rot := atan2(dir.y, dir.x) + PI / 4.0
		var d := 0.0
		while d < len and out.size() < MAX_LINKS:
			out.append([Vector2(int(pt.x), int(pt.y)), rot])   # (int) truncation before the draw
			pt += dir * LINK_STEP
			d += LINK_STEP
	return out

func _apply() -> void:
	if deck == null:
		return
	deck.rotation = angle()
	var c := chain()
	link_count = c.size()
	for i in MAX_LINKS:
		var s: Sprite2D = links[i]
		s.visible = i < c.size()
		if i < c.size():
			s.position = c[i][0]
			s.rotation = c[i][1]

func _exit_tree() -> void:
	SePlayer.stop(loop_h)
	loop_h = null
