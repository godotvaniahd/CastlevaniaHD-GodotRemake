# balance (scale with two pans, set.dat class 5, ctor 0x8237d620, vtable 0x821e5968), docs/gimmicks/balance.md, roadmap M1/46.
# p0 = gap between the pans' inner edges (x -/+ p0/2), p1 = chain length, max travel = max(p1 - 32, 0) (+0xfc).
# Weigh 0x8237ed70: sum of rider weights, left minus right. Move 0x8237dae0: heavier pan sinks, other rises at 40 px/s
# (0x821d8f34), empty -> back to level at 40 px/s; 0.4 s wait (0x821c06c4) whenever the direction code changes.
# SE_GM_TENBIN_KASHIGU 0xf1 every 1.0 s while moving (counted in `se_count` / signal `se`, played at the scale's position).
# Pan box 0x8237f228 (CONFIRMED): [cx-24, ty]..[cx+24, ty+8], cx = x -/+ (p0/2 + 24), ty = y + p1 + 121 + off (left) / - off (right);
# positive off = left pan lower (constants 0x821df934 = 121, 0x821cba90 = 24). The pans are the ONE-WAY kind (0x20000001, collider 0x82372cf8; stand from above, solid = false).
# Move probe (0x8237dae0, read 2026-11-14): when the integer offset changes by d (also on the return), the SINKING pan's box (x0 + 4 .. x1 - 4) shifted down by d is probed: the bottom line
# (y1 + d) with 0x823c37d0 mode 0x201 (room boxes only: other platforms; StageHit.ray_hit takes 0x200 as "skip tiles"), else the top line (y0 + d) with mode 0x101
# (tiles only); on a hit the floor probe 0x823c2d80 (tile: at the walk point that hit; room box: at the line's left end) gives depth = -ofs (minus 8 when > 8) and the
# step becomes d - depth (depth 0 = no change). So the pan stops when its TOP reaches the floor tiles. Each player weighs 1 (0x204 weight +0x1c = 1, the player move step 0x82457b80, CONFIRMED 2026-11-15).
# Enemies are never weighed (they never send 0x204, FAITHFUL). Online: weigh / net_recv replicate the weights (host total + per-slot list; layout M5/30 INFERRED).
# Draw 0x8237e1b8 (read 2026-11-16, balance.md "Draw read", CONFIRMED unless tagged; `BalanceDraw`): beam frame 0 rotated off / 24 rad at (X -+ half, Y + 48); hooks anim 1 / 2 (9 / 10
# while moving) at (X -+ half, Y); pans frame 3 + frame 8 at (X -+ (half + 24), Y + 48 + len +- off); chain = one textured item (libra_chain 2 x 2 atlas, links tile-size quads): top run
# (ceil(p0 / 8) links from x0 = -5 - (off rem 16) - half, y Y + 16, tiles TL / BL by parity) and two vertical runs (x X - half - 32 / X + half + 16, L = len +- off, links 8 apart
# from Y + L + 35, tiles TR / BR by parity), depth 5065.536 layer 3. Instance layers CONFIRMED 2026-12-05: beam 5131.072, hooks 5196.608, pans 5000 (layer 3), pan rim frame 8 layer 5 depth 20000 (FRONT); the beam rotation sign and the link direction match the exe.
# INFERRED: the vertical link quad hanging below its anchor line Y + L + 35 - 8 i (doc wording "above" read as render y-up).
class_name GimmickBalance extends Node
const SPEED := 40.0
const DELAY := 0.4
const SE_PERIOD := 1.0
const SE_ID := 0xf1
const PAN_W := 48.0
const PAN_H := 8.0
signal se(id: int)

var origin := Vector2.ZERO
var dist := 0.0       # p0
var chain := 0.0      # p1
var max_travel := 0.0 # +0xfc
var offset := 0.0     # +0x100: positive = left pan lower, right pan higher
var code := 0         # +0x10c direction code: 1 offset rising, 2 falling, 0 not moved yet
var wait := 0.0
var se_t := 0.0
var se_count := 0
var moving := false
var left: Pan
var right: Pan
var hit: StageHit = null   # the stage grid (move probe)
var draw_node: Node2D = null
var so: StageObjects = null
var remote_w := {}        # online: slot -> that console's own weight (+0x1c4 list, message 0x20e)
var host_total := 0       # +0x19c as a client: the host's last total (message 0x20d)
var sent_total := 0       # host: the last total sent (+0x19c)
var sent_local := 0       # client: the last own weight sent (+0x1d0)

class Pan extends StageMover:   # one solid pan; the left one steps the whole scale before its own move
	func _init() -> void:
		moving_flag = true   # kind 0x20000001 (0x8237da18)
	var bal: GimmickBalance
	var is_left := false
	var _players: Array = []
	func update(dt: float, players: Array) -> void:
		_players = players
		super.update(dt, players)
	func step(dt: float) -> void:
		if is_left:
			bal.step(dt, _players)
		position = bal.pan_pos(is_left)

static func add_to(so: Node, o: Dictionary) -> GimmickBalance:
	var p: Array = o.get("params", [0, 0])
	var b := GimmickBalance.new()
	b.setup(Vector2(int(o.x), int(o.y)), float(p[0]), float(p[1]))
	b.hit = so.hit
	b.so = so as StageObjects
	so.add_child(b)
	for pan in [b.left, b.right]:
		so.add_child(pan)
		if so.hit:
			so.hit.movers.append(pan)
	b.draw_node = BalanceDraw.make(b)
	so.add_child(b.draw_node)
	so.movers.append(b.left)   # left first: its step advances the scale
	so.movers.append(b.right)
	return b

func setup(at: Vector2, p0: float, p1: float) -> void:
	origin = at
	dist = p0
	chain = p1
	max_travel = maxf(p1 - 32.0, 0.0)
	left = Pan.new()
	right = Pan.new()
	for pan in [left, right]:
		pan.w = PAN_W; pan.h = PAN_H; pan.solid = false   # collider kind word 0x20000001 = one-way
		pan.bal = self
	left.is_left = true
	left.position = pan_pos(true)
	right.position = pan_pos(false)

func line_y() -> float:
	return origin.y + chain + 121.0

func pan_pos(is_left: bool) -> Vector2:   # top-centre of the pan box
	return Vector2(origin.x - (dist * 0.5 + 24.0), line_y() + offset) if is_left else Vector2(origin.x + dist * 0.5 + 24.0, line_y() - offset)

func weigh(players: Array) -> int:   # 0x8237ed70: left minus right
	if so != null and so.online():
		return _weigh_online()
	var wl := 0
	var wr := 0
	for p in players:
		if left._riding(p): wl += 1
		elif right._riding(p): wr += 1
	return wl - wr

# Online weigh (read 2026-11-16, balance.md "Weigh online"): only the local player's contact counts here. The host adds the remote players' weights from the 0x20e list and
# sends the total (0x20d) when it changes; a client sends its own weight (0x20e) when it changes and follows the host's total. Godot sign: left heavy = positive.
func _local_weight() -> int:
	var lp := so.local_player()
	if lp == null:
		return 0
	return 1 if left._riding(lp) else (-1 if right._riding(lp) else 0)

func _weigh_online() -> int:
	var w := _local_weight()
	if so.is_host():
		var total := w
		for slot in remote_w:
			total += int(remote_w[slot])
		if total != sent_total:
			sent_total = total
			so.net_send(self, _pack(false, total))
		return total
	if w != sent_local:
		sent_local = w
		so.net_send(self, _pack(true, w))
	return host_total

static func _pack(is_weight: bool, v: int) -> int:   # our layout (INFERRED, M5/30): ((value + 0x8000) << 1) | 0x20d / 0x20e
	return ((v + 0x8000) << 1) | (1 if is_weight else 0)

## Receive 0x8237eb20: kind 4 (0x20d) = the host's total, kind 5 (0x20e) = the sender's weight, stored by slot. A console ignores the echo of its own kind.
func net_recv(word: int, slot: int) -> void:
	var v := (word >> 1) - 0x8000
	if (word & 1) != 0:
		remote_w[slot] = v
	elif so != null and not so.is_host():
		host_total = v

func step(dt: float, players: Array) -> void:   # 0x8237dae0
	var wsum := weigh(players)
	var c := _direction(wsum)
	if c != code:   # also the start of a return to level
		code = c
		wait = DELAY
	if wait > 0.0:
		wait -= dt
		_set_moving(false, dt)
		return
	var target := max_travel * signf(wsum)   # left heavier: left sinks (offset > 0); empty: level
	var before := offset
	offset = move_toward(offset, target, SPEED * dt)
	if int(offset) != int(before):
		offset = _probe(before, offset)
	_set_moving(offset != before, dt)

# Direction code +0x10c: 1 = offset rising (left heavier, or empty below level), 2 = falling; empty and level keeps the old code.
func _direction(wsum: int) -> int:
	if wsum > 0 or (wsum == 0 and offset < 0.0):
		return 1
	if wsum < 0 or offset > 0.0:
		return 2
	return code

# 0x8237dae0 probe of the pan moving down (code 1: left, code 2: right): returns the offset after the floor stop.
# The floor probe runs where the line probe hit: the walk point for a tile, the line's left end for a room box (0x8237df50).
func _probe(old: float, new: float) -> float:
	if hit == null:
		return new
	var pan: Pan = left if code == 1 else right
	var d := absi(int(new) - int(old))
	var r := pan.rect()
	var x0 := int(r.position.x) + 4
	var x1 := int(r.end.x) - 4
	var y0 := int(r.position.y) + d
	var y1 := int(r.end.y) + d
	var depth := 0
	var own := hit.movers.duplicate()   # the pans themselves are room boxes of this scale: keep them out of the bottom-line probe
	hit.movers = hit.movers.filter(func(m): return m != left and m != right)
	var hit_it := hit.ray_hit(Vector2(x0, y1), Vector2(x1, y1), 0x201)   # room boxes only (other platforms)
	hit.movers = own
	var at := Vector2(x0, y1)
	if not hit_it:
		at = hit.ray_cast(Vector2(x0, y0), Vector2(x1, y0), 0x101)   # tiles only
	if at == Vector2.INF:
		return new
	depth = -hit.floor_ofs(int(at.x), int(at.y))
	if depth > 8:
		depth -= 8
	if depth == 0:
		return new
	return old + (d - depth) if code == 1 else old - (d - depth)

var snd: AudioStreamPlayer2D = null
func _set_moving(m: bool, dt: float) -> void:
	if m and not moving:
		se_t = 0.0
	if m:
		se_t -= dt
		if se_t <= 0.0:
			se_t += SE_PERIOD
			se_count += 1
			se.emit(SE_ID)
			snd = SePlayer.play_loop(SE_ID, origin)   # SE_GM_TENBIN_KASHIGU, handle +0x1d8 (no loop point: plays once)
	elif snd != null:   # 0x8237e0ec
		SePlayer.stop(snd)
		snd = null
	moving = m

func _exit_tree() -> void:
	SePlayer.stop(snd)
	snd = null


# ---- draw (0x8237e1b8)
class BalanceDraw extends Node2D:
	const DIR := "res://assets/gimmicks/libra"
	var bal: GimmickBalance
	var frames: Array = []        # Texture2D by OPD frame index
	var meta: Array = []          # {ox, oy}
	var anims: Array = []
	var chain_tex: Texture2D = null
	var chain_node: Node2D = null
	var beam_node: Node2D = null
	var hook_node: Node2D = null
	var rim_node: Node2D = null
	var clock := 0.0

	static func make(b: GimmickBalance) -> BalanceDraw:
		var d := BalanceDraw.new()
		d.bal = b
		d.z_index = DrawOrder.layer_depth(3, 5000.0)   # the pan bodies (frame 3): instance depth 5000, layer 3
		d.z_as_relative = false
		if FileAccess.file_exists(DIR + "/object.json"):
			var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
			for f in data.frames:
				d.frames.append(load(DIR + "/" + f.png) if f.png != null else null)
				d.meta.append(Vector2(f.ox, f.oy))
			d.anims = data.anims
			d.material = OpdLoader.make_material(DIR)
		if ResourceLoader.exists(DIR + "/libra_chain.png"):
			d.chain_tex = load(DIR + "/libra_chain.png")
		d.chain_node = Node2D.new()   # the chain item: depth 5065.536, layer 3 (behind the pans / beam of the same band: added first)
		d.chain_node.z_index = DrawOrder.layer_depth(3, 5065.536)
		d.chain_node.z_as_relative = false
		d.chain_node.draw.connect(d._draw_chain)
		d.add_child(d.chain_node)
		d.beam_node = d._layer_node(DrawOrder.layer_depth(3, 5131.072), d._draw_beam)   # tree order breaks ties inside a z band: pans < chain < beam < hooks
		d.hook_node = d._layer_node(DrawOrder.layer_depth(3, 5196.608), d._draw_hooks)
		d.rim_node = d._layer_node(DrawOrder.layer_depth(5, 20000.0), d._draw_rims)   # pan frame 8: layer 5, in front of the players
		return d

	func _layer_node(z: int, drawer: Callable) -> Node2D:
		var n := Node2D.new()
		n.z_index = z
		n.z_as_relative = false
		n.draw.connect(drawer)
		add_child(n)
		return n

	func _physics_process(dt: float) -> void:
		clock += dt
		queue_redraw()
		chain_node.queue_redraw()
		beam_node.queue_redraw()
		hook_node.queue_redraw()
		rim_node.queue_redraw()

	func half() -> int:
		return int(bal.dist / 2.0)   # +0xf4 = p0 / 2 truncated toward 0

	func anim_frame(anim: int) -> int:   # looping anim steps {frame, ticks} at the OPD tick rate (60)
		if anim < 0 or anim >= anims.size():
			return 0
		var steps: Array = anims[anim].steps
		var total := 0
		for st in steps:
			total += int(st.dur)
		var k := int(clock * 60.0) % maxi(total, 1)
		for st in steps:
			k -= int(st.dur)
			if k < 0:
				return int(st.frame)
		return int(steps[-1].frame)

	func _frame_at(c: CanvasItem, f: int, pos: Vector2, rot := 0.0) -> void:
		if f < 0 or f >= frames.size() or frames[f] == null:
			return
		c.draw_set_transform(pos, rot)
		c.draw_texture(frames[f], meta[f])

	func _pan_points() -> Array:
		var off := int(bal.offset)
		var h := float(half())
		return [Vector2(bal.origin.x - h - 24.0, bal.origin.y + 48.0 + bal.chain + off), Vector2(bal.origin.x + h + 24.0, bal.origin.y + 48.0 + bal.chain - off)]

	func _draw() -> void:   # pan bodies (frame 3), instances 4 / 5
		if frames.is_empty():
			return
		for p in _pan_points():
			_frame_at(self, 3, p)
		draw_set_transform(Vector2.ZERO, 0.0)

	func _draw_beam() -> void:   # beam ends, frame 0 rotated off / 24 rad
		if frames.is_empty():
			return
		var h := float(half())
		var ang := fposmod(float(int(bal.offset)) / 24.0, TAU)   # off x 2 pi x 0.00663146
		_frame_at(beam_node, 0, Vector2(bal.origin.x - h, bal.origin.y + 48.0), -ang)
		_frame_at(beam_node, 0, Vector2(bal.origin.x + h, bal.origin.y + 48.0), -ang)
		beam_node.draw_set_transform(Vector2.ZERO, 0.0)

	func _draw_hooks() -> void:   # hooks, anim 1 / 2 (9 / 10 while moving)
		if frames.is_empty():
			return
		var h := float(half())
		_frame_at(hook_node, anim_frame(9 if bal.moving else 1), Vector2(bal.origin.x - h, bal.origin.y))
		_frame_at(hook_node, anim_frame(10 if bal.moving else 2), Vector2(bal.origin.x + h, bal.origin.y))
		hook_node.draw_set_transform(Vector2.ZERO, 0.0)

	func _draw_rims() -> void:   # pan frame 8 (instances 6 / 7): layer 5
		if frames.is_empty():
			return
		for p in _pan_points():
			_frame_at(rim_node, 8, p)
		rim_node.draw_set_transform(Vector2.ZERO, 0.0)

	func _tile(u: int, v: int) -> Rect2:   # atlas quadrant: TL (0, 0), BL (0, 1), TR (1, 0), BR (1, 1)
		var tw := chain_tex.get_width() / 2.0
		var th := chain_tex.get_height() / 2.0
		return Rect2(u * tw, v * th, tw, th)

	# The chain links as [world rect, atlas tile (u, v)] in draw order (top run, then the left and right vertical runs, odd indices first).
	func chain_quads() -> Array:
		var out := []
		if chain_tex == null:
			return out
		var tw := chain_tex.get_width() / 2.0
		var th := chain_tex.get_height() / 2.0
		var x := bal.origin.x
		var y := bal.origin.y
		var h := float(half())
		var off := int(bal.offset)
		var n_top := int(ceil(bal.dist / 8.0))   # +0x110
		var x0 := -5.0 - float(off - 16 * int(off / 16.0)) - h   # off rem 16 (C remainder)
		for i in n_top:
			out.append([Rect2(x + x0 + 8.0 * i, y + 16.0, tw, th), Vector2i(0, i & 1)])   # TL even, BL odd
		for side in 2:
			var l := bal.chain + (off if side == 0 else -off)
			var cx := x - h - 32.0 if side == 0 else x + h + 16.0
			var n := maxi(int(ceil((l + 7.0) / 8.0)), 0)
			for pass_odd in [1, 0]:   # two passes (odd, then even indices) into the same item
				for i in n:
					if (i & 1) != pass_odd:
						continue
					var top := y + l + 35.0 - 8.0 * i   # anchor line = the quad top (the doc "+ texH / 2 above that" is render y-up: the quad reaches texH / 2 further in the pan direction; link direction matches the exe, CONFIRMED 2026-12-05)
					out.append([Rect2(cx, top, tw, th), Vector2i(1, 0 if pass_odd == 1 else 1)])   # TR odd, BR even
		return out

	func _draw_chain() -> void:
		if chain_tex == null:
			return
		for q in chain_quads():
			chain_node.draw_texture_rect_region(chain_tex, q[0], _tile(q[1].x, q[1].y))
