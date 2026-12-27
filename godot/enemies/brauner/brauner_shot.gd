# Brauner's three status shots (state 4 curse "noroi", state 5 poison "doku", state 6 petrify "sekika"). docs/enemies/brau.md Stage C.
# POISON (CONFIRMED, update 0x824a5aa0): spawn (x, y - 90); sub 1 scale 0 -> 1 at 2 / s; sub 2 brau00 anim 0x1c -> 0x1d (vial), 0.1 s; sub 3 horizontal burst
# (+-280, 0) (0x821dfbcc, side = facing) for 0.25 s then x 0.85 per frame until 0.5 s, SE 0x13c, stop; sub 4 / 5 two gas ends (doku anim 0) at the stop
# point separate along x, speed += 40 / s up to 60 px/s (0x821c3000), SE 0x13d every 1/3 s, each end fades (1000 / s) once its map area differs from the start area (here: a
# solid tile), 5 trailing segments per end. Boxes (0x824a6790): one per end + the segments, flags 0x4000 (power ATK x 1.25).
# Rebuilt 2026-11-10 (Sonnet, from the Opus "Stage E" read): sub 2 ends with the vial hidden and the thrown blob (brau00 frame 0x8b) shown; sub 4 (0.64 s): the
# blob grows 1 + min(3 t, 5) and fades 255 - 400 t, the end parts scale min(t, 1) and fade in min(400 t, 255); each end carries FIVE SPOKE segments (doku frame 6,
# 40 x 120), angle 2 pi x 0.2 x (i mod 5) + max(0, ts - 1) x d x r (d = -1 end A, +1 end B, r = 1.08 rad/s, Hard 2.25), each spoke with 4 boxes 20 x 20 (scale 1)
# at 25 / 50 / 75 / 100 px along (cos th, sin th), th = 0.3 - angle; the end box is a square of half size 30 x scale; every box only while its end's
# alpha (+0x198 / +0x19c, starts 255, falls 1000 / s in sub 5) is above 127.5. Rule 9: flags 0x4000 only -> NOT breakable.
# PETRIFY (ctor 0x824a8230, Load 0x824a83f8, update 0x824a8740, child spawner vt+0x64 0x824a85e0; re-read 2026-11-14, brau.md "Stage F", CONFIRMED): parts d8[0] brau00
# anim 0x1c and c8[0] brau00 FRAME 0x8b (the thrown stone, hidden); sub 1 scale 0 -> 1 at 2 / s; sub 2 anim 0x1c -> 0x1d, when it ends the stone frame shows and the anim
# part hides, 0.2 s later velocity (70 s, -170); sub 3 spin -0.25 rad per frame (+0.25 while vx < 0) on the stone frame, vy += 9.8 per frame, until t > 0.6 s (t kept);
# sub 4 spin, v x 0.8 per frame; once |vy| < 8 and the angle is past +-4 pi (0x8292a098 = 2 x 2 pi, static init 0x828312d0): rotations 0, the stone frame hides, anim
# 0x1e shows (stopped at tick 36 = its last frame), v 0, puff clock 0.3; sub 5 t keeps running from sub 3: while t <= 2.5 every frand(-0.05, 0.05) + 0.3 s a puff
# (0x824a8e28 -> class 0x8222d478: brau00 frame 0x91, scale 3 t, alpha 255 - 300 t) and the child flag +0x1b8 (vt+0x64: a BraunerStone while fewer than 6, with pair i of
# the aux roll); after 2.5 s the sprite fades at 500 / s, removed at 0. No box: the base registrar 0x824844b8 walks the shown parts' frame boxes and brau00 frames
# 132..145 have none; flags 0x40000002 (base, enemy owner), power 0 (+0x110 never set: the aux passes ATK to vt+0x94 = +0x194, unused). The petrify bit 0x8000 is
# on the children only (BraunerStone). Rule 9: the stone itself has no box (nothing to hit); its children are BREAKABLE.
# CURSE (class 0x821ea8b8, update 0x824a3fb8, boxes 0x824a50c0; read from the listing 2026-11-09, docs/enemies/brau.md Stage D1, CONFIRMED): sub 0 / 1 scale-in
# 2 / s (brau00 anim 0x1c); 2 anim 0x1d (once) -> the thrown blob (brau00 frame 0x8b) shown, 0.1 s, velocity (70 s, -170); 3 the arc: spin +-0.3 rad per frame
# (+ when vx < 0), vy += 9.8 per frame, 0.65 s; 4 v x 0.8, then SE 0x13a, landing point L, ghost A = (L.x, y0 - 80), ghost B = (L.x, y0 + 80); 5 the splash
# (anim 0x1e up / down at 50 px/s, grows 1 + min(1.5 u, 5) and fades 500 / s after 0.35 s, SE 0x13b), the two curse faces (noroi anim 0) fade in; 6 the sweep:
# B moves sideways (speed += 260 h up to 130 h), A after 0.7 s (0.15 on Hard) (speed += 340 h up to 150 h), both wiggle; a ghost fades 1000 / s once its room
# (room id at (ghost.x, y0)) differs from the start room; A gone -> removed. Boxes: ghost A (alpha > 127.5) x A.x +- 40, y A.y - 20 .. A.y + 60, ghost B
# x B.x +- 40, y B.y - 60 .. B.y + 20; flags 0x40002002 (base enemy-owner + curse), power ATK x 1.25. h = 1.5 on Hard. The blob and splash carry no box.
# Rule 9: none of the three ctors writes flag bit 3 -> NOT breakable (D11).
class_name BraunerShot extends EnemyProjectile

const DIRS := ["res://assets/enemies/noroi", "res://assets/enemies/doku", "res://assets/enemies/sekika"]
const BRAU := "res://assets/enemies/brau00"
const FLAGS := [0x40002002, 0x40004002, 0x40000002]   # base ctor 0x82481d60 (enemy owner) 0x40000002 | curse 0x2000 / poison 0x4000 (ctors); the stone adds none

var kind := 0
var aim := Vector2.ZERO
var facing_dir := -1
var flags := 0x40002002
var hard := false                  # save +0xfc4 (Hard): h = 1.5
var room_at: Callable = Callable()  # room id at a world point (stage hook): the curse ghosts fade outside the start room
var _p0: Part = null               # curse: +0xd8[0] brau00 anims 0x1c / 0x1d / 0x1e
var _p1: Part = null               # +0xd8[1] brau00 anim 0x1e (the lower splash half)
var _blob: Part = null             # +0xc8[0] brau00 frame 0x8b
var _ga: Part = null               # +0xd8[2] noroi anim 0 (ghost A)
var _gb: Part = null               # +0xd8[3] noroi anim 0 (ghost B)
var _x0 := 0.0                     # +0x188 / +0x18c spawn point
var _y0 := 0.0
var _ta := 0.0                     # +0x1b0
var _tb := 0.0                     # +0x1ac
var _ang := 0.0                    # +0x1c0
var _spin := 0.0                   # +0x1c4
var _land := Vector2.ZERO          # +0x180
var _pa := Vector2.ZERO            # +0x190 ghost A
var _pb := Vector2.ZERO            # +0x198 ghost B
var _alpha_a := 0.0                # +0x1a0
var _alpha_b := 0.0                # +0x1a4
var _sp_a := 0.0                   # +0x1b8
var _sp_b := 0.0                   # +0x1b4
var _se13b := false
var _se13b2 := false
var t := 0.0
var sub := 0
var _spr := Sprite2D.new()
var _anim: Array = []
var _ai := 0
var _ft := 0
var _loop := true
var _dir := ""
var _data: Dictionary = {}
var _cache := {}
var _ends: Array = []
var _segs: Array = []              # the 10 spoke parts (poison)
var _seg_t: Array = []             # each spoke's own clock +0x1e0
var _seg_a: Array = []             # each spoke's stored angle (record +0x14): the boxes read it, the clock advances after it
var _start_room := 0               # poison: room id at the stop point (+0x180, +0x184)
var _venom_n := 0                  # droplets spawned (test)
var _puff_t := 0.0
var _speed := 0.0
const GAS_SPEED := 60.0   # 0x821c3000
var _scale := 0.0
var _t2 := 0.0
var _se_t := 0.0
var _fade := 1.0
var _cur_box := Rect2(-8, -8, 16, 16)
var pairs: Array = []              # stone: the 7 (velocity, accel) pairs the aux rolled (+0x1bc + 8i / +0x1f4 + 8i), BraunerStone.roll_pairs
var boss_def := 0.0                # stone: Brauner +0xb0 -> shot +0x198 -> child DEF
var boss_resist: Array = []        # stone: Brauner +0xc4 (0x16 bytes) -> shot +0x19c -> child resist
var spawn_child: Callable = Callable()   # stage hook for the stone children (bones list)
var children_made := 0             # +0x1b4
var _stone_a := 255.0              # +0x190

func _data_of(dir: String) -> Dictionary:
	if not _cache.has(dir):
		_cache[dir] = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	return _cache[dir]

func _set_anim(dir: String, id: int, loop: bool) -> void:
	_dir = dir
	_data = _data_of(dir)
	_anim = []
	for s in _data.anims[id].steps:
		_anim.append([int(s.frame), int(s.dur)])
	_ai = 0
	_ft = 0
	_done = false
	_loop = loop
	_show(int(_anim[0][0]))

func _show(frame: int) -> void:
	var f = _data.frames[frame]
	_spr.texture = load(_dir + "/" + f.png)
	_spr.offset = Vector2(f.ox, f.oy)
	_cur_box = Rect2(-8, -8, 16, 16)
	if f.boxes.size() > 0:
		var b = f.boxes[0]
		_cur_box = Rect2(float(b.x), float(b.y), float(b.w), float(b.h))

var _done := false

func _tick_anim() -> bool:   # true while a non-looping anim has ended (stays on its last frame)
	if _done:
		return true
	_ft += 1
	if _ft >= int(_anim[_ai][1]):
		_ft = 0
		if _ai + 1 >= _anim.size():
			if _loop:
				_ai = 0
			else:
				_done = true
				return true
		else:
			_ai += 1
		_show(int(_anim[_ai][0]))
	return false

func _ready() -> void:
	flags = FLAGS[kind]
	z_index = DrawOrder.FRONT + 1   # 0x824a3d00 / 0x824a5808 / 0x824a76e0: layer 5
	_spr.centered = false
	add_child(_spr)
	match kind:
		0:
			_curse_init()
		1, 2:
			_spr.material = OpdLoader.make_material(BRAU)
			_set_anim(BRAU, 0x1c, true)
			_spr.scale = Vector2.ZERO
			_scale = 0.0
			sub = 1
			_blob = _mk(BRAU)   # +200[0] / +0xc8[0] brau00 frame 0x8b: the thrown vial / stone, shown from the end of sub 2
			_blob.show_frame(0x8b)

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var out := []
	match kind:
		0:
			if _alpha_a > 127.5:
				out.append(Rect2(_pa.x - 40.0, _pa.y - 20.0, 80.0, 80.0))   # 0x821f8910 = 40, 0x821f8990 = 20
			if _alpha_b > 127.5:
				out.append(Rect2(_pb.x - 40.0, _pb.y - 60.0, 80.0, 80.0))
		1:
			if sub >= 4:
				for i in 10:   # 0x824a6790: the end box, then 4 boxes per spoke, each only while its end's alpha is above 127.5
					var e: Dictionary = _ends[i / 5]
					if e.alpha255 > 127.5:
						if i % 5 == 0:
							out.append(Rect2(e.pos - Vector2(30.0, 30.0) * e.scale, Vector2(60.0, 60.0) * e.scale))
						var th: float = 0.3 - _seg_a[i]   # 0x824a6c54: 0.3 - record +0x14
						for k in range(1, 5):
							var c: Vector2 = e.pos + Vector2(cos(th), sin(th)) * (k * e.scale * 25.0)
							var hs: float = e.scale * 10.0
							out.append(Rect2(c - Vector2(hs, hs), Vector2(hs, hs) * 2.0))
		2:
			pass   # base registrar 0x824844b8: frame boxes of the shown parts; brau00 frames 132..145 have none
	return out

func _physics_process(dt: float) -> void:
	t += dt
	match kind:
		0: _curse(dt)
		1: _poison(dt)
		2: _stone(dt)

# ---- curse 0x824a3fb8
class Part extends Sprite2D:   # one drawn part: an OPD anim of `dir` (60 Hz ticks) or a single frame, with the exe's flip about the frame origin
	var data: Dictionary = {}
	var dir := ""
	var steps: Array = []
	var ai := 0
	var ft := 0
	var loop := true
	var done := false
	var anim := -1
	var flip := false
	var cur := -1

	func setup(p_dir: String, p_data: Dictionary) -> void:
		dir = p_dir
		data = p_data
		centered = false
		material = OpdLoader.make_material(p_dir)
		z_index = 0   # its shot carries the layer
		visible = false

	func set_anim(id: int, p_loop: bool) -> void:
		anim = id
		steps = []
		for s in data.anims[id].steps:
			steps.append([int(s.frame), int(s.dur)])
		ai = 0
		ft = 0
		done = false
		loop = p_loop
		_show(int(steps[0][0]))

	func show_frame(i: int) -> void:
		anim = -1
		_show(i)

	func set_flip(f: bool) -> void:
		flip = f
		if cur >= 0:
			_show(cur)

	func _show(i: int) -> void:
		cur = i
		var f = data.frames[i]
		texture = load(dir + "/" + f.png)
		flip_h = flip
		offset = Vector2(float(f.ox), float(f.oy))
		if flip:
			offset.x = -float(f.ox) - float(f.w)

	func tick() -> void:
		if anim < 0 or done:
			return
		ft += 1
		if ft >= int(steps[ai][1]):
			ft = 0
			if ai + 1 >= steps.size():
				if loop:
					ai = 0
				else:
					done = true
					return
			else:
				ai += 1
			_show(int(steps[ai][0]))

func _h() -> float:
	return 1.5 if hard else 1.0

func _mk(dir: String) -> Part:
	var p := Part.new()
	p.setup(dir, _data_of(dir))
	add_child(p)
	return p

func _curse_init() -> void:
	_x0 = position.x
	_y0 = position.y
	_p0 = _mk(BRAU)
	_p1 = _mk(BRAU)
	_blob = _mk(BRAU)
	_ga = _mk(DIRS[0])
	_gb = _mk(DIRS[0])
	_p0.set_anim(0x1c, true)
	_p0.visible = true
	_p0.scale = Vector2.ZERO
	_p1.set_anim(0x1e, false)
	_blob.show_frame(0x8b)
	_ga.set_anim(0, true)
	_gb.set_anim(0, true)
	_ga.set_flip(true)                    # d8[2] vt+0x70(1 | (side & 2)): always flipped
	_gb.set_flip(facing_dir > 0)          # d8[3] vt+0x70(side flag): flipped when the side flag is set (right)
	_scale = 0.0
	sub = 1

static func room_id(hook: Callable, p: Vector2) -> int:   # the stage's room id at a world point (0x823c3150)
	return int(hook.call(p))

func _room_of(p: Vector2) -> int:
	if room_at.is_valid():
		return room_id(room_at, p)
	return 1 if (is_solid.is_valid() and is_solid.call(p)) else 0   # tests / render: the floor stands for a room edge

func _curse(dt: float) -> void:
	var f := dt * 60.0
	var s := float(facing_dir)   # +1 when the body part is flipped (facing right), else -1
	var h := _h()
	for p in [_p0, _p1, _blob, _ga, _gb]:
		p.tick()
	match sub:
		1:   # 0 + 1: scale-in
			_scale = minf(_scale + 2.0 * dt, 1.0)
			_p0.scale = Vector2(_scale, _scale)
			if _scale >= 1.0:
				sub = 2
				_t2 = 0.0
		2:
			if _p0.anim == 0x1c:
				_p0.set_anim(0x1d, false)
			elif _p0.anim == 0x1d and _p0.done:
				_blob.visible = true
				_p0.visible = false
				_t2 += dt
				if _t2 > 0.1:
					_t2 = 0.0
					vel = Vector2(70.0 * s, -170.0)
					sub = 3
		3:
			_spin = 0.3 if vel.x < 0.0 else -0.3
			_ang += _spin * f
			_blob.rotation = -_ang   # the exe's rotation runs the other way round
			vel.y += 9.8 * f
			position += vel * dt
			_t2 += dt
			if _t2 > 0.65:
				sub = 4
		4:
			_ang += _spin * f
			vel.x *= pow(0.8, f)
			position += vel * dt
			if (_spin >= 0.0 and _ang >= PI) or (_spin < 0.0 and _ang <= 0.0):
				SePlayer.enemy_play(self, 0x13a, position)
				_blob.rotation = 0.0
				_t2 = 0.0
				_land = position
				vel = Vector2.ZERO
				_pa = Vector2(_land.x, _y0 - 80.0)
				_pb = Vector2(_land.x, _y0 + 80.0)
				sub = 5
		5:   # the splash
			_blob.visible = false
			_p0.visible = true
			_p1.visible = true
			if _p0.anim != 0x1e:
				_p0.set_anim(0x1e, false)
			position.y -= 50.0 * dt
			_land.y += 50.0 * dt
			_t2 += dt
			_tb += dt
			_ta += dt
			if _t2 > 0.35:
				var u := _t2 - 0.35
				if not _se13b:
					_se13b = true
					SePlayer.enemy_play(self, 0x13b, position)
				var sc := 1.0 + minf(1.5 * u, 5.0)
				_p0.scale = Vector2(sc, sc)
				_p1.scale = Vector2(sc, sc)
				var a := maxf((255.0 - 500.0 * u) / 255.0, 0.0)
				_p0.modulate = Color(1, 1, 1, a)
				_p1.modulate = Color(1, 1, 1, a)
				_alpha_a = minf(500.0 * u, 255.0)
				_alpha_b = _alpha_a
				_ga.visible = true
				_gb.visible = true
				_sp_b = minf(_sp_b + 260.0 * h * dt, 130.0 * h)
				_pb += Vector2(s * _sp_b * dt, 0.5 * sin(6.0 * h * _tb) * f)
				_pa += Vector2(0.0, 0.5 * cos(7.0 * h * _ta) * f)
				if 255.0 - 500.0 * u <= 0.0:
					_p0.visible = false
					_p1.visible = false
					vel = Vector2.ZERO
					_t2 = 0.0
					_tb = 0.0
					sub = 6
		6:   # the sweep
			_sp_b = minf(_sp_b + 260.0 * h * dt, 130.0 * h)
			_pb += Vector2(s * _sp_b * dt, 0.7 * sin(6.0 * h * _tb) * f)
			_pa += Vector2(0.0, 0.7 * cos(7.0 * h * _ta) * f)
			if _t2 > (0.15 if hard else 0.7):
				if not _se13b2:
					_se13b2 = true
					SePlayer.enemy_play(self, 0x13b, position)
				_sp_a = minf(_sp_a + 340.0 * h * dt, 150.0 * h)
				_pa += Vector2(s * _sp_a * dt, 0.0)
			var r0 := _room_of(Vector2(_x0, _y0))
			_alpha_a = _alpha_a - 1000.0 * dt if _room_of(Vector2(_pa.x, _y0)) != r0 else 255.0
			_alpha_b = _alpha_b - 1000.0 * dt if _room_of(Vector2(_pb.x, _y0)) != r0 else 255.0
			_t2 += dt
			_tb += dt
			_ta += dt
			if _alpha_a <= 0.0:
				sub = 7
	if sub == 5 or sub == 6:   # splash halves ride on pos / L; the face parts sit at A / B (offset = ghost - pos)
		_p0.position = Vector2.ZERO
		_p1.position = _land - position
		_ga.position = _pa - position
		_gb.position = _pb - position
		_ga.modulate = Color(1, 1, 1, clampf(_alpha_a, 0.0, 255.0) / 255.0)
		_gb.modulate = Color(1, 1, 1, clampf(_alpha_b, 0.0, 255.0) / 255.0)
		_gb.visible = _alpha_b > 0.0   # ghost B at alpha 0 only stops drawing
	if sub == 7 or t >= 15.0:   # 7: removed (+0x17 = 1); 15 s = a guard for stages with no room edge in reach (not in the exe)
		_end()

func _end() -> void:
	dead = true
	harmful = false
	queue_free()

# ---- poison 0x824a5aa0
func _seg_angle(i: int) -> float:   # 0x824a7160: 2 pi x 0.2 x (i mod 5) + max(0, ts - 1) x d x r
	var r := 2.25 if hard else 1.08
	var d := -1.0 if i < 5 else 1.0
	return TAU * 0.2 * float(i % 5) + maxf(_seg_t[i] - 1.0, 0.0) * d * r

func _make_ends() -> void:
	_data = _data_of(DIRS[1])
	_dir = DIRS[1]
	for dirn in [1.0, -1.0]:
		var pt := Part.new()
		pt.setup(DIRS[1], _data)
		add_child(pt)
		pt.set_anim(0, true)
		pt.visible = true
		pt.scale = Vector2.ZERO
		_ends.append({"pos": position, "dir": dirn, "alpha255": 255.0, "scale": 0.0, "vis": 0.0, "part": pt, "ended": false})
	for i in 10:   # 10 spoke parts (list +200[1..10]): doku frame 6, drawn at the end's point with its scale / colour
		var sp := Part.new()
		sp.setup(DIRS[1], _data)
		add_child(sp)
		sp.show_frame(6)
		sp.visible = false
		_segs.append(sp)
		_seg_t.append(0.0)
		_seg_a.append(_seg_angle(i))

## 0x824a5920 (vt+0x64, every update of sub 5): only while the end B's room equals the stop point's room; rand(0, 0x30) == 0 and end A's alpha > 127.5 -> a droplet at A,
## else a second rand(0, 0x30) == 1 and end B's alpha > 127.5 -> a droplet at B (at most one per update).
func _venom_spawn() -> void:
	var a: Dictionary = _ends[0]
	var b: Dictionary = _ends[1]
	if _room_of(Vector2(b.pos.x, position.y)) != _start_room:
		return
	var from_end := -1
	if randi_range(0, 0x2f) == 0 and a.alpha255 > 127.5:
		from_end = 0
	elif randi_range(0, 0x2f) == 1 and b.alpha255 > 127.5:
		from_end = 1
	if from_end >= 0:
		make_venom(_ends[from_end].pos)

func make_venom(end_pos: Vector2) -> BraunerVenom:   # 0x824a6f68
	var v := BraunerVenom.new()
	var even := int(_t2 * 60.0) % 2 == 0   # int(+0x1a0 x 60) even
	var deg := randf_range(70.0, 90.0) if even else randf_range(90.0, 110.0)
	v.heading = Vector2.from_angle(deg_to_rad(deg))
	v.position = end_pos + Vector2((randf_range(0.0, 2.0) - 1.0) * 5.0, 32.0)
	v.atk = atk
	v.is_solid = is_solid
	if spawn_child.is_valid():   # stage hook (bones list, as the stone children)
		spawn_child.call(v)
	elif get_parent() != null:
		get_parent().add_child(v)
	_venom_n += 1
	return v

func _fade_end(e: Dictionary, dt: float) -> void:   # 0x824a5aa0: an end outside the stop point's room fades 1000 / s; at 0 it is over
	if e.ended or _room_of(Vector2(e.pos.x, position.y)) == _start_room:
		return
	e.alpha255 -= 1000.0 * dt
	if e.alpha255 <= 0.0:
		e.alpha255 = 0.0
		e.ended = true

func _poison(dt: float) -> void:
	match sub:
		1:
			_scale = minf(_scale + 2.0 * dt, 1.0)
			_spr.scale = Vector2(_scale, _scale)
			_tick_anim()
			if _scale >= 1.0:
				sub = 2
				_t2 = 0.0
				_set_anim(BRAU, 0x1d, false)
		2:
			if _tick_anim():
				_spr.visible = false      # part swap: the vial hides, the thrown blob shows
				_blob.visible = true
				_t2 += dt
				if _t2 > 0.1:
					_t2 = 0.0
					sub = 3
					vel = Vector2(float(facing_dir) * 280.0, 0.0)
		3:
			position += vel * dt
			_t2 += dt
			if _t2 > 0.25:
				vel *= 0.85
				if _t2 > 0.5:
					SePlayer.enemy_play(self, 0x13c, position)
					vel = Vector2.ZERO
					_t2 = 0.0
					sub = 4
					_speed = 0.0
					_start_room = _room_of(position)
					_make_ends()
		4, 5:
			var moving := sub == 5   # the update that ends state 4 returns before the ends move
			_se_t += dt
			if sub == 5 and _se_t >= 20.0 / 60.0:
				_se_t = 0.0
				SePlayer.enemy_play(self, 0x13d, position)
			if sub == 4:
				var bs := 1.0 + minf(_t2 * 3.0, 5.0)
				_blob.scale = Vector2(bs, bs)
				var ba := 255.0 - _t2 * 400.0
				_blob.modulate.a = clampf(ba / 255.0, 0.0, 1.0)
				if ba <= 0.0:
					_blob.visible = false
					_speed = 0.0
					sub = 5
			_t2 += dt   # +0x1a0: not reset at sub 5, so the end scale stays at 1
			if moving:
				_speed = GAS_SPEED if _speed >= GAS_SPEED else _speed + 40.0 * dt   # once per update, for both ends
			var alive := 0
			for e in _ends:
				e.scale = minf(_t2, 1.0)
				if not moving:
					e.vis = minf(_t2 * 400.0, 255.0)
				if moving:
					_fade_end(e, dt)   # the room test comes before the move
					e.pos.x += e.dir * _speed * dt
					e.vis = e.alpha255
				if not e.ended:
					alive += 1
				var pt: Part = e.part
				pt.tick()
				pt.position = e.pos - position
				pt.scale = Vector2(e.scale, e.scale)
				pt.modulate.a = e.vis / 255.0
				pt.visible = not e.ended
			for i in 10:   # 0x824a7160, after the ends moved
				var e: Dictionary = _ends[i / 5]
				var sp: Part = _segs[i]
				sp.position = e.pos - position
				sp.scale = Vector2(e.scale, e.scale)
				sp.modulate.a = e.vis / 255.0
				_seg_a[i] = _seg_angle(i)      # record +0x14 = part vt+0x64, then the clock +0x1e0 += dt (0x824a7160)
				sp.rotation = -_seg_a[i]   # the exe's rotation runs the other way round
				sp.visible = true
				_seg_t[i] += dt
			if moving:
				_venom_spawn()
			if sub == 5 and alive == 0:
				_end()
			if t > 60.0:   # the shared shot age
				_end()

# ---- petrify 0x824a8740
func _stone(dt: float) -> void:
	var f := dt * 60.0
	match sub:
		1:
			_scale = minf(_scale + 2.0 * dt, 1.0)
			_spr.scale = Vector2(_scale, _scale)
			_tick_anim()
			if _scale >= 1.0:
				sub = 2
				_t2 = 0.0
				_set_anim(BRAU, 0x1d, false)
		2:
			if _tick_anim():
				_blob.visible = true      # c8[0] shown, d8[0] hidden
				_spr.visible = false
				_t2 += dt
				if _t2 > 0.2:
					_t2 = 0.0
					sub = 3
					vel = Vector2(float(facing_dir) * 70.0, -170.0)
		3:
			_spin = 0.25 if vel.x < 0.0 else -0.25   # 0x82103a2c / 0x821dd1cc
			_ang += _spin * f
			_blob.rotation = -_ang   # the exe's rotation runs the other way round
			vel.y += 9.8 * f
			position += vel * dt
			_t2 += dt
			if _t2 > 0.6:
				sub = 4
		4:
			_ang += _spin * f
			_blob.rotation = -_ang
			vel *= pow(0.8, f)
			position += vel * dt
			if absf(vel.y) < 8.0 and ((_spin >= 0.0 and _ang >= 4.0 * PI) or (_spin < 0.0 and _ang <= -4.0 * PI)):
				_blob.rotation = 0.0
				_blob.visible = false
				_set_anim(BRAU, 0x1e, false)   # looped in the exe but stopped at tick 36 (> 0x23): holds its last frame
				_spr.visible = true
				vel = Vector2.ZERO
				_puff_t = 0.3                 # +0x17c
				sub = 5
		5:
			_tick_anim()
			_t2 += dt                     # +0x178, not reset since sub 2
			_puff_t += dt
			if _t2 <= 2.5:
				var iv := randf_range(-0.05, 0.05) + 0.3
				if _puff_t >= iv:
					_puff()
					_puff_t -= iv
					_spawn_stone()        # +0x1b8 = 1 -> vt+0x64
			else:
				_stone_a -= 500.0 * dt
				_spr.modulate.a = maxf(_stone_a, 0.0) / 255.0
				if _stone_a <= 0.0:
					_end()

func _spawn_stone() -> void:   # vt+0x64 0x824a85e0: while +0x1b4 < 6, a child at the shot point with pair +0x1b4
	if children_made >= 6:
		return
	var c := BraunerStone.new()
	c.position = position
	var pr: Array = pairs[children_made] if children_made < pairs.size() else [Vector2.ZERO, 0.0]
	c.vel_t = pr[0]
	c.accel = pr[1]
	c.side = facing_dir > 0
	c.def = boss_def
	c.resist = boss_resist
	c.atk = 0.0
	c.hard = hard
	c.room_at = room_at
	c.is_solid = is_solid
	children_made += 1
	if spawn_child.is_valid():
		spawn_child.call(c)
	elif get_parent() != null:
		get_parent().add_child(c)

func _puff() -> void:   # 0x824a8e28 -> class 0x8222d478 (ctor 0x824a8ee8): a visual-only puff (brau00 frame 0x91) at the stone, layer 5
	var p := Sprite2D.new()
	var f = _data_of(BRAU).frames[0x91]
	p.texture = load(BRAU + "/" + f.png)
	p.material = OpdLoader.make_material(BRAU)
	p.centered = false
	p.offset = Vector2(f.ox, f.oy)
	p.z_index = 1
	p.scale = Vector2.ZERO
	add_child(p)
	var life := 255.0 / 300.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(p, "modulate:a", 0.0, life)                    # 0x824a8f90: alpha = 255 - 300 t
	tw.tween_property(p, "scale", Vector2.ONE * 3.0 * life, life)   # scale = 3 t (0x821be748)
	tw.chain().tween_callback(p.queue_free)
