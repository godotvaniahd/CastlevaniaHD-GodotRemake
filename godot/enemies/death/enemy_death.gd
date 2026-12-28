# Death (`death`, boss of 00_07; factory 0x822ba248, ctor 0x822b9dc8, vtable 0x821e2c68; docs/enemies/death.md, RE passes 1 + 2). Sprite set p_sgami00 (`boss_sgami00`).
# Built 2026-11-09 from the Opus build spec: Think 0x822ba9a0 over the state functions 0x822bd7c8 (3 turn), 0x822bd880 (4 danmaku = Deathscythe stream), 0x822be200 (5 finger
# snap, ground scythes), 0x822be840 (6 ghost trio), 0x822bebb0 (7 vertical slash), 0x822bf498 (8 great scythe charge + slam), 0x822c01f8 (9 arc sweep), 0x822c0aa8 (10 death),
# 0x822c0f58 (11 ghost hover), 0x822c1718 (12 ghost stream), 0x822c1d60 (13 reposition), 0x822c25e0 (14 wake-up); picker 0x822bc260, steering 0x822bcb88, hit 0x822bb528.
# Two phases: NOT bounded (the ghost phase, before the wake-up: states 11 / 12 / 13 / 0, no contact damage, every hit processed, at most 666 HP taken) and BOUNDED (the fight in
# his home room: 5 attacks from a shuffled deck).
# RE pass 7 (2026-11-14, docs/enemies/death.md "RE pass 7"): every earlier INFERRED stand-in is read (effect "blend 3" = the layer word, normal alpha; the sound-manager byte =
# boss_music_stop; flag 0x80000 = the SearchLight crossing circle; S13 / S14, steering, eye trails, hit voices: RE pass 3). The p_sgami00 art faces LEFT: every part gets flip
# mode 2 (mirrored) when f = 1 (0x822c57d8), so art_dir = -1. The contact flags handed to the player are those of the box that hit this frame (player_damage re-reads them).
class_name EnemyDeath extends EnemyBase

signal boss_fight_started
signal boss_music_stop

# EnemyParam row 49 (death): HP 1999, ATK 42, DEF 0, EXP 3000.
const STATS := {"name": "death", "display_name": "Death", "hp": 1999, "record": {
	"index": 49, "name": "death", "o00": 0, "o02": 51, "o04": 0, "o06": 1999, "o08": 0, "o0a": 0, "o0c": 0, "o0e": 42, "o10": 0, "o12": 0, "o14": 0, "o16": 0,
	"o18": 0, "o1a": 3000, "o1c": 0, "o1e": 0, "o20": 0, "o22": 0, "o24": 6, "o26": 2, "o28": 0, "o2a": 54, "o2c": 0, "o2e": -1, "o30": 0, "o32": 0, "o34": 0, "o36": 0,
	"o38": 0, "o3a": 0, "o3c": -10, "o3e": 50, "o40": 0, "o42": 0, "o44": 0, "o46": 0, "o48": 20, "o4a": -1, "o4c": 1, "o4e": 50}}

enum {S_IDLE, S_FLY, S_2, S_TURN, S_DANMAKU, S_PATIN, S_BOUREI, S_TATEGIRI, S_OOGAMA, S_SWEEP, S_DEATH, S_GHOST, S_STREAM, S_REPOS, S_WAKE}

const CAP_666 := 666.0                 # 0x822bb528: the ghost-phase damage cap
const ACCEL := 160.0                   # steering accel (px/s^2)
const SPEED_CAP := 160.0
const SPEED_CAP_8 := 240.0
const WANDER_T := 0.5
const TOSS_T := 1.08                   # 0x821dc488 (Hard x 0.8 = 0x821c497c)
const PICK_RANGE := 256.0              # 0x821d9a34
const PICK_FRONT := 128.0
const PICK_T := 1.0
const SE_SWING := 0x176
const SE_POP := 0x177
const SE_APPEAR := 0x178
const SCYTHE_POWER := 0.75             # 0x82103380
const PART_SLASH_ANIM := 0x12
const PART_KAMAE_ANIM := 0x16
const PART_KIRA_ANIM := 0x1d
const DECK_ATTACKS := [S_DANMAKU, S_PATIN, S_BOUREI, S_TATEGIRI, S_OOGAMA, S_SWEEP]
const VOICE_7 := ["VX_DEATH_ATK1", "VX_DEATH_ATK2", "VX_DEATH_ATK3", "VX_DEATH_ATK4", "VX_DEATH_ATK5", "VX_DEATH_ATK11", "VX_DEATH_ATK12"]   # 0x821dc4b8
const VOICE_STREAM := ["VX_DEATH_ATK8", "VX_DEATH_ATK10", "VX_DEATH_ATK15"]
const VOICE_BOUREI := ["VX_DEATH_ATK6", "VX_DEATH_ATK7", "VX_DEATH_ATK9"]
const HOME_SCAN := 16.0
const ROLL_BANK := 2         # Init 0x822baee0: vt+0xac(0.05, 1, 2): palette bank 2 (the red lining) turns one entry every 0.05 s
const ROLL_T := 0.05
const DIE_FRAME := 7
const DIE2_FRAME := 109
const SCYTHE_FRAME := 0
const THROWN_STEP := 1.0 / 59.94

var param := 0
var players: Array = []
var room_at: Callable = Callable()          # room id at a world point (0x823c3150)
var spawn_shot: Callable = Callable()       # stage hook: add an enemy shot / effect (track_shot + bones)
var stage_size := Vector2(4096.0, 1024.0)   # stage width / height in px (hit.w x 16, hit.h x 16)
var on_se: Callable = Callable()

var sub := 0                                # +0xf3b4
var t := 0.0                                # +0xf3bc
var t2 := 0.0                               # +0xf3c0
var counter := 0                            # +0xf3c4 / +0xf3d0
var saved_v := Vector2.ZERO                 # +0xf3e0
var store_pt := Vector2.ZERO                # +0xf3d8
var mv_vec := Vector2.ZERO                  # move vector (S7 / S9)
var mv_p0 := Vector2.ZERO
var sweep_dest := Vector2.ZERO
var sweep_right := false                    # +0xfb25 = 0: going right
var turn_latch := false                     # +0xfb26
var sw_turn := 0                            # S9 mid-sweep turn: 0 not yet, 1 turning, 2 done
var wander := Vector2.ZERO
var fvec := Vector2.RIGHT                   # facing vector +0x78 (smoothed steering direction)
var ghost_alpha_t := 0.0                    # +0xfb20
var ghost_clock := 0.0                      # +0xfb1c
var eyes: DeathEyeTrail = null
var wander_t := 0.0
var toss_t := 0.0                           # +0xf3d4
var spawn_t := 0.0
var busy := false                           # body anim byte +0x49
var voice_t := 0.0
var ghost_speed := 100.0

var init_hp := 1.0                          # +0xfac0
var home_room := 0                          # +0xfabc
var home_pt := Vector2.ZERO                 # +0xfac4 / c8
var ghost_dmg := 0.0                        # +0xfaf0
var bounded := false                        # +0xfaf4
var wake := false                           # +0xfaf5
var bgm_latch := false                      # +0xfe10
var phase := 0                              # +0xfab8
var ptimer := 0.0                           # +0xfab4
var deck: Array = []
var deck_n := 0                             # +0xfae4
var tgt: Node2D = null                      # +0xfa5c
var bl := 64.0                              # bounds +0xfb08..+0xfb14
var bt := 64.0
var br := 0.0
var bb := 0.0
var contact_on := true                      # +0x1d0
var finished := false                       # +0x1d3 (boss clear: the stage's chest)
var slam_pt := Vector2.ZERO
var slam_on := false
var _cf := 0x40001009
var punish: Dictionary = {}                 # player -> timer (off-room punishment)
var slashed := 0                            # +0xf3cc bits
var parts: Array = []                       # DeathPart #0..: 1..8 slash, [8] = #9, [9] = #10
var fx: DeathFx = null
var f_scythe: DeathPart = null              # frame part 0 (the thrown scythe)
var f_die: DeathPart = null                 # frame part 1 (frame 7)
var f_die2: DeathPart = null                # frame part 2 (frame 109)
var th_off := Vector2.ZERO                  # thrown scythe offset
var th_c := 0.0
var th_landed := false
var th_acc := 0.0
var wisp_cd := 0.0
var wisp_stop := false
var scythe_a := 1.0
var roll_t := 0.0                           # body sprite +0x98
var roll_n := 0                             # +0x92

func _init() -> void:
	art_dir = -1   # 0x822c57d8: every part flip mode 2 (mirrored) when f = 1 (facing right): the p_sgami00 art faces left (slam frame 91 lunges left)
	boss = true

func _pivot_x() -> float:
	return 0.0

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.play(id, position)

func _cue(cue: String) -> void:
	SePlayer.play_cue(cue, position)

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	var j: Dictionary = enemy_json.duplicate()
	j["stats"] = STATS
	super.setup(dir, j, p_target, is_hard)
	sf.set_meta("asset_dir", dir)
	z_index = DrawOrder.FRONT   # Load 0x822ba298 / Init 0x822baee0: every part render layer 5, depth 25001: in front of the players
	init_hp = max_hp
	home_pt = position
	spr.animation_finished.connect(_on_cycle)
	spr.animation_looped.connect(_on_cycle)
	var mat := spr.material
	spr.material = mat.duplicate()   # the body alone has the palette roll
	(spr.material as ShaderMaterial).set_shader_parameter("roll_bank", ROLL_BANK)
	(spr.material as ShaderMaterial).set_shader_parameter("roll_n", 0)
	for i in 10:   # #1..8 slash parts (alpha 0x40), #9 kamae effect (0x70), #10 patin kirakira
		var a := 0x40 / 255.0 if i < 8 else (0x70 / 255.0 if i == 8 else 1.0)
		var p := DeathPart.make(sf, mat, a, 1)
		add_child(p)
		parts.append(p)
	f_scythe = DeathPart.make(sf, mat, 1.0, 4)
	f_die = DeathPart.make(sf, mat, 0.0, 3)
	f_die2 = DeathPart.make(sf, mat, 1.0, 2)
	for p in [f_scythe, f_die, f_die2]:
		add_child(p)
	f_scythe.show_frame(SCYTHE_FRAME)
	f_die.show_frame(DIE_FRAME)
	f_die2.show_frame(DIE2_FRAME)
	eyes = DeathEyeTrail.new()
	add_child(eyes)
	fx = DeathFx.new()
	add_child(fx)
	fx.setup(sf, mat)
	br = stage_size.x - 64.0
	bb = stage_size.y - 64.0

func _on_cycle() -> void:
	busy = false

# ---- anim helpers (0x8225cec0)
func _anim(n: int, loop := true, force := false) -> void:
	var an := "a%03d" % n
	if not force and spr.animation == an and spr.is_playing():
		return
	sf.set_animation_loop(an, loop)
	spr.speed_scale = 1.0
	busy = true
	spr.play(an)
	_place_sprite()

func _all_parts() -> void:
	var m := facing != art_dir
	for p in parts:
		p.mirror = m
	f_scythe.mirror = m
	f_die.mirror = m
	f_die2.mirror = m

# ---- geometry
func _L() -> float:
	return bl if bounded else 64.0

func _T() -> float:
	return bt if bounded else 64.0

func _R() -> float:
	return br if bounded else stage_size.x - 64.0

func _B() -> float:
	return bb if bounded else stage_size.y - 64.0

func _room(p: Vector2) -> int:
	return room_at.call(p) if room_at.is_valid() else 0

func _in_home(p: Vector2) -> bool:
	return not room_at.is_valid() or _room(p) == home_room

func _plist() -> Array:
	var out := []
	var src: Array = players if not players.is_empty() else ([target] if target != null else [])
	for p in src:
		if is_instance_valid(p):
			out.append(p)
	return out

func _alive_players() -> Array:
	var out := []
	for p in _plist():
		if not bool(p.get("dead")):
			out.append(p)
	return out

func _any_player_in_home() -> bool:   # 0x822c4ac0
	for p in _plist():
		if _in_home(_pt_of(p)):
			return true
	return false

func _pick_target() -> void:   # 0x822c4cf8: a random alive player on his area, else a random dead one
	var c := []
	for p in _alive_players():
		c.append(p)
	if c.is_empty():
		c = _plist()
	tgt = c[rng.randi() % c.size()] if not c.is_empty() else null

func _tpt() -> Vector2:   # 0x822c4c38: the target's point, else his own
	if tgt != null and is_instance_valid(tgt):
		return _pt_of(tgt)
	return position

func _target_in_room() -> bool:   # 0x822c4938
	if here(_plist()).size() >= 2:   # with 2+ players: any player there keeps him going
		return here(_plist()).any(func(p): return _in_home(p.position))
	return tgt != null and is_instance_valid(tgt) and _in_home(_pt_of(tgt))

func hittable() -> bool:
	return state < S_DEATH or state >= S_GHOST

func hittable_by(attacker: Node2D) -> bool:   # bounded: a hit from a player outside the home room is refused (0x822c63e8)
	if bounded and is_instance_valid(attacker):
		return _in_home(_pt_of(attacker))
	return true

func _scan_bounds() -> void:   # 0x822bbbf0: 16 px steps while the room id stays, stage edges - 64, then inset 32 left / right, 16 top / bottom
	var h := home_pt
	if not room_at.is_valid():
		bl = 64.0 + 32.0
		br = stage_size.x - 64.0 - 32.0
		bt = 64.0 + 16.0
		bb = stage_size.y - 64.0 - 16.0
		return
	var x := h.x
	while x - HOME_SCAN >= 64.0 and _room(Vector2(x - HOME_SCAN, h.y)) == home_room:
		x -= HOME_SCAN
	bl = x + 32.0
	x = h.x
	while x + HOME_SCAN <= stage_size.x - 64.0 and _room(Vector2(x + HOME_SCAN, h.y)) == home_room:
		x += HOME_SCAN
	br = x - 32.0
	var y := h.y
	while y - HOME_SCAN >= 64.0 and _room(Vector2(h.x, y - HOME_SCAN)) == home_room:
		y -= HOME_SCAN
	bt = y + 16.0
	y = h.y
	while y + HOME_SCAN <= stage_size.y - 64.0 and _room(Vector2(h.x, y + HOME_SCAN)) == home_room:
		y += HOME_SCAN
	bb = y - 16.0

func set_arena(r: Rect2) -> void:   # tests / stages without room data: the bounded rectangle (L, T, R, B)
	bl = r.position.x
	bt = r.position.y
	br = r.end.x
	bb = r.end.y

# ---- Init 0x822baee0 (first update)
func _init_state() -> void:
	target_ui_offset = Vector2(0.0, -64.0)   # 0x822bb258 (0x821f8ed0): the Target label arrow 64 px above him
	home_pt = position
	home_room = _room(position)
	_scan_bounds()
	init_hp = max_hp
	_anim(0, true, true)
	state = S_FLY
	_new_wander()
	_all_parts()
	_place_sprite()

# ---- transitions 0x822bbf78
func _to(s: int) -> void:
	state = s
	saved_v = vel
	t = 0.0
	sub = 0
	wander_t = 0.0
	if s == S_FLY:
		_new_wander()

func _new_wander() -> void:   # 0x822bcb88: the offset is re-rolled when zero (zeroed every 0.5 s and on entering state 1)
	wander = Vector2.ZERO

func _roll_wander() -> void:   # x = rand(40, 80), negated when target.x < x (the aim point is on the far side of the target); y = rand01 x -24 - 32
	var x := rng.randf_range(40.0, 80.0)
	if _tpt().x < position.x:
		x = -x
	wander = Vector2(x, rng.randf() * -24.0 - 32.0)
	if wander == Vector2.ZERO:
		wander.y = -1.0

func _ease(dur: float, tt: float, start: Vector2) -> Vector2:   # 0x825c1cc0: linear decay of the saved velocity
	if tt >= dur or start.length() < 0.0001:
		return Vector2.ZERO
	return start * (1.0 - tt / dur)

func _stopped() -> bool:   # 0x825c1030
	return absf(vel.x) <= 0.00001 and absf(vel.y) <= 0.00001

func _need_turn(q: Vector2) -> bool:
	return (q.x < position.x and facing > 0) or (q.x >= position.x and facing < 0)

func _flip() -> void:
	facing = -facing
	_all_parts()

func _behind(p: Vector2) -> bool:   # 0x822c6320 side test: the point is behind him
	return (p.x - position.x) * float(facing) < 0.0

func _target_front() -> bool:   # 0x822c6240
	return (_tpt().x - position.x) * float(facing) > 0.0

func _spawn(n: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)

func _scythe_atk() -> float:
	return atk * SCYTHE_POWER

func _make_scythe(kind: int, at: Vector2, heading: Vector2, flip: bool, rehit := 0.5, tg: Node2D = null, ang := 0.0) -> DeathScythe:
	var s := DeathScythe.make(kind, at, heading, flip, _scythe_atk(), self)
	s.rehit = rehit
	s.target = tg
	s.start_angle = ang
	CharlotteBound.tag(s, self)   # BS-C2: Deathscythe 1877
	_spawn(s)
	return s

# ---- attack voices 0x822c60f0
func _voice(st: int) -> void:
	if voice_t > 0.0:
		return
	var cue := ""
	if st == S_SWEEP:
		cue = "VX_DEATH_ATK14"
	elif rng.randi() % 3 == 0:
		var even := rng.randi() % 2 == 0
		if even:
			cue = VOICE_7[rng.randi() % 7]
		elif st == S_DANMAKU or st == S_PATIN or st == S_STREAM:
			cue = VOICE_STREAM[rng.randi() % 3]
		elif st == S_BOUREI:
			cue = VOICE_BOUREI[rng.randi() % 3]
		else:
			cue = VOICE_7[rng.randi() % 7]
	if cue != "":
		_play_voice(cue)

# ---- boxes (0x82245af8 for this class)
func _body_boxes() -> Array:
	if not spr.visible or removed:
		return []
	return boxes()

func hurt_boxes() -> Array:
	var bs := _body_boxes()
	return bs.slice(0, 1)

func contact_boxes() -> Array:
	var bs := _body_boxes()
	var out := []
	if not contact_on:
		return out
	if bs.size() == 1:
		out.append(bs[0])
	elif bs.size() >= 2:
		out.append(bs[0])
		out.append(bs[1])
	return out

func contact_flags() -> int:
	return _cf

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], _flags := 0x40000009) -> float:
	if removed or not visible or hp <= 0.0:
		return 0.0
	var bs := _body_boxes()
	var cands: Array = []   # [rect, flags]
	if contact_on:
		if bs.size() == 1:
			cands.append([bs[0], 0x40001029])
		elif bs.size() >= 2:
			cands.append([bs[0], 0x40001009])
			cands.append([bs[1], 0x40000021])
	if slam_on:
		var c := slam_pt + Vector2(0, -24)
		var near := Vector2(clampf(c.x, player_rect.position.x, player_rect.end.x), clampf(c.y, player_rect.position.y, player_rect.end.y))
		if near.distance_squared_to(c) <= 58.0 * 58.0:
			_cf = 0x40000021
			return CvDamage.enemy_hits_player(atk, 0x40000021, player_def, player_mnd, player_max_hp, p_resist)
	for c in cands:
		if HitCheck.overlap(player_rect, c[0]):
			_cf = c[1]
			return CvDamage.enemy_hits_player(atk, c[1], player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

# ---- hit received 0x822bb528
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if removed or hp <= 0.0:
		return 0.0
	mark_hit()
	if not bounded and (flags & 0x80000) != 0:   # attack flag 0x80000: the wake latch (once; a second such hit is ignored entirely)
		if wake:
			return 0.0
		wake = true
		if phase == 0:
			phase = 1
			ptimer = 0.0
	var d := CvDamage.player_hits_enemy(power, flags, def, max_hp, resist, dragon_helm, berserker, petrified)
	var applied := d
	if not bounded:   # the ghost phase takes at most 666 HP; the crossing hit leaves exactly initial - 666
		if (init_hp - hp) + d >= CAP_666:
			hp = init_hp - CAP_666
			applied = 0.0
		ghost_dmg += applied
	hp = clampf(hp - applied, 0.0, max_hp)
	if int(d) > 0:   # damage number / sound / spark use the full damage
		_hit_feedback(d, flags)
	if hp > 0.0:
		_apply_ailments(flags)
	if hp <= 0.0:
		kill()
	else:
		_hit_voice(d)
	return d

func _hit_voice(d: float) -> void:   # 0x822c5fe8 (RE pass 3): 20 %, DAM1..7 when HP <= 50 % or d > 10, else even -> WAZA5, odd -> WAZA4
	var r := rng.randi() % 10000
	if voice_t > 0.0 or hp - 0.0 <= 0.0 or r / 100 >= 20:
		return
	if hp <= init_hp * 0.5 or d > 10.0:
		_play_voice("VX_DEATH_DAM%d" % (1 + r % 7))
	else:
		_play_voice("VX_DEATH_WAZA5" if r % 2 == 0 else "VX_DEATH_WAZA4")

func _play_voice(cue: String) -> void:   # the voice handle stays busy for the cue's own playback length
	_cue(cue)
	var st := SePlayer.stream(cue)
	voice_t = st.get_length() if st != null else 0.5

func _on_death() -> void:   # OnDeath 0x822bb2a8
	vel = Vector2.ZERO
	slam_on = false
	for p in parts:
		p.visible = false
	state = S_DEATH
	sub = 0
	t = 0.0
	contact_on = false

func _roll(dt: float) -> void:   # 0x823d42b0, at every draw of the body
	roll_t += dt
	if roll_t >= ROLL_T - 0.0001:
		roll_t = 0.0
		roll_n = (roll_n + 1) & 15
		(spr.material as ShaderMaterial).set_shader_parameter("roll_n", roll_n)

func _process(dt: float) -> void:   # a draw matter: on every console, in every state
	if spr.visible:
		_roll(minf(dt, Player.DT_MAX))

# ---- Think 0x822ba9a0
func _think(dt: float) -> void:
	voice_t = maxf(voice_t - dt, 0.0)
	_all_parts()
	if state != S_DEATH:
		_eyes()
		if state <= S_2:
			_picker(dt)
		_punish(dt)
	match state:
		S_IDLE, S_FLY, S_2: pass
		S_TURN: _s_turn(dt)
		S_DANMAKU: _s_danmaku(dt)
		S_PATIN: _s_patin(dt)
		S_BOUREI: _s_bourei(dt)
		S_TATEGIRI: _s_tategiri(dt)
		S_OOGAMA: _s_oogama(dt)
		S_SWEEP: _s_sweep(dt)
		S_DEATH: _s_death(dt)
		S_GHOST: _s_ghost(dt)
		S_STREAM: _s_stream(dt)
		S_REPOS: _s_repos(dt)
		S_WAKE: _s_wake(dt)
	_limit(dt)
	_place_parts()

func _eyes() -> void:   # 0x822bd550: body frame boxes 2 and 3 are the eye markers
	var bs := boxes() if spr.visible else []
	for i in 2:
		eyes.feed(i, (global_position + (bs[2 + i].position - position) + Vector2(0.5, 0.5)) if bs.size() > 2 + i else null)

func _place_parts() -> void:
	for i in 8:
		var p: DeathPart = parts[i]
		if p.visible:
			p.extra = Vector2(0.0, 8.0 * i - 40.0)
			p.place()
	var kam: DeathPart = parts[8]
	if kam.visible:
		kam.extra = Vector2.ZERO
		kam.place()
	var kir: DeathPart = parts[9]
	if kir.visible:
		kir.extra = Vector2(8.0 * facing, -80.0)
		kir.place()
	f_die.extra = Vector2.ZERO
	f_die2.extra = Vector2.ZERO
	if f_die.visible:
		f_die.place()
	if f_die2.visible:
		f_die2.place()

# clamp 0x822c4f28 (RE pass 3, after every state incl. 10): cap 160 per axis (240 in S8, none in S7), then the box: bounded x [L, R], y [T, B - 24];
# unbounded [64, W - 64] x [64, H - 64]; an axis that would leave the box loses its velocity and P is clamped
func _limit(dt: float) -> void:
	if state != S_TATEGIRI:
		var cap := SPEED_CAP_8 if state == S_OOGAMA else SPEED_CAP
		vel.x = clampf(vel.x, -cap, cap)
		vel.y = clampf(vel.y, -cap, cap)
	var np := position + vel * dt
	var lo := Vector2(_L(), _T())
	var hi := Vector2(_R(), _B() - 24.0 if bounded else _B())
	if np.x < lo.x or np.x > hi.x:
		vel.x = 0.0
	if np.y < lo.y or np.y > hi.y:
		vel.y = 0.0
	position = position.clamp(lo, hi)

# ---- picker 0x822bc260
func _picker(dt: float) -> void:
	match phase:
		0:
			ptimer -= dt
			if ptimer <= 0.0:
				phase = 1
		1:
			_pick_target()
			if bounded:
				if not bgm_latch:
					bgm_latch = true
					boss_fight_started.emit()
					modulate = Color(1, 1, 1, 1)
				phase = 3
				_to(S_FLY)
			else:
				if (init_hp - hp) >= CAP_666 or wake or _any_player_in_home() or tgt == null:
					phase = 4
					_to(S_WAKE)
				else:
					phase = 2
					_to(S_GHOST)
		3:
			if not _target_in_room():
				phase = 0
				ptimer = 1.0
				vel = Vector2.ZERO
				return
			ptimer += dt
			_steer(dt)
			_toss(dt)
			if deck_n == 0:
				_deal()
			_try_attack()

func _deal() -> void:   # n = 5 (6 when Hard or HP <= initial x 0.5): shuffle, count = n - 1 (deck[0] is never used)
	var n := 6 if (hard or hp <= init_hp * 0.5) else 5
	deck = []
	for i in n:
		deck.append(i)
	for i in n:
		var j := rng.randi() % n
		var tmp = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	deck_n = n - 1

func _try_attack() -> void:
	if state == S_TURN:
		return
	var c := _tpt()
	if bounded:
		c.y = minf(c.y, _B() - 116.0)
	c.x = clampf(c.x, _L() + 48.0, _R() - 48.0) if bounded else c.x
	if room_at.is_valid() and _room(position) != _room(c):
		return
	if (c - position).length() >= PICK_RANGE:
		return
	if ptimer <= PICK_T:
		return
	ptimer = 0.0
	if (rng.randi() >> 8) % (5 if bounded else 4) == 0:
		return
	var v: int = deck[deck_n]
	var ok := true
	var tp := _tpt()
	match v:
		3: ok = absf(tp.x - position.x) < PICK_FRONT
		4:
			ok = not _need_turn(tp)
			if ok:
				if bounded:
					ok = position.y < _B() and absf(tp.y - position.y) > 32.0
				else:
					ok = tp.y > position.y and absf(tp.x - position.x) > 96.0
	if not ok:
		return
	deck_n -= 1
	var st: int = [S_DANMAKU, S_PATIN, S_BOUREI, S_TATEGIRI, S_OOGAMA, S_SWEEP][v] if v < 6 else S_DANMAKU
	# deck value -> state: 0 -> 4, 1 -> 5, 2 -> 6, 3 -> 7, 4 -> 8, 5 -> 9
	_to(st)
	if st == S_DANMAKU or st == S_TATEGIRI:
		sub = 1

# ---- steering 0x822bcb88 (RE pass 3; runs from the picker only: states 0..3)
func _steer(dt: float) -> void:
	if state > S_TURN:
		return
	wander_t += dt
	if wander_t >= WANDER_T:
		wander_t = 0.0
		wander = Vector2.ZERO
	if wander == Vector2.ZERO:
		_roll_wander()
	var tp := _tpt()
	if bounded:
		tp.y = clampf(tp.y, _B() - 120.0, _B() - 32.0)
	var aim := tp + wander
	if bounded:
		aim.x = clampf(aim.x, _L(), _R())
		aim.y = clampf(aim.y, _B() - 72.0, _B())
	var dirv := (aim - position).normalized()
	fvec = (fvec + dirv).normalized() if (fvec + dirv).length() > 0.0001 else dirv   # smoothed facing vector
	vel += fvec * ACCEL * dt
	if position.y <= _B() - 120.0 and vel.y < 0.0:
		vel.y = 0.0
		fvec.y = absf(fvec.y)
	if position.y >= _B() - 32.0 and vel.y > 0.0:
		vel.y *= 0.25
	_anim(1 if vel.length() > 80.0 else 0, true)
	if state == S_FLY and ((dirv.x < 0.0 and facing > 0) or (dirv.x >= 0.0 and facing < 0)):
		state = S_TURN   # directly (saved v = v, t = 0, sub 0, wander timer 0), not through the transition
		saved_v = vel
		t = 0.0
		sub = 0
		wander_t = 0.0

# ---- homing toss 0x822c3198: its only caller is the picker's phase 3 (bl 0x822bc360, states 0..2), so it is thrown while he flies in state 1 only;
# its own tests for states 7 and 11 never hold there
func _toss(dt: float) -> void:
	if state != S_FLY:
		return
	toss_t += dt
	if toss_t <= (TOSS_T * (0.8 if hard else 1.0)):
		return
	toss_t = 0.0
	var tp := _tpt()
	for k in 128:
		var x := rng.randf_range(position.x - 128.0, position.x + 128.0)
		var y := rng.randf_range(position.y - 128.0, position.y + 128.0)
		var ok := false
		if bounded:
			ok = x >= bl and x <= _R() and y >= bt and y <= _B()
		else:
			ok = x >= 72.0 and x <= stage_size.x - 72.0 and y >= 72.0 and y <= stage_size.y - 72.0
		if not ok:
			continue
		if x + 8.0 > tp.x - 24.0 and x - 8.0 < tp.x + 24.0 and y + 8.0 > tp.y - 64.0 and y - 8.0 < tp.y + 64.0:
			continue   # inside the target's 48 x 128 box
		_pick_target()
		_make_scythe(3, Vector2(x, y), Vector2.RIGHT, rng.randi() % 2 == 0, 0.5, tgt, rng.randf_range(-PI / 2.0, PI / 2.0))
		return

# ---- off-room punishment 0x822c6498
func _punish(dt: float) -> void:
	if not bounded or (state >= S_DEATH and state <= S_WAKE):
		return
	for p in _plist():
		if _in_home(_pt_of(p)):
			continue
		var tm: float = punish.get(p, 0.0) + dt
		if tm < 0.5:
			punish[p] = tm
			continue
		punish[p] = 0.0
		var pp := _pt_of(p)
		for k in 128:
			var q := pp + Vector2(rng.randf_range(-80.0, 80.0), rng.randf_range(-80.0, 80.0))
			if q.distance_to(pp) < 32.0 or q.x < 0.0 or q.y < 0.0 or q.x > stage_size.x or q.y > stage_size.y:
				continue
			_make_scythe(3, q, Vector2.RIGHT, rng.randi() % 2 == 0, 0.25, p, rng.randf_range(-PI / 2.0, PI / 2.0))
			break

var _atk := DeathAttackStates.new(self)   # M10 P4: death_attack_states.gd
func _ground_pair(n: int) -> void:
	_atk._ground_pair(n)
func _s_bourei(dt: float) -> void:
	_atk._s_bourei(dt)
func _s_danmaku(dt: float) -> void:
	_atk._s_danmaku(dt)
func _s_oogama(dt: float) -> void:
	_atk._s_oogama(dt)
func _s_patin(dt: float) -> void:
	_atk._s_patin(dt)
func _s_tategiri(dt: float) -> void:
	_atk._s_tategiri(dt)
func _s_turn(dt: float) -> void:
	_atk._s_turn(dt)
func _stream_scythe() -> void:
	_atk._stream_scythe()
func _trio() -> void:
	_atk._trio()


func _spawn_fx(n: Node) -> void:
	if get_parent() != null:
		get_parent().add_child(n)
	else:
		add_child(n)

func _tile_hit(p: Vector2) -> bool:   # 0x822bff60 / 0x822c3e08: tile type 0x823c31d8 at the point has a floor or solid bit; one-way floors count, a slope cell counts whole
	return hit != null and (hit.tile_px(int(p.x), int(p.y)) & 3) != 0

func _spark(at: Vector2, d: Vector2) -> void:   # 0x822c5e70 (ribbon class 0x82236468): speed 500 +- 50, life 0.1 +- 0.05, cone 0.349, 2 strips (CONFIRMED 2026-11-10: the emitter update returns its strips-alive flag, so it ends with its first emission)
	var par: Node = get_parent() if get_parent() != null else self
	for i in 2:
		RibbonSpark.spawn_strip(par, at, d, 0.3490659, 500.0, 50.0, 0.1, 0.05, rng,
			null, DrawOrder.layer_depth(5, 65535.0))

var _late := DeathLateStates.new(self)   # M10 P4: death_late_states.gd
func _s_death(dt: float) -> void:
	_late._s_death(dt)
func _s_ghost(dt: float) -> void:
	_late._s_ghost(dt)
func _s_repos(dt: float) -> void:
	_late._s_repos(dt)
func _s_stream(dt: float) -> void:
	_late._s_stream(dt)
func _s_sweep(dt: float) -> void:
	_late._s_sweep(dt)
func _s_wake(dt: float) -> void:
	_late._s_wake(dt)
func _sweep_scythe(going_right: bool) -> void:
	_late._sweep_scythe(going_right)
func _wisps(dt: float) -> void:
	_late._wisps(dt)


func _reset() -> void:
	state = S_FLY
	bounded = false
	wake = false
	phase = 0
	ghost_dmg = 0.0
	bgm_latch = false
	deck_n = 0
	contact_on = true
	finished = false
	spr.visible = true
	modulate = Color(1, 1, 1, 1)
	position = home_pt
	_anim(0, true, true)

## The slam circle is independent of the body and can outlive body contact.
func net_extra() -> Array:
	var effects: Array = []
	for p: DeathPart in parts + [f_scythe, f_die, f_die2]:
		effects.append([net_part(p), p.extra, p.rot, p.alpha] if p.visible else [])
	return [phase, bounded, home_room, contact_on, slam_on, slam_pt, effects, target_ui_offset]

func net_apply_extra(a: Array) -> void:
	phase = int(a[0])
	bounded = bool(a[1])
	home_room = int(a[2])
	contact_on = bool(a[3])
	slam_on = bool(a[4])
	slam_pt = a[5]
	target_ui_offset = a[7]
	_all_parts()
	var nodes: Array = parts + [f_scythe, f_die, f_die2]
	for i in nodes.size():
		var p: DeathPart = nodes[i]
		var pose: Array = a[6][i]
		p.visible = not pose.is_empty()
		if p.visible:
			net_apply_part(p, pose[0])
			p.extra = pose[1]
			p.rot = float(pose[2])
			p.alpha = float(pose[3])
			p.place()
