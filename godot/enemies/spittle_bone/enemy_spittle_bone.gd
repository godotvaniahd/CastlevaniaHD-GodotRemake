# Spittle Bone ("boosk") per docs/enemies/boosk.md (vtable 0x821e3bd0, Think 0x822f7968, spit timer 0x822fcd58).
# param (+0x4c): & 0xf = n (n 2..8 -> crawl n*60 px/s, else 60); & 0xf0 -> start on the ceiling (+0xf3ac); & 0xf00 -> start on a wall (+0xf3ad:
# nearest wall within 1024 px, left wins a tie); (param >> 5) & 0x780 -> dormant (+0xf3b0): wait rand(50,100)*0.1 s before attacking.
# Crawl = 1:1 port of Think states 1..6 (2026-10-31) on the exe terrain probes of StageHit (0x823c37d0 ray, 0x823c2d80 floor, 0x823c29c8
# ceiling, 0x823c2720 / 0x823c2468 wall edges, 0x823c31d8 tile): 1 floor, 2 ceiling, 3 wall on its left, 4 wall on its right, 5 floor slope,
# 6 ceiling slope. Only cells with bit 0x02 are crawlable (ray mode 2): one-way plates are not. The dir vector +0xf3b4 is the motion;
# 0x822fb180 turns the drawn dir +0xf3bc toward it by speed / 60 * 4.71239 * dt rad (4.71 rad/s at 60 px/s: a corner takes 1/3 s) and adds
# the turn to the body angle (exe angle = -rotation, sign CONFIRMED by 0x825c0d50 and the attach constants). 7 = death (parts fade by rand(2,5) alpha per frame), 8 = hidden. Spit: see _attack. Hooks: hit (StageHit), is_solid
# (spray particles), spawn_shot(node).
class_name EnemySpittleBone extends EnemyBase
# The crawling body is anim A_KABSKL0 (frames 51.., 16x32 at canvas (8,8), body box (12,12,8,25)): feet centre = box bottom centre (16, 37) in that canvas.
# (The old (-82,-127) was the A_BOOSK* canvas: it drew the body ~100 px off the surface it crawls on, V 2026-10-26.)
func _init() -> void:
	origin_shift = Vector2(-16, -37)
const S_FLOOR := 1
const S_CEIL := 2
const S_LWALL := 3              # wall on its left (x - 1 solid: 0x823c2468 at x - 1), exe angle -pi/2 (0x821df738), rotation +pi/2
const S_RWALL := 4              # wall on its right (0x823c2720 at x + 1), exe angle +pi/2 (0x821df71c), rotation -pi/2
const S_FSLOPE := 5             # 0x822fba48
const S_CSLOPE := 6             # 0x822fc0a0
const S_DEAD := 7
const S_HIDDEN := 8
const TURN_K := 4.71239         # 0x828f6954; turn limit = speed * 0x821de448 (1/60) * this * dt (f1 = dt reaches 0x825c1a68 at 0x822fb5c8)
const HEAD_OUT := 24.0          # head offset magnitude (0x821cba90 / 0x821d62b0)
const HEAD_SPR := Vector2(0, -22)   # head sprite offset +0xf3c4 at angle 0 (0x821daf38; the +-3 x term is +0xf3dc * -3, +0xf3dc = 0 at ctor)
const PROBE := 1024             # attach ray length 0x400
const BASE_SPEED := 60.0        # 0x821c3000
const STEP_CAP := 8.0           # 0x821c0328
const SWEEP_RATE := PI / 2.0    # 0x828f6958
const SWEEP_MAX := 0.7853982
const MOUTH_OUT := 8.0
const DIE_FRAME := 77           # "die": the +0xf8 frame part 0x82242c88(0x4d) shown by OnDeath (4 parts)
const DIE_PARTS := [[8, 16, 8, 24], [16, 16, 8, 24], [8, 16, 16, 16], [9, 4, 16, 16]]
# into-surface vector per crawl state (slope states take the vector of their surface)
const GRAV := {1: Vector2(0, 1), 2: Vector2(0, -1), 3: Vector2(-1, 0), 4: Vector2(1, 0), 5: Vector2(0, 1), 6: Vector2(0, -1)}

var param := 0
var speed := BASE_SPEED         # +0xf3e4
var dormant := 0                # +0xf3b0
var armed := true               # +0xf43c
var wake := 0.0                 # +0xf440
var sub := 0                    # +0xf3a8
var timer := 0.0                # +0xf444
var sweep := 0.0                # +0xf44c
var sweep_dir := -1.0           # +0xf450 = 0 at ctor: angle decreases first
var sweep_left := 0.0           # +0xf448 sweep length 2 s
var ramp := 0.0                 # +0xf454
var dir := Vector2(1, 0)        # +0xf3b4 motion dir
var drawn := Vector2(1, 0)      # +0xf3bc drawn dir (eases toward dir)
var turning := false            # +0xf3d7
var spray: EnemySpray = null
var spits := 0
var head_ofs := Vector2(0, -HEAD_OUT) # +0xf3cc at angle 0 (0x821f8ee0); rotated with the body angle
var head: AnimatedSprite2D = null     # +0x108[2], anim 7 "KABSKL FACE"
var parts: Array = []                 # death parts [sprite, velocity, spin, alpha, fade step] (0x82247d00 slots)
var spawn_shot: Callable = Callable()

func _init_state() -> void:
	var n := param & 0xf
	speed = n * BASE_SPEED if n >= 2 and n <= 8 else BASE_SPEED
	dormant = (param >> 5) & 0x780
	dir = Vector2(1 if facing >= 0 else -1, 0)   # vt+0x08: +0xf3b4 = +0x78 (facing)
	drawn = dir
	turning = false
	rotation = 0.0
	if (param & 0xf0) != 0:
		_attach_vertical(S_CEIL)
	elif (param & 0xf00) != 0:
		_wall_start()
	else:
		_attach_vertical(S_FLOOR)
	armed = dormant == 0
	wake = rng.randi_range(50, 100) * 0.1
	sub = 0
	timer = 0.0
	ramp = 0.0
	sweep = 0.0
	sweep_dir = -1.0
	spray = null
	play(5, true)   # A_KABSKL0
	_make_head()

# attach 0x822fa258: floor = ray 1024 px down (mode 2), position (hit x, hit y + 0x823c2d80) = the free row above the floor; ceiling = ray up,
# hit y + 0x823c29c8 (free row below), body angle += pi. No hit: the state stays as it was (stays put).
func _attach_vertical(s: int) -> void:
	state = s
	if s == S_CEIL:
		rotation = PI
	if hit == null:
		return
	var x := int(position.x)
	var y := int(position.y)
	var h := hit.ray_cast(Vector2(x, y), Vector2(x, y + (PROBE if s == S_FLOOR else -PROBE)), 2, true)
	if h == Vector2.INF:
		return
	position = Vector2(h.x, h.y + (hit.floor_ofs(int(h.x), int(h.y), false, true) if s == S_FLOOR else hit.ceil_ofs(int(h.x), int(h.y), true)))

# +0xf3ad (attach 0x822fa258): rays 1024 px right and left at the body height (mode 2), nearest wall wins, left on a tie; right hit -> x = hit
# + 0x823c2720 (state 4, -pi/2), left hit -> hit + 0x823c2468 (state 3, +pi/2); dir = (0, -1) when the stored dir.x <= 0 else (0, +1).
func _wall_start() -> void:
	state = S_FLOOR
	if hit == null:
		return
	var x := int(position.x)
	var y := int(position.y)
	var r := hit.ray_cast(Vector2(x, y), Vector2(x + PROBE, y), 2, true)
	var l := hit.ray_cast(Vector2(x, y), Vector2(x - PROBE, y), 2, true)
	if r == Vector2.INF and l == Vector2.INF:
		return
	var left := r == Vector2.INF or (l != Vector2.INF and x - l.x <= r.x - x)
	dir = Vector2(0, -1 if dir.x <= 0 else 1)
	drawn = dir
	if left:
		state = S_LWALL
		position.x = l.x + hit.edge_l(int(l.x), int(l.y), true)
		rotation = PI / 2.0
	else:
		state = S_RWALL
		position.x = r.x + hit.edge_r(int(r.x), int(r.y), true)
		rotation = -PI / 2.0

func grav() -> Vector2:   # into-surface vector
	return GRAV.get(state, Vector2(0, 1))

func surface_angle() -> float:   # resting body rotation of a crawl state (floor 0, ceiling pi, left wall +pi/2, right wall -pi/2)
	return Vector2(0, 1).angle_to(grav())

# vt+0x9c 0x822f9c18: every box of the body frame becomes a quad region (class 0x821e1948, type 3): corners (x0, y0), (x1, y0), (x1, y1),
# (x0, y1) turned by -+0xf3d8 (= rotation here: x' = c x - s y, y' = s x + c y) about the body position, flags 0x40000009, power 1.0, ATK;
# hit test 0x823c4410 = two triangles = the quad. The hit tests use these (hurt_shapes / contact_shapes, HitQuad); boxes() gives their
# bounding rects for overlays and spark points. None while dying (states 7 / 8: the slot runs only for the drawn body sprite).
func quads() -> Array:
	if state >= S_DEAD:
		return []
	var out := []
	for r in super.boxes():
		var pts := PackedVector2Array()
		for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			pts.append(position + (c - position).rotated(rotation))
		out.append(HitQuad.new(pts))
	return out

func boxes() -> Array:
	var out := []
	for q in quads():
		out.append(q.bounds())
	return out

func hurt_shapes() -> Array:   # each region carries 0x40000009 (body and contact): the same quad for both (one box per crawl frame)
	return quads().slice(0, 1)

func contact_shapes() -> Array:
	var q := quads()
	return q if q.size() <= 1 else q.slice(1, 2)

func streams_late_parts() -> bool:   # the head is made in the think
	return true

func _think(dt: float) -> void:
	if state == S_DEAD:
		_dying(dt)
		return
	if state == S_HIDDEN or state < S_FLOOR:
		return
	if not armed:
		wake -= dt
		if wake <= 0.0:
			armed = true
	match state:
		S_FLOOR: _floor(dt, 1)
		S_CEIL: _floor(dt, -1)
		S_LWALL: _wall(dt, 1)
		S_RWALL: _wall(dt, -1)
		S_FSLOPE: _slope(dt, 1)
		S_CSLOPE: _slope(dt, -1)
	_turn(dt)
	_head()
	_attack(dt)

func _ray(x0: int, y0: int, x1: int, y1: int, mode := 2) -> Vector2:
	return hit.ray_cast(Vector2(x0, y0), Vector2(x1, y1), mode, true) if hit != null else Vector2.INF

func _tile(x: int, y: int) -> int:
	return hit.tile_px(x, y) if hit != null else 0

# 0x8224eaf8(4, pos, (0, g), flag 1): the start cell counts when it has bit 0x02 and the floor probe moves it; else a 4 px ray (mode 2).
func _ground(p: Vector2, g: int) -> bool:
	if hit == null:
		return true
	var x := int(p.x)
	var y := int(p.y)
	if (_tile(x, y) & 2) != 0 and hit.floor_ofs(x, y, false, true) != 0:
		return true
	return _ray(x, y, x, y + 4 * g) != Vector2.INF

func _slope_cell(t: int, ceiling: bool) -> bool:   # slope bits with (ceiling) / without (floor) bit 0x02
	return (t & 0xc0) != 0 and ((t & 2) != 0) == ceiling

func _switch_to(s: int, d: Vector2) -> void:
	state = s
	dir = d
	turning = true

# States 1 (g = 1) and 2 (g = -1), Think 0x822f7968: step dir * min(speed dt, 8); a slope cell at (x, y + g), (x, y - g) or (x + 4 dir.x,
# y + 4 g) -> state 5 / 6 at (x, y +- 1); no ground within 4 px -> outer corner onto the side face at (x -+ 8, y + 8 g) (wall edge, floor
# probe + 1 / ceiling probe), dir (0, g); a wall 1 px ahead on the line y - 8 g -> inner corner, x = hit + wall edge, dir (0, -g).
func _floor(dt: float, g: int) -> void:
	var p := position + dir * minf(speed * dt, STEP_CAP)
	var x := int(p.x)
	var y := int(p.y)
	var on_ceil := g < 0
	var into := S_CSLOPE if on_ceil else S_FSLOPE
	if _slope_cell(_tile(x, y + g), on_ceil):
		state = into
		position = Vector2(x, y + g)
		return
	if _slope_cell(_tile(x, y - g), on_ceil):
		state = into
		position = Vector2(x, y - g)
		return
	if _slope_cell(_tile(x + int(4.0 * dir.x), y + 4 * g), on_ceil):
		state = into
		position = Vector2(x, y + g)
		return
	if absf(dir.x) > 1e-5 and not _ground(p, g):
		var ix: int
		var iy := int(p.y + 8.0 * g)
		if dir.x <= 0.0:
			ix = int(p.x + 8.0)
			_switch_to(S_RWALL, Vector2(0, g))
			p = Vector2(ix + hit.edge_r(ix, iy, true), iy)
		else:
			ix = int(p.x - 8.0)
			_switch_to(S_LWALL, Vector2(0, g))
			p = Vector2(ix + hit.edge_l(ix, iy, true), iy)
		p.y += (hit.floor_ofs(ix, iy, false, true) + 1) if not on_ceil else hit.ceil_ofs(ix, iy, true)
		position = p
		return
	var ly := int(p.y - 8.0 * g)
	if dir.x < 0.0:
		var h := _ray(x, ly, x - 1, ly)
		if h != Vector2.INF:
			_switch_to(S_LWALL, Vector2(0, -g))
			p.x = h.x + hit.edge_l(int(h.x), int(h.y), true)
	elif dir.x > 0.0:
		var h := _ray(x, ly, x + 1, ly)
		if h != Vector2.INF:
			_switch_to(S_RWALL, Vector2(0, -g))
			p.x = h.x + hit.edge_r(int(h.x), int(h.y), true)
	position = p

# States 3 (s = 1, wall on the left) and 4 (s = -1, wall on the right): rays on the body line x + 8 s. Ahead (1 px up / down) hit -> ceiling
# (going up) or floor (going down) with dir (s, 0); else the wall cell at x - s ends (wall edge 0) -> outer corner: ray from (x - 3 s, y -+ 8)
# over 16 px -> floor (going up) / ceiling (going down) with dir (-s, 0). State 4 going down probes x + 1, not x + 3 (decompile, as read).
func _wall(dt: float, s: int) -> void:
	var p := position + dir * minf(speed * dt, STEP_CAP)
	var x := int(p.x)
	var y := int(p.y)
	var bx := x + 8 * s
	if dir.y < 0.0:
		var h := _ray(bx, y, bx, y - 1)
		if h != Vector2.INF:
			_switch_to(S_CEIL, Vector2(s, 0))
			position = Vector2(p.x, h.y + hit.ceil_ofs(int(h.x), int(h.y), true))
			return
		if _edge_side(x - s, y, s) == 0:
			var ox := x - 3 * s
			var o := _ray(ox, y - 8, ox, y + 8)
			if o != Vector2.INF:
				_switch_to(S_FLOOR, Vector2(-s, 0))
				position = Vector2(ox, o.y + hit.floor_ofs(int(o.x), int(o.y), false, true))
				return
	else:
		var h := _ray(bx, y, bx, y + 1)
		if h != Vector2.INF:
			_switch_to(S_FLOOR, Vector2(s, 0))
			position = Vector2(p.x, h.y + hit.floor_ofs(int(h.x), int(h.y), false, true))
			return
		if _edge_side(x - s, y, s) == 0:
			var ox := x - 3 * s if s > 0 else x + 1
			var o := _ray(ox, y + 8, ox, y - 8)
			if o != Vector2.INF:
				_switch_to(S_CEIL, Vector2(-s, 0))
				position = Vector2(ox, o.y + hit.ceil_ofs(int(o.x), int(o.y), true))
				return
	position = p

func _edge_side(x: int, y: int, s: int) -> int:   # wall still there? left wall: 0x823c2468, right wall: 0x823c2720
	if hit == null:
		return 1
	return hit.edge_l(x, y, true) if s > 0 else hit.edge_r(x, y, true)

# States 5 (g = 1, 0x822fba48) and 6 (g = -1, 0x822fc0a0): step along normalize(dir); the cell at (x, y + g): a slope sets dir by its kind
# (t >> 6: (+-1, v), (+-2, v), (+-4, v) normalised, v = -g uphill / +g downhill by bit 0x04 and the sign of dir.x); a plain cell hands over
# to floor / ceiling / wall (0x822fc718 / 0x822fc8c0 / 0x822fca68 / 0x822fcbe0); then re-snap with a 16 px ray (mode 2) + floor / ceiling probe.
func _slope(dt: float, g: int) -> void:
	dir = dir.normalized()
	position += dir * minf(speed * dt, STEP_CAP)
	var x := int(position.x)
	var y := int(position.y)
	var t := _tile(x, y + g)
	var kd := 0
	if (t & 0xc0) != 0:
		kd = 3 if (t & 4) != 0 else 4
	var sx := 1.0 if dir.x >= 0.0 else -1.0
	var v := 0   # new dir y (0 = no slope turn): bit 0x04 ("/") with dir.x > 0 or no bit 0x04 ("\") with dir.x < 0 -> -1 (up), else +1;
	if kd != 0 and dir.x != 0.0:   # same table in 5 and 6 (0x822fbc04 / 0x822fbd70, 0x822fc3c4 / 0x822fc25c)
		v = -1 if (kd == 3) == (dir.x > 0.0) else 1
	if v != 0:
		var k: float = [0.0, 1.0, 2.0, 4.0][t >> 6]
		dir = Vector2(sx * k, v).normalized()
		turning = true
	elif _hand_over(t, x, y, g, sx):
		return
	var h := _ray(x, y, x, y + 16 * g)
	if h != Vector2.INF:
		position.y = h.y + (hit.floor_ofs(int(h.x), int(h.y), false, true) if g > 0 else hit.ceil_ofs(int(h.x), int(h.y), true))

func _hand_over(t: int, x: int, y: int, g: int, sx: float) -> bool:
	var t3 := 0
	if t == 3:
		var t2 := _tile(x, y - 16 * g) if g > 0 else _tile(x, y + 15)
		if (t2 & 0xc0) != 0:
			return false
		if t2 == 3:   # a wall ahead: up it from the floor slope (flag 1), down it from the ceiling slope (flag 0)
			return _exit(x, y, g > 0, dir.x > 0.0)
		if t2 != 0:
			return false
		t3 = _tile(x + int(sx * 8.0), y + g)
		if (t3 & 0xc0) != 0:
			return false
	elif t == 0:
		t3 = _tile(x, y + 8) if g > 0 else _tile(x, y - 1)
		if (t3 & 0xc0) != 0:
			return false
	else:
		return false
	if t3 == 0:   # nothing under the next step: outer corner down (floor) / up (ceiling) the face behind
		if g > 0:
			return _exit(x - 8, y + 1, false, false) if dir.x > 0.0 else _exit(x + 8, y + 1, false, true)
		return _exit(x + 8, y - 1, true, true) if dir.x <= 0.0 else _exit(x - 8, y - 1, true, false)
	return _to_flat(x, y, g)

# 0x822fc718 (g = 1: ray 16 px down, mode 1, floor probe, state 1) / 0x822fc8c0 (g = -1: ray up, mode 2, ceiling probe, state 2); dir (+-1, 0).
func _to_flat(x: int, y: int, g: int) -> bool:
	var h := _ray(x, y, x, y + 16 * g, 1 if g > 0 else 2)
	if h == Vector2.INF:
		return false
	position = Vector2(h.x, h.y + (hit.floor_ofs(int(h.x), int(h.y), false, true) if g > 0 else hit.ceil_ofs(int(h.x), int(h.y), true)))
	_switch_to(S_FLOOR if g > 0 else S_CEIL, Vector2(-1 if dir.x <= 0.0 else 1, 0))
	return true

# 0x822fca68 (right = false: ray 1 px left, x = hit + 0x823c2468, state 3) / 0x822fcbe0 (right: ray 1 px right, + 0x823c2720, state 4);
# dir (0, -1) when up (flag 1) else (0, +1).
func _exit(x: int, y: int, up: bool, right: bool) -> bool:
	var h := _ray(x, y, x + (1 if right else -1), y)
	if h == Vector2.INF:
		return false
	position.x = h.x + (hit.edge_r(int(h.x), int(h.y), true) if right else hit.edge_l(int(h.x), int(h.y), true))
	_switch_to(S_RWALL if right else S_LWALL, Vector2(0, -1 if up else 1))
	return true

# 0x822fb180: while +0xf3d7 is set and |dir - drawn| >= 1e-5, turn the drawn dir toward dir by at most speed / 60 * 4.71239 * dt rad
# (0x825c1a68), add the signed turn (0x825c0d50: acos of the dot, sign of cross(new, old)) to the body angle; else clear the flag and add the
# rest. Exe angle = -rotation (0x825c0d50 sign; attach: wall on the right = +pi/2), so the head offset (-24 sin a, -24 cos a) = (0, -24)
# rotated by rotation, on the free side. CONFIRMED.
func _turn(dt: float) -> void:
	if not turning:
		return
	var want := dir.normalized()
	var a := drawn.angle_to(want)
	var mx := speed / 60.0 * TURN_K * dt
	var d := clampf(a, -mx, mx)
	drawn = drawn.rotated(d)
	rotation = wrapf(rotation + d, -PI, PI)
	if absf(a) <= mx:
		drawn = want
		turning = false

# vt+0x6c: normalize(+0xf3cc) turned by the sweep angle +0xf44c with 0x8222ada8 / 0x82387f48 (x' = c x - s y, y' = s x + c y: clockwise on
# screen for a positive angle = Godot rotated(+sweep)), so the spray leaves where the face points (head sprite angle = body - sweep in exe terms
# = rotation + sweep here). No player read. CONFIRMED.
func aim_dir() -> Vector2:
	return head_ofs.rotated(rotation).normalized().rotated(sweep)

func head_pos() -> Vector2:
	return position + head_ofs.rotated(rotation)

# Head sprite +0x108[2] (vt+0x08 0x82242600(7): anim 7 "KABSKL FACE"), drawn at +0xf3c4 = (0, -22) rotated with the body (0x822fb180),
# its own angle = body angle - sweep (0x822fcd58 vt+0x64) = rotation + sweep here. In front of the body: the base draw 0x82241ba0 gives
# each later sprite list +0.001 depth (0x821de404) and larger depth draws later, so a later child at the same z_index. +0x108[1] (anim 6
# A_KABSKL1) is hidden at vt+0x08 and never shown by the class (no other reference in 0x822f7018..0x822fd040): not built.
func _make_head() -> void:
	if head != null or sf == null or not sf.has_animation("a007"):
		return
	head = StepSprite.new()
	head.sprite_frames = sf
	head.material = spr.material
	head.centered = false
	head.top_level = true
	head.z_index = z_index
	add_child(head)
	head.frame_changed.connect(_place_head)
	head.play("a007")
	_place_head()

func _place_head() -> void:
	if head == null:
		return
	var offs: Array = sf.get_meta("offsets").get(head.animation, [])
	var o: Vector2 = offs[head.frame] if head.frame < offs.size() else Vector2.ZERO
	head.rotation = rotation + sweep
	head.position = to_global(HEAD_SPR) + o.rotated(head.rotation)
	head.visible = visible and state < S_DEAD

func _head() -> void:
	_place_head()
	if spray != null and is_instance_valid(spray) and not spray.dead:   # vt+0x6c sub 2: re-placed at the mouth and re-aimed each frame
		spray.global_position = head_pos() + aim_dir() * MOUTH_OUT
		spray.dir = aim_dir()

func _attack(dt: float) -> void:   # 0x822fcd58 (traced 2026-10-18)
	match sub:
		0:   # rest: +0xf444 counts down (0 at ctor -> first sweep at once); head angle eases back via the 1 -> 0 ramp +0xf454
			timer -= dt
			if timer < 0.0:
				sub = 1
				sweep_left = 2.0   # +0xf448 (PS3-boosk-2: the +0xf3b0 == 2 halved / doubled branch is dead code)
			ramp = clampf(ramp - dt, 0.0, 1.0)
			sweep *= ramp
		1:   # vt+0x6c creates and launches the emitter in this frame (only when ready +0xf43c)
			if armed and (spray == null or not is_instance_valid(spray)):
				_spit()
			sub = 2
		2:   # sweep +-45 deg at pi/2 rad/s (flag +0xf450: 0 = turning negative first); the emitter follows the mouth
			sweep += sweep_dir * SWEEP_RATE * dt
			if sweep_dir > 0.0 and sweep > SWEEP_MAX:
				sweep_dir = -1.0
			elif sweep_dir < 0.0 and sweep < -SWEEP_MAX:
				sweep_dir = 1.0
			sweep_left -= dt
			if sweep_left < 0.0:
				sub = 3
		3:   # release the emitter handle (+0xf438, marks it dead), rest 5 s
			_drop_spray()
			timer = 5.0
			ramp = 1.0
			sub = 0
func _spit() -> void:   # vt+0x6c
	spits += 1
	spray = EnemySpray.new()
	CharlotteBound.tag(spray, self)   # BS-C2: the particles copy it (Raging Fire 1865)
	spray.atk = atk
	spray.dir = aim_dir()
	spray.is_solid = is_solid
	spray.hit = hit
	spray.lifetime = INF   # enemy owner: no 1 s limit (0x8249a9f8); sub 3 drops it after the 2 s sweep
	spray.position = head_pos() + aim_dir() * MOUTH_OUT
	if spawn_shot.is_valid():
		spray.spawn_particle = spawn_shot
		spawn_shot.call(spray)
	elif get_parent():
		get_parent().add_child(spray)
	spray.launch()

# OnDeath 0x822f9790: state 7; body and head sprites hidden; the "die" frame part (frame 77, 4 parts) shown at the body angle, each part
# registered by 0x82247d00: spin +-frand(0.314, 4 pi) (exe sign: negative when the part's x velocity > 0, i.e. turning clockwise on screen
# = Godot positive), velocity = normalize(+0x1b4) turned clockwise (0x82387f48) by frand(0.26, 0.52), or frand(-0.52, -0.26) when its x > 0,
# both x 0.5 when its y > 0, times +0x1cc x frand(0.5, 1.2); alpha 255, fade step rand(2, 5) per frame (+0xf410..), gravity +0xf354 = 400.
# +0x1b4 = the killing hit's direction (hit record +0x20, or attacker region -> victim region 0x823c7010 when that is zero), +0x1cc = the hit
# record's +0x18 (min 0, 0 from the ctor): both come from HitCheck.mark_attack (hit_vec / hit_from / hit_knock, PS3-boosk-3); a
# kill without an attacker record leaves 0: the parts drop. The emitter handle +0xf438 is marked removed and cleared; SE_EN_SKEL_SMALL_OUT.
var _hit_power := 0.0           # +0x1cc (PS3-boosk-3: attacker +0x18 via HitCheck.mark_attack)
var _hit_dir := Vector2.ZERO    # +0x1b4
var hit_from := Vector2.INF     # HitCheck.mark_attack: attacker region centre of the coming hit
var hit_knock := 0.0            # attacker +0x18
var hit_vec := Vector2.ZERO     # the attacking region's +0x20 vector
const GRAVITY := 400.0          # +0xf354 = 0x821eb7e0, set by OnDeath, read by the part integrator 0x82247fd0
const BOUNCE := 0.1             # 0x82247d00 slot +0x274 (0x821037d8): restitution per terrain contact

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if hit_from != Vector2.INF or hit_vec != Vector2.ZERO:   # 0x82246df0: +0x1b4 = unit(region +0x20), else unit(victim centre - attacker centre); +0x1cc = attacker +0x18, min 0
		var hb := hurt_boxes()
		var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else position
		_hit_dir = hit_vec.normalized() if hit_vec != Vector2.ZERO else (vc - hit_from).normalized()
		_hit_power = maxf(hit_knock, 0.0)
	else:   # no attacker record: the ctor zeros stay (the parts drop)
		_hit_dir = Vector2.ZERO
		_hit_power = 0.0
	hit_from = Vector2.INF
	hit_knock = 0.0
	hit_vec = Vector2.ZERO
	return super(power, flags, dragon_helm, berserker)

func _on_death() -> void:
	state = S_DEAD
	_drop_spray()
	SePlayer.play_cue("SE_EN_SKEL_SMALL_OUT", position)   # OnDeath 0x822f9c04
	spr.visible = false
	if head != null:
		head.visible = false
	_fling()

func _fling() -> void:
	_clear_parts()
	if sf == null or not sf.has_meta("frames"):
		return
	var f = sf.get_meta("frames")[DIE_FRAME]
	var tex := load("%s/frames/%03d.png" % [asset_dir, DIE_FRAME]) as Texture2D
	if tex == null:
		return
	var u := _hit_dir
	for pdef in DIE_PARTS:
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(pdef[0] - f.ox, pdef[1] - f.oy, pdef[2], pdef[3])
		s.texture = at
		s.material = spr.material
		s.centered = true   # the part turns about its centre (slot pivot +0x288)
		s.top_level = true
		s.z_index = z_index
		s.rotation = rotation
		s.global_position = to_global(Vector2(pdef[0] + pdef[2] * 0.5, pdef[1] + pdef[3] * 0.5) + origin_shift)
		add_child(s)
		var k := 0.5 if u.y > 0.0 else 1.0
		var turn := rng.randf_range(-0.52 * k, -0.26 * k) if u.x > 0.0 else rng.randf_range(0.26 * k, 0.52 * k)
		var v := u.rotated(turn) * _hit_power * rng.randf_range(0.5, 1.2)
		var spin := rng.randf_range(0.314159, 12.56637) * (1.0 if v.x > 0.0 else -1.0)
		parts.append([s, v, spin, 255, rng.randi_range(2, 4)])   # rand(2, 5) = 2..4

## Resolve an embedded death piece against the neighbours behind its motion.
## A blocked horizontal neighbour selects vertical reflection, even if both
## coordinates need a correction. Only an isolated tile compares push lengths.
func _part_contact(q: Vector2, v: Vector2) -> Array[Vector2]:
	var x: int = int(q.x)
	var y: int = int(q.y)
	var dx: int = -int(signf(v.x)) if absf(v.x) > 0.00001 else 0
	var dy: int = -int(signf(v.y)) if absf(v.y) > 0.00001 else 0
	var px: int = 0
	var py: int = 0
	var blocked_x: bool = false
	var blocked_y: bool = false
	if dx != 0:
		px = hit.edge_r(x, y) if dx < 0 else hit.edge_l(x, y)
		blocked_x = hit.tile_px(x + 16 * dx, y) not in [0, 8]
	if dy != 0:
		py = hit.floor_ofs(x, y) if dy < 0 else hit.ceil_ofs(x, y)
		blocked_y = hit.tile_px(x, y + 16 * dy) not in [0, 8]
	if blocked_x or blocked_y:
		if blocked_x and py * dy > 0:
			q.y += py
		if blocked_y and px * dx > 0:
			q.x += px
		if blocked_x and dy != 0:
			v.y = -v.y
		elif not blocked_x and dx != 0:
			v.x = -v.x
	elif px == 0 or (py != 0 and absi(py) < absi(px)):
		q.y += py
		if dy != 0:
			v.y = -v.y
	else:
		q.x += px
		v.x = -v.x
	return [q, v]

## Apply the shared restitution and stop threshold after the contact response.
func _dying(dt: float) -> void:
	var any := false
	for p in parts:
		if p[3] > 0:
			p[3] = maxi(p[3] - p[4], 0)
			any = true
		var s: Sprite2D = p[0]
		var v: Vector2 = p[1]
		var q := s.global_position + v * dt
		if hit != null and hit.floor_ofs(int(q.x), int(q.y)) != 0:
			var contact: Array[Vector2] = _part_contact(q, v)
			q = contact[0]
			v = contact[1]
			if BOUNCE * v.length() < 1.0:
				v = Vector2.ZERO
				p[2] = 0.0
			else:
				v *= BOUNCE
				p[2] *= BOUNCE
		else:
			v.y += GRAVITY * dt
		p[1] = v
		s.global_position = q
		s.rotation = wrapf(s.rotation + p[2] * dt, -PI, PI)
		s.modulate.a = p[3] / 255.0
	if not any:
		_clear_parts()
		state = S_HIDDEN
		removed = true
		visible = false

func _clear_parts() -> void:
	for p in parts:
		if is_instance_valid(p[0]):
			p[0].queue_free()
	parts.clear()

func _drop_spray() -> void:
	if spray != null and is_instance_valid(spray):
		spray.dead = true
		spray.queue_free()
	spray = null

func _exit_tree() -> void:   # Free slot +0x0c 0x822f71b0
	_drop_spray()

func _reset() -> void:
	_clear_parts()
	_hit_power = 0.0
	_hit_dir = Vector2.ZERO
	spr.visible = true
	visible = true
	rotation = 0.0
	_init_state()
