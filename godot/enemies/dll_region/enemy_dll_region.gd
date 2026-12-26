# DLL_Region (Legion, "The One Who Is Many"; Extra Stage boss, set.dat 00_03), docs/enemies/DLL_Region.md. DLL `The_One_Who_is_Many/dll/enemy/DLL_Region.dll` (base 0x8bf00000,
# vtable 0x8bf01e60, object 0x4754): Load 0x8bf11b08, Init 0x8bf12090, pre-think 0x8bf122c0, Update 0x8bf12548, damaged 0x8bf13798, death 0x8bf13810, states 0x8bf139d0 / 3bc8 /
# 3f90 / 3dc0 / 40f0, idle pick 0x8bf12d78, region break 0x8bf13308, satellites 0x8bf142f8 / 3118, shots 0x8bf146f0 (laser) / 47f8 (fire jet) / 4968 (human).
# A floater boss (host boss flag +0x3d, room lock +0x44b9, no gravity) made of 31 static pieces of p_region.opd: the body masses (one per octant = a shell REGION with its own HP
# pool), the core, 8 tentacles ("satellites") with a tip piece each. Nine region pools (8 shell + core): a pool at 0 breaks its region (debris, SE 0x12b, the satellite goes);
# host HP < 50 % breaks all of them. Attack states 0..5 chosen by the idle pick, shots = dll_common/dll_shot_region_*.gd.
# Rebuilt 2026-11-10 from "Godot fix list (pass 2)" (docs/enemies/DLL_Region.md): nine region records (octant masses + the centre mass frame 60, box 0 each, 0x40000009) drain only their
# own pool; the core (frame 0) is the main region = host HP and is hittable only once it is shown (record 8 broken); pieces drawn at depth 25000 + 65.536 k (layer 3, in front of the players);
# the picks / waits / human spawns as in the doc; the lasers report done to their satellite.
# Pass 3 build (2026-11-13, "Godot fix list (pass 3)"): the bob is a velocity 5 sin(phase) (phase += pi/4 rad/s) integrated into the position; tentacle / tip records without the spin (the host adds it to every piece, _place_sats);
# the idle human spawner runs before the wake and the first pick comes 3.0 s after it; debris = 2.0 s life, full alpha to 1.0 s then linear to 0 (consumer 0x82250238), pos += v dt then
# v += a dt; death = 16 debris pieces (8 bases + 8 tips) at 80 px/s along their rotated local +y, the boss sinks (vy += 50 dt), p_com00 anim 7 puff + SE 0xab every 0.1 s; laser rebuilt.
class_name EnemyDllRegion extends EnemyDllBase
const DIR := "res://assets/enemies_dlc/04/dll_region/region"
const S_IDLE := -1
const S_JETS := 0            # alternating jet sweep
const S_RING := 1            # ring of lasers
const S_LASER_A := 2         # single laser (all-broken pick)
const S_LASER_B := 3         # single laser (shell region facing the target alive)
const S_JET := 4             # single jet
const S_HUMANS := 5          # human ring
const S_DEATH := 6
const N_SAT := 8
const CORE := 8              # the ninth region
const MASS_FRAMES := [78, 75, 71, 68, 64, 89, 85, 82]   # region k = octant k (0 down, 1 down-left, 2 left, 3 up-left, 4 up, 5 up-right, 6 right, 7 down-right): the box mass in it
const CORE_MASS := 60        # centre mass (the core region's body until it breaks)
const FILLS := {61: 8, 65: 4, 72: 2, 79: 0, 86: 6}      # box-less twins of the cardinal masses (frame -> region)
const RADIUS := [28.0, 28.0, 23.0, 28.0, 28.0, 28.0, 23.0, 28.0]   # 0x8bf01d14
const BASE_FRAMES := [13, 12, 11, 10, 9, 10, 11, 12]
const TIP_FRAME := 57
const DEBRIS := [[0x50, 0x51], [0x4c, 0x4d], [0x49, 0x4a], [0x45, 0x46], [0x42, 0x43], [0x5a, 0x5b], [0x57, 0x58], [0x53, 0x54], [0x3e, 0x3f]]
# debris velocities (px/s, y down; acceleration (0, 300)): doc "Region break"; region 2 read from the listing 0x8bf13308 (0x49 (-100, -60), 0x4a (-100, -30): the doc left it as "same pattern")
const DEBRIS_V := [[Vector2(-30, 50), Vector2(30, 50)], [Vector2(-60, 0), Vector2(-30, 0)], [Vector2(-100, -60), Vector2(-100, -30)], [Vector2(-60, -80), Vector2(-30, -50)],
	[Vector2(50, -100), Vector2(-50, -100)], [Vector2(60, -80), Vector2(30, -50)], [Vector2(100, -60), Vector2(100, -30)], [Vector2(60, 0), Vector2(30, 0)], [Vector2(50, -50), Vector2(-50, -50)]]
const PIECE_OF := [7, 8, 2, 5, 4, 6, 3, 9, 1]   # record k -> piece index (frames 78, 75, 71, 68, 64, 89, 85, 82, 60)
const MAIN := -1                                  # the main region (the core, frame 0) = host HP
const WOBBLE := 0.349
const AIM_K := 0.5882
const SPIN_RATE := 30.0      # degrees / s
const SPIN_MAX := 135.0
const JET_EVERY := 0.05
const SE_EVERY := 0.2
const IDLE_T := 2.0          # 3.0 while a shell region is alive
const IDLE_T_SHELL := 3.0
const FLAGS_SHOT_LASER := 0x40000802
const FLAGS_SHOT_JET := 0x40000102
const FLAGS_SHOT_HUMAN := 0x40000042
const PAL_EVERY := 0.24
const DEATH_T := 3.0
const BOX_LIFE := 2.0   # debris life 2 x f (f = 1.0)
const HASTE_T := 1.5
const DEATH_V := 80.0         # death debris speed along the piece's local +y
const COM_DIR := "res://assets/fx/common/com00"
const Z_BASE := 5            # depth 25000 + 65.536 k -> z = EFFECT_ORTHO + k - 1 (docs "Godot fix list" 5)

var regions_dead := 0        # +0x44c0
var regions_broken := 0      # +0x44c4
var ext_mask := 0            # +0x44c8
var ret_mask := 0            # +0x44cc
var toggle := 0              # +0x44d8: 0 -> mask 0x55, 1 -> 0xaa
var awake := false           # +0x44d9
var pal_idx := 0             # +0x44dc
var pal_t := 0.0             # +0x44e0
var death_t := 0.0           # +0x44ec
var puff_t := 0.0            # +0x44e8
var phase := 0               # +0x4564
var timer := 0.0             # +0x4648
var idle_t := 0.0
var chosen := 0              # +0x4660
var toggle_b := 0            # +0x4659
var human_t := 0.6           # +0x4668 (ctor 0.6)
var haste_t := 0.0           # +0x4670 (flag +0x466c): the idle spawner runs twice as fast for 1.5 s after a hit
var laser_done: Array = [false, false, false, false, false, false, false, false]   # +0x4550 + k, written by the laser through its owner pointer
var laser_fired := false
var ring_i := 0
var jet_t := 0.0
var se_t := 0.0
var pool: Array = []         # nine region pools (+0x4420..)
var pool_max: Array = []
var frac_shell := 0.2        # +0x4744
var frac_core := 0.2         # +0x4748
var w_a := 5000              # +0x474c
var w_b := 5000              # +0x4750
var spin := 0.0              # +0x98, degrees
var bob_ph := 0.0            # pre-think phase: the velocity +0xb0 = 5 sin(phase), phase += pi/4 rad/s (wraps at 2 pi)
var idle_started := false    # idle sub 0 done: the wait timer was set after the wake
var wob := []                # +0x45c8..: per-satellite spin angle (rad)
var tip_frame: Array = []    # +0x4608..: 57 / 58 / 59
var tip_t: Array = []        # +0x4628..
var chain_f: Array = []      # tentacle base frame (9..13)
var chain_d: Array = []
var chain_t := 0.0
var room_lock := true        # +0x44b9
var hit_part := -1           # set by the attacker (HitCheck.mark_part): index into hurt_boxes()
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
var shots: Array = []        # specs pushed (tests read them)
var shot_nodes: Array = []
var se_log: Array = []
var finish_voice := -1       # death entry: +0x34 = rand mod 2 -> the wrapper (0x82252a68) has the local player say 0x10 + (id != 0) = FINISH1 / 2 (tests read it)

var body: Node2D = null
var p_core: Sprite2D = null
var p_mass: Array = []
var p_mass_core: Sprite2D = null
var p_fill: Dictionary = {}
var p_base: Array = []
var p_tip: Array = []
var _json = null
var _box_region: Array = []  # parallel to hurt_boxes(): the region of each box
var _decor: Array = []       # debris / fling nodes (children of the body root)

func _init() -> void:
	boss = true                       # ctor +0x3d = 1
	part_layer = 3
	part_depth = 25000.0              # depth base [0x8bf31594] = 25000 (static chain 0x8bf26404..0x8bf26470) + 65.536 k per piece
	dying_state = S_DEATH
	wake_from = -1
	walker = false
	art_dir = -1
	state = S_IDLE                    # the start state (Init) is unread: idle, the first pick waits for the awake latch (INFERRED)

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	z_index = 0                       # the pieces carry their own absolute z (EFFECT_ORTHO + k - 1)
	want_players = true
	spr.visible = false               # the OPD's own sprite is unused: every piece is a static frame
	flags = 0x40000009
	_apply_param()
	for k in 9:
		var f := frac_core if k == CORE else frac_shell
		pool.append(f * max_hp)
		pool_max.append(f * max_hp)
	_build_pieces()

# set.dat param 0x8bf117e8: two decimal-nibble fractions (shell: nibbles of bits 8..11 / 4..7 / 0..3, core: bits 20..23 / 16..19 / 12..15); a result <= 0 keeps 0.2
func _apply_param() -> void:
	var p := param
	var s := float((p >> 8) & 15) + 0.1 * float((p >> 4) & 15) + 0.01 * float(p & 15)
	var c := float((p >> 20) & 15) + 0.1 * float((p >> 16) & 15) + 0.01 * float((p >> 12) & 15)
	frac_shell = s if s > 0.0 else 0.2
	frac_core = c if c > 0.0 else 0.2

func _piece(frame: int, z: int) -> Sprite2D:
	if _json == null:
		_json = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var fr: Dictionary = _json.frames[frame]
	var s := Sprite2D.new()
	s.texture = load(DIR + "/" + fr.png)
	s.centered = false
	s.offset = Vector2(fr.ox - fr.px, fr.oy - fr.py)   # frame pivot on the piece point
	s.material = OpdLoader.make_material(DIR)
	s.z_index = z
	body.add_child(s)
	return s

static func mass_z(r: int) -> int:   # piece PIECE_OF[r] has k = 18 - piece (piece 1 frontmost)
	return Z_BASE + 18 - PIECE_OF[r]

func _frame_box(frame: int) -> Dictionary:
	var fr: Dictionary = _json.frames[frame]
	return fr.boxes[0] if not fr.boxes.is_empty() else {}

func _build_pieces() -> void:
	body = Node2D.new()
	add_child(body)
	_json = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	# draw order from the depth statics: depth 25000 + 65.536 k, z = 5 + k: twins (pieces 10..14) k 6..2, tentacles k 7, core + tips k 8, masses (pieces 9..1) k 9..17
	for f in FILLS:
		p_fill[f] = _piece(f, Z_BASE + 16 - (10 + [61, 65, 72, 79, 86].find(f)))
	for k in N_SAT:
		p_mass.append(_piece(MASS_FRAMES[k], mass_z(k)))
	p_mass_core = _piece(CORE_MASS, mass_z(CORE))
	p_core = _piece(0, Z_BASE + 8)
	p_core.visible = false            # Init: the first piece hidden until the core region breaks
	for k in N_SAT:
		p_base.append(_piece(BASE_FRAMES[k], Z_BASE + 7))
		chain_f.append(BASE_FRAMES[k])
		chain_d.append(-1 if k < 4 else 1)
	for k in N_SAT:
		p_tip.append(_piece(TIP_FRAME, Z_BASE + 8))
		tip_frame.append(TIP_FRAME)
		tip_t.append(0.0)
		wob.append(float(k) * PI / 4.0 / 3.0)
	_apply_pal()
	_place_sats()

func _init_state() -> void:
	dir = 1.0

# ---- satellite geometry 0x8bf142f8 ----
func _wobble(k: int) -> float:
	return (cos(wob[k]) if k % 2 == 0 else sin(wob[k])) * WOBBLE

func _t_ang(k: int) -> float:   # k x 45 deg - spin + 90 deg
	return deg_to_rad(float(k) * 45.0 - spin + 90.0)

func _aim_ang(k: int) -> float:
	return _t_ang(k) - _wobble(k) * AIM_K

func tip_dir(k: int) -> Vector2:
	var a := _aim_ang(k)
	return Vector2(cos(a), sin(a))

func tip_offset(k: int) -> Vector2:   # boss struct +0x44f0 + 8k: (R + 60) along the aim, relative to the boss
	return tip_dir(k) * (RADIUS[k] + 60.0)

func tip_point(k: int) -> Vector2:
	return position + tip_offset(k)

func laser_stop() -> bool:   # struct stop byte +0x68 = the boss dead flag: live lasers remove themselves
	return state == dying_state or removed

func se_at(id: int, at: Vector2) -> void:   # SE record pushed with a position (shots)
	se_log.append(id)
	SePlayer.play(id, at)
	if on_se.is_valid():
		on_se.call(id, at)

func puff(at: Vector2, pal := 0) -> void:   # 100-byte effect record type 1 kind 1, blend 1: p_com00 anim 7, additive, palette row pal
	DllPuff.record(get_parent(), 1, 1, at, pal)

# A piece is drawn with its own rotation + the object's: the host sets part vt+0x64(DLL vt+0x3cc(part) + vt+0x1fc()) (0x82255ea0, 0x82256500) and vt+0x1fc returns +0x98, the spin.
# So the shell and the core turn with the ring, and the tentacles keep pointing outwards.
func _sat_rot(k: int) -> float:   # the piece's own rotation: exe w - k x 45 deg, Godot = -exe
	return deg_to_rad(float(k) * 45.0) - _wobble(k)

func _place_sats() -> void:
	var turn := -deg_to_rad(spin)
	for s: Sprite2D in p_mass + p_fill.values() + [p_core, p_mass_core]:
		s.rotation = turn
	for k in N_SAT:
		var t := _t_ang(k)
		var base: Sprite2D = p_base[k]
		base.position = Vector2(cos(t), sin(t)) * RADIUS[k]
		base.rotation = _sat_rot(k) + turn
		var tip: Sprite2D = p_tip[k]
		tip.position = tip_dir(k) * (RADIUS[k] + 42.0)
		tip.rotation = _sat_rot(k) + turn

func _set_frame(s: Sprite2D, frame: int) -> void:
	var fr: Dictionary = _json.frames[frame]
	s.texture = load(DIR + "/" + fr.png)
	s.offset = Vector2(fr.ox - fr.px, fr.oy - fr.py)   # frame pivot on the piece point

func _apply_pal() -> void:   # every visible piece's palette shift (+0x5c) = the cycle index
	for c in body.get_children():
		if c is Sprite2D and c.material is ShaderMaterial:
			(c.material as ShaderMaterial).set_shader_parameter("palette_offset", pal_idx)
			(c.material as ShaderMaterial).set_shader_parameter("shift_all", pal_idx != 0)

# ---- boxes: nine region records (box 0 of the mass frames, host 0x82256b88) + the main region (the core frame 0 box, only while the core piece is shown), all 0x40000009 ----
func _rebuild_boxes() -> void:
	_box_region.clear()
	var out := []
	var at := position
	for r in 9:
		if regions_dead & (1 << r) != 0:
			continue
		var b := _frame_box(MASS_FRAMES[r] if r < N_SAT else CORE_MASS)
		out.append(Rect2(at + Vector2(b.x, b.y), Vector2(b.w, b.h)))
		_box_region.append(r)
	if p_core.visible:
		var b := _frame_box(0)
		out.append(Rect2(at + Vector2(b.x, b.y), Vector2(b.w, b.h)))
		_box_region.append(MAIN)
	_last_boxes = out

var _last_boxes: Array = []

func boxes() -> Array:
	if state == dying_state:
		return []
	_rebuild_boxes()
	return _last_boxes

func hurt_boxes() -> Array:
	return boxes()

# EnemyAimPoint (AL-T2, writer 0x82240cb0): box 0 of the first part of the base list +0xf8 = piece 0, the core (frame 0), even while the core is hidden / its region dead
# (INFERRED: the aim reads the part's frame box, not the region registration), not the first live mass region that hurt_boxes() lists first.
func aim_box() -> Rect2:
	var b := _frame_box(0)
	if b.is_empty():
		return Rect2(position, Vector2.ZERO)
	return Rect2(position + Vector2(b.x, b.y), Vector2(b.w, b.h))

func contact_boxes() -> Array:
	return boxes()

# ---- room lock +0x44b9 (as DLL_FCfranc) ----
func hittable_by(attacker: Node2D) -> bool:
	if not room_lock or attacker == null:
		return true
	var pt: Vector2 = attacker.target_point() if attacker.has_method("target_point") else attacker.position
	return _room(pt) == _room(position)

# ---- hit: a record region drains only its own pool (host damage formula against the record, host HP untouched; death -> OnDeath sets its dead bit), the main region (core) = host HP;
# damaged 0x8bf13798: wake latch + the idle spawner's haste flag for 1.5 s ----
func receive_hit(power: float, fl := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, fl)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var part := hit_part
	hit_part = -1
	if removed or hp <= 0.0:
		return 0.0
	_rebuild_boxes()
	var r: int = _box_region[part] if part >= 0 and part < _box_region.size() else (_box_region[0] if not _box_region.is_empty() else MAIN)
	awake = true
	haste_t = HASTE_T
	if r == MAIN:
		return super.receive_hit(power, fl, dragon_helm, berserker)
	var saved := hp
	hp = max_hp   # the record absorbs the hit: host HP untouched, no death through this path
	var d := super.receive_hit(power, fl, dragon_helm, berserker)
	hp = saved
	pool[r] = maxf(pool[r] - d, 0.0)
	if pool[r] <= 0.0:
		regions_dead |= 1 << r
	return d

func _on_hit_alive() -> void:
	hit_flag = true

# ---- Update ----
func _think(dt: float) -> void:
	if done:
		return
	_fill_players()
	if death_flag:
		death_flag = false
		_enter(S_DEATH)
	if state == S_DEATH:
		_dying_region(dt)
		return
	# pre-think 0x8bf122c0: the sway, the awake latch, host HP < 50 % breaks every region
	vel = Vector2(vel.x, 5.0 * sin(bob_ph))   # +0xb0 (velocity, integrated by the host Move): the whole boss bobs 6.37 px
	bob_ph = fmod(bob_ph + PI * 0.25 * dt, TAU)
	haste_t = maxf(haste_t - dt, 0.0)
	if not awake:
		for r in (player_recs if not player_recs.is_empty() else []):
			if r.room == _room(position):
				awake = true
		if player_recs.is_empty() and _room(_tp()) == _room(position):
			awake = true
	if hp < 0.5 * max_hp and regions_broken != 0x1ff:
		regions_dead |= 0x1ff
		for k in 9:
			pool[k] = 0.0
	_break_regions()
	_palette(dt)
	_spins(dt)
	_machine(dt)
	_place_sats()
	hit_flag = false

func _break_regions() -> void:   # 0x8bf13308
	for r in 9:
		if regions_dead & (1 << r) != 0 and regions_broken & (1 << r) == 0:
			regions_broken |= 1 << r
			_debris(r)
			if r < N_SAT:
				p_mass[r].visible = false
				p_base[r].visible = false
				p_tip[r].visible = false
				for f in FILLS:
					if FILLS[f] == r:
						p_fill[f].visible = false
			else:
				p_mass_core.visible = false
				p_fill[61].visible = false
				p_core.visible = true
			_se(0x12b)

func _debris(r: int) -> void:   # two effect records per region {frame, boss position, velocity from the table, acceleration (0, 300), the hidden piece's layer / depth}; the fade is invented (consumer unread)
	for i in 2:
		var s := _piece(DEBRIS[r][i], mass_z(r))
		s.position = Vector2.ZERO
		_decor.append({"node": s, "p": position, "v": DEBRIS_V[r][i], "t": 0.0, "life": BOX_LIFE})

func _tick_decor(dt: float) -> void:
	for d in _decor.duplicate():
		var n: Sprite2D = d.node
		d.t += dt
		d.p += d.v * dt   # 0x82250238: pos += v dt, then v += a dt (a = (0, 300))
		d.v.y += 300.0 * dt
		n.position = d.p - position
		n.modulate.a = 1.0 if d.t <= 1.0 else clampf(1.0 - (d.t - 1.0), 0.0, 1.0)   # life 2 f = 2.0 s, full alpha to f = 1.0 s, linear to 0 at 2.0 s
		if d.t >= d.life:
			n.queue_free()
			_decor.erase(d)

func _palette(dt: float) -> void:   # every 0.24 s the index 0..3
	pal_t += dt
	if pal_t >= PAL_EVERY:
		pal_t -= PAL_EVERY
		pal_idx = (pal_idx + 1) % 4
		_apply_pal()

func _spins(dt: float) -> void:   # 0x8bf13118
	for k in N_SAT:
		wob[k] += PI * dt
		var bit := 1 << k
		if ext_mask & bit != 0 or ret_mask & bit != 0:
			tip_t[k] += dt
			if tip_t[k] >= 0.2:
				tip_t[k] -= 0.2
				if ext_mask & bit != 0:
					tip_frame[k] += 1
					if tip_frame[k] >= 59:
						ext_mask &= ~bit
				else:
					tip_frame[k] -= 1
					if tip_frame[k] <= TIP_FRAME:
						ret_mask &= ~bit
				_set_frame(p_tip[k], tip_frame[k])
	chain_t += dt
	if chain_t >= 0.1:
		chain_t -= 0.1
		for k in N_SAT:
			chain_f[k] += chain_d[k]
			if chain_f[k] >= 13 or chain_f[k] <= 9:
				chain_d[k] = -chain_d[k]
				chain_f[k] = clampi(chain_f[k], 9, 13)
			_set_frame(p_base[k], chain_f[k])
	_tick_decor(dt)

func _extend(mask: int) -> void:
	ext_mask |= mask
	ret_mask &= ~mask

func _retract(mask: int) -> void:
	ret_mask |= mask
	ext_mask &= ~mask

func _se(id: int) -> void:
	se_log.append(id)
	SePlayer.play(id, position)
	if on_se.is_valid():
		on_se.call(id, position)

func _all_broken() -> bool:
	return regions_broken == 0x1ff

# ---- state machine ----
func _machine(dt: float) -> void:
	match state:
		S_IDLE: _idle(dt)
		S_JETS: _st_jets(dt)
		S_RING: _st_ring(dt)
		S_LASER_A, S_LASER_B: _st_laser(dt)
		S_JET: _st_jet(dt)
		S_HUMANS: _st_humans(dt)

func _start(s: int) -> void:
	state = s
	phase = 0
	timer = 0.0
	jet_t = 0.0
	se_t = 0.0
	ring_i = 0
	laser_fired = false
	if s == S_RING:
		for k in N_SAT:
			laser_done[k] = false

func _end_state() -> void:
	state = S_IDLE
	idle_started = true
	idle_t = IDLE_T if _all_broken() else IDLE_T_SHELL

func _facing_region() -> int:   # 0x8bf13908: the octant of the target around the boss, rotated by half an octant (0 = down)
	var d := _tp() - position
	var a := rad_to_deg(atan2(d.y, d.x)) - 90.0   # 0 = straight down
	return int(floorf(fposmod(a + 22.5, 360.0) / 45.0)) % 8

func _idle(dt: float) -> void:   # idle pick 0x8bf12d78
	if not awake:   # before the wake latch the idle human spawner already runs (pass 3 item 3)
		if not _all_broken():
			_human_idle(dt)
		return
	if not idle_started:   # idle sub 0: the wait timer is set at the first idle frame after the wake: 3.0 s (2.0 when all are broken)
		idle_started = true
		idle_t = IDLE_T if _all_broken() else IDLE_T_SHELL
	if not _all_broken():
		_human_idle(dt)   # sub 1: the idle human spawner runs while the wait runs (not when all nine are broken)
	if idle_t > 0.0:
		idle_t -= dt
		return
	chosen = _facing_region()
	if _all_broken():
		_pick_all_broken()
		return
	if regions_broken & (1 << chosen) == 0:   # the facing region intact -> humans
		_start(S_HUMANS)
	else:   # broken -> states 4 / 3 alternating (toggle 0 -> state 4)
		_start(S_JET if toggle_b == 0 else S_LASER_B)
		toggle_b ^= 1

func _pick_all_broken() -> void:   # 0x8bf12f98: normal with host HP >= 50 %: state 2 / 1 by rand(0, 30000) >= 20000; Hard, or HP < 50 %: the weights pick state 0 first
	var s12 := S_LASER_A if rng.randi_range(0, 29999) >= 20000 else S_RING
	if not hard and hp >= 0.5 * max_hp:
		_start(s12)
		return
	var r := rng.randi_range(0, w_a + w_b - 1)
	if r < w_a:
		w_a = clampi(w_a - 1000, 0, 10000)
		w_b = clampi(w_b + 1000, 0, 10000)
		_start(S_JETS)
	else:
		w_a = clampi(w_a + 1000, 0, 10000)
		w_b = clampi(w_b - 1000, 0, 10000)
		_start(s12)

# idle human spawner 0x8bf144b0: every 0.6 s (Hard 0.4), x 0.5 while the haste flag is on: region k = 0..8; an intact region drops a human (offset 70 out for k < 8)
func _human_idle(dt: float) -> void:
	human_t -= dt
	if human_t > 0.0:
		return
	human_t = (0.4 if hard else 0.6) * (0.5 if haste_t > 0.0 else 1.0)
	var k := rng.randi_range(0, 8)
	if regions_broken & (1 << k) == 0:
		_human(k)

func _human(k: int) -> void:   # 0x8bf14968
	var p := position + Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0))
	if k < N_SAT:
		var a := deg_to_rad(float(k) * 45.0 + 90.0)
		p += Vector2(cos(a), sin(a)) * 70.0
	var spec := {"type": 0xb, "id": 0x65, "pos": p, "vel": Vector2.ZERO, "coin": 1 if rng.randi_range(0, 9999) > 4999 else 0, "power": atk * 0.6, "flags": FLAGS_SHOT_HUMAN}
	shots.append(spec)
	shot_nodes.append(DllShotRegionHuman.emit(self, spec))

func _laser(k: int) -> void:   # 0x8bf146f0
	laser_done[k] = false
	var spec := {"type": 0, "id": 6, "pos": position, "vel": Vector2.ZERO, "sat": k, "power": atk * 1.25, "flags": FLAGS_SHOT_LASER}
	shots.append(spec)
	shot_nodes.append(DllShotRegionLaser.emit(self, spec))

func laser_finished(k: int) -> void:   # the laser writes byte +0x4550 + k through its owner pointer when it ends
	laser_done[k] = true

func _jet(k: int) -> void:   # 0x8bf147f8: origin tip + 10 x direction, velocity 280 x direction
	var d := tip_dir(k)
	var spec := {"type": 0xb, "id": 100, "pos": tip_point(k) + d * 10.0, "vel": d * DllShotRegionFire.SPEED, "power": atk * 1.25, "flags": FLAGS_SHOT_JET}
	shots.append(spec)
	shot_nodes.append(DllShotRegionFire.emit(self, spec))

func _mask_bits(mask: int) -> Array:
	var out := []
	for k in N_SAT:
		if mask & (1 << k) != 0:
			out.append(k)
	return out

func _out(k: int) -> bool:   # satellite k is extended (tip past the rest frame) and not moving
	return tip_frame[k] > TIP_FRAME and ext_mask & (1 << k) == 0 and ret_mask & (1 << k) == 0

func _st_jets(dt: float) -> void:   # 0x8bf139d0: extend at once, 1.0 s AND extended, then the sweep out (+30 deg/s to > 135) and back with jets in both, retract, 1.0 s AND retracted
	var mask := 0xaa if toggle == 1 else 0x55
	match phase:
		0:
			ret_mask = 0
			timer = 1.0
			spin = 0.0
			_extend(mask)
			phase = 1
		1:
			timer -= dt
			if timer <= 0.0 and ext_mask & mask == 0:
				phase = 2
				se_t = 0.0
				jet_t = 0.0
		2:   # spin up while the jets fly
			spin += SPIN_RATE * dt
			_stream(dt, mask)
			if spin > SPIN_MAX:
				phase = 3
		3:   # back -30 deg/s to 0, jets again
			spin -= SPIN_RATE * dt
			_stream(dt, mask)
			if spin <= 0.0:
				spin = 0.0
				timer = 1.0
				_retract(mask)
				phase = 4
		4:
			timer -= dt
			if timer <= 0.0 and ret_mask & mask == 0:
				toggle ^= 1
				_end_state()

func _stream(dt: float, mask: int) -> void:   # a jet every 0.05 s per satellite, SE 0x6c every 0.2 s
	jet_t += dt
	se_t += dt
	while jet_t >= JET_EVERY:
		jet_t -= JET_EVERY
		for k in _mask_bits(mask):
			_jet(k)
	if se_t >= SE_EVERY:
		se_t -= SE_EVERY
		_se(0x6c)

func _st_ring(dt: float) -> void:   # 0x8bf13bc8: i = 0..7: extend i (0.5 s), laser i once extended, then every satellite whose laser reported done retracts; at the end wait for all lasers + retractions
	match phase:
		0:
			_extend(1 << ring_i)
			timer = 0.5
			laser_fired = false
			phase = 1
		1:
			if not laser_fired and ext_mask & (1 << ring_i) == 0:
				_laser(ring_i)
				laser_fired = true
			timer -= dt
			if timer <= 0.0:
				for k in N_SAT:
					if laser_done[k] and _out(k):
						_retract(1 << k)
				ring_i += 1
				phase = 2 if ring_i >= N_SAT else 0
		2:
			var all_done := true
			for k in N_SAT:
				if not laser_done[k]:
					all_done = false
				elif _out(k):
					_retract(1 << k)
			if all_done and ext_mask == 0 and ret_mask == 0:
				_end_state()

func _st_laser(dt: float) -> void:   # 0x8bf13f90: extend k; extended -> 1.0 s -> laser k -> wait for its done flag -> retract -> retracted -> end
	var k := chosen
	match phase:
		0:
			_extend(1 << k)
			phase = 1
		1:
			if ext_mask & (1 << k) == 0:
				timer = 0.0
				phase = 2
		2:
			timer += dt
			if timer >= 1.0:
				_laser(k)
				phase = 3
		3:
			if laser_done[k]:
				_retract(1 << k)
				phase = 4
		4:
			if ret_mask & (1 << k) == 0:
				_end_state()

func _st_jet(dt: float) -> void:   # 0x8bf13dc0: extend k; extended -> 1.0 s -> jets every 0.05 s for 2.0 s (SE 0x6c every 0.2 s) -> retract -> end
	var k := chosen
	match phase:
		0:
			_extend(1 << k)
			phase = 1
		1:
			if ext_mask & (1 << k) == 0:
				timer = 0.0
				phase = 2
		2:
			timer += dt
			if timer >= 1.0:
				timer = 0.0
				jet_t = 0.0
				se_t = 0.0
				phase = 3
		3:
			timer += dt
			_stream(dt, 1 << k)
			if timer >= 2.0:
				_retract(1 << k)
				phase = 4
		4:
			if ret_mask & (1 << k) == 0:
				_end_state()

func _st_humans(dt: float) -> void:   # 0x8bf140f0: for 2.0 s every 0.6 s (Hard 0.4) one human from the chosen region while it is intact
	timer += dt
	jet_t += dt
	var every := 0.4 if hard else 0.6
	if jet_t >= every:
		jet_t -= every
		if regions_broken & (1 << chosen) == 0:
			_human(chosen)
	if timer >= 2.0:
		_end_state()

# ---- death 0x8bf13810: the satellite pieces fly out, the core fades over 3.0 s with a puff + SE 0xab every 0.1 s ----
func _dying_region(dt: float) -> void:
	if not entered:
		entered = true
		# +0x34 = rand(0, 10000) mod 2: the pending event id (DLL vt+0x58 reads and clears it); the wrapper Update 0x82252a68 hands it to the
		# local player 0x8245cce8 as voice cue 0x82453960(player, 0x10 + (id != 0)) = FINISH1 / FINISH2 (the host does it on its next update)
		finish_voice = 0x10 + (1 if rng.randi_range(0, 9999) % 2 != 0 else 0)
		if target != null:
			SePlayer.voice(finish_voice, target.position, target)   # target stands in for the local player (as Gergoth / Menace)
		death_t = DEATH_T
		puff_t = 0.1
		regions_dead = 0x1ff
		_break_regions()
		p_core.visible = true
		p_core.modulate.a = 1.0
		p_mass_core.visible = false
		for i in 16:   # 16 effect records: pieces 15..30 (8 tentacle bases, 8 tips): v = 80 (sin r, cos r) = 80 px/s along the sprite's rotated local +y, a = (0, 300)
			var src: Sprite2D = p_base[i] if i < N_SAT else p_tip[i - N_SAT]
			var f: int = chain_f[i] if i < N_SAT else tip_frame[i - N_SAT]
			var s := _piece(f, Z_BASE + 8 if i >= N_SAT else Z_BASE + 7)
			s.position = Vector2.ZERO
			var own := _sat_rot(i % N_SAT)   # the record carries the piece's own rotation, without the object's
			s.rotation = own
			var v := Vector2(-sin(own), cos(own)) * DEATH_V
			_decor.append({"node": s, "p": position + src.position, "v": v, "t": 0.0, "life": 2.0})
		for k in N_SAT:
			p_base[k].visible = false
			p_tip[k].visible = false
	vel = Vector2(0.0, vel.y + 50.0 * dt)   # the boss sinks: vx = 0, vy += 50 dt
	death_t -= dt
	p_core.modulate.a = clampf(death_t / DEATH_T, 0.0, 1.0)   # 0xFFFFFF00 | int(85 x timer)
	puff_t -= dt
	if puff_t < 0.0:
		puff_t = 0.1
		puff(position + Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-32.0, 32.0)))
		_se(0xab)
	_tick_decor(dt)
	if death_t < 0.0:
		p_core.visible = false
		for d in _decor:
			d.node.queue_free()
		_decor.clear()
		done = true
		removed = true

func _dying() -> void:
	pass

func fight_started_3e() -> bool:   # DLL +0x3e: pre-think 0x8bf122c0 raises it with the room latch; +0x3f at the end of the death burst
	return awake

func defeated_3f() -> bool:   # DLL +0x3f
	return done

func _reset() -> void:
	super._reset()
	state = S_IDLE
	awake = false
	regions_dead = 0
	regions_broken = 0
	ext_mask = 0
	ret_mask = 0
	idle_t = 0.0
	idle_started = false
	bob_ph = 0.0
	human_t = 0.6
	spin = 0.0
	for k in 9:
		pool[k] = pool_max[k]
	for c in body.get_children():
		c.queue_free()
	p_mass.clear()
	p_fill.clear()
	p_base.clear()
	p_tip.clear()
	chain_f.clear()
	chain_d.clear()
	tip_frame.clear()
	tip_t.clear()
	wob.clear()
	_decor.clear()
	_build_pieces()
	spr.visible = false

## Keep shell registration separate from drawing. A region can lose its
## box before the break routine removes the corresponding piece.
func net_extra() -> Array:
	var pieces: Array = []
	for p: Sprite2D in p_mass + p_base + p_tip + p_fill.values():
		pieces.append(p.visible)
	return [phase, room_lock, regions_dead, regions_broken, p_core.visible, p_mass_core.visible,
		pieces, spin, wob.duplicate(), tip_frame.duplicate(), chain_f.duplicate(), pal_idx]

func net_apply_extra(a: Array) -> void:
	phase = int(a[0])
	room_lock = bool(a[1])
	regions_dead = int(a[2])
	regions_broken = int(a[3])
	p_core.visible = bool(a[4])
	p_mass_core.visible = bool(a[5])
	var pieces: Array = p_mass + p_base + p_tip + p_fill.values()
	for i in pieces.size():
		pieces[i].visible = bool(a[6][i])
	spin = float(a[7])
	wob = a[8]
	for k in N_SAT:
		if tip_frame[k] != a[9][k]:
			_set_frame(p_tip[k], int(a[9][k]))
		if chain_f[k] != a[10][k]:
			_set_frame(p_base[k], int(a[10][k]))
	tip_frame = a[9]
	chain_f = a[10]
	if pal_idx != int(a[11]):
		pal_idx = int(a[11])
		_apply_pal()
	_place_sats()
