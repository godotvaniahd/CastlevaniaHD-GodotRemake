# Test scene: stage 00 atlas as background, Soma walking/jumping with collision, stage BGM (BgmPlayer).
# Stage: `-- --stage 00_01`; Tab cycles stages; V cycles Soma's colour variant (palette shader).
# Controls: see docs/CONTROLS.md (godot/input_map.gd). Esc quits.
# `godot --path godot -- --selftest` runs a scripted walk+jump, prints positions, saves _selftest.png and exits.
extends Node2D
const STAGES := ["00_00", "00_01", "00_02", "00_05", "00_07", "00_08", "00_03", "00_04", "00_09", "00_10", "00_11"]
var hit: StageHit
var player: Player
var selftest := DebugTools.enabled() and "--selftest" in OS.get_cmdline_user_args()
var t := 0
var stage_id := "00_00"
var spawn_rule := ""
var objs: StageObjects
var cam: PlayerCamera   # one per local player; step with C / right-stick click
var net: NetSession = null   # online test level only (`--host` / `--join`); solo null

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--stage") if DebugTools.enabled() else -1   # start flags are debug-build only (DebugTools)
	if i >= 0 and i + 1 < a.size():
		stage_id = a[i + 1]
	elif get_parent() is SceneFlow and get_parent().net != null and get_parent().net.started:   # started from the online lobby (M5/23)
		net = get_parent().net   # the lobby's session; every console builds the same level with the roster in slot order
		var sid := LevelRegistry.stage_of(int(net.settings.chapter))   # the team's chapter (the host chose it in the lobby, Finalize lowered it to one everybody has)
		stage_id = sid if sid != "" else TestLevel.ID
		net.apply_play_mode()   # 1 Co-op / 2 Survival (the arena then is stage00_00 with the Survival set, StageLoader.build)
		if StageSession.survival():
			stage_id = "00_00"   # BGM too: the chapter 1 cues (stage index 0, SURVIVAL.md "Stage id / BGM")
		SaveData.sel_chapter = int(net.settings.chapter)   # records and the Results use the chapter on every console
		SaveData.sel_hard = net.stage_hard()
		seed(net.start_seed)
	elif get_parent() is SceneFlow:   # started from the lobby: chapter chosen there (LevelRegistry)
		var sid := LevelRegistry.stage_of(SaveData.sel_chapter)
		if sid != "":
			stage_id = sid
	GameInput.setup()
	if not selftest and not SaveData._booted:   # normal play boots at PRESS START (title_screen.gd); `--stage` boots here
		SaveData.boot()   # load user://save/savedata.rchd, or create and write a new save (docs/SAVE.md)
	var ci := a.find("--char")   # debug: `-- --char <id>` (1 Soma, 2 Alucard, 3 Jonathan, 4 Julius, 5 Richter, 6 Shanoa, 7 Charlotte, 8 Yoko, 9 Maria, 10 Simon, 11 Fuma)
	if ci >= 0 and ci + 1 < a.size() and CharacterRegistry.KITS.has(int(a[ci + 1])):
		SaveData.sel_char = int(a[ci + 1])
	_load_stage()

func _exit_tree() -> void:
	# The static Callable holds a lambda of this script instance (captures the HUD): left set it crashed the engine at shutdown (exit 139, alucard_stage_test)
	GimmickFountain.time_left_fn = Callable()
	SePlayer.stop_loops()   # looping SE of objects freed with the stage (they live under the root host)
	SaveData.damage_hook = Callable()   # Survival: a lambda of the freed StageSession (the same static-lambda pattern as time_left_fn above)
	Telemetry.stage_left()   # web demo stats: heartbeats stop (net/telemetry.gd)
	ErrorLog.event("stage end", stage_id)

func _load_stage() -> void:
	SePlayer.stop_loops()   # a reload frees the old stage's objects without their own stop
	for c in get_children():
		if c != net:   # the online session outlives a stage reload
			c.queue_free()
	if stage_id == TestLevel.ID:   # debug multiplayer test level (stage/test_level.gd): `-- --stage test_mp`
		_load_test_level()
		return
	var specs: Array = []   # one player solo; online: one per roster slot, in slot order (every console builds the same stage)
	var local := 0
	if net != null:
		local = net.local_slot
		for r in net.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": int(r[NetSession.R_COLOR])})
	else:
		specs.append({"char": SaveData.sel_char, "color": SaveData.current().char_color(SaveData.sel_char)})
	StageSession.play_mode = StageSession.MODE_SOLO if net == null else net.play_mode()   # 0 solo, 1 Co-op, 2 Survival (+0xfb8)
	var ld := StageLoader.new()   # stage/stage_loader.gd: the one builder for every stage and player count
	var hard: bool = net.stage_hard() if net != null else SaveData.sel_hard   # StageObjects passes it to every enemy's setup
	ld.build(self, stage_id, specs, local, hard)
	var info := Telemetry.stage_info(int(specs[local].char), stage_id, StageSession.play_mode, specs.size())
	Telemetry.stage_started(info)   # web demo stats only (net/telemetry.gd)
	ErrorLog.set_context({"stage": info.ch, "char": info.char, "mode": info.mode, "np": info.np, "hard": hard})   # error log (debug/error_log.gd)
	ErrorLog.event("stage start", "%s %s %s np=%d%s" % [info.ch, info.char, info.mode, info.np, " hard" if hard else ""])
	hit = ld.hit
	objs = ld.objs
	cam = ld.cam
	player = ld.local_player
	var soul: CharacterSpells = player.soul
	var hud := ld.hud
	var session := ld.session
	var atlas_w: int = ld.bg.texture.get_width()
	var atlas_h: int = ld.bg.texture.get_height()
	var spawn := ld.spawn
	spawn_rule = ld.spawn_rule
	if get_parent() is SceneFlow:   # lobby colour (palette only, saved per character); online: every slot's colour
		for i in ld.players.size():
			ld.players[i].set_variant(int(specs[i].color))
	GimmickFountain.time_left_fn = func() -> float: return hud.remaining(true)   # Grimoire "Time Left" (0x82592938(1))
	if net != null:
		net.attach(ld.players, objs, session, ld.chests())
		net.start_barrier(self)   # nothing runs until every member has built its stage (NETCODE.md 5)
		net.lost.connect(func() -> void: _net_lost_at_results(session, "disconnected"))   # the session is lost while the Results page is open: the network notice (MN-network-error-1)
		net.disbanded.connect(func(why: String) -> void: _net_lost_at_results(session, why))
	session.finished.connect(func(code: int):   # records (0x82479998 states 12 / 18): High Score, Best Time, clear flag
		if not StageSession.records_allowed():
			return   # no records in Survival: High Score, best clear time and clear flags are written only when mode != 2 (0x82479998 state 18); play time still counts
		if get_parent() is SceneFlow and LevelRegistry.has_records(SaveData.sel_chapter):
			SaveData.current().record_result(SaveData.sel_chapter, SaveData.sel_hard, code, session.total(), int(round(maxf(session.clear_time, 0.0) * 100.0))))
	session.ending.connect(_stage_ending)
	session.network_lost.connect(_net_lost_in_stage)
	session.restart.connect(_stage_done)   # Results "Next" (its save point 0x8241e600 ran on the page): back to the lobby, or restart in dev mode
	var smenu := StageMenu.new()   # Start = pause menu, Back = phrase wheel, give-up combo (stage_menu.gd)
	add_child(smenu)
	smenu.setup(player, hud, specs.size() if net != null else 1)
	session.finished.connect(func(_code: int): smenu.stage_ended())   # the pause closes itself when the stage result is set
	smenu.exit_requested.connect(func():   # pause Exit Game: result -3, no records or save; the title flow reloads the last save
		GameInput.menu_mode = 0
		if net != null and net.lobby and get_parent() is SceneFlow:   # online: host aborts for everyone, a client leaves the team (INFERRED, V unsure)
			if not net.exit_stage():
				get_parent().go.call_deferred("online", {"page": OnlineMenu.Page.MATCH})
		elif get_parent() is SceneFlow:
			get_parent().to_title.call_deferred()
		else:
			SaveData.boot()
			_load_stage.call_deferred())
	if DebugTools.enabled():   # developer tools exist only in a debug build (editor F5); a release export creates none (debug/debug_tools.gd)
		add_child(DebugOverlay.create(hit, objs, player))   # F3: collision + box overlay, Shift+F3 frame-time readout (docs/DEBUG_MODE.md)
		add_child(DebugTeleport.create(hit, objs, player))   # F5 next point, Shift+F5 previous, left click = to the cursor (docs/DEBUG_MODE.md)
		add_child(DebugTime.create())   # F7 speed, F8 pause, F9 frame step, F12 screenshot (docs/DEBUG_MODE.md)
	elif DebugTools.has_arg("--perf"):   # release build measured locally: the frame-time readout alone, no key (DebugTools)
		add_child(PerfReadout.create())
	DebugInventory.model = DebugInventoryModel.for_save(SaveData.current(), SaveData.sel_char)   # saved equipment + soul slots -> Soma now
	add_child(DebugInventory.create(soul.soul_slots(), player))   # applies the saved equipment (always); F4 menu only in a debug build (docs/DEBUG_INVENTORY.md)
	var bgm := BgmPlayer.create(stage_id)   # stage cue from the exe's stage table, boss cue on a boss's fight start (docs/AUDIO.md)
	add_child(bgm)
	bgm.play_stage()
	bgm.watch(objs.all_enemies())
	if selftest:
		player.use_script = true
		print("objs: candles=%d bossDoors=%d zones=%d enemies=%d skipped=%s" % [objs.candles.size(), objs.boss_doors.size(), objs.zones.size(), objs.enemy_count, objs.skipped])
		print("stage=%s spawn=%s (%s) atlas=%dx%d hit=%dx%d" % [stage_id, spawn, spawn_rule, atlas_w, atlas_h, hit.w, hit.h])

func _load_test_level() -> void:
	if not SaveData._booted:
		SaveData.boot()
	if net == null:   # online prototype: `-- --stage test_mp --host` / `--join <ip>` (net/net_session.gd, docs/COOP.md "Prototype")
		net = NetSession.from_args(OS.get_cmdline_user_args(), SaveData.sel_char)
		if net != null:
			add_child(net)
			if net.begin_from_cfg() != OK:
				push_error("net: could not open the ENet peer")
				get_tree().quit(1)
				return
			var wait := Label.new()
			wait.text = "Online test: waiting for the other player..."
			add_child(wait)
			net.start.connect(func(_r, _s): _load_stage(), CONNECT_ONE_SHOT)
			net.lost.connect(func(): wait.text = "Online test: connection lost")
			return
	var local := net.local_slot if net != null else 0
	var kit := CharacterRegistry.kit(SaveData.sel_char)
	var ps: Array = []
	for i in (net.roster.size() if net != null else 1):   # one player solo (V 2026-10-31); online: one per roster slot
		var p := Player.new()
		p.def = kit.player_def() if i == local else CharacterRegistry.kit(int(net.roster[i][1])).player_def()
		p.z_index = DrawOrder.PLAYER
		if i == local:
			p.save = SaveData.current()
		ps.append(p)
	var lvl := TestLevel.new()
	add_child(lvl)
	lvl.build(ps, true, local)
	if net != null and net.lobby:   # the lobby's colour per member (palette only)
		for i in ps.size():
			ps[i].set_variant(int(net.roster[i][NetSession.R_COLOR]))
	player = ps[local]
	objs = lvl.objs
	hit = lvl.hit
	kit.build(player, objs, SaveData.current())
	if net != null:
		net.attach(ps, lvl.objs, lvl.session, [lvl.gold_chest, lvl.item_chest, lvl.boss_chest])
		net.start_barrier(self)
	lvl.session.restart.connect(_stage_done)   # no records for this level
	for c in player.get_children():
		if c is PlayerCamera:
			cam = c

# Results A after the chapter 6 clear: the staff roll (pages 0x3e / 0x3f); dev mode (no scene flow) just leaves
func _stage_ending(first_clear: bool) -> void:
	if get_parent() is SceneFlow:
		get_parent().go.call_deferred("ending", {"first_clear": first_clear})
	else:
		_stage_done()

# the online session is lost while page 0x25 or Results is open: pages 0x2b / 0x2c (the exe task acts whenever a book page other than the lobby pages is open)
func _net_lost_at_results(session: StageSession, why: String) -> void:
	if get_parent() is SceneFlow and session.stage_end_open():
		get_parent().go.call_deferred("network_error", {"text": NetSession.reason_text(why)})

# the host was lost during the stage and the stage has faded out: pages 0x2b / 0x2c instead of Results (0x8247ec70)
func _net_lost_in_stage() -> void:
	GameInput.menu_mode = 0   # an open pause / phrase wheel goes with the stage
	var text := NetSession.reason_text("disbanded")   # 16/556
	if get_parent() is SceneFlow:
		get_parent().go.call_deferred("network_error", {"text": text})
	else:
		NetworkNotice.request(self, text)   # dev mode (--host / --join): the notice over the stage

# Results "Next": online back to the team's lobby (V 2026-11-07), solo to the lobby, dev mode restarts the stage.
func _stage_done() -> void:
	if get_parent() is SceneFlow and net != null and net.lobby and not net._closed:
		net.return_to_lobby()
		OnlineState.session_last = 0x26   # from Results: the host's 0xc / a client's 0xd opens on the left list (results.md step 9)
		get_parent().go.call_deferred("online_lobby")
	elif get_parent() is SceneFlow and net != null and net.lobby:   # the team is gone (Survival: the host was lost): Co-op Mode with the exe's text 16/556
		get_parent().go.call_deferred("online", {"page": OnlineMenu.Page.MATCH, "notice": NetSession.reason_text("lost" if StageSession.survival() else "disbanded")})
	elif get_parent() is SceneFlow:
		get_parent().go.call_deferred("lobby")
	else:
		_load_stage.call_deferred()

func _unhandled_key_input(e: InputEvent) -> void:
	# A menu (pause, Grimoire, phrase wheel, book fountain) owns the keys: Esc is its Back, C / V its X / Y (MenuInput). This handler runs BEFORE the
	# menus' _unhandled_input (Godot: unhandled key input first), so without the guard Esc in the pause menu quit the game and Tab left menu_mode stuck at 1.
	if GameInput.menu_mode != 0:
		return
	if e is InputEventKey and e.pressed and e.keycode == KEY_C:
		cam.press_zoom()
	if not DebugTools.enabled():   # Esc quit, V colour variant, Tab next stage: debug build only
		return
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_tree().quit()
	elif e is InputEventKey and e.pressed and e.keycode == KEY_V:   # Soma colour variant 0-7
		player.set_variant(player.variant + 1)
	elif e is InputEventKey and e.pressed and e.keycode == KEY_TAB:   # cycle stages
		stage_id = STAGES[(STAGES.find(stage_id) + 1) % STAGES.size()]
		_load_stage()

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_RIGHT_STICK:
		cam.press_zoom()

func _physics_process(_dt: float) -> void:
	t += 1
	if not selftest:
		return
	# 0-120 idle, 120-300 walk right, 300-360 jump while walking, 360-420 walk left, 420-470 crouch
	var d := 0.0; var j := 0.0; var dn := 0.0
	if t > 120 and t < 300: d = 1
	if t >= 300 and t < 330: d = 1; j = 1
	if t >= 360 and t < 420: d = -1
	if t >= 420 and t < 470: dn = 1
	player.script_in = Vector3(d, j, dn)
	if t % 30 == 0:
		print("t=%d pos=%s ground=%s anim=%s room=%d" % [t, player.position, player.on_ground, player.cur_anim, hit.room_at(int(player.position.x) >> 4, (int(player.position.y) - 1) >> 4)])
	if t == 200 and objs.candles.size() > 0:   # attack check: put a candle in front of Soma and swing
		objs.candles[0].position = player.position + Vector2(45 * player.facing, -2)
		print("attack request=%s" % player.attack.request())
	if t in [1, 31, 61, 91]: print("intro_state=", cam.intro_state, " z=", cam.z)
	if t == 205: print("swing body anim=", player.cur_anim)
	if t == 300:
		for z in objs.zones:
			for e in z.members:
				if e.visible and e is EnemyZombie and e.state == EnemyZombie.S_WALK and not has_meta("killed"):
					set_meta("killed", e); e.kill()
	if t == 330 and has_meta("killed"):
		var k: EnemyZombie = get_meta("killed")
		print("death: state=%d body_visible=%s parts=%d p0=%s" % [k.state, k.spr.visible, k._scatter.get_child_count() if k._scatter else -1, k._scatter.get_child(0).position if k._scatter else Vector2.ZERO])
	if t == 340:
		print("static enemies=%d skipped=%s" % [objs.static_enemies.size(), objs.skipped])
		var b: EnemyBase = objs.static_enemies.filter(func(x): return x is EnemyAxeKnight)[0]
		b.position = player.position + Vector2(0, -10); b.active = false
		print("dbg", b.name, b.visible, b.removed, b.hp, b.boxes().size(), b.position, b.spr.animation, b.spr.frame); print("contact dmg=", b.contact_damage(Rect2(player.position + Vector2(-6, -44), Vector2(12, 44)), 2.5, 5.0, 300.0))
	if t == 345:
		print("player hp=%s inv=%s hurt=%s" % [player.hp, player.damage.invincible(), player.hurt_t])
	if t == 400:
		for z in objs.zones:
			for e in z.members: print("zombie ", e.state, e.position, e.facing, e.hit != null and e.hit.solid(int(e.position.x), int(e.position.y)))
	if t == 260 and objs.candles.size() > 0:
		print("candle broken=%s attacking=%s" % [objs.candles[0].broken, player.attack.attacking])
		print("drop pickups=%d id=%s" % [objs.pickups.size(), (objs.pickups[0].id if is_instance_valid(objs.pickups[0]) else "collected") if objs.pickups.size() > 0 else -1])
		if objs.pickups.size() > 0 and is_instance_valid(objs.pickups[0]):
			objs.pickups[0].position = player.position
	if t == 270:
		print("collected gold=%d mp=%s left=%d" % [player.gold, player.mp, objs.pickups.filter(func(x): return is_instance_valid(x) and not x.done).size()])
		var rng := RandomNumberGenerator.new()
		var heart_ids := {}
		for i in 50:
			heart_ids[Pickup.roll(0, true, 0, 0, rng)] = 1
		var p := Player.new(); p.mp = 50.0; p.max_mp = 100.0
		Pickup.apply(p, 0x2a); Pickup.apply(p, 5)
		print("unit hearts=%s mp=%s gold=%d" % [heart_ids.keys(), p.mp, p.gold])
	if t in [100, 200, 280, 400]:   # palette variants
		player.set_variant(player.variant + 1)
	if t in [60, 150, 240, 330, 420]:   # zoom cycle check
		cam.next_zoom()
	if t % 30 == 0:
		print("  cam slot=%s zoom=%s center=%s" % [cam.mode_name(), cam.zoom, cam.get_screen_center_position()])
	if (t == 250 or t == 320) and DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("res://_selftest_%d.png" % t)
	if t >= 480:
		get_tree().quit()
