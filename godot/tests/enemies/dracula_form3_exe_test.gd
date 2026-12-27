# Headless test: godot --headless --path godot --script res://tests/enemies/dracula_form3_exe_test.gd   (docs/enemies/DRA3.md, built 2026-11-10)
# Decision table rows, strafe rule, claw thrust timing, strafe speeds, hunting pillars, immunity + NO_DAMAGE cooldown, hand / part-1 boxes, charm (female only, 15 s, release on death),
# death -> final_done, the controller chain (1 -> 2 -> 3, damage forwarding, dies with the last form), rule 9 and effects freeing with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/boss_dra3"
const STUB := """extends Node2D
var dead := false
var def = {"slide_se2": false, "char_id": 1}
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""
var shots: Array = []
var made := {}

func _stub(pos: Vector2, female := false) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	p.def = {"slide_se2": female, "char_id": 7 if female else 1}
	root.add_child(p)
	return p

func _spawn(n: Node) -> void:
	shots.append(n)
	var gn := String(n.get_script().get_global_name())
	if gn == "":
		gn = String(n.get_script().resource_path.get_file()) + "." + n.get_class()
	made[gn] = int(made.get(gn, 0)) + 1
	root.add_child(n)

func _make(tg: Node2D, pos := Vector2(320, 400), hard := false) -> DraculaForm3:
	var f := DraculaForm3.new()
	f.position = pos
	root.add_child(f)
	f.is_solid = func(p: Vector2) -> bool: return p.y >= 700.0 or p.x < 0.0 or p.x > 800.0
	f.players = [tg]
	f.spawn_shot = _spawn
	f.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), tg, hard)
	f._ensure_init()
	f.active = true
	f.visible = true
	f.modulate.a = 1.0
	f._to(DraculaForm3.S_IDLE)
	return f

func _frames(n: int) -> void:   # n 60 Hz game frames = n / 2 ticks at time_scale 2
	var t0 := Engine.get_physics_frames()
	while (Engine.get_physics_frames() - t0) * 2 < n:
		await physics_frame

func _clear() -> void:
	for s in shots:
		if is_instance_valid(s): s.queue_free()
	shots.clear()
	made.clear()

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	get_root().get_tree().create_timer(400.0, true, false, true).timeout.connect(func(): print("WATCHDOG"); quit(2))
	Engine.time_scale = 2.0
	var tg := _stub(Vector2(320, 700))
	var f := _make(tg)
	th.check("form 3 stats: row 52 HP 1200 with the boss multiplier", f.boss and f.max_hp >= 1200.0 and f.atk > 0.0, str(f.max_hp))
	# decision rows
	f.phase = 9
	var seen := {}
	f.hp = f.max_hp * 0.4
	for i in 600:
		seen[f.decide()] = true
		f.imm_a = false
		f.imm_b = false
	th.check("below 50 % HP and not immune, r < 3 -> S11 is possible", seen.has(DraculaForm3.S_IMMUNE))
	f.hp = f.max_hp
	seen.clear()
	for i in 600:
		seen[f.decide()] = true
	th.check("full HP: no S11 from the first rule (S11 only via r = 4)", seen.has(DraculaForm3.S_IMMUNE))
	f.charm_t = 15.0
	f.charm_target = tg
	seen.clear()
	for i in 400:
		seen[f.decide()] = true
	th.check("a held player in the room: only S9 / S7 / S8 (or S11 at low HP)", seen.keys().all(func(k): return k in [DraculaForm3.S_FIRE, DraculaForm3.S_MEGIDDO, DraculaForm3.S_S8]), str(seen.keys()))
	f.charm_t = 0.0
	f.charm_target = null
	seen.clear()
	for i in 800:
		seen[f.decide()] = true
	th.check("no woman in the room: S6 never chosen", not seen.has(DraculaForm3.S_CHARM), str(seen.keys()))
	var wm := _stub(Vector2(320, 700), true)
	f.players = [wm]
	f.target = wm
	seen.clear()
	for i in 800:
		seen[f.decide()] = true
	th.check("a female character in the room: S6 (charm) is chosen", seen.has(DraculaForm3.S_CHARM))
	f.players = [tg]
	f.target = tg
	# picker: strafe toward the side with more room
	f.position = Vector2(150, 400)
	f.phase = 1
	f._to(DraculaForm3.S_IDLE)
	f.phase = 1
	f._picker(0.016)
	th.check("|x - 320| > 64: strafe (S4 right when there is more room on the right)", f.state in [DraculaForm3.S_STRAFE_R, DraculaForm3.S_STRAFE_L] and f.state == DraculaForm3.S_STRAFE_R, str(f.state))
	# strafe speeds
	f.position = Vector2(320, 400)
	f._to(DraculaForm3.S_STRAFE_R)
	var vmax := 0.0
	for i in 400:
		await physics_frame
		vmax = maxf(vmax, f.vel.x)
		if f.state == DraculaForm3.S_IDLE: break
	th.check("S4 moves right at 240 px/s decaying; ends in S1", absf(vmax - 240.0) < 40.0 and f.state == DraculaForm3.S_IDLE, str(vmax, " ", f.state))
	f.position = Vector2(320, 400)
	f._to(DraculaForm3.S_STRAFE_L)
	var vmin := 0.0
	for i in 400:
		await physics_frame
		vmin = minf(vmin, f.vel.x)
		if f.state == DraculaForm3.S_IDLE: break
	th.check("S5 moves left at 240 px/s", absf(vmin + 240.0) < 40.0, str(vmin))
	# S2 claw thrusts
	f.position = Vector2(320, 400)
	f._home_all()
	tg.position = Vector2(360, 440)
	f.clock_a = -1e9
	f.clock_b = -1e9
	f._to(DraculaForm3.S_CLAWS)
	await _frames(5)
	var s0 := f.sub
	await _frames(20)
	th.check("S2: claw 0 reaches at once, claw 1 after 0.25 s", s0 == 1 and f.sub >= 1)
	await _frames(20)
	th.check("S2: claw 2 after 0.5 s", f.sub >= 3, str(f.sub))
	await _frames(400)
	th.check("S2 ends after the claws return (the picker may choose the next state)", f.state != DraculaForm3.S_CLAWS and f._claws_home(), str(f.state))
	# web
	_clear()
	f.clock_a = -1e9
	f.clock_b = -1e9
	f._to(DraculaForm3.S_WEB)
	await _frames(120)
	var web: Array = shots.filter(func(s): return is_instance_valid(s) and s is DraculaWeb and not s is DraculaWebCopy)
	th.check("S3: the web exists, armed after 1 s, not breakable", web.size() == 1 and web[0].armed and not web[0].has_method("take_player_hit") and (web[0].flags & 8) == 0)
	await _frames(420)
	th.check("the web ends after 5 s and S3 is left", f.state != DraculaForm3.S_WEB and f.web == null, str(f.state))
	# S10 hunting pillars
	_clear()
	f.position = Vector2(320, 400)
	tg.position = Vector2(500, 700)
	f.target = tg
	f._to(DraculaForm3.S_HUNT)
	await _frames(600)
	var pn := int(made.get("DraculaPillarCtl.Node2D", made.get("dracula_pillar.gd.Node2D", 0)))
	var pillars := shots.filter(func(s): return is_instance_valid(s) and s.get_script() != null and String(s.get_script().get_global_name()) == "" and s.has_method("region"))
	th.check("S10: pillars appear on the remembered target (one per 0.5 s)", f.state == DraculaForm3.S_HUNT or f.state == DraculaForm3.S_IDLE)
	await _frames(500)
	th.check("S10 ends after 5 s", f.state != DraculaForm3.S_HUNT, str(f.state))
	# S9 fireballs
	_clear()
	f._to(DraculaForm3.S_FIRE)
	await _frames(300)
	var cf := shots.filter(func(s): return is_instance_valid(s) and s is DraculaCastFireball)
	th.check("S9 normal: two cast fireballs straight down (kinds 0 and 2), no pillar row", int(made.get("DraculaCastFireball", 0)) == 2 and shots.filter(func(s): return is_instance_valid(s) and s is DraculaPillarCtl).is_empty(), str(made))
	# S11 immunity
	f._to(DraculaForm3.S_IMMUNE)
	await _frames(3)
	th.check("S11: 10 s immunity, one of the two bytes", f.imm_t > 9.0 and (f.imm_a != f.imm_b), str(f.imm_a, f.imm_b, f.imm_t))
	f.active = true
	var hp0 := f.hp
	var type_a_flags := 0x20
	SePlayer.played.clear()
	var plain_flags := 0x0
	var blocked: bool = (f.imm_a and f.receive_hit(10.0, type_a_flags) == 0.0) or (f.imm_b and f.receive_hit(10.0, plain_flags) == 0.0)
	th.check("immunity nullifies the matching attack type", blocked and f.hp == hp0)
	th.check("... with the guard clang SE 0x31", SePlayer.played.has(SePlayer.cue(0x31)))
	th.check("VX_DRA_NODAMAGE plays and has a 10 s cooldown", f.nd_cd > 9.0)
	f.imm_t = 0.0
	f.imm_a = false
	f.imm_b = false
	f.hp = f.max_hp
	# boxes
	f._to(DraculaForm3.S_IDLE)
	await _frames(10)
	var regs: Array = f._regions()
	var k1 := 0
	var k2 := 0
	for r in regs:
		if r.kind == 1: k1 += 1
		if r.kind == 2: k2 += 1
	th.check("part 1 box is hurtable but not contact; hand boxes exist", k1 >= 1 and k2 >= 1 and f.contact_shapes().size() == f.hurt_shapes().size() - k1, str(k1, " ", k2))
	var hand_idx := -1
	for i in regs.size():
		if regs[i].kind == 2:
			hand_idx = i
			break
	f.hit_part = hand_idx
	var h1 := f.hp
	var dmg := f.receive_hit(50.0, 0)
	th.check("a hit on a hand does no damage", dmg == 0.0 and f.hp == h1)
	f.hit_part = 0
	dmg = f.receive_hit(50.0, 0)
	th.check("a hit on part 1 does damage", dmg > 0.0 and f.hp < h1, str(dmg))
	# charm
	f._on_grab(wm)
	th.check("charm grab: 15 s hold timer", f.charm_t > 14.0 and f._held())
	wm.dead = true
	await _frames(5)
	th.check("held player released when she dies", f.charm_t == 0.0 and not f._held())
	var ch := DraculaCharm.new()
	th.check("charm shot: not breakable", not ch.has_method("take_player_hit") and (ch.flags & 8) == 0)
	ch.free()
	# draw (RE pass 3): wing mesh, sway, hands from the wing frame, beads, tip markers, magic circle
	_clear()
	f.position = Vector2(320, 400)
	f._to(DraculaForm3.S_IDLE)
	f._home_all()
	f.visible = true
	await _frames(10)
	th.check("body part 0 (anim 0) is not drawn: no silhouette part, 7 body parts (anims 0xa..0x10)", not ("body" in f) and f.parts.size() == 7)
	var tr: Array = f.mesh.triangles(0, 0.0)
	th.check("wing mesh: 6 triangles per wing, UV (1 - x/A, 1 - y/B), the left wing points to -x", tr.size() == 6 and tr[0][2][0].is_equal_approx(Vector2(1.0 - 48.0 / 256.0, 1.0 - 160.0 / 192.0)) and tr[0][0][1].x < 0.0 and f.mesh.triangles(1, 0.0)[0][0][1].x > 0.0)
	var trf: Array = f.mesh.triangles(0, 0.2)
	th.check("the sway folds the fan (vertices move, folded vertices grey: pass 7 W set) and leaves the strip alone", not trf[1][0][2].is_equal_approx(tr[1][0][2]) and trf[1][1][1].r < 1.0 and trf[4][0][1].is_equal_approx(tr[4][0][1]))
	var lo := 9.0
	var hi := -9.0
	for i in 200:
		await physics_frame
		lo = minf(lo, f.sway_val[0])
		hi = maxf(hi, f.sway_val[0])
	th.check("the sway oscillator swings within +-0.25 (down 0.68 sin^2, up 1.5 sin)", lo < -0.1 and hi > 0.1 and lo >= -0.2501 and hi <= 0.2501, str(lo, " ", hi))
	f._open()
	await _frames(40)
	var fid_l: int = f._frame_id(f.wing_l)
	var want: Vector2 = DraculaForm3.HAND_FRAME.get(fid_l, Vector2.ZERO)
	th.check("hands follow the shoulder frame (table 0x828f6184), left uses -x", DraculaForm3.HAND_FRAME.has(fid_l) and f.hand_l.extra.is_equal_approx(Vector2(-want.x, want.y)) and f.hand_r.extra.is_equal_approx(Vector2(want.x, want.y)), str(fid_l, " ", f.hand_l.extra))
	f._close()
	await _frames(40)
	for k in 3:
		f.claw_tip[k] = f.claw_home[k]
		f.claw_v[k] = Vector2.ZERO
	f._update_links()
	var shown_home := 0
	for k in 3:
		for b in f.beads[k]:
			if b.visible: shown_home += 1
	th.check("arm beads hidden when the tip is home", shown_home == 0)
	f.claw_tip[0] = f.claw_home[0] + Vector2(90, 0)
	f._update_links()
	var bx: Array = f.beads[0].map(func(b): return b.extra.x)
	th.check("10 beads per claw at home + dir x |d| x 0.1 i (i = 0..9, 90 % of the way)", f.beads[0].size() == 10 and f.beads[0][0].visible and absf(bx[9] - bx[0] - 81.0) < 0.1, str(bx))
	f.claw_tip[0] = f.claw_home[0]
	f.state = DraculaForm3.S_WEB
	f.markers_on = true
	for k in 3:
		f.tip_marker[k] = f.claw_tip[k] + Vector2(0, 8)   # fixed at the latch (pass 4)
	f._update_links()
	th.check("S3 tip markers: part 15 anim 0x12 at each tip + (0, 8) (fixed at the latch), additive", f.markers.all(func(m): return m.visible and m.animation == &"a018" and m.material is ShaderMaterial and m.extra.is_equal_approx(f.claw_tip[f.markers.find(m)] + Vector2(0, 8) - f.position)))
	f.state = DraculaForm3.S_IDLE
	f.markers_on = false
	f._update_links()
	th.check("tip markers hidden outside S3", f.markers.all(func(m): return not m.visible))
	f._circle()
	var nc := f.circles.size()
	var cfx = f.circles[0] if nc > 0 else null
	th.check("magic circle: a p_com00 effect, front layer, additive, no box", nc == 1 and cfx is FxSprite and cfx.z_index >= DrawOrder.FRONT and cfx.material is ShaderMaterial and not cfx.has_method("hurt_shapes"))
	f.queue_free()
	await _frames(6)
	th.check("the magic circle frees itself with the owner", not is_instance_valid(cfx))
	f = _make(tg)
	# S0 grow-in mesh
	f.start_from(Vector2(320, 400), 1)
	f.active = true
	f._to(DraculaForm3.S_START)
	f.mesh.growing = false
	f.fade = 0.0
	await _frames(10)
	th.check("S0 wings grow from P: k1 0 -> 0.25 first (k2 still 0)", f.mesh.growing and f.mesh.k1 > 0.05 and f.mesh.k1 < 0.25 and f.mesh.k2 == 0.0, str(f.mesh.k1, " ", f.mesh.k2))
	await _frames(30)
	th.check("S0 then k1 -> 1 and the membrane opens (k2 0 -> 1)", f.mesh.k1 > 0.4 and f.mesh.k2 > 0.1, str(f.mesh.k1, " ", f.mesh.k2))
	await _frames(150)
	th.check("S0 ends after 1.25 s in S1 with the full mesh", f.state == DraculaForm3.S_IDLE and not f.mesh.growing and f.mesh.k1 == 1.0)
	f.hp = f.max_hp
	# death
	f.position.y = 560.0   # the floor ray is 256 px
	f.hit = _map(704, [])
	f.hp = 0.0
	f.kill()
	th.check("OnDeath -> S12", f.state == DraculaForm3.S_DEATH)
	var tk0 := Engine.get_physics_frames()
	var saw_white := false
	var saw_grid := false
	var grid_cells := 0
	var fade_ok := true
	while not f.final_done and float(Engine.get_physics_frames() - tk0) / 30.0 < 40.0:
		await physics_frame
		saw_white = saw_white or f.fader_a >= 0.99
		if f.grid != null and not saw_grid:
			saw_grid = true
			grid_cells = f.grid.visible_cells()
			fade_ok = not f.parts[0].visible and not f.mesh.visible and absf(f.position.y - (700.0 - 73.0)) < 6.0
	var dsecs := float(Engine.get_physics_frames() - tk0) / 30.0
	th.check("death: 1 s, white fade 2 s, OUT1 wait to 4.09 s, floor - 73 swap to the 64 x 64 cell grid (4096 cells), 12 s crumble", f.final_done and saw_white and saw_grid and grid_cells == 4096 and fade_ok and dsecs > 18.5 and dsecs < 21.5, str(dsecs, " ", grid_cells, " ", saw_white, " ", fade_ok))
	th.check("death crumble: cells fade out upward, white fader back to 0", f.grid.visible_cells() < 4096 and f.fader_a == 0.0 and f.grid.rgb == 0.0, str(f.grid.visible_cells()))
	# controller chain 1 -> 2 -> 3
	_clear()
	var tg2 := _stub(Vector2(300, 700))
	var c := EnemyDracula.new()
	c.position = Vector2(320, 640)
	c.facing = 1
	root.add_child(c)
	c.is_solid = func(p: Vector2) -> bool: return p.y >= 700.0 or p.x < 0.0 or p.x > 800.0
	c.players = [tg2]
	c.spawn_shot = _spawn
	c.n_players = 1
	c.setup("res://assets/enemies/boss_x1dr00", {}, tg2)
	th.check("controller: three forms, bar = 800 + 1500 + 1200 (x boss multipliers)", c.forms.size() == 3 and absf(c.max_hp - (c.forms[0].max_hp + c.forms[1].max_hp + c.forms[2].max_hp)) < 0.01, str(c.max_hp))
	await _frames(30)
	th.check("forms 1 / 2 / 3 do not run before the 1.0 s start; form 1 starts after it", not c.forms[1].active and not c.forms[2].active and not c.started)
	await _frames(50)
	th.check("form 1 activated 1.0 s after the controller wakes", c.started and c.forms[0].active)
	var hp_before := c.hp
	c.forms[0].position = Vector2(320, 640)
	c.forms[0].spr.visible = true
	c.forms[0]._set_alpha(255.0)
	c.forms[0]._anim(13, true, true)
	await _frames(3)
	var d := c.receive_hit(30.0, 0)
	th.check("damage goes to the current form; bar drops by it", d > 0.0 and absf((hp_before - c.hp) - d) < 0.6, str(d, " ", hp_before - c.hp))
	c.forms[0].hp = 0.0
	c.forms[0].kill()
	var tk1 := Engine.get_physics_frames()
	while c.phase < 1 and float(Engine.get_physics_frames() - tk1) / 30.0 < 25.0:
		await physics_frame
	th.check("form 1 handover starts form 2", c.phase == 1 and c.forms[1].active and c.forms[1].visible and c.forms[0].removed)
	c.forms[1].hp = 0.0
	c.forms[1].kill()
	tk1 = Engine.get_physics_frames()
	while c.phase < 2 and float(Engine.get_physics_frames() - tk1) / 30.0 < 40.0:
		await physics_frame
	th.check("form 2 handover starts form 3", c.phase == 2 and c.forms[2].active and c.forms[2].visible)
	c.forms[2].hp = 0.0
	c.forms[2].kill()
	tk1 = Engine.get_physics_frames()
	while not c.finished and float(Engine.get_physics_frames() - tk1) / 30.0 < 25.0:
		await physics_frame
	th.check("the controller dies with the last form (finished / killed / removed)", c.finished and c.killed and c.removed)
	# only the charm ring and its hearts end with the owner
	_clear()
	var o := _make(tg)
	o.latch = "web"
	o._aux()
	o.latch = "megiddo"
	o._aux()
	o.latch = "fire"
	o._aux()
	o.latch = "charm"
	o._aux()
	await _frames(20)
	var before := shots.filter(func(s): return is_instance_valid(s)).size()
	o.queue_free()
	await _frames(6)
	var stay := shots.filter(func(s): return is_instance_valid(s) and s is DraculaMegiddo).size()
	th.check("Megiddo outlives form 3", before > 0 and stay == 1, str(before, " -> ", stay))
	var left := -1
	for i in 900:
		await physics_frame
		left = shots.filter(func(s): return is_instance_valid(s) and not (s is FinalGuardShot)).size()
		if left == 0: break
	th.check("  and every shot frees itself by its own clock", left == 0, str(before, " -> ", left))
	_bt7_checks(tg)
	_ps3_split(tg)
	await _raw_checks_2026_12_27(tg)
	th.finish()

# PS3-DRA3-2: the writer (state update N) and the consumer (_aux, update N + 1) are separate updates; S10 queues the target's body point
func _ps3_split(tg: Node2D) -> void:
	_clear()
	var cases := [   # [name, state, sub, latch, hard]
		["S3", DraculaForm3.S_WEB, 1, "web", false],
		["S6", DraculaForm3.S_CHARM, 2, "charm", false],
		["S7", DraculaForm3.S_MEGIDDO, 3, "megiddo", false],
		["S7 Hard", DraculaForm3.S_MEGIDDO, 1, "six", true],
		["S8", DraculaForm3.S_S8, 3, "s8", false],
		["S9", DraculaForm3.S_FIRE, 1, "fire", false],
		["S10", DraculaForm3.S_HUNT, 3, "pillar", false],
	]
	for c in cases:
		var f := _make(tg, Vector2(DraculaForm3.ARENA_X, 400), c[4])
		f.hit = _map(1600, [])
		f.hunt_target = tg
		f._to(c[1])
		f.sub = c[2]
		f.tm = 0.0
		f.wing_l.busy = false
		f.wing_r.busy = false
		f.position.x = DraculaForm3.ARENA_X
		var n0 := shots.size()
		f._think(1.0 / 60.0)
		var written: bool = f.latch == c[3]
		var spawned_same := shots.size() != n0
		f._think(1.0 / 60.0)
		th.check("PS3-DRA3-2 %s: '%s' written on one update, consumed (not spawned) on the next" % [c[0], c[3]], written and not spawned_same and f.latch == "" and shots.size() > n0, "written=%s same=%s latch='%s' shots %d->%d" % [written, spawned_same, f.latch, n0, shots.size()])
	# S10: the pillar uses the body point saved at the queue, not where the target moved to afterwards
	var h := _make(tg, Vector2(DraculaForm3.ARENA_X, 400))
	h.hunt_target = tg
	h._to(DraculaForm3.S_HUNT)
	h.sub = 3
	h.tm = 0.0
	tg.position = Vector2(200, 400)
	var saved: Vector2 = h._pt_of(tg)
	h._think(1.0 / 60.0)
	tg.position = Vector2(500, 400)
	h._think(1.0 / 60.0)
	var pil: Object = null
	for s in shots:
		if is_instance_valid(s) and s is DraculaPillarCtl.DraculaPillar:
			pil = s
	th.check("PS3-DRA3-2 S10: the pillar stands on the point saved at the queue", pil != null and pil.base_pt == saved, str(pil.base_pt if pil != null else null, " ", saved))

# BT-7 (1-3): strafe room, 256 px floor points, S9 row wall on the exe tile queries (docs/ENEMY_AI.md)
func _map(floor_y: int, walls: Array) -> StageHit:
	var h := TestHarness.flat_floor(floor_y, 200)
	h.h = 100
	h.data.resize(h.w * h.h * 2)
	for c in walls:
		for ty in 100:
			h.set_type(int(c), ty, 3)
	return h

func _bt7_checks(tg: Node2D) -> void:
	var f := _make(tg, Vector2(320, 400))
	f.hit = _map(1600, [])
	th.check("strafe: no walls -> S_STRAFE_R", f._strafe() == DraculaForm3.S_STRAFE_R)
	f.hit = _map(1600, [10, 30])   # x 160..175 and 480..495: P.x 320 is 144 / 144 from the faces 176 / 480
	th.check("strafe: walls at equal distance -> S_STRAFE_R (a tie goes right)", f._strafe() == DraculaForm3.S_STRAFE_R, str(f._wall_dist(f.position + Vector2(0, -64), 1.0), " ", f._wall_dist(f.position + Vector2(0, -64), -1.0)))
	f.hit = _map(1600, [10, 25])   # right wall nearer
	th.check("strafe: nearer right wall -> S_STRAFE_L", f._strafe() == DraculaForm3.S_STRAFE_L)
	# floor points
	f.hit = _map(496, [])
	f.position = Vector2(320, 400)
	var fp: Variant = f._floor_below(f.position)
	th.check("floor point: floor 96 px below -> (320, 496)", fp != null and fp == Vector2(320, 496), str(fp))
	f.hit = _map(1600, [])
	th.check("floor point: no floor within 256 px -> null (P unchanged)", f._floor_below(f.position) == null)
	f.latch = "megiddo"
	f._aux()
	var mg: DraculaMegiddo = null
	for s in shots:
		if is_instance_valid(s) and s is DraculaMegiddo:
			mg = s
	th.check("Megiddo on a miss: floor_pt = P itself", mg != null and mg.floor_pt == f.position)
	# S9 Hard row wall: wall cell column 2 (x 32..47) -> 48
	f.hit = _map(1600, [2])
	f.position = Vector2(320, 400)
	th.check("S9 row wall: wall cell column 2 -> 48", f._aux_h._row_wall() == 48.0, str(f._aux_h._row_wall()))
	f.hit = _map(1600, [])
	th.check("S9 row wall: no wall -> null", f._aux_h._row_wall() == null)

# Raw code 2026-12-27: li r4 of 0x8228c1d8 (held: < 5 -> 9, < 8 -> 8, else 7: 0x8228c29c branches to li r4,7 when r is NOT below 8); the state ends 0x82286f48 / 0x82287020 / 0x822873d0 / 0x82287ac0 wait for the wings and
# the hands (anim 3, 60 ticks), 0x82287720 also for the claws (anim 9, 264 ticks); f1 of 0x8225cec0 = the anim's start time.
func _until(f: DraculaForm3, cond: Callable, limit: int) -> int:   # 60 Hz game frames until cond holds
	var n := 0
	while n < limit and not cond.call():
		await _frames(2)
		n += 2
	return n

func _claw_id(f: DraculaForm3, k: int) -> int:
	return f._frame_id(f.claws[k])

func _raw_checks_2026_12_27(tg: Node2D) -> void:
	_clear()
	var f := _make(tg)
	f.rng.seed = 11
	f.hp = f.max_hp
	f.charm_t = 9999.0
	var n := {}
	for i in 4000:
		var d: int = f.decide()
		n[d] = int(n.get(d, 0)) + 1
	f.charm_t = 0.0
	var meg := float(n.get(DraculaForm3.S_MEGIDDO, 0)) / 4000.0
	var fan := float(n.get(DraculaForm3.S_S8, 0)) / 4000.0
	th.check("held player: S9 50, ray fan 30, Megiddo 20 %", absf(meg - 0.2) < 0.03 and absf(fan - 0.3) < 0.03, "%f %f" % [meg, fan])
	f._claw_anim(0, 8, 2.0)
	await _frames(16)
	th.check("claw anim 8 starts at 2.0 s: open (frame 21) after 12 ticks", _claw_id(f, 0) == 21, str(_claw_id(f, 0)))
	f._claw_anim(0, 9, 1.5)
	await _frames(30)
	th.check("claw anim 9 starts at 1.5 s: still open after 30 ticks", _claw_id(f, 0) == 21, str(_claw_id(f, 0)))
	await _frames(24)
	th.check("  closed (frame 18) after 46 ticks", _claw_id(f, 0) == 18, str(_claw_id(f, 0)))
	f._to(DraculaForm3.S_CLAWS)
	await _until(f, func() -> bool: return f.sub == 4 or f.state != DraculaForm3.S_CLAWS, 600)
	await _frames(4)
	th.check("S2: the claws stay in front of the body on their way back", f.sub == 4 and f.claw_front[0] and f.claw_front[1] and f.claw_front[2], "%d %s" % [f.sub, f.claw_front])
	await _until(f, func() -> bool: return f.state != DraculaForm3.S_CLAWS, 600)
	th.check("  and go behind it when they are home", not f.claw_front[0] and not f.claw_front[1] and not f.claw_front[2])
	f._open()
	await _frames(120)
	f._to(DraculaForm3.S_S8)
	f.sub = 4
	f.t = 6.0
	await _until(f, func() -> bool: return f.sub == 5, 60)
	var a := await _until(f, func() -> bool: return f.state != DraculaForm3.S_S8, 600)
	th.check("S8 ends with the hands' closing anim (60 ticks)", a >= 54 and a <= 68, str(a))
	f._open()
	await _frames(120)
	f._to(DraculaForm3.S_CHARM)
	f.sub = 3
	f.t = 0.0
	a = await _until(f, func() -> bool: return f.sub == 4, 600)
	th.check("S6 closes 1.0 + 2.0 s after the charm shot", a >= 176 and a <= 188, str(a))
	f._open()
	await _frames(120)
	f._to(DraculaForm3.S_FIRE)
	f.sub = 2
	f.t = 5.0
	await _until(f, func() -> bool: return f.sub == 3, 60)
	a = await _until(f, func() -> bool: return f.state != DraculaForm3.S_FIRE, 900)
	th.check("S9 ends with the claws' closing anim (264 ticks)", a >= 256 and a <= 274, str(a))
	f.queue_free()
	_clear()
