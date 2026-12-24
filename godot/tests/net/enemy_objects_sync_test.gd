# Headless test: godot --headless --path godot --script res://tests/net/enemy_objects_sync_test.gd
# M5/34 "Enemy objects host-only": 2 peers. Nodes the host's enemies make in their think reach the client through the VIS world source (NetVisuals WORLD:
# a thrown scythe, the Aliorumnas glyph, the Moldy Corpse threads); the plant and Menace's LastBombs are driven on the client (_puppet_step / net_extra);
# a shot that draws from script state (Merman water) carries its variables.
extends SceneTree
var th := TestHarness.new(self)
var _port := 25029

func _boot(stage: String, client_char := 2) -> Array:   # [sessions, loaders]
	_port += 1
	var t := [th.net_node("H" + stage), th.net_node("C" + stage)]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 2}, _port)
	t[1].char_id = client_char
	t[1].join_lobby("127.0.0.1", _port)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var ld := []
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), stage, specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	t[0].net.measure_packets = true
	return [t, ld]

func _first(objs: StageObjects, script: Script) -> EnemyBase:
	for e in objs.all_enemies():
		if is_instance_of(e, script):
			return e
	return null

func _world_sprites(n: NetSession) -> int:   # visible mirror sprites of the world source on that console
	var h: Node2D = n.vis._holders.get(NetVisuals.WORLD)
	if h == null:
		return 0
	return h.get_node("sprites").get_children().filter(func(c): return c.visible).size()

func _init() -> void:
	# Poll both local peers between physics ticks, including after loading a stage.
	Engine.max_physics_steps_per_frame = 1
	await th.setup()
	await _stage_01()
	await _stage_02()
	await _stage_08()
	await _boss_regions("00_03", EnemyDllRegion)
	await _boss_regions("00_04", EnemyAsyu)
	await _boss_regions("00_05", EnemyBrauner)
	await _boss_regions("00_07", EnemyDeath)
	await _boss_regions("00_09", EnemyDllPsBeel)
	await _boss_regions("00_10", EnemyDllFcDracula)
	await _boss_regions("00_11", EnemyDllRyukotsu)
	await _stage_glyph()
	await _stage_parts()
	await _stage_dll_puff()
	await _stage_dll_splash()
	await _stage_dll_child_fx()
	th.finish()

# M5/34: the DLL effect sprite (region-human death puff, spawn_effect) is an enemy-script node (DllPuff), so it streams to the client as a mirror sprite.
func _stage_dll_puff() -> void:
	var b: Array = await _boot("00_02")
	var t: Array = b[0]
	var ld: Array = b[1]
	var lvl: Node2D = t[0].vis.level
	var at: Vector2 = ld[1].players[1].position + Vector2(0, -70)
	var puff := DllPuff.spawn(lvl, DllShotRegionHuman.COM_DIR, "a000", at, DrawOrder.SHOT)
	puff.set_process_internal(false)
	puff.set_physics_process(false)   # hold it on screen while the stream is checked
	th.check("the DLL puff is a world-source sprite on the client", await th.wait_for(func(): return _world_sprite_at(t[1], at), 180))
	th.check("the host draws it once (no replica of its own on the host)", _reps(t[0]).size() == 0 or not _reps(t[0]).any(func(r): return r is DllPuff))
	puff.queue_free()
	th.check("it is gone on the client with the host's", await th.wait_for(func(): return not _world_sprite_at(t[1], at), 180))
	await _down(t)

# M5/34: the rain skull's splash effect (a shot's level cosmetic) streams like the DLL puff: the shot's script-less StepSprite was invisible on clients.
func _stage_dll_splash() -> void:
	var b: Array = await _boot("00_02")
	var t: Array = b[0]
	var ld: Array = b[1]
	var lvl: Node2D = t[0].vis.level
	var at: Vector2 = ld[1].players[1].position + Vector2(0, -70)
	var shot := DllShotFumaDokugan.new()
	shot.set_meta("net_shot", true)   # the shot stream owns the shot; only its splash is under test
	shot.position = at
	lvl.add_child(shot)
	shot.set_physics_process(false)
	shot._splash()
	var puffs := lvl.get_children().filter(func(c): return c is DllPuff)
	th.check("the splash is a DllPuff on the level", puffs.size() == 1)
	for p in puffs:
		p.set_process_internal(false)
		p.set_physics_process(false)
	th.check("the splash is a world-source sprite on the client", await th.wait_for(func(): return _world_sprite_at(t[1], at), 180))
	for p in puffs:
		p.queue_free()
	th.check("it is gone on the client with the host's", await th.wait_for(func(): return not _world_sprite_at(t[1], at), 180))
	shot.queue_free()
	await _down(t)

# M5/34: a DLL shot's pop flame (child of the shot) and an enemy's death flame (child of the enemy) are DllPuff nodes: streamed as world sprites although they sit below
# a streamed shot / an enemy (NetVisuals._world_root_ok), flip and place included.
func _stage_dll_child_fx() -> void:
	var b: Array = await _boot("00_02")
	var t: Array = b[0]
	var ld: Array = b[1]
	var lvl: Node2D = t[0].vis.level
	var at: Vector2 = ld[1].players[1].position + Vector2(0, -70)
	var shot := DllShotAxe.make(at, false, 5.0, null, func() -> bool: return false, RandomNumberGenerator.new())
	shot.set_meta("net_shot", true)   # the shot stream owns the shot; only its pop flame is under test
	lvl.add_child(shot)
	shot.set_physics_process(false)
	shot._pop()
	th.check("the axe pop flame is a DllPuff child of the shot", shot.fx is DllPuff and shot.fx.get_parent() == shot)
	shot.fx.set_process_internal(false)
	shot.fx.set_physics_process(false)
	var fp: Vector2 = shot.fx.global_position
	th.check("it is a world-source sprite on the client", await th.wait_for(func(): return _world_sprite_at(t[1], fp), 180))
	shot.queue_free()
	th.check("it is gone on the client with the shot", await th.wait_for(func(): return not _world_sprite_at(t[1], fp), 180))
	var en: EnemyBase = null   # a visible host enemy: the real death flame (enemy_dll_base._dying) hides only the body spr, the enemy node stays visible
	for c in ld[0].objs.all_enemies():
		if c.is_node_ready() and c.is_visible_in_tree():
			en = c
			break
	th.check("00_02 has a visible host enemy", en != null)
	if en != null:
		# Keep the parent still while comparing its child's world position.
		en.set_physics_process(false)
		var pf := DllPuff.spawn(en, DllShotRegionHuman.COM_DIR, "a000", Vector2.ZERO, DrawOrder.SHOT)
		pf.global_position = ld[1].players[1].position + Vector2(0, -90)   # inside the interest box of the remote player
		pf.set_process_internal(false)
		pf.set_physics_process(false)
		var ep: Vector2 = pf.global_position
		var started: int = Time.get_ticks_msec()
		var delivered: bool = await th.wait_for(func() -> bool: return _world_sprite_at(t[1], ep), 180)
		print("Enemy child effect delivery (ms): ", Time.get_ticks_msec() - started)
		th.check("an enemy's child DllPuff is a world sprite on the client", delivered)
		pf.queue_free()
		th.check("it is gone on the client with the host's", await th.wait_for(func(): return not _world_sprite_at(t[1], ep), 180))
	await _down(t)

func _stage_01() -> void:
	var b: Array = await _boot("00_01")
	var t: Array = b[0]
	var ld: Array = b[1]
	var o0: StageObjects = ld[0].objs
	var o1: StageObjects = ld[1].objs
	# the plant: parts exist on the copy, draw clocks run, the open flag arrives, the death plays
	var master: EnemyPuppet = _first(o0, EnemyPuppet)
	var guest_master: EnemyPuppet = _first(o1, EnemyPuppet)
	master.set_physics_process(false)
	master.position = ld[0].players[1].position + Vector2(130, -75)
	master.state = EnemyPuppet.S_SWITCH
	master.sub = 1
	master.sw_limb = 2
	master.decision = -1
	master.arms[2][2].play("a007")
	master._draw_limbs()
	th.check("00_01 switch hand has guest weak box", await th.wait_for(func() -> bool:
		return guest_master.weak_active() and guest_master._weak_rect().has_area(), 180))
	master.decision = 1
	th.check("00_01 switch decision closes weak box", await th.wait_for(func() -> bool:
		return not guest_master.weak_active(), 180))
	var hp: EnemyManEatingPlant = _first(o0, EnemyManEatingPlant)
	var cp: EnemyManEatingPlant = _first(o1, EnemyManEatingPlant)
	th.check("00_01 has a Man-eating Plant on both consoles", hp != null and cp != null)
	if hp != null and cp != null:
		th.check("the copy built its head and nine parts", await th.wait_for(func(): return cp.head != null and cp.parts.size() == 9, 120))
		var sway0: float = cp.sway
		await th.wait_seconds(0.4)
		th.check("the copy's sway clock runs without the AI", cp.sway != sway0)
		hp.set_physics_process(false)   # hold the host's plant: its think would recompute the flag
		hp.awake = true
		hp.state = EnemyManEatingPlant.S_BALLS
		th.check("the host's open flag reaches the copy", await th.wait_for(func(): return cp.awake, 120))
		hp.hp = 0.0
		hp.kill()
		th.check("the host's kill: the copy runs its death timer", await th.wait_for(func(): return cp.death_t > 0.3, 240))
	# Moldy Corpse threads: host-made in a think, drawn on the client as world sprites
	var hm: EnemyMoldyCorpse = _first(o0, EnemyMoldyCorpse)
	if hm != null:
		var before := _world_sprites(t[1])
		_think_on()
		var part := MoldPart.thread(hm, 0, false)
		_think_off()
		th.check("a host-made mold thread is a sprite on the client", await th.wait_for(func(): return _world_sprites(t[1]) > before, 120))
		if part != null:
			part.queue_free()
		th.check("it is gone on the client with the host's", await th.wait_for(func(): return _world_sprites(t[1]) == before, 120))
	# a scythe thrown by an enemy in its think
	var scythe := EvilScythe.make(ld[0].players[0].position + Vector2(0, -60), false, hm.sf if hm != null else null, null)
	if hm != null:
		var before2 := _world_sprites(t[1])
		_think_on()
		o0.add_child(scythe)
		_think_off()
		scythe.set_physics_process(false)
		th.check("the scythe's sprite shows on the client", await th.wait_for(func(): return _world_sprites(t[1]) > before2, 120))
	scythe.queue_free()
	# the glyph (draws from script state): a replica on the client with the host's variables
	_think_on()
	var spell := EnemyMazeSpell.spawn(o0, ld[0].players[0].position + Vector2(0, -80), 1, false, 5)
	_think_off()
	spell.set_physics_process(false)
	spell.state = 2
	spell.t = 0.7
	th.check("the glyph is a replica on the client", await th.wait_for(func(): return _reps(t[1]).size() == 1, 120))
	var rep: Node = _reps(t[1])[0] if _reps(t[1]).size() == 1 else null
	th.check("with the host's state and glyph kind", rep != null and rep.state == 2 and rep.kind == 1 and rep.parts.size() == 25, str(rep))
	spell.queue_free()
	th.check("the replica goes with the glyph", await th.wait_for(func(): return _reps(t[1]).is_empty(), 120))
	# effects an enemy makes in its think (hit spark, blood) show on the client; the same calls outside a think do not (the puppets make their own scatter)
	var at: Vector2 = ld[0].players[0].position + Vector2(0, -80)
	await th.wait_seconds(0.3)
	var quiet := HitSpark.spawn(o0, at + Vector2(37, 0), 0)
	quiet.set_process_internal(false)
	quiet.set_physics_process(false)
	await th.wait_seconds(0.2)
	quiet.queue_free()
	th.check("a hit spark made outside a think stays on the host", not _world_sprite_at(t[1], at + Vector2(37, 0)))
	_think_on()
	var spark := HitSpark.spawn(o0, at, 0)
	spark.set_process_internal(false)
	spark.set_physics_process(false)
	var blood := BloodEffect.emitter(o0, at, 12.0, 250.0, -PI / 2.0, 0.3, 200.0)
	# Keep both sources alive while ENet delivers their first visual state.
	blood._physics_process(1.0 / 60.0)
	blood.set_physics_process(false)
	_think_off()
	th.check("a hit spark made in a think is a sprite on the client", await th.wait_for(func(): return _world_sprite_at(t[1], at), 120))
	await th.wait_seconds(0.3)
	th.check("the blood is a replica on the client", await th.wait_for(func(): return _reps(t[1]).any(func(r): return r is BloodEffect), 120))
	spark.queue_free()
	blood.queue_free()
	th.check("both are gone with the host's", await th.wait_for(func(): return _reps(t[1]).is_empty() and not _world_sprite_at(t[1], at), 120))
	# the maze's inner-class effects (ring: _draw replica; triangle: a sprite with its trail replica)
	var ring := EnemyMazeSpell.MazeSpellRing.spawn(o0, at, 0)
	ring.set_physics_process(false)
	th.check("the maze ring is a replica on the client", await th.wait_for(func(): return _reps(t[1]).any(func(r): return r.get_script().get_global_name() == &"" and "tt" in r), 120))
	ring.queue_free()
	var tri := EnemyMazeSpell.MazeSpellTriangle.spawn(o0, at, false, 0)
	th.check("the maze triangle shows as a sprite and its trail as a replica", await th.wait_for(func(): return _world_sprite_at(t[1], at) and _reps(t[1]).any(func(r): return "view" in r), 120))
	tri.queue_free()
	# a cosmetic spark made by a shot's step (no think window) and an enemy's afterimage trail (a child of the enemy) show on the client too
	var sp_at: Vector2 = ld[0].players[0].position + Vector2(0, -90)
	var sparkle := BraunerSparkle.make(sp_at, Vector2.RIGHT, RandomNumberGenerator.new())
	sparkle.position = sp_at
	o0.add_child(sparkle)
	sparkle.set_physics_process(false)
	th.check("a shot-made spark is a sprite on the client", await th.wait_for(func(): return _world_sprite_at(t[1], sp_at), 120))
	if is_instance_valid(sparkle):
		sparkle.queue_free()
	if hm != null:
		var tr := AfterimageTrail.new()
		tr.setup(hm.sf, 0, null)
		var old_trails: Array = t[1].vis.replicas(NetVisuals.WORLD).duplicate()
		hm.position = ld[0].players[1].position + Vector2(150, -20)   # a trail far from every guest is not sent
		hm.add_child(tr)
		tr.start(0.3, 1.0, 0.02)
		th.check("an enemy's afterimage trail is a replica on the client", await th.wait_for(func(): return t[1].vis.replicas(NetVisuals.WORLD).any(func(r): return r is AfterimageTrail and r not in old_trails), 120))
		tr.queue_free()
		th.check("it goes with the host's", await th.wait_for(func(): return t[1].vis.replicas(NetVisuals.WORLD).size() == old_trails.size(), 120))
	# a shot that draws from script state
	var owner_e: EnemyBase = null
	for e in o0.all_enemies():
		if "spawn_shot" in e and e.spawn_shot.is_valid():
			owner_e = e
			break
	var shot := EnemyMermanShot.new()
	shot.position = ld[1].players[1].position + Vector2(300, -20)
	owner_e.spawn_shot.call(shot)
	var sid: int = o0.shots.back().id
	th.check("the client builds the merman shot", await th.wait_for(func(): return o1.net_shots.has(sid), 120))
	shot.set_physics_process(false)   # hold it: the test sets what its script would
	shot.scale_f = 6.0
	th.check("its _draw variable (scale) reaches the client", await th.wait_for(func(): return is_instance_valid(o1.net_shots.get(sid)) and absf(o1.net_shots[sid].scale_f - 6.0) < 0.01, 120))
	shot.queue_free()
	await _down(t)

func _stage_02() -> void:
	var b: Array = await _boot("00_02")
	var t: Array = b[0]
	var ld: Array = b[1]
	var h_es: Array = ld[0].objs.all_enemies()
	var c_es: Array = ld[1].objs.all_enemies()
	var menace: EnemyMenace = _first(ld[0].objs, EnemyMenace)
	var guest_menace: EnemyMenace = _first(ld[1].objs, EnemyMenace)
	menace.set_physics_process(false)
	menace.position = ld[0].players[1].position + Vector2(150, -80)
	menace.standing = true
	menace.window = EnemyMenace.J_FOOT_A
	th.check("00_02 standing foot window", await th.wait_for(func() -> bool:
		return guest_menace.standing and guest_menace.window == menace.window, 180))
	menace.weak_broken[1] = true
	th.check("00_02 face break alone updates guest", await th.wait_for(func() -> bool:
		return guest_menace.weak_broken[1], 180))
	var bi := []
	for i in h_es.size():
		if h_es[i] is EnemyLastBomb:
			bi.append(i)
	th.check("00_02: Menace's five LastBombs are in the list on both consoles at the same indices", bi.size() == 5 and h_es.size() == c_es.size() and bi.all(func(i): return c_es[i] is EnemyLastBomb))
	if bi.size() == 5:
		var hb: EnemyLastBomb = h_es[bi[0]]
		var cb: EnemyLastBomb = c_es[bi[0]]
		th.check("the copy's bomb is a puppet", cb.puppet)
		hb.set_physics_process(false)   # hold it: the test sets what its think would
		hb.position = ld[0].players[1].position + Vector2(60, -40)   # inside the client's interest radius: every change is sent at once
		hb.state = EnemyLastBomb.S_CHASE
		hb.visible = true
		hb.part_scale = 1.0
		hb.flip = 2
		hb.power = 7
		hb.tint = Color(1, 1, 1, 0.5)
		th.check("a launched bomb shows, hits and looks the same on the copy", await th.wait_for(func(): return cb.visible and cb.state == EnemyLastBomb.S_CHASE and cb.power == 7 and cb.flip == 2 and absf(cb.scale.x - 1.0) < 0.01 and absf(cb.spr.modulate.a - 0.5) < 0.01 and not cb.boxes().is_empty(), 180), "%s %s %s %s %s %s" % [cb.visible, cb.state, cb.power, cb.flip, cb.scale, cb.spr.modulate])
		hb.kill()
		hb.state = EnemyLastBomb.S_FADE   # the host's fade: the copy plays the fade SE on its own schedule
		var okse: bool = await th.wait_for(func(): return cb.se_log.has(EnemyLastBomb.SE_FIRE_OUT), 180)
		th.check("the copy plays the fade SE (0xab)", okse)
		hb.t = 255.0
		hb._s12_fade(0.0)
		hb._s0_init()
		hb._s1_ready()
		th.check("the same pool slot retires without contact", await th.wait_for(func() -> bool:
			return cb.state == EnemyLastBomb.S_READY and not cb.spr.visible and cb.boxes().is_empty(), 180))
		hb.launch(hb.position + Vector2(30, 0), ld[0].players[1])
		hb.state = EnemyLastBomb.S_CHASE
		hb.part_scale = 1.0
		th.check("a second launch restores the same guest bomb", await th.wait_for(func() -> bool:
			return cb.spr.visible and cb.hp == hb.max_hp and not cb.boxes().is_empty() and cb.boxes() == hb.boxes(), 180))
	await _down(t)

## Jump straight to the last form over ENet, without sending the morph.
func _stage_08() -> void:
	var b: Array = await _boot("00_08")
	var ld: Array = b[1]
	var host: EnemyDracula = _first(ld[0].objs, EnemyDracula)
	var copy: EnemyDracula = _first(ld[1].objs, EnemyDracula)
	if host == null or copy == null:
		th.check("00_08 has both controllers", false)
		await _down(b[0])
		return
	host.set_physics_process(false)
	host.position = ld[0].players[1].position + Vector2(90, -40)
	host.started = true
	host.phase = 2
	var last: DraculaForm3 = host.forms[2]
	last.set_physics_process(false)
	last.activate()
	last.position = host.position
	last.claws[0].extra = Vector2(150, 25)
	var synced: bool = await th.wait_for(func() -> bool:
		return copy.phase == 2 and copy.forms[2].visible and copy.contact_boxes() == host.contact_boxes() and not copy.contact_boxes().is_empty(), 180)
	th.check("00_08 guest uses the live third form for contact", synced)
	last.claws[0].extra += Vector2(40, 0)
	th.check("claw movement alone updates the guest", await th.wait_for(func() -> bool:
		return copy.forms[2].claws[0].extra == last.claws[0].extra and copy.hurt_boxes() == host.hurt_boxes(), 180))
	await _down(b[0])

## Exercise real chapter indices and the delta cache. Move only the boss
## registration state after the first packet, keeping its body stationary.
func _boss_regions(stage: String, kind: Script) -> void:
	var b: Array = await _boot(stage)
	var ld: Array = b[1]
	var h: EnemyBase = _first(ld[0].objs, kind)
	var c: EnemyBase = _first(ld[1].objs, kind)
	if h == null or c == null:
		th.check(stage + " boss on both peers", false)
		await _down(b[0])
		return
	h.set_physics_process(false)
	h.position = ld[0].players[1].position + Vector2(150, -80)
	var check: Callable
	if h is EnemyDllRegion:
		h.regions_dead = 1
		h.p_mass[0].visible = false
		check = func() -> bool: return not c.p_mass[0].visible and c.boxes() == h.boxes()
	elif h is EnemyAsyu:
		h._sweep = true
		check = func() -> bool: return c._sweep and c.contact_boxes() == h.contact_boxes()
	elif h is EnemyBrauner:
		h._show_pic()
		check = func() -> bool: return c.pic.visible and c.pic.texture == h.pic.texture
	elif h is EnemyDeath:
		h.contact_on = false
		h.slam_on = true
		h.slam_pt = h.position + Vector2.DOWN * 60
		check = func() -> bool: return not c.contact_on and c.slam_on and c.slam_pt == h.slam_pt
	elif h is EnemyDllPsBeel:
		h.L[2].rec_dead = true
		check = func() -> bool: return c.L[2].rec_dead and c.boxes() == h.boxes()
	elif h is EnemyDllFcDracula:
		h.form = 1
		h._mode("head", 2)
		h._apply_vis()
		check = func() -> bool: return not c.boxes().is_empty() and c.boxes() == h.boxes()
	elif h is EnemyDllRyukotsu:
		h.play(4, true)
		h._push_regions()
		check = func() -> bool: return not c.regions.is_empty() and c.regions == h.regions
	th.check(stage + " boss registration reaches guest", await th.wait_for(check, 180))
	if h is EnemyDllPsBeel:
		await _fly_reuse(h, ld[0].objs, ld[1].objs)
	if h is EnemyDeath:
		var head: EnemyMedusaHead = _first(ld[0].objs, EnemyMedusaHead)
		var copy: EnemyMedusaHead = _first(ld[1].objs, EnemyMedusaHead)
		head.set_physics_process(false)
		head.position = h.position
		head.state = EnemyMedusaHead.S_FLY
		head.visible = true
		head.spr.visible = true
		head.play(1, true)
		head.alpha_v = 255.0
		head.stone = true
		th.check("00_07 stone head has matching guest contact", await th.wait_for(func() -> bool:
			return copy.stone and not copy.boxes().is_empty() and copy.boxes() == head.boxes(), 180))
		head.alpha_v = 0.0
		head.stone = false
		th.check("same slot clears stone and boxes without moving", await th.wait_for(func() -> bool:
			return not copy.stone and copy.boxes().is_empty(), 180))
	await _down(b[0])

## Two generations share the logical pool slot while the old fly fades.
func _fly_reuse(boss: EnemyDllPsBeel, host: StageObjects, guest: StageObjects) -> void:
	boss._spawn_fly(0)
	var first: DllShotPsBeelFly = boss.shot_nodes.back()
	first.set_physics_process(false)
	var old_id: int = host.shots.back().id
	var spawned: bool = await th.wait_for(func() -> bool: return guest.net_shots.has(old_id), 180)
	th.check("fly spawn reaches guest", spawned)
	if not spawned:
		return
	var old: DllShotPsBeelFly = guest.net_shots[old_id]
	first.box_on = true
	first.scale_f = 1.0
	first.dir = -1.0
	first._place()
	th.check("same fly gains contact after growth", await th.wait_for(func() -> bool:
		return old.hit_rects() == first.hit_rects() and not old.hit_rects().is_empty(), 180))
	first._pop(false)
	boss._spawn_fly(0)
	var second: DllShotPsBeelFly = boss.shot_nodes.back()
	second.set_physics_process(false)
	var new_id: int = host.shots.back().id
	second.box_on = true
	second.scale_f = 1.0
	second._place()
	th.check("reused fly slot has one damaging generation", await th.wait_for(func() -> bool:
		var fresh: DllShotPsBeelFly = guest.net_shots.get(new_id)
		return fresh != null and old_id != new_id and old.slot == fresh.slot and old.hit_rects().is_empty() and not fresh.hit_rects().is_empty(), 180))
	first.queue_free()
	th.check("old fly retirement preserves its replacement", await th.wait_for(func() -> bool:
		return not guest.net_shots.has(old_id) and guest.net_shots.has(new_id), 180))

func _down(t: Array) -> void:
	var transport: NetTransport = t[0].net
	# A reliable glyph event can finish before the first 30 Hz update.
	await th.wait_for(func() -> bool: return transport.unreliable_peak.has(NetSession.ENEMIES), 180)
	var peak: int = transport.unreliable_peak.get(NetSession.ENEMIES, 0)
	th.check("enemy packets fit without reliable fallback", peak > 0 and peak <= NetTransport.UNRELIABLE_BUDGET and not transport.reliable_fallbacks.has(NetSession.ENEMIES), "%s %s" % [peak, transport.reliable_fallbacks])
	for n in t:
		n.shutdown()
		n.get_parent().queue_free()
	await process_frame
	await process_frame

func _think_on() -> void:
	root.get_tree().set_meta(EnemyBase.THINK, 1)

func _think_off() -> void:
	root.get_tree().set_meta(EnemyBase.THINK, 0)

func _world_sprite_at(n: NetSession, p: Vector2) -> bool:   # a visible world sprite of the host's source at that point
	var h: Node2D = n.vis._holders.get(NetVisuals.WORLD)
	return h != null and h.get_node("sprites").get_children().any(func(c): return c.visible and c.position.distance_to(p) < 1.0)

func _reps(n: NetSession) -> Array:   # replicas of the world source except enemies' afterimage trails (those come and go with the stage's enemies)
	return n.vis.replicas(NetVisuals.WORLD).filter(func(r): return not (r is AfterimageTrail))

# M5/34 last pass: a part sprite an enemy gets after its _ready is a world sprite on the client (cosmetic); the Bone Pillar fireball, a bare class on the client,
# builds its own draws there and hurts the client's local player (harmful).
func _stage_parts() -> void:
	var b: Array = await _boot("00_02")
	var t: Array = b[0]
	var ld: Array = b[1]
	var o0: StageObjects = ld[0].objs
	var o1: StageObjects = ld[1].objs
	var host_e: EnemyBase = null
	for e in o0.all_enemies():
		if e.sf != null and e.is_node_ready() and "spawn_shot" in e and e.spawn_shot.is_valid():
			host_e = e
			break
	th.check("a host enemy with a shot hook exists", host_e != null)
	if host_e == null:
		await _down(t)
		return
	var part_e: EnemyBase = null   # a class whose late parts are streamed (the Imp here)
	for e in o0.all_enemies():
		if e.sf != null and e.is_node_ready() and e.streams_late_parts():
			part_e = e
			break
	th.check("00_02 has an enemy that streams late parts", part_e != null)
	var at: Vector2 = ld[1].players[1].position + Vector2(0, -70)
	var part := StepSprite.new()   # a late part, like the Imp's smoke or Persephone's parts
	part.sprite_frames = part_e.sf
	part.animation = part_e.sf.get_animation_names()[0]
	part.centered = false
	part_e.add_child(part)
	part.global_position = at
	part.set_process_internal(false)
	th.check("a late part of a host enemy is a sprite on the client", await th.wait_for(func(): return _world_sprite_at(t[1], at), 120))
	part.queue_free()
	th.check("it is gone on the client with the host's", await th.wait_for(func(): return not _world_sprite_at(t[1], at), 300))
	# the fireball: harmful, class built bare on the client
	var fb := EnemyFireball.new()
	fb.facing = 1
	fb.atk = 5.0
	fb.position = ld[1].players[1].position
	fb.is_solid = func(_p: Vector2) -> bool: return false
	fb.setup(CharlotteFireball.DIR, OpdLoader.load_object(CharlotteFireball.DIR), OpdLoader.make_material(CharlotteFireball.DIR))
	host_e.spawn_shot.call(fb)
	fb.set_physics_process(false)
	var sid: int = o0.shots.back().id
	th.check("the client builds the fireball", await th.wait_for(func(): return o1.net_shots.has(sid), 400), "%s %s %s" % [sid, o0.shots.size(), o1.net_shots.keys()])
	var cf: EnemyFireball = o1.net_shots.get(sid)
	th.check("with its own draws (body + second draw + glow)", cf != null and cf.spr != null and cf.get_children().filter(func(c): return c is AnimatedSprite2D).size() == 3)
	th.check("it is on the client's damage list and covers the client's player", cf != null and o1.bones.has(cf) and cf.hit_rects().any(func(r: Rect2): return r.has_point(ld[1].players[1].position)))
	fb.queue_free()
	# an inner-class shot (the Spittle Bone spray particle) is streamed as "enemy_spray.gd#SprayParticle"
	var sp := EnemySpray.SprayParticle.new()
	NetVisuals.tag_inner(sp, EnemySpray)
	sp.atk = 9.0
	sp.speed = 0.0
	sp.position = ld[1].players[1].position
	host_e.spawn_shot.call(sp)
	sp.set_physics_process(false)
	var pid: int = o0.shots.back().id
	th.check("the client builds the inner-class spray particle", await th.wait_for(func(): return o1.net_shots.has(pid) and is_instance_valid(o1.net_shots[pid]) and "atk" in o1.net_shots[pid] and o1.net_shots[pid].atk == 9.0, 180))
	th.check("it is on the client's damage list", o1.bones.has(o1.net_shots.get(pid)))
	sp.queue_free()
	# a DLL shot (built in _ready from its own assets)
	var ds := DllShotPsFishh.make(ld[1].players[1].position + Vector2(0, -30), false, 6.0, RandomNumberGenerator.new(), 0x4000010a)
	host_e.spawn_shot.call(ds)
	# Keep the shot alive through the send tick, as for the other two shots.
	ds.set_physics_process(false)
	var did: int = o0.shots.back().id
	var sent_at: int = Time.get_ticks_msec()
	var ready: bool = await th.wait_for(func() -> bool:
		var replica: Node = o1.net_shots.get(did)
		return is_instance_valid(replica) and replica.get("spr") != null and replica.is_node_ready(), 180)
	print("DLL shot delivery (ms): ", Time.get_ticks_msec() - sent_at)
	th.check("the client builds the DLL shot", ready, str(o0.shots.size()))
	var cd: Node = o1.net_shots.get(did)
	th.check("with its sprite", cd != null and cd.spr != null and cd.spr.get_parent() == cd and cd.is_node_ready(), str(cd))
	ds.queue_free()
	await _down(t)

# V-OBSERVED 2026-12-03: the guest's Shanoa who absorbs a glyph learns it on her own console (host detects on her copy, GLYPH message, her save).
func _stage_glyph() -> void:
	var b: Array = await _boot("00_01", 6)
	var t: Array = b[0]
	var ld: Array = b[1]
	var guest: Player = ld[1].players[1]
	var copy: Player = ld[0].players[1]
	var before: int = guest.save.count(EnemyMazeSpell.ITEM_BASE + 1)
	var spell := EnemyMazeSpell.spawn(ld[0].objs, copy.position + Vector2(0, -40), 1, false, 0)   # seed 0: the LCK roll always passes
	var sref: WeakRef = weakref(spell)
	spell.set_target(copy)
	spell.state = 5
	spell.t = EnemyMazeSpell.LEARN_T - 0.01
	th.check("the guest's console learns the glyph", await th.wait_for(func(): return t[1].glyph_learned == EnemyMazeSpell.ITEM_BASE + 1, 240), str(t[1].glyph_learned))
	th.check("it is in her own save, not the host's copy", guest.save.count(EnemyMazeSpell.ITEM_BASE + 1) > before and copy.save.count(EnemyMazeSpell.ITEM_BASE + 1) == 0)
	th.check("the host's spell is spent", await th.wait_for(func(): return not sref.get_ref(), 60))
	await _down(t)
