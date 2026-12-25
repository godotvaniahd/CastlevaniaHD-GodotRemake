# Headless test: godot --headless --path godot --script res://tests/enemies/asyu_exe_test.gd   (docs/enemies/asyu.md, roadmap M7)
# Exe values of Astarte (asyu): DLC EnemyParam row (HP 3000, ATK 70, DEF 20), wait -> idle -> 1 s delay -> intro 1.05 s -> hub, picker shares (30 % charm,
# never twice in a row), the leap (150 px back, apex 96 px, triangle bolts), swing B (sweep box + 5 whirl pieces one per 0.1 s), the charm (7 + 3 hearts,
# Hard 13 + 7; a caught player's input is replaced and freed after 15 + 5.96 s; a Charlotte-type player is immune), boxes (box 0 hurt + contact,
# box 1 contact only), death chain (0.33 + 1.05 + 5.5 + 1.0 + 1.7 + 3.0 s) and the effects free themselves with the owner.
# Stage C (docs/enemies/asyu.md): cape layer passes (layer 0 behind, layer 1 in front; whole cape behind in swing B 3 / 4), heart grow + 80 px burst +
# pause + fly back + burst past the wave x (no end on a catch), the charm effect on the caught player, death wipe / statue reveal, strips landing on B
# after 1 s, the wall break into frame 2's 34 cells with chips, release table 0x821dd7a8.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const DIR := "res://assets/enemies/boss_asyu"
const STUB := """extends Node2D
var dead := false
var possessed_by = null
var held_by = null
var forced_dir := 0
var def = null
signal sound_made(cue, pos)
var cues: Array = []
func _ready() -> void: sound_made.connect(func(c, _p): cues.append(c))
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""
const DEFSRC := """extends RefCounted
var slide_se2 := false
var key := "Soma"
"""

func _stub(pos: Vector2, female := false) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	var gd := GDScript.new()
	gd.source_code = DEFSRC
	gd.reload()
	p.def = gd.new()
	p.def.slide_se2 = female
	root.add_child(p)
	return p

func _make(target: Node2D, hard := false) -> EnemyAsyu:
	var m := EnemyAsyu.new()
	m.position = Vector2(500, 303)
	m.facing = 1
	root.add_child(m)
	m.hit = TestHarness.flat_floor(304, 400)
	m.is_solid = m.hit.point
	m.players = [target]
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target, hard)
	m._ensure_init()
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _kids(cls) -> Array:
	return root.get_children().filter(func(c): return is_instance_of(c, cls))

func _charms(m: EnemyAsyu, n: int) -> int:
	var c := 0
	for i in n:
		m.last_move = 0
		m._pick()
		if m.last_move == 6: c += 1
		m.next_state = -1; m.after_walk = -1; m.after_turn = -1
	return c

# PS3-asyu-1..3: the charm only against a male in her room, the finish voice, the held-player voices and the skeleton / dead preconditions (no frames awaited)
func _ps3_voices() -> void:
	var male := _stub(Vector2(535, 304))
	var fem := _stub(Vector2(535, 304), true)
	var m := _make(fem)
	m.players = [fem]
	m.rng.seed = 11
	th.check("PS3-asyu-1: a female alone: 1000 picks never give the charm", _charms(m, 1000) == 0)
	m.room_at = func(pt: Vector2) -> int: return 0 if pt.x < 1000.0 else 1
	male.position = Vector2(2000, 304)
	m.players = [male]
	th.check("PS3-asyu-1: a male in another room: never", _charms(m, 1000) == 0)
	male.position = Vector2(535, 304)
	var c := _charms(m, 1000)
	th.check("PS3-asyu-1: a male in her room: about 30 %", c > 230 and c < 370, str(c))
	m.players = [fem, male]
	m.tgt = fem
	male.position = Vector2(100, 304)   # behind her (facing right)
	m.last_move = 0
	m.rng.seed = 5
	var turned := false
	for i in 200:
		m.last_move = 0
		m._pick()
		if m.last_move == 6 and m.next_state == EnemyAsyu.S_TURN: turned = true
	th.check("PS3-asyu-1: the charm's turn test follows the male, not the target", turned)
	m.room_at = Callable()
	# finish voice at the death
	var killer := _stub(Vector2(900, 304))
	var dm := _make(killer)
	dm._go(EnemyAsyu.S_D0)
	dm._s_death(DT)
	dm._s_death(DT)
	th.check("PS3-asyu-2: the death entry plays FINISH1 / FINISH2 once", killer.cues.size() == 1 and killer.cues[0] in ["VX_SOM_FINISH1", "VX_SOM_FINISH2"], str(killer.cues))
	# held-player preconditions and releases
	var hm := _make(male)
	hm.players = [male]
	var skl := _stub(Vector2(520, 304))
	skl.set_meta("skeleton", true)
	th.check("PS3-asyu-3: a skeleton is never caught", not hm.catchable(skl) and hm.catchable(male))
	hm.catch_player(male)
	male.dead = true
	hm._held_update(DT)
	th.check("PS3-asyu-3: a held player who dies is released with voice 0x5f", hm.held.is_empty() and male.cues == ["VX_SOM_TEMP_01", "VX_SOM_TEMP_02"], str(male.cues))
	male.dead = false
	hm.catch_player(male)
	male.set_meta("skeleton", true)
	hm._held_update(DT)
	th.check("PS3-asyu-3: a held player who becomes a skeleton is released with voice 0x5f", hm.held.is_empty() and male.cues.size() == 4 and male.cues[3] == "VX_SOM_TEMP_02", str(male.cues))
	male.remove_meta("skeleton")
	# Charlotte's reaction: 0x46 with one held player, 0x47 with more, none for a skeleton / without a held player
	var ch := _stub(Vector2(560, 304), true)
	ch.def.key = "Charlotte"
	hm.players = [ch, male]
	hm.charlotte_voice()
	th.check("PS3-asyu-3: no held player: Charlotte says nothing", ch.cues.is_empty())
	hm.catch_player(male)
	hm.charlotte_voice()
	th.check("PS3-asyu-3: one held player: Charlotte says 0x46 (VX_CHA_ETC1)", ch.cues == ["VX_CHA_ETC1"], str(ch.cues))
	var male2 := _stub(Vector2(540, 304))
	hm.catch_player(male2)
	hm.charlotte_voice()
	th.check("PS3-asyu-3: two held players: 0x47 (VX_CHA_ETC2), once per call", ch.cues == ["VX_CHA_ETC1", "VX_CHA_ETC2"], str(ch.cues))
	ch.set_meta("skeleton", true)
	hm.charlotte_voice()
	th.check("PS3-asyu-3: a skeleton Charlotte stays silent", ch.cues.size() == 2)
	for n in [male, fem, killer, skl, ch, male2, m, dm, hm]:
		n.queue_free()

func _init() -> void:
	SePlayer.enabled = false
	var p := _stub(Vector2(900, 304))
	var m := _make(p)
	await _frames(2)
	for cue in ["SE_BS_ASH_AIR_AGE", "SE_BS_ASH_JUMP", "SE_BS_ASH_CHAKUTI", "SE_BS_ASH_SODE_FURI", "SE_BS_ASH_AIR_FURI", "SE_BS_ASH_OUT", "SE_GM_KABE_KOWARERU"]:
		th.check("cue %s has a sound" % cue, SePlayer.stream(cue) != null)
	for cue in ["VX_ASH_DAM", "VX_ASH_WAZA_D", "VX_ASH_TEMP", "VX_ASH_WARAI", "VX_ASH_ATK1", "VX_ASH_ATK2", "VX_ASH_OUT"]:
		th.check("cue %s has a sound" % cue, SePlayer.stream(cue) != null)
	th.check("hp 3000 / atk 70 / def 20 (boss, solo)", m.max_hp >= 3000.0 and absf(m.atk - 70.0) < 1.0 and absf(m.def - 20.0) < 1.0, str(m.max_hp, " ", m.atk, " ", m.def))
	th.check("waits until a player is near", m.state == EnemyAsyu.S_WAIT)
	th.check("base terrain keeps her on the floor row (probes registered, within 2 px of 304)", m.exe_terrain.registered and absf(m.position.y - 304.0) < 2.0, str(m.position))
	# vt+0x30 0x82261958: a hit counts only from a player in her room (room at her (x, y - 16)); rooms here: x < 700 = 1, else 2
	m.room_at = func(q: Vector2) -> int: return 1 if q.x < 700.0 else 2
	th.check("hit filter: a player in another room cannot hit her", not m.hittable_by(p))
	p.position = Vector2(650, 304)
	th.check("hit filter: a player in her room can", m.hittable_by(p))
	m.room_at = Callable()
	p.position = Vector2(900, 304)
	# wait -> idle -> delay 1 s -> intro 1.05 s -> hub
	p.position = Vector2(600, 304)
	th.check("idle once a player is near", await _until(func(): return m.state == EnemyAsyu.S_IDLE0, 10))
	th.check("intro follows a 1 s delay", await _until(func(): return m.state == EnemyAsyu.S_INTRO, 100))
	th.check("hub after 1.05 s of intro", await _until(func(): return m.state == EnemyAsyu.S_HUB or m.state == EnemyAsyu.S_DELAY, 90))
	# boxes
	m.pair(10, true)
	await _frames(2)
	th.check("wait pose: one box 12 x 56 = hurt + contact", m.hurt_boxes().size() == 1 and m.contact_boxes().size() == 1 and m.hurt_boxes()[0].size == Vector2(12, 56), str(m.hurt_boxes()))
	m.pair(50, false)
	await _frames(2)
	th.check("swing frame: 2 boxes, box 0 hurt, both contact", m.hurt_boxes().size() == 1 and m.contact_boxes().size() == 2, str(m.contact_boxes()))
	# cape layer passes (C1)
	m.pair(12, true)
	m.spr2.pause()
	m.spr2.frame = 4   # frame 67 "walk  mant": cells of layer 0 and 1 (63..66 have layer 0 only)
	m._place_cape()
	th.check("walk: cape layer 0 behind (z -1) and layer 1 in front (z +1), the whole-frame cape hidden",
		m.cape0.visible and m.cape1.visible and m.cape0.texture != null and m.cape1.texture != null and m.cape0.z_index == -1 and m.cape1.z_index == 1 and not m.spr2.visible,
		str(m.cape0.visible, m.cape1.visible, m.spr2.visible))
	th.check("layer images are the frame's own split (different textures)", m.cape0.texture != m.cape1.texture and m.cape0.texture.get_size() == m.cape1.texture.get_size())
	var st0: int = m.state
	m.state = EnemyAsyu.S_SWB3
	m.pair(50, false)
	m._place_cape()
	th.check("swing B 3: the whole cape behind, no layer passes", m.spr2.visible and not m.cape0.visible and not m.cape1.visible and m.spr2.z_index == -1)
	m.state = st0
	m.pair(12, true)
	m.spr2.pause()
	m.spr2.frame = 0
	m._place_cape()
	th.check("a single-layer cape frame (63, layer 0) goes behind only", m.cape0.visible and not m.cape1.visible)
	m.pair(10, true)
	th.check("wall objects in the BG layer behind the fg tiles (depth 15000 / 15000.001)", not m.wall0.z_as_relative and m.wall0.z_index > DrawOrder.STAGE_BG and m.wall0.z_index < DrawOrder.STAGE_FG and m.wall1.z_index == m.wall0.z_index + 1)
	# heart (C6): grow, 80 px burst, pause, fly toward the target, burst past the wave x
	var hh := AsyuHeart.make(Vector2(3000, 200), Vector2(-1, 0), Vector2(3020, 220), 35.0, m)
	root.add_child(hh)
	hh.release()
	th.check("heart starts at scale 0 (grows, not fades)", hh.scale.x < 0.001 and hh.state == AsyuHeart.GROW_S)
	await _frames(6)
	th.check("heart scale = 5 t while growing", absf(hh.scale.x - 5.0 * hh.t) < 0.02, str(hh.scale.x, " ", hh.t))
	await _until(func(): return hh.state != AsyuHeart.GROW_S, 30)
	th.check("burst ends 80 px out at rest", hh.position.distance_to(Vector2(2920, 200)) < 0.5 and hh.vel == Vector2.ZERO and hh.scale == Vector2.ONE, str(hh.position))
	th.check("then a 0.1 s pause", hh.state == AsyuHeart.PAUSE_S)
	await _until(func(): return hh.state == AsyuHeart.FLY, 12)
	th.check("fly heads for the target point", hh.fly_dir.x > 0.0 and absf(hh.fly_dir.angle() - (Vector2(3020, 220) - Vector2(2920, 200)).angle()) < 0.01)
	var last := hh.position
	var hit_dead := false
	for i in 120:
		await physics_frame
		if not is_instance_valid(hh) or hh.dead:
			hit_dead = true
			break
		last = hh.position
	th.check("heart bursts once it passes the wave x moving outward (no 3 s life)", hit_dead and last.x > 2995.0 and last.x < 3015.0, str(last))
	th.check("burst = 5 kirakira sparkles", root.get_children().filter(func(c): return c is FxSprite and absf(c.life - 0.5) < 0.001).size() == 5)
	# PS3-asyu-4: owner gone in ANY state forces the end burst (5 sparkles + removal), also grow / pause / wait
	for st in [AsyuHeart.WAIT, AsyuHeart.GROW_S, AsyuHeart.PAUSE_S]:
		var ho := AsyuHeart.make(Vector2(3000, 300), Vector2(-1, 0), Vector2(3020, 320), 35.0, m)
		root.add_child(ho)
		ho.state = st
		var sp0 := root.get_children().filter(func(c): return c is FxSprite and absf(c.life - 0.5) < 0.001).size()
		var saved_removed: bool = m.removed
		m.removed = true
		ho.step(0.016)
		m.removed = saved_removed
		var sp1 := root.get_children().filter(func(c): return c is FxSprite and absf(c.life - 0.5) < 0.001).size()
		th.check("PS3-asyu-4: owner gone in state %d: heart ends with 5 sparkles" % st, ho.dead and sp1 - sp0 == 5, "%s %d" % [ho.dead, sp1 - sp0])
		ho.queue_free()
	var hw := AsyuHeart.make(Vector2(3000, 200), Vector2(1, 0), Vector2(2950, 220), 35.0, m)
	root.add_child(hw)
	hw.state = AsyuHeart.FLY
	hw.position = Vector2(3064, 215)
	hw.fly_dir = Vector2(-1, 0)
	var catcher := _stub(Vector2(3060, 230))
	m.players = [p, catcher]
	await _frames(4)
	th.check("a heart that catches a player keeps flying", catcher.possessed_by == m and not hw.dead and hw.state == AsyuHeart.FLY)
	th.check("PS3-asyu-3: the catch plays voice 0x5e (VX_SOM_TEMP_01) on the held player", catcher.cues == ["VX_SOM_TEMP_01"], str(catcher.cues))
	var charm_fx := root.get_children().filter(func(c): return c is AsyuCharm and c.player == catcher)
	th.check("the caught player gets the charm effect (anim 3 heart at the point + (0, -32))", charm_fx.size() == 1 and charm_fx[0].global_position.distance_to(catcher.position + Vector2(0, -32)) < 0.5 and absf(charm_fx[0].life - (m.hold_s + 5.96)) < 0.01)
	hw.queue_free()   # the heart would catch the player again
	await _frames(1)
	m.release_all()
	await _frames(2)
	th.check("the charm effect is freed when the hold ends", root.get_children().filter(func(c): return c is AsyuCharm and is_instance_valid(c) and not c.is_queued_for_deletion()).is_empty())
	m.players = [p]
	catcher.queue_free()
	# picker: 30 % charm, never twice in a row, queue semantics
	var charm := 0
	var n := 2000
	m.rng.seed = 7
	for i in n:
		m.last_move = 0
		m._pick()
		if m.last_move == 6: charm += 1
		m.next_state = -1; m.after_walk = -1; m.after_turn = -1
	th.check("charm share about 30 %", charm > n * 0.25 and charm < n * 0.35, str(charm))
	var any6 := false
	for i in 200:
		m.last_move = 6
		m._pick()
		if m.last_move == 6: any6 = true
		m.next_state = -1; m.after_walk = -1; m.after_turn = -1
	th.check("never charm after charm", not any6)
	m.state = EnemyAsyu.S_HUB
	p.position = Vector2(1200, 304)
	m.tgt = p
	m.facing = 1
	m.last_move = 6
	m.rng.seed = 3
	m._pick()
	th.check("far target queues walk before the attack", m.next_state == EnemyAsyu.S_WALK and m.after_walk >= 0, str(m.next_state, " ", m.after_walk))
	m.after_walk = -1; m.after_turn = -1; m.next_state = -1
	p.position = Vector2(100, 304)
	m.last_move = 6
	m._pick()
	th.check("target behind queues the turn first", m.next_state == EnemyAsyu.S_TURN, str(m.next_state))
	# leap: 150 px back, apex 96 px, triangle bolts
	m.after_walk = -1; m.after_turn = -1; m.next_state = -1
	m.position = Vector2(500, 304)
	m.facing = 1
	m.vel = Vector2.ZERO
	m._go(EnemyAsyu.S_LEAP1)
	var top := 304.0
	var landed := false
	for i in 400:
		await physics_frame
		top = minf(top, m.position.y)
		if m.state == EnemyAsyu.S_LAND:
			landed = true
			break
	var tri: int = m.tri_count
	th.check("leap lands", landed)
	th.check("leap goes backwards, lands about 105..120 px away (vx0 x 0.44 + the reversed tail)", m.position.x < 500.0 and absf(m.position.x - 500.0) > 80.0 and absf(m.position.x - 500.0) < 140.0, str(m.position.x))
	th.check("leap apex about 96 px", absf((304.0 - top) - 96.0) < 12.0, str(304.0 - top))
	th.check("triangle bolts fired during the leap", tri >= 6, str(tri))
	th.check("triangle power = her ATK, flags 0x40000002", tri > 0 and absf(_kids(AsyuTriangle)[0].atk - m.atk) < 0.01 and _kids(AsyuTriangle)[0].flags == 0x40000002)
	for c in _kids(AsyuTriangle): c.queue_free()
	# swing B: sweep box, 5 whirl pieces released 0.1 s apart
	await _until(func(): return m.state == EnemyAsyu.S_HUB, 120)
	m.position = Vector2(500, 304)
	m.facing = 1
	m._go(EnemyAsyu.S_SWB1)
	th.check("swing B reaches the swing", await _until(func(): return m.state == EnemyAsyu.S_SWB3, 120))
	await _frames(2)
	var sweep := false
	for r in m.contact_boxes():
		if r.size == Vector2(64, 12): sweep = true
	th.check("sweep box 64 x 12 live in the swing, strong flags", sweep and m.contact_flags() == 0x40020009)
	var rel := _kids(AsyuWhirl).filter(func(c): return not c.waiting).size()
	th.check("whirl pieces wait for the spawner clock", rel <= 1, str(rel))
	await _frames(40)
	rel = _kids(AsyuWhirl).filter(func(c): return not c.waiting).size()
	th.check("all five whirl pieces released within 0.5 s", rel == 5, str(rel))
	th.check("whirl power = ATK x 1.25", absf(_kids(AsyuWhirl)[0].atk - m.atk * 1.25) < 0.01)
	th.check("whirl drawn at alpha 144 of 255 (0xffffff90, 0x82500ea8)", absf(_kids(AsyuWhirl)[0].part.spr.modulate.a - 144.0 / 255.0) < 0.001, str(_kids(AsyuWhirl)[0].part.spr.modulate.a))
	await _until(func(): return m.state == EnemyAsyu.S_HUB, 200)
	th.check("sweep box off after the swing", m.contact_flags() == 0x40000009)
	for c in _kids(AsyuWhirl): c.queue_free()
	# charm: 7 + 3 hearts, caught male (input replaced), hold 15 + 5.96 s, immune female
	m.position = Vector2(500, 304)
	m.facing = 1
	p.position = Vector2(535, 304)
	m._go(EnemyAsyu.S_CH1)
	th.check("charm kiss", await _until(func(): return m.state == EnemyAsyu.S_CH2, 150))
	await _frames(3)
	var hearts := _kids(AsyuHeart).size()
	th.check("10 hearts (7 behind + 3 in front), created at charm 1", hearts == 10, str(hearts))
	var caught := await _until(func(): return p.possessed_by == m, 240)
	th.check("a hit male is caught: input replaced", caught and p.forced_dir == 0)
	th.check("hold lasts 15 + 5.96 s", not m.held.is_empty() and absf(m.held[0].timer - 20.96) < 1.5, str(m.held.size()))
	th.check("charm 4 ends in the grab", await _until(func(): return m.state == EnemyAsyu.S_GRAB1, 400))
	th.check("grab, laugh, then one chase attack", await _until(func(): return m.state == EnemyAsyu.S_GRAB2, 120) and await _until(func(): return m.state != EnemyAsyu.S_GRAB2, 120))
	m.held[0].timer = 0.01
	await _frames(3)
	th.check("released when the timer runs out", p.possessed_by == null and m.held.is_empty())
	th.check("PS3-asyu-3: the timer release plays voice 0x5f (VX_SOM_TEMP_02) once", p.cues.count("VX_SOM_TEMP_02") == 1 and p.cues.count("VX_SOM_TEMP_01") >= 1, str(p.cues))
	_ps3_voices()
	var f := _stub(Vector2(560, 304), true)
	th.check("a Charlotte-type player cannot be caught", not m.catchable(f))
	for c in _kids(AsyuHeart): c.queue_free()
	f.queue_free()
	# Hard: 13 + 7
	var hm := _make(p, true)
	hm.position = Vector2(2000, 304)
	hm.facing = 1
	hm.wave = {"pos": hm.position, "side": 1, "at": hm.position}
	hm._wave_start()
	hearts = _kids(AsyuHeart).filter(func(c): return c.owner_boss == hm).size()
	th.check("Hard: 20 hearts (13 + 7)", hearts == 20, str(hearts))
	hm.removed = true
	await _frames(3)
	th.check("hearts free themselves when the owner is removed", _kids(AsyuHeart).filter(func(c): return c.owner_boss == hm and not c.dead).is_empty())
	hm.queue_free()
	# death chain
	m.position = Vector2(500, 304)
	m.kill()
	th.check("death starts (state D0)", m.state == EnemyAsyu.S_D0)
	var frames := 0
	var done := false
	var kira := 0
	var wipe_ok := false
	var reveal_ok := false
	var strip_ok := false
	var strip_seen := false
	var strip_track = null
	var strip_done := false
	var broke := false
	var released_order := []
	for i in 1500:
		await physics_frame
		frames += 1
		if m.state == EnemyAsyu.S_D1:
			kira = m.get_children().filter(func(c): return c is FxSprite and absf(c.life - 0.7) < 0.001).size()
		if m.state == EnemyAsyu.S_D2 and m._gb != null and absf(m.t - 1.5) < 0.01:
			var hgt := float(m._gb.texture.get_height())
			wipe_ok = absf(m._gb.region_rect.position.y - 0.5 * hgt) < 1.0 and m._gb.position.y > m._gb_pos.y
		if m.state == EnemyAsyu.S_D2 and absf(m._reveal - 1.5) < 0.01:
			reveal_ok = m.wall1.region_enabled and absf(m.wall1.region_rect.size.y - 0.5 * float(m.wall1.texture.get_height())) < 1.0
		if m.state == EnemyAsyu.S_D2 and strip_track == null and not m._strips.is_empty():
			strip_track = m._strips[0]
		if strip_track != null and not strip_seen and not strip_done:
			strip_seen = true
			var b: Vector2 = strip_track.n.get_meta("b")
			var a0: Vector2 = strip_track.n.get_meta("a")
			strip_ok = (a0 + strip_track.n.get_meta("v0") + 0.5 * strip_track.n.accel).distance_to(b) < 0.01
		if strip_track != null and strip_seen and not strip_done and not is_instance_valid(strip_track.n):
			strip_ok = strip_ok and strip_track.t >= 1.0 and strip_track.t < 1.0 + DT * 1.5
			strip_done = true
		if m.state == EnemyAsyu.S_D3 and not broke:
			broke = true
			th.check("wall break: frame 2's 34 cells + 34 chips, her point on the wall point", m._shards.size() == 34 and m._chips.size() == 34 and m.position == m._home + Vector2(0, 2), str(m._shards.size(), " ", m._chips.size()))
			th.check("wall + statue hidden at the break", not m.wall0.visible and not m.wall1.visible)
		if m.state == EnemyAsyu.S_D4:
			for k in m._shards.size():
				if m._shards[k].go and not released_order.has(k):
					released_order.append(k)
		if m.removed:
			done = true
			break
	th.check("die2: kirakira every 0.1 s (life 0.7 s)", kira >= 6 and kira <= 8, str(kira))
	th.check("body wiped from the top (t = 1.5 s: half cut away)", wipe_ok)
	th.check("statue revealed from the top (+0xf4c0 = 1.5: half shown)", reveal_ok)
	th.check("a strip lands on its end point B after 1 s (a = 2 (B - A - v0), life 1 s)", strip_done and strip_ok)
	th.check("cells released in the order of 0x821dd7a8", released_order == EnemyAsyu.RELEASE, str(released_order))
	th.check("removed after the whole chain (0.33 + 1.05 + 5.5 + 1.0 + 1.7 + 3.0 s)", done and absf(float(frames) * DT - 12.58) < 0.4, str(float(frames) * DT))
	th.finish()
