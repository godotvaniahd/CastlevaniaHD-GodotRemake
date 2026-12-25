# DLL_PsBeel (Beelzebub, Extra Stage "Lord of Flies" boss, set.dat 00_09), docs/enemies/DLL_PsBeel.md ("RE pass 2" 2026-11-10 = this build, all CONFIRMED from the listings).
# DLL `Lord_of_Flies/dll/enemy/DLL_PsBeel.dll` (base 0x8bf00000, vtable 0x8bf02070, object 0x4b5c): Load 0x8bf11a08, Init 0x8bf11e18, bookkeeping vt+0x14 0x8bf11f78, pre-think 0x8bf12530,
# Update 0x8bf12620, states 0x8bf12870 (0 scan) / 12b70 (1 swarm attack) / 12de0 (2 path-fly launch) / 13138 (3 death), pick 0x8bf13200, limb update 0x8bf13be0, detach 0x8bf14218,
# chains 0x8bf13a28, fly spawn 0x8bf142b0.
# A floater boss (host boss flag +0x3d, room lock +0x44b9, no gravity), drawn on render layer 2 (SRN2D_BG) behind the FG tiles: body (limb 0, part 0 anim 1) + head (limb 1, part 1) +
# nine limb pieces, all flat children of the boss placed at the offsets of the limb table (index order; children sit at the parent's TIP POINT and do not inherit its rotation), three
# chains from the ceiling. 11 regions (0x40000009 = hurt + contact): the body and the head are boss HP; a limb only drains its own pool (25 % of max HP, param bits 0..3 / 16); a pool at 0
# or the damage fraction passing a threshold (0.5 limb 4, 0.55 -> 6, 0.6 -> 3, 0.65 -> 5, 0.7 -> 8, 0.75 -> 7, 0.8 -> 10, 0.85 -> 9, 0.9 -> 2) detaches the limb and its children
# (their records stay alive: a falling child keeps its box until hidden). Flies = dll_common/dll_shot_psbeel_fly.gd.
# Still unread (docs): online packs (0x81 / 0x82 / 0x83 messages, M5); what the flies do after the boss dies (the DLL does nothing to them, they stay).
class_name EnemyDllPsBeel extends EnemyDllBase
const DIR := "res://assets/enemies_dlc/01/dll_psbeel/bel"
const S_SCAN := 0
const S_SWARM := 1
const S_LAUNCH := 2
const S_DEATH := 3
const S_PICK := 4              # no state running (the 0.5 s wait + pick 0x8bf13200)
const BODY_PIVOT := Vector2(40.0, 56.0)
const HEAD_PIVOT := Vector2(12.0, 69.0)
const PICK_WAIT := 0.5
const DEATH_T := 2.0
const FLAGS_FLY := 0x4002104a
const SWING := 1
const ATTACH := 2
const ROT := 4
const BAND_STEP := 131.072
# limb table 0x8bf134d8 (limb: sprite frame (-1 = part), parent, rest offset, tip vector, amp rad, period s, flags, depth, fall factor, puff box x0 x1 y0 y1)
const TAB := [
	{"frame": -1, "parent": -1, "off": Vector2(0, 0), "tip": Vector2.ZERO, "amp": 0.0, "per": 1.0, "fl": 0, "depth": 10131.072, "fall": 1.0, "puff": [-32.0, 48.0, -16.0, 32.0]},
	{"frame": -1, "parent": 0, "off": Vector2(20, -20), "tip": Vector2.ZERO, "amp": 0.0, "per": 1.0, "fl": 0, "depth": 10000.0, "fall": 1.1, "puff": [-1.0, 32.0, -32.0, 1.0]},
	{"frame": 9, "parent": 0, "off": Vector2(-26, 38), "tip": Vector2.ZERO, "amp": 0.0, "per": 1.0, "fl": 0, "depth": 10786.432, "fall": 1.3, "puff": [-18.0, 20.0, -8.0, 16.0]},
	{"frame": 5, "parent": 0, "off": Vector2(-44, -25), "tip": Vector2(-16, -7), "amp": 0.020944, "per": 1.6, "fl": SWING | ROT, "depth": 10262.144, "fall": 1.1, "puff": [-16.0, 8.0, -8.0, 16.0]},
	{"frame": 6, "parent": 3, "off": Vector2.ZERO, "tip": Vector2.ZERO, "amp": 0.026180, "per": 1.5, "fl": SWING | ATTACH, "depth": 10917.504, "fall": 1.3, "puff": [-24.0, 4.0, -1.0, 48.0]},
	{"frame": 7, "parent": 0, "off": Vector2(45, 4), "tip": Vector2(0, 48), "amp": -0.015708, "per": 1.3, "fl": SWING | ROT, "depth": 10262.144, "fall": 1.2, "puff": [-10.0, 10.0, -1.0, 48.0]},
	{"frame": 8, "parent": 5, "off": Vector2.ZERO, "tip": Vector2.ZERO, "amp": -0.022689, "per": 1.8, "fl": SWING | ATTACH, "depth": 10917.504, "fall": 1.4, "puff": [-10.0, 10.0, -1.0, 48.0]},
	{"frame": 10, "parent": 2, "off": Vector2(-42, 48), "tip": Vector2(-44, 52), "amp": 0.029671, "per": 1.7, "fl": SWING | ROT, "depth": 10393.216, "fall": 1.5, "puff": [-64.0, 1.0, -1.0, 48.0]},
	{"frame": 11, "parent": 7, "off": Vector2.ZERO, "tip": Vector2.ZERO, "amp": 0.022689, "per": 1.2, "fl": SWING | ATTACH, "depth": 10524.288, "fall": 1.7, "puff": [-4.0, 35.0, -1.0, 80.0]},
	{"frame": 12, "parent": 2, "off": Vector2(-20, 50), "tip": Vector2(0, 68), "amp": -0.013963, "per": 1.9, "fl": SWING | ROT, "depth": 10393.216, "fall": 1.6, "puff": [-10.0, 10.0, -1.0, 48.0]},
	{"frame": 13, "parent": 9, "off": Vector2.ZERO, "tip": Vector2.ZERO, "amp": -0.020944, "per": 1.4, "fl": SWING | ATTACH, "depth": 10524.288, "fall": 1.8, "puff": [-14.0, 8.0, -1.0, 80.0]},
]
const CHAIN_X := [-50.0, 12.0, 88.0]                 # anchor x from the boss
const CHAIN_LIMB := [0, 1, 0]
const CHAIN_TARGET := [Vector2(-16, -48), Vector2(1, -66), Vector2(68, -34)]
const CHAIN_DEPTH := 11048.576
const DETACH_AT := [[0.5, 4], [0.55, 6], [0.6, 3], [0.65, 5], [0.7, 8], [0.75, 7], [0.8, 10], [0.85, 9], [0.9, 2]]
const FLY_TYPES := [5, 6, 9, 8]
const THRESH := [[1, 1], [1, 1], [1, 2], [2, 3], [2, 3], [2, 4], [3, 5], [3, 5], [3, 6], [4, 6], [4, 6], [5, 9], [5, 9], [5, 9], [5, 10], [6, 11], [6, 11], [6, 12], [7, 13], [7, 13], [7, 14], [8, 15], [8, 15], [8, 16], [9, 17], [9, 17], [9, 18], [10, 19], [10, 19], [10, 19], [11, 20], [11, 20]]   # 0x8bf01e50

var pool_frac := 0.25          # +0x44d8
var fly_mult := 1.0            # +0x44e4
var fly_param := 10            # +0x44e0
var awake := false             # +0x44d0
var pick_t := PICK_WAIT        # +0x44d4
var prev_state := 0            # the state that just ended (the pick reads "previous state was 0")
var phase := 0
var timer := 0.0
var lost := 0                  # +0x44dc
var detached := 0              # mask over limbs (bit i = limb i is falling)
var pools: Dictionary = {}     # limb 2..10 -> HP left of its region record
var pool_max := 0.0
var swarm_angle := 0.0         # +0x4558
var swarm_mode := 0            # +0x45b0: 0 normal, 1 double orbit speed, 2 dash
var dash_flag := false         # +0x455c
var dash_pt := Vector2.ZERO    # +0x4560
var home := Vector2.ZERO       # +0x4568: the boss point saved by state 0
var top := 0.0
var bottom := 0.0
var left := 0.0
var right := 0.0
var wps: Array = []            # waypoints 0..8
var fly_state: Array = []      # +0x4518[32]: 0 free, 1 launched, 2 flying, 3 dead
var flies_alive := 0
var refill_target := 0
var launch_target := 4
var formation := 1
var to_launch := 0
var launched := 0
var swarm_count := 0
var interval := 0.0
var launch_t := 0.0
var voice_t := 0.0
var room_lock := true
var hit_part := -1
var finished := false          # host +0x1d3 (boss chest appears) 2.0 s after the death
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
var shots: Array = []
var shot_nodes: Array = []
var se_log: Array = []
var L: Array = []              # limb runtime records (+0x45d8)
var chains: Array = []         # [{node, a0, amp, sign}]
var chain_phase := 0.0
var body: Node2D = null        # parent of nothing (kept for the tests): the boss node itself
var head: AnimatedSprite2D = null
var pieces: Dictionary = {}    # limb -> Sprite2D
var _json = null
var _box_list: Array = []      # [{rect, limb}] parallel to hurt_boxes()

func _init() -> void:
	boss = true
	part_layer = 2                    # Load: layer 2 (SRN2D_BG) on every part and piece
	dying_state = S_DEATH
	wake_from = -1
	walker = false
	art_dir = -1
	state = S_SCAN
	for i in 32:
		fly_state.append(0)

static func band(depth: float) -> int:   # layer 2 (BG) z band of a depth
	return DrawOrder.layer_depth(2, depth)

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	want_players = true
	flags = 0x40000009
	_apply_param()
	pool_max = pool_frac * max_hp
	for l in range(2, 11):
		pools[l] = pool_max
	z_index = 0
	body = self
	origin_shift = -BODY_PIVOT
	facing = art_dir                  # the boss does not flip
	_build_pieces()
	_anim_body()

# set.dat param 0x8bf11f00: bits 0..3 / 16 = limb pool fraction, bits 16..23 = fly parameter byte (fly HP = byte x 10), bits 24..31 / 16 = fly power multiplier; a zero field keeps the ctor value
func _apply_param() -> void:
	var n := param & 15
	if n > 0:
		pool_frac = float(n) / 16.0
	var b := (param >> 16) & 255
	if b > 0:
		fly_param = b
	var m := (param >> 24) & 255
	if m > 0:
		fly_mult = float(m) / 16.0

func _piece(frame: int, z: int) -> Sprite2D:
	var fr: Dictionary = _json.frames[frame]
	var s := Sprite2D.new()
	s.texture = load(DIR + "/" + fr.png)
	s.centered = false
	s.offset = Vector2(float(fr.ox), float(fr.oy)) - Vector2(float(fr.px), float(fr.py))
	s.material = OpdLoader.make_material(DIR)
	s.z_index = z
	add_child(s)
	return s

func _new_limb(i: int) -> Dictionary:
	var d: Dictionary = TAB[i]
	return {"off": d.off, "tip": Vector2.ZERO, "ang": 0.0, "phase": 0.0, "hit_t": 0.0, "det": false, "gone": false, "rec_dead": false, "fade": 1.0, "spd": 0.0, "puff_t": 0.0, "node": null}

func _build_pieces() -> void:
	_json = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	L.clear()
	for i in 11:
		L.append(_new_limb(i))
	L[0].node = spr
	spr.z_index = band(TAB[0].depth)
	head = StepSprite.new()
	var hsf := OpdLoader.load_object(DIR, true)
	hsf.set_animation_loop("a000", true)
	head.sprite_frames = hsf
	head.material = OpdLoader.make_material(DIR)
	head.centered = false
	head.z_index = band(TAB[1].depth)
	add_child(head)
	head.position = TAB[1].off
	head.frame_changed.connect(func() -> void: head.offset = hsf.get_meta("offsets")["a000"][head.frame])
	head.play("a000")
	head.offset = hsf.get_meta("offsets")["a000"][0]
	L[1].node = head
	for i in range(2, 11):
		var s := _piece(TAB[i].frame, band(TAB[i].depth))
		pieces[i] = s
		L[i].node = s
		s.position = TAB[i].off
	for c in 3:   # three chains (frame 34 = 8 x 160, top middle)
		var n := _piece(34, band(CHAIN_DEPTH))
		chains.append({"node": n, "a0": 0.0, "amp": 0.0})

func _anim_body() -> void:
	sf.set_animation_loop("a001", true)
	spr.play("a001")
	_place_sprite()

func _init_state() -> void:   # Init 0x8bf11e18: the chains (0x8bf13a28)
	dir = 1.0
	var x := position.x
	var y := position.y
	var found := false
	if hit != null:
		for i in 50:
			y -= 8.0
			var r: int = hit.ceil_ofs(int(x), int(y), true)
			if r > 0:
				y += float(r)
				found = true
				break
	if not found:
		y = position.y - 400.0
	var ceil_y := y
	for i in 3:
		var anchor := Vector2(position.x + CHAIN_X[i], ceil_y - 2.0)
		var target: Vector2 = position + TAB[CHAIN_LIMB[i]].off + CHAIN_TARGET[i]
		var dd := target - anchor
		var a0 := PI * 0.5 - atan2(dd.y, dd.x)   # 0 = hanging straight down, counter-clockwise positive
		var c: Dictionary = chains[i]
		c.a0 = a0
		c.amp = absf(a0)
		var n: Sprite2D = c.node
		n.position = anchor - position
		n.rotation = -a0

func waypoint(id: int) -> Vector2:   # path entries: id 0 = room centre (wp2.x, wp4.y), else the waypoint
	if id == 0:
		return Vector2(wps[2].x, wps[4].y) if wps.size() > 4 else position
	return wps[id] if id < wps.size() else position

func fly_died(slot: int) -> void:   # the fly reports its loss (slot state 3, ack, message 0x83)
	if fly_state[slot] == 3:
		return
	fly_state[slot] = 3
	flies_alive = maxi(flies_alive - 1, 0)

# ---- boxes: 11 regions, box 0 of each current frame at the part point, unrotated, all 0x40000009 (hurt + contact) ----
func _rebuild_boxes() -> void:
	_box_list.clear()
	if state == S_DEATH:
		return
	var at := position
	var bs := HitCheck.frame_boxes(sf, spr.animation, spr.frame)
	if not bs.is_empty():
		_box_list.append({"rect": Rect2(at + L[0].off + Vector2(bs[0].x, bs[0].y) - BODY_PIVOT, Vector2(bs[0].w, bs[0].h)), "limb": 0})
	if not L[1].rec_dead and not L[1].gone:
		var hb := HitCheck.frame_boxes(head.sprite_frames, head.animation, head.frame)
		if not hb.is_empty():
			_box_list.append({"rect": Rect2(at + L[1].off + Vector2(hb[0].x, hb[0].y) - HEAD_PIVOT, Vector2(hb[0].w, hb[0].h)), "limb": 1})
	for l in range(2, 11):
		if L[l].rec_dead or L[l].gone:
			continue
		var fr: Dictionary = _json.frames[TAB[l].frame]
		var b: Dictionary = fr.boxes[0]
		_box_list.append({"rect": Rect2(at + L[l].off + Vector2(b.x, b.y) - Vector2(float(fr.px), float(fr.py)), Vector2(b.w, b.h)), "limb": l})

func boxes() -> Array:
	_rebuild_boxes()
	return _box_list.map(func(e) -> Rect2: return e.rect)

func hurt_boxes() -> Array:
	return boxes()

# EnemyAimPoint (AIM-5, writer 0x82240cb0): box 0 of FRAME 0 of body part 0 (fixed, not the current body region); no box: the position itself.
func aim_box() -> Rect2:
	var bs: Array = sf.get_meta("frames")[0].boxes
	if bs.is_empty():
		return Rect2(position, Vector2.ZERO)
	return Rect2(position + L[0].off + Vector2(bs[0].x, bs[0].y) - BODY_PIVOT, Vector2(bs[0].w, bs[0].h))

func contact_boxes() -> Array:
	return boxes()

func hittable_by(attacker: Node2D) -> bool:
	if not room_lock or attacker == null:
		return true
	var pt: Vector2 = attacker.target_point() if attacker.has_method("target_point") else attacker.position
	return _room(pt) == _room(position)

# ---- hit 0x8bf13378 + the host region damage 0x82254240: a hit on any region wakes the boss and sets the limb's 0.5 s timer; a limb region drains its own pool, body / head = boss HP ----
func receive_hit(power: float, fl := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, fl)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var part := hit_part
	hit_part = -1
	if removed or hp <= 0.0:
		return 0.0
	_rebuild_boxes()
	var limb: int = _box_list[part].limb if part >= 0 and part < _box_list.size() else 0
	awake = true
	if limb < 2:
		L[limb].hit_t = 0.5
		return super.receive_hit(power, fl, dragon_helm, berserker)
	L[limb].hit_t = 0.5
	var saved := hp
	hp = max_hp   # the limb absorbs the hit: host HP untouched, no death through this path
	var d2 := super.receive_hit(power, fl, dragon_helm, berserker)
	hp = saved
	pools[limb] = maxf(pools[limb] - d2, 0.0)
	if pools[limb] <= 0.0:
		_kill_limb(limb)
	return d2

func _on_hit_alive() -> void:
	hit_flag = true

func _kill_limb(l: int) -> void:   # a threshold bit or a dead record: THAT limb's record is dead, it and its descendants detach (records of the descendants stay alive)
	if L[l].rec_dead:
		return
	L[l].rec_dead = true
	_detach(l)

func _detach(l: int) -> void:   # 0x8bf14218: recursive, children follow
	if L[l].det:
		return
	L[l].det = true
	detached |= 1 << l
	lost += 1
	L[l].fade = 1.0
	L[l].spd = 0.0
	L[l].puff_t = 0.0
	for c in range(1, 11):
		if TAB[c].parent == l:
			_detach(c)

func _check_detach() -> void:
	var frac := 1.0 - hp / max_hp
	for e in DETACH_AT:
		if frac >= e[0]:
			_kill_limb(e[1])

# ---- Update ----
func _think(dt: float) -> void:
	if done:
		return
	_fill_players()
	if death_flag:
		death_flag = false
		_enter(S_DEATH)
		phase = 0
	hit_flag = false
	swarm_angle += PI * (2.0 if swarm_mode == 1 else 1.0) * dt   # pre-think 0x8bf12530
	if swarm_angle >= PI:
		swarm_angle -= TAU
	if not awake:   # pre-think latch: the target is in my room
		for r in player_recs:
			if r.room == _room(position):
				awake = true
		if player_recs.is_empty() and _room(_tp()) == _room(position):
			awake = true
	if state != S_DEATH:
		_bookkeeping()
		match state:
			S_SCAN: _st_scan()
			S_PICK: _st_pick(dt)
			S_SWARM: _st_swarm(dt)
			S_LAUNCH: _st_launch(dt)
	else:
		_st_death(dt)
		_swing_chains(dt)
	_limbs(dt)

func _bookkeeping() -> void:   # vt+0x14 0x8bf11f78 (offline): thresholds, the flies wanted, the dash flag
	_check_detach()
	var frac := 1.0 - hp / max_hp
	refill_target = maxi(0, (12 if hard else 8) - int(float(lost) * 1.5))
	var base := 8 if hard else 4
	launch_target = clampi(lost + base + int(frac / (0.05 if hard else 0.12)), base, 32)
	if swarm_mode == 2:
		dash_flag = true
		dash_pt = _tp()
		if flies_alive == 0:
			swarm_mode = 0
			dash_flag = false
	else:
		dash_flag = false

func _targets() -> void:   # kept for the tests: the bookkeeping part that computes the fly targets
	_bookkeeping()

func _limbs(dt: float) -> void:   # 0x8bf13be0, in index order (parents first)
	for i in 11:
		var l: Dictionary = L[i]
		var d: Dictionary = TAB[i]
		if l.gone:
			continue
		if l.det:
			l.fade -= dt / 1.2
			if l.fade > 0.0:
				l.spd += 250.0 * d.fall * dt
				l.off.y += l.spd * dt
				_alpha(i, l.fade)
				if l.puff_t < 0.1:
					l.puff_t += dt
				else:
					_puffs(i)
					l.puff_t = 0.0
			else:
				l.gone = true
				l.node.visible = false
		else:
			if d.fl & SWING:
				l.hit_t = maxf(l.hit_t - dt, 0.0)
				l.phase += dt
				if l.phase >= d.per:
					l.phase -= d.per
				var s := sin(TAU * l.phase / d.per)
				if l.hit_t > 0.1:
					s = 1.0
				elif l.hit_t > 0.0:
					s = clampf(10.0 * l.hit_t + s, -1.0, 1.0)
				l.ang = d.amp * s
				l.off = d.off if not (d.fl & ATTACH) else L[d.parent].tip
				if d.fl & ROT:
					l.tip = l.off + d.tip.rotated(-l.ang)
		_apply(i)

func _apply(i: int) -> void:
	var l: Dictionary = L[i]
	match i:
		0:
			origin_shift = -BODY_PIVOT + l.off
			_place_sprite()
		1:
			head.position = l.off
		_:
			var n: Sprite2D = l.node
			n.position = l.off
			n.rotation = -l.ang   # counter-clockwise on screen is positive

func _alpha(i: int, a: float) -> void:
	var n: CanvasItem = L[i].node
	n.modulate.a = clampf(a, 0.0, 1.0)

func _puffs(i: int) -> void:   # three effect records {type 0, kind 1, blend 1, layer 2} (p_com00 anim 1, additive) at the limb point + the limb's random box (host spawner 0x822592e8), SE 0x38 at the boss
	var par := get_parent()
	if par != null:
		var pb: Array = TAB[i].puff
		for k in 3:
			var at: Vector2 = position + L[i].off + Vector2(rng.randf_range(pb[0], pb[1]), rng.randf_range(pb[2], pb[3]))
			DllPuff.record(par, 0, 1, at, 0, band(TAB[i].depth))
	_se(0x38)

func _se(id: int) -> void:
	se_log.append(id)
	SePlayer.play(id, position)
	if on_se.is_valid():
		on_se.call(id, position)

func _voice() -> void:
	se_log.append("VX_EN_BEELZEBUB")
	SePlayer.play_cue("VX_EN_BEELZEBUB", position)

func _end_state() -> void:   # a state ended: wait 0.5 s, then pick
	prev_state = state
	state = S_PICK
	entered = false
	pick_t = PICK_WAIT

# ---- states ----
func _st_scan() -> void:   # 0x8bf12870: room bounds by tile probes, eight waypoints
	var x := position.x
	var y := position.y
	home = position
	top = y
	for i in 80:
		if _solid(Vector2(x, top - 16.0)):
			break
		top -= 16.0
	bottom = y
	for i in 80:
		if _solid(Vector2(x, bottom + 16.0)):
			break
		bottom += 16.0
	left = x
	right = x
	for i in 120:
		if _solid(Vector2(left - 16.0, top)):
			break
		left -= 16.0
	for i in 120:
		if _solid(Vector2(right + 16.0, top)):
			break
		right += 16.0
	var l := left + 16.0
	var r := right - 16.0
	var t := top + 16.0
	var b := bottom - 16.0
	var cx := (left + right) * 0.5
	var cy := (top + bottom) * 0.5
	wps = [Vector2(cx, cy), Vector2(l, t), Vector2(cx, t), Vector2(r, t), Vector2(l, cy), Vector2(r, cy), Vector2(l, b), Vector2(cx, b), Vector2(r, b)]
	_end_state()   # prev_state = 0 (scan)

func _st_pick(_dt: float) -> void:   # 0x8bf13200 (needs the awake latch; the wait runs after a state ended)
	if not awake:
		return
	pick_t -= _dt
	if pick_t > 0.0:
		return
	var n := mini(launch_target, 18)
	var p := n * 350 + 3200 if n > 7 else 0
	var r := rng.randi_range(0, 10000)
	if refill_target == 0 or (prev_state != S_SCAN and r < p):
		formation = (rng.randi_range(0, 3) if n < 12 else rng.randi_range(0, 5)) + 1
		_enter(S_LAUNCH)
	else:
		_enter(S_SWARM)
	phase = 0
	timer = 0.0

func _st_swarm(dt: float) -> void:   # 0x8bf12b70: the swarm attack
	if flies_alive > 0:   # the voice cue every 0.5 s while flies are alive
		voice_t -= dt
		if voice_t <= 0.0:
			voice_t += 0.5
			_voice()
	match phase:
		0:
			swarm_angle = 0.0
			voice_t = 0.0
			launched = 0
			swarm_count = refill_target - flies_alive
			if swarm_count > 0:
				interval = 3.0 / float(swarm_count)
				timer = 0.0
				phase = 1
			else:
				phase = 2
		1:
			timer -= dt
			if timer <= 0.0:
				_spawn_fly(0)
				launched += 1
				if launched >= swarm_count:
					phase = 2
				else:
					timer += interval
		2:
			timer = 9.0
			phase = 3
		3:
			timer -= dt
			if timer <= 0.0:
				timer = 1.0
				swarm_mode = 1
				phase = 4
		4:
			timer -= dt
			if timer <= 0.0:
				swarm_mode = 2
				dash_pt = _tp()
				phase = 5
		5:
			if swarm_mode != 2:   # the bookkeeping dropped it: no fly is alive
				timer = 1.5 if hard else 3.0
				phase = 6
		6:
			timer -= dt
			if timer <= 0.0:
				_end_state()

func _fly_type(k: int) -> int:
	if formation <= 4:
		return FLY_TYPES[formation - 1]
	return 10 + k if formation == 5 else 12 - k

func _st_launch(dt: float) -> void:   # 0x8bf12de0: path flies
	match phase:
		0:
			to_launch = launch_target - flies_alive
			launched = 0
			launch_t = 0.0
			phase = 1 if to_launch > 0 else 4
		1:
			launch_t -= dt
			while launch_t <= 0.0 and launched < to_launch:
				var gap := _launch_one()
				launch_t += 0.05 + gap
			if launched >= to_launch:
				phase = 2
				timer = 0.1
		2:
			timer -= dt
			if timer <= 0.0:
				phase = 3
				timer = 0.1
		3:
			if flies_alive == 0:
				phase = 4
		4:
			timer = 0.5 if hard else 1.5
			phase = 5
		5:
			timer -= dt
			if timer <= 0.0:
				phase = 6
		6:
			_end_state()

func _launch_one() -> float:   # 0x8bf142f8 / 0x8bf142b0; returns the gap added to the next timer
	var th: Array = THRESH[clampi(to_launch, 1, 32) - 1]
	var a: int = th[0]
	var b: int = th[1]
	var k := 0 if launched < a else (1 if launched < b else 2)
	_voice()
	_spawn_fly(_fly_type(k))
	launched += 1
	var base := 0.18 if hard else 0.28
	if formation >= 5:
		if launched == a:
			return base + float(11 - a) * 0.05
		if launched == b:
			return base + float(a - b + 9) * 0.05
	return 0.0

func _spawn_fly(typ: int) -> void:   # 0x8bf142b0
	var slot := -1
	for i in 32:
		if fly_state[i] == 0 or fly_state[i] == 3:
			slot = i
			break
	if slot < 0:
		return
	fly_state[slot] = 1
	flies_alive += 1
	var spec := {"type": 0xb, "id": 5, "pos": position, "vel": Vector2.ZERO, "word8": (fly_param << 16) | (typ << 8) | slot, "power": atk * fly_mult, "flags": FLAGS_FLY}
	shots.append(spec)
	shot_nodes.append(DllShotPsBeelFly.emit(self, spec))

func _st_death(dt: float) -> void:   # 0x8bf13138 + the root path of the limb update: everything falls and fades, the chains swing, 2.0 s, then finished
	if phase == 0:
		phase = 1
		timer = DEATH_T
		for l in range(1, 11):
			L[l].rec_dead = true
		_detach(0)
		for c in chains:
			c.amp = absf(c.a0)
		chain_phase = 0.0
		vel = Vector2.ZERO
	if timer > 0.0:
		timer -= dt
		if timer <= 0.0:
			finished = true   # host +0x1d3 (the boss chest appears); the object stays, the chains stay drawn

func _swing_chains(dt: float) -> void:   # from death: amp falls 0.01 rad/s, phase period 2.0 s, angle = sign(a0) x amp x cos(pi x phase)
	chain_phase += dt
	if chain_phase >= 2.0:
		chain_phase -= 2.0
	for c in chains:
		c.amp = maxf(c.amp - 0.01 * dt, 0.0)
		var a: float = signf(c.a0) * c.amp * cos(PI * chain_phase)
		c.node.rotation = -a

func _dying() -> void:
	pass

func fight_started_3e() -> bool:   # DLL +0x3e: pre-think 0x8bf12530 raises it with the room latch; +0x3f with +0x41 = finished (2.0 s into the death)
	return awake

func defeated_3f() -> bool:   # DLL +0x3f
	return finished

func _reset() -> void:
	super._reset()
	state = S_SCAN
	awake = false
	detached = 0
	lost = 0
	flies_alive = 0
	finished = false
	pick_t = PICK_WAIT
	swarm_mode = 0
	for i in 32:
		fly_state[i] = 0
	for c in get_children():
		if c != spr:
			c.queue_free()
	pieces.clear()
	chains.clear()
	_build_pieces()
	for l in range(2, 11):
		pools[l] = pool_max
	_anim_body()
	_first = true

## A falling descendant can still have a live hit record. Rebuild boxes
## from each limb's own flags and offset in the original registration order.
func net_extra() -> Array:
	var poses: Array = []
	for l: Dictionary in L:
		poses.append([l.off, l.ang, l.rec_dead, l.gone, l.node.visible, l.node.modulate.a])
	var links := PackedVector3Array()
	for chain: Dictionary in chains:
		var n: Sprite2D = chain.node
		links.append(Vector3(n.position.x, n.position.y, n.rotation))
	return [phase, room_lock, detached, lost, net_part(head), poses, links]

func net_apply_extra(a: Array) -> void:
	phase = int(a[0])
	room_lock = bool(a[1])
	detached = int(a[2])
	lost = int(a[3])
	net_apply_part(head, a[4])
	for i in chains.size():
		var link: Vector3 = a[6][i]
		chains[i].node.position = Vector2(link.x, link.y)
		chains[i].node.rotation = link.z
	for i in L.size():
		var pose: Array = a[5][i]
		var l: Dictionary = L[i]
		l.off = pose[0]
		l.ang = float(pose[1])
		l.rec_dead = bool(pose[2])
		l.gone = bool(pose[3])
		l.node.visible = bool(pose[4])
		_alpha(i, float(pose[5]))
		_apply(i)
