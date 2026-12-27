# Dracula form 3 (class `DRA3`, the winged demon; ctor 0x82281580, vtable 0x821e2478; docs/enemies/DRA3.md, RE pass 2 2026-11-09 Opus). Built 2026-11-10 (Sonnet).
# Think 0x82284478 over S0 start, S1 idle (picker 0x82285360 + decision 0x8228c1d8), S2 claw thrusts, S3 claw web, S4 / S5 strafe, S6 charm, S7 Demonic Megiddo, S8, S9 fireballs,
# S10 hunting pillars, S11 immunity, S12 death. Floats (no gravity). P = the body pivot; frames 22..37 share the pivot (128, 128) = the body assembled at P (parts 1..7).
# Draw (RE pass 3, applied 2026-11-10): body part 0 (anim 0) is never drawn; the wings are the DRA3_wing mesh (`DraculaWingMesh`, folded by the two sway oscillators; the grow-in mesh in S0);
# hands follow the shoulder frame (table 0x828f6184); the claw arms are 10 frame-16 beads per claw; S3 tip markers (part 15, additive); magic circles (p_com00 anim 2, additive, front);
# the death is the S12 timeline (white fade, p_x1dr00 frame 11 as a 64 x 64 cell crumble, camera shake). Frame 53 is never drawn.
# Shots (RE pass 4, built 2026-11-10 pass 4): the web + flying copies (dracula_web.gd / dracula_web_copy.gd), the charm ring of 16 hearts (dracula_charm.gd / dracula_heart.gd), the S8 ray fan
# (dracula_ray_fan.gd), Demonic Megiddo (dracula_megiddo.gd), Thor's Hammer + bolts (dracula_thor.gd), the S7 Hard six pillars, the S9 Hard row point, the S4 / S5 wing gusts (dracula_gust.gd),
# the death's camera focus (PlayerCamera.focus / release), boss music fade-out and non-boss clear at 1 s. INFERRED / unread (DRA3.md): the type-A attacker meaning (the hit flags only: elements 0..2), Thor's Hammer object (0x82568508: not drawn, no region),
# the bolt trail snapshot / pass offsets / spark. Built to RE pass 5: charm hold (possession flag + sparkle emitter), ray fan power = ATK, Megiddo dome tables, Thor bolt strips.
class_name DraculaForm3 extends EnemyBase

enum {S_START, S_IDLE, S_CLAWS, S_WEB, S_STRAFE_R, S_STRAFE_L, S_CHARM, S_MEGIDDO, S_S8, S_FIRE, S_HUNT, S_IMMUNE, S_DEATH}

const ARENA_X := 320.0
const PART_ANIMS := [10, 11, 12, 13, 14, 15, 16]   # parts 1..7 (frames 22..37)
const HOMES := [Vector2(-18, 18), Vector2(24, -20), Vector2(-24, -20)]
const REACH := 240.0
const RETURN_SPEED := 120.0
const CLAW_RANGE := 120.0

var players: Array = []
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()

var sub := 0
var t := 0.0
var tm := 0.0                  # +0xf668 timer
var phase := 0
var clock_a := 0.0
var clock_b := 0.0
var sway_on := true
var bob_phase := 0.0
var room0 := 0
var imm_a := false             # +0xf6f0
var imm_b := false             # +0xf6f1
var imm_t := 0.0               # +0xf6ec
var nd_cd := 0.0               # +0xf71c voice cooldown
var nd_ready := true
var hit_part := -1
var charm_t := 0.0
var charm_target: Node2D = null
var hunt_target: Node2D = null
var hunt_pt: Variant = null   # S10: the body point saved when a pillar is queued (+0xf6e4)
var hunt_t := 0.0
var latch := ""
var final_done := false
var fade := 0.0
var voice_t := 0.0
var counter := 0
var web: DraculaWeb = null
var charm_shot: DraculaCharm = null
var charm_sparkles: DraculaCharm.Sparkles = null
var gust_t := 0.0
var cam_mode_saved := 0
var focus_hook: Callable = Callable()      # tests: (point, mode, time)
var release_hook: Callable = Callable()    # tests: (mode, time)
var clear_hook: Callable = Callable()      # tests: replaces the stage walk of the non-boss clear
var cleared_count := 0
var tip_marker: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]   # S3 markers: fixed at the latch (tip + (0, 8))
var s3_base_up := false
var parts: Array = []
var mesh: DraculaWingMesh = null
var beads: Array = []              # [claw][i] frame-16 sprites (0x82289540)
var claw_front := [false, false, false]   # S2: the reaching claw's tip depth +20 (in front of the body)
var markers: Array = []            # part 15 (anim 0x12, additive): the S3 tip markers (0x82289680)
var markers_on := false
var sway_val := [0.0, 0.25]        # +0xf68c / +0xf698 (ctor 0x82281580: sway1 0, sway2 0.25)
var sway_clk := [0.0, 0.0]         # +0xf694 / +0xf6a0
var sway_dir := [0, 0]             # +0xf690 / +0xf69c (0 = going down)
var sway_amp := 1.0                # +0xf6a4
var circles: Array = []
var grid: DraculaCellGrid = null
var fader: ColorRect = null
var fader_layer: CanvasLayer = null
var fader_a := 0.0
var fader_rate := 0.0
var fader_target := 0.0
var death_t2 := 0.0
var shake_hook: Callable = Callable()
var wing_l: DeathPart = null
var wing_r: DeathPart = null
var hand_l: DeathPart = null
var hand_r: DeathPart = null
var claws: Array = []
var claw_home: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var claw_tip: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var claw_v: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var claw_goal: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var claw_goal_home: Array = [false, false, false]
var trail: AfterimageTrail = null
var _s8_target := Vector2.ZERO

func _init() -> void:
	art_dir = -1
	boss = true
	own_move = true

func _pivot_x() -> float:
	return 0.0

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	sf = DraculaFx.frames3()
	spr.sprite_frames = sf
	spr.material = DraculaFx.mat3()
	spr.visible = false
	var m := DraculaFx.mat3()
	mesh = DraculaWingMesh.new()   # behind every part: depth obj - 65.536 (0x828f6158), layer 3
	mesh.z_index = 0
	add_child(mesh)
	for a in PART_ANIMS:   # parts 1..7 (part 0 = the whole silhouette, never shown: Init 0x82282c18)
		var p := DeathPart.make(sf, m, 1.0, 1)
		add_child(p)
		p.visible = true
		p.play_anim(a, true, true)
		parts.append(p)
	wing_l = _mk(m, 2)
	wing_r = _mk(m, 2)
	wing_r.mirror = true
	wing_l.extra = Vector2(-60, 15)
	wing_r.extra = Vector2(60, 15)
	hand_l = _mk(m, 4)
	hand_r = _mk(m, 4)
	hand_r.mirror = true
	hand_l.extra = Vector2(-85, 0)
	hand_r.extra = Vector2(85, 0)
	hand_l.play_anim(3, true, true)
	hand_r.play_anim(3, true, true)
	wing_l.play_anim(6, false, true)
	wing_r.play_anim(6, false, true)
	for k in 3:
		var c := _mk(m, 3)
		c.play_anim(7, true, true)
		claws.append(c)
		var row := []
		for i in 10:
			var b := DeathPart.make(sf, m, 1.0, 3)
			add_child(b)
			b.show_frame(16)
			row.append(b)
		beads.append(row)
	var am := OpdLoader.make_material(DraculaFx.DIR3, OpdLoader.BLEND_ADD)   # part 15 / 16: sprite blend 1 = additive
	for k in 3:
		var mk := DeathPart.make(sf, am, 1.0, 6)
		add_child(mk)
		markers.append(mk)
	trail = AfterimageTrail.new()
	trail.z_index = -1
	add_child(trail)
	trail.setup(sf, 10, m)
	modulate.a = 1.0
	visible = false

func _mk(m: Material, z: int) -> DeathPart:
	var p := DeathPart.make(sf, m, 1.0, z)
	add_child(p)
	p.visible = true
	return p

func _se(id: int) -> void:
	SePlayer.play(id, position)

func _cue(c: String) -> void:
	SePlayer.play_cue(c, position)

func _plist() -> Array:
	var out := []
	for p in (players if not players.is_empty() else ([target] if target != null else [])):
		if is_instance_valid(p):
			out.append(p)
	return out

func _tpt() -> Vector2:
	if target != null and is_instance_valid(target):
		return _pt_of(target)
	return position

func _room(p: Vector2) -> int:
	return int(room_at.call(p)) if room_at.is_valid() else 0

func _in_room(p: Vector2) -> bool:
	return not room_at.is_valid() or _room(p) == room0

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and bool(is_solid.call(p))

func _init_state() -> void:   # 0x82282c18
	state = S_START
	room0 = _room(position)
	_home_all()

func _home_all() -> void:
	for k in 3:
		claw_home[k] = position + HOMES[k]
		claw_tip[k] = claw_home[k]

func activate() -> void:   # 0x82282660 start: shown, active
	active = true
	visible = true

func start_from(pos: Vector2, _face: int) -> void:
	position = pos
	visible = true
	modulate.a = 1.0
	fade = 0.0
	room0 = _room(position)
	state = S_START
	sub = 0
	t = 0.0
	_home_all()

func _to(s: int) -> void:   # 0x82281d60
	state = s
	sub = 0
	t = 0.0
	tm = 0.0
	gust_t = 0.0

# ---- walls / rooms
func _wall_dist(from: Vector2, s: float) -> float:   # 0x82285360: tile ray 2048 px (mode 3) from the int point; room to the wall's face, 2048 = no wall
	if hit == null:
		return 2048.0
	var o := Vector2(int(from.x), int(from.y))
	var h := hit.ray_cast(o, o + Vector2(s * 2048.0, 0), 3, true)
	if h == Vector2.INF:
		return 2048.0
	var edge := hit.edge_r(int(h.x), int(h.y), true) if s > 0.0 else hit.edge_l(int(h.x), int(h.y), true)
	return (Vector2(h.x + edge, h.y) - from).length()

# ---- decision 0x8228c1d8
func _held() -> bool:
	return charm_t > 0.0

func _woman() -> Node2D:   # 0x8228cef8: a living female character in the room who is not held (vt+0x248 = CharacterDef.slide_se2)
	for p in _plist():
		if bool(p.get("dead")) or p == charm_target and _held() or p.get("possessed_by") != null or SkeletonForm.is_skeleton(p):
			continue
		if "def" in p and p.def != null and bool(p.def.slide_se2) and _in_room(_pt_of(p)):
			return p
	return null

func _immune() -> bool:
	return imm_a or imm_b

func _strafe() -> int:
	var dr := _wall_dist(position + Vector2(0, -64), 1.0)
	var dl := _wall_dist(position + Vector2(0, -64), -1.0)
	return S_STRAFE_R if dl <= dr else S_STRAFE_L   # a tie goes right (exe)

func decide() -> int:
	var r := rng.randi() % 10
	var f := float(rng.randi() % 11) * 0.1
	if not _immune() and hp < max_hp * 0.5 and r < 3:
		return S_IMMUNE
	if _held():
		return S_FIRE if r < 5 else (S_MEGIDDO if r >= 8 else S_S8)   # 0x8228c27c: < 5 li r4,9; 0x8228c29c branches to li r4,7 when r is not below 8, else li r4,8
	if r < 2:
		if position.y <= _tpt().y:
			return _strafe()
		return S_CLAWS if rng.randi() % 10 < 5 else S_WEB
	if r == 2:
		return S_HUNT
	if r == 3:
		return S_FIRE
	if r == 4:
		if not _immune():
			return S_IMMUNE
		return S_FIRE if f < 0.25 else (S_MEGIDDO if f < 0.5 else (S_S8 if f < 0.75 else S_WEB))
	if r == 5:
		return S_MEGIDDO if f < 0.5 else S_S8
	if r == 6:
		if _woman() != null and f < 0.5:
			return S_CHARM
		return S_MEGIDDO if (float(rng.randi() % 11) * 0.1) < 0.5 else S_S8
	if _woman() != null and f < 0.5:
		return S_CHARM
	return S_WEB

func _picker(dt: float) -> void:   # 0x82285360
	match phase:
		0:
			clock_a += dt
			clock_b += dt
			if clock_a > 1.0:
				clock_a = 0.0
				phase = 1
			if clock_b > 2.0:
				phase = 2
		1:
			clock_b += dt
			if target == null or not is_instance_valid(target):
				phase = 0
			elif absf(position.x - ARENA_X) > 64.0:
				phase = 0
				clock_b = 0.0
				_to(_strafe())
			elif (_tpt() - position).length() >= 128.0:
				phase = 0
			else:
				phase = 2
		2:
			_to(decide())
			phase = 0
			clock_b = 0.0

# ---- claws 0x82288c18 / 0x82289020
func _claw_aim(k: int, tgt: Vector2, spd: float) -> void:
	var d: Vector2 = tgt - claw_home[k]
	var dir: Vector2 = d.normalized() if d.length() > 0.001 else Vector2.ZERO
	claw_goal[k] = tgt if d.length() <= CLAW_RANGE else claw_home[k] + dir * CLAW_RANGE
	claw_goal_home[k] = false
	claw_v[k] = dir * spd

func _claw_return(k: int, spd: float) -> void:
	var d: Vector2 = claw_home[k] - claw_tip[k]
	claw_goal[k] = claw_home[k]
	claw_goal_home[k] = true
	claw_v[k] = (d.normalized() * spd) if d.length() > 4.0 else Vector2.ZERO

func _claw_arrived(k: int) -> bool:
	return claw_v[k] == Vector2.ZERO

func _claw_move(dt: float) -> void:
	for k in 3:
		if claw_goal_home[k]:
			var d: Vector2 = claw_home[k] - claw_tip[k]
			if d.length() > 4.0 and claw_v[k] != Vector2.ZERO:
				claw_v[k] = d.normalized() * claw_v[k].length()
		if claw_v[k] != Vector2.ZERO:
			claw_tip[k] += claw_v[k] * dt
			if claw_tip[k].distance_to(claw_goal[k]) < 4.0:
				claw_tip[k] = claw_goal[k]
				claw_v[k] = Vector2.ZERO
			elif not claw_goal_home[k] and claw_tip[k].distance_to(claw_home[k]) > CLAW_RANGE:
				claw_v[k] = Vector2.ZERO
		var c: DeathPart = claws[k]
		c.extra = claw_tip[k] - position
		c.place()

func _claws_home() -> bool:
	for k in 3:
		if claw_tip[k].distance_to(claw_home[k]) > 4.0:
			return false
	return true

func _claw_anim(k: int, n: int, start := 0.0) -> void:   # f1 of 0x8225cec0 = the start time (+0x6c -> clock +0x68, 0x823d1f10), not a speed
	var c: DeathPart = claws[k]
	c.play_anim(n, n == 7, true)
	var tk := start * 59.94
	var fr := 0
	while fr < sf.get_frame_count(c.animation) - 1 and tk >= sf.get_frame_duration(c.animation, fr):
		tk -= sf.get_frame_duration(c.animation, fr)
		fr += 1
	c.set_frame_and_progress(fr, tk / maxf(sf.get_frame_duration(c.animation, fr), 1.0))
	c.place()

# ---- wings / hands
func _open() -> void:
	wing_l.play_anim(5, false, true)
	wing_r.play_anim(5, false, true)
	hand_l.play_anim(4, false, true)
	hand_r.play_anim(4, false, true)

func _close() -> void:
	wing_l.play_anim(6, false, true)
	wing_r.play_anim(6, false, true)
	hand_l.play_anim(3, false, true)
	hand_r.play_anim(3, false, true)

func _wings_done() -> bool:
	return not wing_l.busy and not wing_r.busy

func _closed() -> bool:   # the state ends 0x82286f48 / 0x82287020 / 0x822873d0 / 0x82287ac0: wings and hands
	return _wings_done() and not hand_l.busy and not hand_r.busy

func _think(dt: float) -> void:
	nd_cd = maxf(nd_cd - dt, 0.0)
	_tick_charm(dt)
	if imm_t > 0.0:
		imm_t -= dt
		if imm_t <= 0.0:
			imm_a = false
			imm_b = false
			trail.stop()
	_aux()   # PS3-DRA3-2: a flag queued by the state writers is consumed on the NEXT update (consumer before the dispatch)
	match state:
		S_START: _s_start(dt)
		S_IDLE:
			tm = maxf(tm - dt, 0.0)
			_picker(dt)
		S_CLAWS: _s_claws(dt)
		S_WEB: _s_web(dt)
		S_STRAFE_R, S_STRAFE_L: _s_strafe(dt)
		S_CHARM: _s_charm(dt)
		S_MEGIDDO: _s_megiddo(dt)
		S_S8: _s_s8(dt)
		S_FIRE: _s_fire(dt)
		S_HUNT: _s_hunt(dt)
		S_IMMUNE: _s_immune(dt)
		S_DEATH: _s_death(dt)
	if state != S_DEATH:
		position += vel * dt
	if sway_on and state != S_DEATH:   # bob 0x82288df8
		bob_phase = fposmod(bob_phase + 4.0 * dt, TAU)
		position.y += -0.25 * sin(bob_phase) * dt * 60.0
	if state != S_CLAWS and state != S_WEB:
		for k in 3:
			claw_home[k] = position + HOMES[k]
			if claw_v[k] == Vector2.ZERO and state != S_DEATH and not claw_goal_home[k]:
				pass
	if _claws_idle():
		for k in 3:
			claw_tip[k] = claw_home[k]
	_claw_move(dt)
	_sway_tick(dt)
	_hands_from_wings()
	for p in parts:
		(p as DeathPart).extra = Vector2.ZERO
		p.place()
	for w in [wing_l, wing_r, hand_l, hand_r]:
		w.place()
	_update_links()
	_update_mesh()
	if imm_t > 0.0:
		trail.record(global_position, false, 0.0)

func _claws_idle() -> bool:
	if state == S_CLAWS or state == S_WEB or state == S_DEATH:
		return false
	if state == S_FIRE and sub >= 1:
		return false
	for k in 3:
		if claw_v[k] != Vector2.ZERO:
			return false
		if claw_goal_home[k] and claw_tip[k].distance_to(claw_home[k]) > 4.0:
			return false
	return true

# ---- sway oscillators (Think tail): down by amp x 0.68 x sin^2(t + pi/2) dt to -0.25, then up by amp x 1.5 x sin(t + pi/2) dt to 0.25, the clock reset at each turn.
# Start state (ctor 0x82281580, pass 4): sway1 = 0, sway2 = 0.25, clocks 0, direction bytes 0 (going down), amp 1.0.
func _sway_tick(dt: float) -> void:
	for i in 2:
		sway_clk[i] += dt
		var ph := sin(sway_clk[i] + PI * 0.5)
		if sway_dir[i] == 0:
			sway_val[i] -= sway_amp * 0.68 * ph * ph * dt
			if sway_val[i] <= -0.25:
				sway_val[i] = -0.25
				sway_dir[i] = 1
				sway_clk[i] = 0.0
		else:
			sway_val[i] += sway_amp * 1.5 * ph * dt
			if sway_val[i] >= 0.25:
				sway_val[i] = 0.25
				sway_dir[i] = 0
				sway_clk[i] = 0.0

const HAND_FRAME := {11: Vector2(85, 0), 12: Vector2(75, 20), 13: Vector2(60, 27), 14: Vector2(30, 20), 15: Vector2(15, 5)}   # table 0x828f6184

func _frame_id(p: DeathPart) -> int:
	var st: Array = sf.get_meta("steps").get(p.animation, [])
	return int(st[p.frame]) if p.frame < st.size() else -1

## 0x82289250: the hand (13 / 14) takes its offset from the current frame of the wing part (8 / 9); hand 13 (left) uses -x.
func _hands_from_wings() -> void:
	for pr in [[wing_l, hand_l, -1.0], [wing_r, hand_r, 1.0]]:
		var f := _frame_id(pr[0])
		if HAND_FRAME.has(f):
			var o: Vector2 = HAND_FRAME[f]
			(pr[1] as DeathPart).extra = Vector2(pr[2] * o.x, o.y)

## 0x82289398 / 0x82289540 / 0x82289680: the claw arm = 10 frame-16 beads from the home to the tip (home + dir x |d| x 0.1 i, i = 0..9), hidden when tip = home; the S3 tip markers.
func _update_links() -> void:
	for k in 3:
		var a: Vector2 = claw_home[k]
		var d: Vector2 = claw_tip[k] - a
		var show := d.length() > 0.01 and state != S_DEATH
		for i in 10:
			var b: DeathPart = beads[k][i]
			b.visible = show
			if show:
				b.extra = a + d * (0.1 * float(i)) - position
				b.z_index = (5 if i >= 1 else 3) if claw_front[k] else 3   # S2: tip depth +20 puts the arm (beads 1..9) and the claw in front of the body
				b.place()
		var c: DeathPart = claws[k]
		c.z_index = 5 if claw_front[k] else 3
	for k in 3:
		var mk: DeathPart = markers[k]
		var on := markers_on and state != S_DEATH
		if on and not mk.visible:
			mk.play_anim(0x12, true, true)
		mk.visible = on
		if on:
			mk.extra = tip_marker[k] - position   # fixed at the latch (tip + (0, 8)), not following (0x82285ed8)
			mk.place()

func _update_mesh() -> void:
	mesh.visible = state != S_DEATH or sub < 3
	mesh.growing = state == S_START
	mesh.sway1 = sway_val[0]
	mesh.sway2 = sway_val[1]
	mesh.queue_redraw()

# ---- magic circle 0x8228d3d0(speed, DRA3, point, -, kind, &colour) (RE pass 7 C, 8 call sites; CONFIRMED): a p_com00 effect (anim 2 at `speed`, corrected 2026-12-11: `+0x66` = 2, the 5 is the layer, layer 5 front, additive), always at P (`addi r4, r31, 0x58`
# at every site); `kind` = the p_com00 palette row of anim 2 (sprite +0x54; kind 0 = the plain palette), the colour word is RGBA (low byte alpha). No box. Call table: S6 charm start kind 0 colour
# 0xff00ffff = magenta (R 255, B 255), S7 Megiddo 4, S8 ray fan 0, S9 start 2, S9 normal latch (cast fireballs) 2, S9 Hard latch (Thor's Hammers) 0, S10 start 2 at speed 5, S10 each hunting pillar 2
# (colour white, speed 1 elsewhere); S11 makes none.
static var _circle_mats := {}

static func circle_material(kind: int) -> ShaderMaterial:   # additive com00; kind != 0 shifts every texel's palette row (shift_all, as the charm sparkles)
	if not _circle_mats.has(kind):
		var m := OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)
		if m != null and kind != 0:
			m.set_shader_parameter("shift_all", true)
			m.set_shader_parameter("palette_offset", kind)
		_circle_mats[kind] = m
	return _circle_mats[kind]

func _circle(speed := 1.0, colour := Color.WHITE, kind := 0) -> void:
	var par := get_parent()
	if par == null:
		return
	var fx := FxSprite.spawn(par, 2, position)   # 0x8228d3d0: +0x66 = 2 (the vt+0x38(5) is the render layer)
	if fx == null:
		return
	var cm := circle_material(kind)
	if cm != null:
		fx.material = cm
	fx.z_index = DrawOrder.FRONT
	fx.speed_scale = speed
	fx.modulate = colour
	fx.set_meta("kind", kind)
	circles = circles.filter(func(c): return is_instance_valid(c))
	circles.append(fx)

static var _gust_mat: ShaderMaterial = null   # S4 / S5 strafe gust material (shared; used by dracula_form3_states.gd)
var _st := DraculaForm3States.new(self)   # M10 P4: dracula_form3_states.gd
func _on_grab(p: Node2D) -> void:
	_st._on_grab(p)
func _release_charm() -> void:
	_st._release_charm()
func _s_charm(dt: float) -> void:
	_st._s_charm(dt)
func _s_claws(dt: float) -> void:
	_st._s_claws(dt)
func _s_fire(dt: float) -> void:
	_st._s_fire(dt)
func _s_hunt(dt: float) -> void:
	_st._s_hunt(dt)
func _s_immune(_dt: float) -> void:
	_st._s_immune(_dt)
func _s_megiddo(dt: float) -> void:
	_st._s_megiddo(dt)
func _s_s8(dt: float) -> void:
	_st._s_s8(dt)
func _s_start(dt: float) -> void:
	_st._s_start(dt)
func _s_strafe(dt: float) -> void:
	_st._s_strafe(dt)
func _s_web(dt: float) -> void:
	_st._s_web(dt)
func _tick_charm(dt: float) -> void:
	_st._tick_charm(dt)

# ---- hits: hand regions and immunity nullify the damage (vt+0x30 0x82285038)
## Snapshot the animated parts used by _regions and reconstruct the thirty
## arm beads locally. Copy mutable arrays for the session's delta cache.
func net_pose() -> Array:
	# These parts all use numbered aNNN animations. Pack the three integers
	# per part together to keep the 30 Hz update below a single datagram.
	var frames := PackedInt32Array()
	var offsets := PackedVector2Array()
	for p: DeathPart in parts + [wing_l, wing_r, hand_l, hand_r] + claws:
		frames.append(String(p.animation).substr(1).to_int())
		frames.append(p.frame)
		frames.append(int(p.visible))
		offsets.append(p.extra)
	return [[frames, offsets], claw_home.duplicate(), claw_front.duplicate(), markers_on,
		tip_marker.duplicate(), sway_val.duplicate(), sub]

func net_apply_pose(a: Array) -> void:
	var nodes: Array = parts + [wing_l, wing_r, hand_l, hand_r] + claws
	var frames: PackedInt32Array = a[0][0]
	var offsets: PackedVector2Array = a[0][1]
	for i in nodes.size():
		var p: DeathPart = nodes[i]
		p.animation = "a%03d" % frames[3 * i]
		p.pause()
		p.frame = frames[3 * i + 1]
		p.extra = offsets[i]
		p.visible = bool(frames[3 * i + 2])
		p.place()
	claw_home = a[1]
	claw_front = a[2]
	markers_on = bool(a[3])
	tip_marker = a[4]
	sway_val = a[5]
	sub = int(a[6])
	for k in 3:
		claw_tip[k] = position + claws[k].extra
	_update_links()
	_update_mesh()

func _regions() -> Array:   # [{rect, kind}] kind 0 = 0x40000009, 1 = part 1 (0x40000008, no contact), 2 = hand (0x40000019)
	var out := []
	var m := false
	var p1: DeathPart = parts[0]
	for b in HitCheck.frame_boxes(sf, p1.animation, p1.frame):
		out.append({"rect": SpriteFlip.box(b, position + p1.extra, m), "kind": 1})
	for h in [hand_l, hand_r]:
		var hp_: DeathPart = h
		for b in HitCheck.frame_boxes(sf, hp_.animation, hp_.frame):
			out.append({"rect": SpriteFlip.box(b, position + hp_.extra, hp_.mirror), "kind": 2})
	for k in 3:
		var c: DeathPart = claws[k]
		for b in HitCheck.frame_boxes(sf, c.animation, c.frame):
			out.append({"rect": SpriteFlip.box(b, position + c.extra, false), "kind": 0})
	return out

func _active_ok() -> bool:
	return active and visible and modulate.a >= 0.99 and state != S_DEATH

func hurt_shapes() -> Array:
	var out := []
	if not _active_ok():
		return out
	for r in _regions():
		out.append(r.rect)
	return out

func hurt_boxes() -> Array:
	return hurt_shapes()

func contact_shapes() -> Array:
	var out := []
	if not _active_ok():
		return out
	for r in _regions():
		if r.kind != 1:
			out.append(r.rect)
	return out

func contact_boxes() -> Array:
	return contact_shapes()

func hittable() -> bool:
	return state != S_DEATH and hp > 0.0

## Type A attacker (0x82285038, pass 4) = a PHYSICAL attack: the character's own weapon, or a player shot, whose region carries element 0..2 (flags 0x20 / 0x40 / 0x80 = slash / strike / pierce,
## COMBAT.md "Elements"). The Godot hit carries only the element bits, so a character's own swing without them reads as non-physical (gap, DRA3.md).
func _type_a(flags: int) -> bool:
	return (flags & 0xe0) != 0

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var kinds := _regions()
	var nullify := false
	if hit_part >= 0 and hit_part < kinds.size() and kinds[hit_part].kind == 2:
		nullify = true
	hit_part = -1
	if state == S_IMMUNE or imm_t > 0.0:
		if (imm_a and _type_a(flags)) or (imm_b and not _type_a(flags)):
			nullify = true
	if nullify:
		if nd_cd <= 0.0:
			nd_cd = 10.0
			_cue("VX_DRA_NODAMAGE")
		_armor_feedback(_refused_hit_point())
		return 0.0
	return super.receive_hit(power, flags, dragon_helm, berserker)

func _on_death() -> void:   # 0x82285218
	_release_charm()
	vel = Vector2.ZERO
	sway_on = false
	state = S_DEATH
	sub = 0
	t = 0.0
	latch = ""
	if web != null and is_instance_valid(web):
		web.end()
	web = null
	trail.stop()
	imm_t = 0.0

var _dth := DraculaForm3Death.new(self)   # M10 P4: dracula_form3_death.gd
func _clear_non_boss() -> void:
	_dth._clear_non_boss()
func _fade_step(dt: float) -> void:
	_dth._fade_step(dt)
func _s_death(dt: float) -> void:
	_dth._s_death(dt)

var death_face := false
var killer_cue := 0    # S12 sub 0: the victory voice variant played (0x10 FINISH1 / 0x11 FINISH2)

var shake_stopped := false
var zone_clear_hook: Callable = Callable()   # tests: replaces StageObjects.clear_zones()
signal boss_music_stop
var removable := false

var _aux_h := DraculaForm3Aux.new(self)   # M10 P4: dracula_form3_aux.gd
func _aux() -> void:
	_aux_h._aux()
func _floor_below(p: Vector2) -> Variant:
	return _aux_h._floor_below(p)
func _local_female() -> bool:
	return _aux_h._local_female()
func _spawn(n: Node) -> void:
	_aux_h._spawn(n)
func union_power(p: float) -> float:
	return _aux_h.union_power(p)

func _exit_tree() -> void:
	removed = true
	_release_charm()
	for n in [web, charm_shot] + circles:
		if n != null and is_instance_valid(n):
			n.queue_free()

# EnemyAimPoint (AIM-4): P (frame 0 of P_DRA3 has no box).
func aim_point() -> Vector2:
	return position
