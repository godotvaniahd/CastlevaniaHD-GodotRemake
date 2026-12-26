# Headless test: godot --headless --path godot --script res://tests/enemies/imp_test.gd   (docs/enemies/imp.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

class FakePlayer extends Node2D:
	var possessed_by: Node = null
	var forced_dir := 0
	var dead := false

# Setup() re-randomizes the imp's own RNG and rolls its hover band (near 30..70, far 80..120) and the first attack clock (0..3 s). The test seeds
# the RNG (attack pick, possession lanes) and pins those three rolls to mid-range values with the 7 s attack clock at 0: with a random clock a
# long chase phase let it reach 7 and the imp picked its next attack in the middle of a check ("back to chase after the 1.5 s hold").
func _make(target: Node2D, param: int) -> EnemyImp:
	var m := EnemyImp.new()
	m.position = Vector2(400, 300)
	m.param = param
	root.add_child(m)
	m.setup("res://assets/enemies/imp", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/imp/enemy.json")), target)
	m.rng.seed = 20261203
	m.near = 50.0
	m.far = 100.0
	m.attack_t = 0.0
	return m

func _init() -> void:
	SePlayer.enabled = false
	var p := FakePlayer.new()
	p.position = Vector2(1000, 300)
	root.add_child(p)
	var m := _make(p, 1)
	for i in 10: await physics_frame
	th.check("param 1: visible hover, range 256 px", m.state == EnemyImp.S_HOVER and m.shown and m.range_px == 256.0)
	p.position = Vector2(600, 320)
	await physics_frame
	await physics_frame
	th.check("player within 256 px: chase", m.state == EnemyImp.S_CHASE)
	var top := 0.0
	for i in 120:
		await physics_frame
		top = maxf(top, m.vel.length())
	th.check("speed capped at 100 px/s", top <= 100.01 and top > 20.0, str(top))
	# chase lanes (0x8232b910), called directly with a known state
	var keep_pos := m.position
	var keep_t := m.attack_t
	m.position = p.position + Vector2(-200, 0)
	m.vel = Vector2(10, -20)
	m.attack_t = 0.0
	var keep_band := Vector2(m.near, m.far)
	m.near = 50.0
	m.far = 100.0
	m._chase(1.0 / 60.0)
	var want := Vector2(200, 0) * 1.2 - Vector2(10, -20)
	th.check("far: pull acc = 1.2 d - v", m.acc.distance_to(want) < 0.01, str(m.acc))
	th.check("attack clock runs in every chase lane", absf(m.attack_t - 1.0 / 60.0) < 1e-5)
	m.position = p.position + Vector2(-(m.near + 1.0), 0)   # brake lane, low
	m._chase(1.0 / 60.0)
	th.check("brake lane: acc = (-5 vx, -150) while low", m.acc.distance_to(Vector2(-50, -150)) < 0.01, str(m.acc))
	m.position = p.position + Vector2(-(m.near - 5.0), 0)   # inside the band, left of the target, low
	m.acc = Vector2(0, -150)
	m._chase(1.0 / 60.0)
	th.check("inside: acc.x -150 away, acc.y steps -150 per frame while low", m.acc.distance_to(Vector2(-150, -300)) < 0.01, str(m.acc))
	m.position = p.position + Vector2(m.near - 5.0, -60)   # right of the target, high
	m._chase(1.0 / 60.0)
	th.check("inside, high: acc = (+150, -5 vy)", m.acc.distance_to(Vector2(150, 100)) < 0.01, str(m.acc))
	m.position = keep_pos
	m.near = keep_band.x
	m.far = keep_band.y
	m.vel = Vector2.ZERO
	m.acc = Vector2.ZERO
	m.attack_t = keep_t
	# bob (0x8232d950): vertical, strength 16 x (200 - |v|) / 200
	m.bob = 16.0
	m.vel = Vector2.ZERO
	m.bob_t = 0.25
	m._bob(0.0)
	th.check("bob at rest: 16 px on y", absf(m._bob_offset.y - 16.0) < 0.01 and m._bob_offset.x == 0.0, str(m._bob_offset))
	m.vel = Vector2(100, 0)
	m._bob(0.0)
	th.check("bob at 100 px/s: 8 px", absf(m._bob_offset.y - 8.0) < 0.01, str(m._bob_offset))
	m.vel = Vector2.ZERO
	# hidden imp (param 0) wakes in range and fades in over 2 s
	var h := _make(p, 0x10)
	h.position = Vector2(560, 300)
	await physics_frame
	await physics_frame
	th.check("param 0x10: hidden, range 16 px", h.range_px == 16.0)
	h.position = p.position + Vector2(10, 0)
	await physics_frame
	await physics_frame
	await physics_frame
	th.check("hidden imp appears in range", h.state == EnemyImp.S_CHASE and h.shown and h.cloak > 0.9 and h.cloak < 1.0 and h.modulate.a == 1.0, "cloak %f" % h.cloak)
	th.check("imp body drawn with the optcam shader (sprite layer 5 = dchd_opd_optcam), power 0.5", h.spr.material is ShaderMaterial and (h.spr.material as ShaderMaterial).shader == Optcam.SHADER and (h.spr.material as ShaderMaterial).get_shader_parameter("power") == 0.5)
	# 0x8232d750 mode 0, first update after the appear start: part shown and +0xf435 cleared at once (the dark contact bit is on from the first frame)
	th.check("appeared imp: contact on at once (+0xf435 cleared by the appear update)", not h.harmless and h.box_flags() == 0x40001009 and not h.contact_boxes().is_empty(), "%x" % h.box_flags())
	th.check("imp draws on render layer 5 (FRONT), pivot (14, 16) / smoke (8, 8)", h.z_index == DrawOrder.FRONT and h.origin_shift == EnemyImp.BODY_PIVOT, str(h.origin_shift))
	for i in 125: await physics_frame
	th.check("contact after 2 s of chase, dark flags 0x40001009", not h.harmless and not h.contact_boxes().is_empty() and h.box_flags() == 0x40001009, "%x" % h.box_flags())
	h.queue_free()
	# vt+0x9c registers the box while hidden too: a struck hidden imp takes the hit and wakes (vt+0x30 1 -> 3)
	var hh := _make(p, 0x10)
	hh.position = Vector2(5000, 300)
	await physics_frame
	th.check("hidden imp: hurt box registered, no contact", hh.state == EnemyImp.S_HIDDEN and not hh.hurt_boxes().is_empty() and hh.contact_boxes().is_empty())
	hh.max_hp = 50.0
	hh.hp = 50.0
	hh.receive_hit(1.0)
	th.check("hidden imp struck: damaged and wakes", hh.hp < 50.0 and hh.state == EnemyImp.S_CHASE and hh.shown, "hp=%f state=%d" % [hh.hp, hh.state])
	hh.queue_free()
	# swoop
	m.state = EnemyImp.S_SWOOP
	m.sub = 0
	var fast := 0.0
	var dash_acc := Vector2.ZERO
	var brake_x := INF
	var dash_flags := 0
	for i in 200:
		await physics_frame
		fast = maxf(fast, m.vel.length())
		if m.sub == 2 and dash_acc == Vector2.ZERO:
			dash_acc = m.acc
			dash_flags = m.box_flags()
		if m.sub == 3 and brake_x == INF: brake_x = m.position.x
		if m.state == EnemyImp.S_CHASE: break
	th.check("swoop: acc = aim x 2000 on both lanes", absf(dash_acc.length() - 2000.0) < 0.1 and dash_acc.normalized().distance_to(m.aim) < 0.01, str(dash_acc))
	th.check("swoop: brakes once past the saved target x", (m.swoop_x < brake_x) != m.swoop_left, str(brake_x) + " " + str(m.swoop_x))
	th.check("swoop: uncapped dash, then back to chase", fast > 150.0 and m.state == EnemyImp.S_CHASE and m.capped, str(fast))
	th.check("swoop dash box adds spear 0x80 (0x40001089)", dash_flags == 0x40001089, "%x" % dash_flags)
	# Sickle Moon cast
	var shots := []
	m.spawn_shot = func(s: Node) -> void:
		shots.append(s)
		root.add_child(s)
	m.state = EnemyImp.S_CAST
	m.sub = 0
	for i in 45: await physics_frame
	th.check("cast after the 0.5 s wind-up", m.casts == 1)
	var sm: EnemySickleMoon = shots[0] if shots.size() == 1 and shots[0] is EnemySickleMoon else null
	th.check("cast spawns the Sickle Moon 0x824de900 at position + aim x 18 + (0, -4)", sm != null and sm.position.distance_to(m.position + m.aim * 18.0 + Vector2(0, -4)) < 2.0, str(shots))
	if sm != null:
		var at0 := sm.position
		th.check("Sickle Moon: heading = aim, type 0 (scale 1.0), owner ATK, slash + knock flags without bit 8",
			sm.heading.distance_to(m.aim) < 1e-4 and sm.scale_max == 1.0 and sm.atk == m.atk and sm.flags == 0x40020022 and not (sm.flags & 8), "%x" % sm.flags)
		th.check("Sickle Moon: Bound Spells id 1883, caster = the imp", CharlotteBound.spell_of(sm) == 1883 and CharlotteBound.caster_of(sm) == m)
		th.check("Sickle Moon: not breakable (no hurt_rect / take_player_hit, rule 9)", not sm.has_method("hurt_rect") and not sm.has_method("take_player_hit"))
		for i in 30: await physics_frame
		th.check("Sickle Moon: spins in place (no ride for an enemy owner), hurts while spinning", sm.state == 1 and sm.position == at0 and sm.hit_rects().size() == 1)
		for i in 75: await physics_frame
		th.check("Sickle Moon: launched along the aim after 1.5 s", sm.state == 2 and (sm.position - at0).dot(m.aim) > 0.0, "state=%d" % sm.state)
		sm.on_player_hit()
		th.check("Sickle Moon: a player contact ends it (vt+0x80)", sm.state == 3 and not sm.harmful)
		for i in 30: await physics_frame
		th.check("Sickle Moon frees itself after the 0.3 s end", not is_instance_valid(sm))
	for i in 20: await physics_frame
	th.check("back to chase after the 1.5 s hold", m.state == EnemyImp.S_CHASE, "state=%d sub=%d attack clock %f" % [m.state, m.sub, m.attack_t])
	# possession
	m.state = EnemyImp.S_POSSESS
	m.sub = 0
	var latched := -1
	var shake_x := 0.0
	var shake_y := 0.0
	var step := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var side := [0.0, 0.0, 0.0]
	var home_ok := true
	for i in 900:
		await physics_frame
		if m.sub == 2:
			shake_x = maxf(shake_x, absf(m._bob_offset.x))
			shake_y = maxf(shake_y, absf(m._bob_offset.y))
		if m.sub == 3:
			var k := 0 if m.t < 0.7 else (1 if m.t < 1.4 else 2)
			if m.t < 2.1:
				step[k] = m.acc
				side[k] = -1.0 if p.position.x - m.position.x < 0.0 else 1.0
		if m.sub == 4 and m.held == null and m.t > 0.0:   # t == 0: the frame sub 3 handed over (acc 0)
			var v0: Vector2 = m.vel - m.acc / 60.0   # undo this frame's integration and move: the Think saw v0 and the old position
			var to: Vector2 = p.position - (m.position - m.vel / 60.0)
			if to.length() > 12.0 and (m.acc + v0).distance_to(to.normalized() * 100.0) > 1.0:
				if home_ok: print("  homing mismatch ", m.acc + v0, " ", to.normalized() * 100.0, " t=", m.t)
				home_ok = false
		if m.held != null and latched < 0: latched = i
		if latched >= 0 and i - latched > 30: break
	th.check("possession: homes in and latches", latched > 0 and p.possessed_by == m and p.forced_dir != 0, str(latched))
	# Think sub 5: part 1 (smoke anim 1) shown on top, part 0 keeps flapping (anim 0)
	th.check("latched: smoke part 1 shown, body keeps anim 0", m.smoke_spr != null and m.smoke_spr.visible and m.smoke_spr.animation == &"a001" and m.spr.visible and m.spr.animation == &"a000", "%s %s" % [m.spr.animation, m.smoke_spr.animation if m.smoke_spr else "-"])
	th.check("possession shake is vertical, 12 px", shake_x == 0.0 and shake_y > 10.0 and shake_y <= 12.0, str(shake_y))
	th.check("possession steps: acc.x -80 away, then (0, -80), then (80 towards, 80)",
		step[0].x == -80.0 * side[0] and step[1] == Vector2(0, -80) and step[2] == Vector2(80.0 * side[2], 80), str(step) + str(side))
	th.check("possession homing: acc = dir x 100 - v", home_ok)
	th.check("held: sits 8 px above the target", m.position.distance_to(p.position + Vector2(0, -8)) < 2.0, str(m.position - p.position))
	for i in 200:
		await physics_frame
		if p.possessed_by == null: break
	th.check("released after 3 s, back to chase", p.possessed_by == null and p.forced_dir == 0 and m.state == EnemyImp.S_CHASE)
	# a hit during the possession frees the player
	m.state = EnemyImp.S_POSSESS
	m.sub = 0
	for i in 900:
		await physics_frame
		if m.held != null: break
	# driver 0x8232a898: petrified -> the held player is released, state 4
	m.petrified = true
	await physics_frame
	th.check("petrified: releases the player, state 4", p.possessed_by == null and m.held == null and m.state == EnemyImp.S_CHASE, "state=%d" % m.state)
	m.petrified = false
	# destructor 0x82329fe0: a removed imp releases the player
	var q := _make(p, 1)
	await physics_frame
	q.state = EnemyImp.S_POSSESS   # latched state set by hand (the homing above is random in length)
	q.sub = 6
	q.held = p
	p.possessed_by = q
	p.forced_dir = 1
	var was_held := p.possessed_by == q
	q.queue_free()
	await physics_frame
	th.check("removed while holding: the player is released", was_held and p.possessed_by == null and p.forced_dir == 0, "%s %s %d" % [was_held, p.possessed_by, p.forced_dir])
	m.state = EnemyImp.S_POSSESS
	m.sub = 0
	for i in 900:
		await physics_frame
		if m.held != null: break
	m.max_hp = 50.0
	m.hp = 50.0
	th.check("possession: harmless (+0xf435) while held", m.harmless and m.contact_boxes().is_empty())
	m.attack_t = 5.0
	m.receive_hit(1.0)
	th.check("hit frees the player (0x8232a738: clock 0, bob 16, state 4)", p.possessed_by == null and m.state == EnemyImp.S_CHASE and m.attack_t == 0.0 and m.bob == EnemyImp.BOB)
	# vt+0x84 0x8232a858: only from sub 2 on; a hit in the 1 s stop (sub 1) does not end the possession
	m.state = EnemyImp.S_POSSESS
	m.sub = 0
	await physics_frame
	await physics_frame
	var sub1 := m.sub
	m.receive_hit(1.0)
	th.check("hit in possession sub 1: no abort", sub1 == 1 and m.state == EnemyImp.S_POSSESS, "sub=%d state=%d" % [sub1, m.state])
	for i in 70: await physics_frame
	th.check("possession sub 2 reached", m.sub == 2, "sub=%d" % m.sub)
	m.receive_hit(1.0)
	th.check("hit in possession sub 2: abort -> 4", m.state == EnemyImp.S_CHASE)
	var par := m.get_parent()
	var before := par.get_child_count()
	m.receive_hit(9999.0)
	th.check("death: knocked up and away", m.state == EnemyImp.S_DEAD and m.vel.y < 0.0)
	th.check("death: flap frozen at the entry (part +0x4c = 0 = play mode hold)", m.spr.speed_scale == 0.0)
	th.check("death: smoke part hidden by the release", m.smoke_spr == null or not m.smoke_spr.visible)
	var obj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/imp/object.json"))
	var pv_ok := true
	for i in 18:
		var fr: Dictionary = obj.frames[i]
		var want_p := Vector2(14, 16) if i < 6 else Vector2(8, 8)
		if Vector2(fr.px, fr.py) != want_p: pv_ok = false
	th.check("baked OPD pivots: body frames (14, 16), smoke frames (8, 8) = BODY_PIVOT / SMOKE_PIVOT", pv_ok and EnemyImp.BODY_PIVOT == Vector2(-14, -16) and EnemyImp.SMOKE_PIVOT == Vector2(-8, -8))
	await physics_frame
	await physics_frame
	var blobs := 0
	var sparks := 0
	for c in par.get_children():
		if c is FxBlob:
			blobs += 1
			if c.z_index != DrawOrder.FRONT: blobs += 100   # layer 5
		if c is FxSprite:
			sparks += 1
			var ref := FxSprite.spark(par, 0, Vector2.ZERO, 5, EnemyImp.SPARK_PAL)   # cached additive row-6 material (ctor 0x8222d4d0 + 0x8232dc80)
			if c.material != ref.material or c.material == Dust.shift_material(EnemyImp.SPARK_PAL) or c.material.get_shader_parameter("palette_offset") != 6: sparks += 100
			ref.free()
	# 2 frames: each frame one blob emitter (first blob at once, 6 over 0.5 s) and one 1-spark emitter
	th.check("death smoke: blob + spark emitter every state 9 frame (0x8232db30 / 0x8232dd80)", blobs == 2 and sparks == 2 and par.get_child_count() > before, "sparks=%d blobs=%d" % [sparks, blobs])
	for i in 30: await physics_frame
	th.check("death fade: colour (c, c, c, c) (RGB darkens with the alpha), optcam amount = t", absf(m.modulate.r - m.modulate.a) < 0.001 and m.modulate.a < 0.7 and absf(m.cloak - m.t) < 0.05, "%s cloak %f t %f" % [m.modulate, m.cloak, m.t])
	for i in 40: await physics_frame
	th.check("gone after 1 s", m.removed and not m.visible)
	for i in 300: await physics_frame
	var left := 0
	for c in par.get_children():
		if c is FxBlob or c is FxBurst or c is FxSprite: left += 1
	th.check("death smoke frees itself (5 s after)", left == 0, "left=%d" % left)
	# target point 0x82448730 (player box centre, here 30 px above the feet): the range and room tests use it, not the feet
	var tps := GDScript.new()
	tps.source_code = "extends Node2D\nvar dead := false\nfunc target_point() -> Vector2: return position + Vector2(0, -30)\n"
	tps.reload()
	var tn: Node2D = tps.new()
	tn.position = Vector2(5000, 300)
	root.add_child(tn)
	var r := _make(tn, 1)
	r.room_at = func(q: Vector2) -> int: return 0 if q.y < 560.0 else 1   # a room edge between the target point and the feet
	r.home_room = 0
	for i in 3: await physics_frame
	tn.position = Vector2(450, 300 + 270)   # feet: dy 270 (> 256) and in room 1; body centre: dy 240, room 0
	await physics_frame
	await physics_frame
	th.check("range + room test by the target point (body centre), not the feet", r.state == EnemyImp.S_CHASE, "state=%d" % r.state)
	th.check("chase d = target point - body", r._rel().distance_to(tn.position + Vector2(0, -30) - r.position) < 0.01, str(r._rel()))
	# possession replaces the whole player input (poll 0x824495e8): forced bit only (1 left, 2 right), no presses, no analog
	GameInput.setup()
	Input.action_press(&"jump")
	Input.action_press(&"attack")
	GameInput.forced_active = true
	GameInput.forced_side = 1
	th.check("possession input: right held, jump / attack / left dead, axis = forced side", GameInput.held(&"right") and not GameInput.held(&"left") and not GameInput.held(&"jump") and not GameInput.held(&"attack") and not GameInput.just(&"jump") and GameInput.axis(&"left", &"right") == 1.0 and GameInput.axis(&"up", &"down") == 0.0)
	GameInput.forced_side = -1
	th.check("possession input: forced left", GameInput.held(&"left") and not GameInput.held(&"right") and GameInput.axis(&"left", &"right") == -1.0)
	GameInput.forced_active = false
	th.check("input back after the release", GameInput.held(&"jump") and GameInput.held(&"attack"))
	Input.action_release(&"jump")
	Input.action_release(&"attack")
	# escape counter (0x8224fc58 -> +0xf40c; 10 fresh presses release, 0x8232a738): fresh = a bit newly set against the last mask
	var u := _make(p, 1)
	await physics_frame
	u.state = EnemyImp.S_POSSESS
	u.sub = 6
	u.held = p
	p.possessed_by = u
	u.esc_n = 0
	u.esc_mask = 0
	u.t = 0.0
	var freed_at := -1
	for i in 12:
		Input.action_press(&"attack")
		await physics_frame
		await physics_frame
		Input.action_release(&"attack")
		await physics_frame
		if freed_at < 0 and p.possessed_by == null: freed_at = i + 1
	th.check("escape: ten fresh presses free the player (a held button counts once)", freed_at == 10 and u.state == EnemyImp.S_CHASE, "freed at press %d, state %d" % [freed_at, u.state])
	# RQ-imp-1: Start is one of the 13 buttons; Back never is, not even with an action mapped to it
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	InputMap.action_add_event(&"attack", back)
	var freed := []
	for b in [JOY_BUTTON_BACK, JOY_BUTTON_START]:
		u.state = EnemyImp.S_POSSESS
		u.sub = 6
		u.held = p
		p.possessed_by = u
		u.esc_n = 0
		u.esc_mask = 0
		u.t = 0.0
		for i in 10:
			for down in [true, false]:
				var ev := InputEventJoypadButton.new()
				ev.button_index = b
				ev.pressed = down
				Input.parse_input_event(ev)
				Input.flush_buffered_events()
				await physics_frame
				await physics_frame
		freed.append(p.possessed_by == null)
	th.check_eq("ten Back presses (attack mapped to it) keep the player, ten Start presses free it", freed, [false, true])
	InputMap.action_erase_event(&"attack", back)
	# Flame blob wobble (0x82497288): 0.3 px per tick across the drift; a straight-up drift (0, -1) without damping moves sideways too
	var bl := FxBlob.spawn(root, Vector2(100, 100), Vector2(0, -1), Vector2.ONE, FxBlob.COLOR, 5.0)
	bl.wob_phase = 0.0
	bl.wob_rate = 0.0   # w = cos(0) = 1: x step = -n.y x 0.3 = +0.3 per tick
	await physics_frame
	await physics_frame
	th.check("flame blob wobble: 0.3 px per tick across the drift (n = (0, -1) -> +x)", bl.position.x > 100.4 and bl.position.x < 100.8, str(bl.position))
	bl.queue_free()
	# PS3-imp-2: approach / latch target = standing box centre x + top (+ draw offset), never the crouch or frame box
	var rp := Player.new()
	root.add_child(rp)
	rp.set_physics_process(false)
	rp.position = Vector2(500, 300)
	var stand_top := Vector2(500, 300) + Vector2(Player.BODY_BOX.get_center().x, Player.BODY_BOX.position.y)
	th.check("target top: standing", u._box_top(rp).distance_to(stand_top) < 0.01, str(u._box_top(rp)))
	rp.crouching = true
	th.check("target top: crouched player still uses the standing box (crouch box top differs)", rp.body_rect().position.y != Player.BODY_BOX.position.y + 300.0 and u._box_top(rp).distance_to(stand_top) < 0.01, "%s %s" % [rp.body_rect(), u._box_top(rp)])
	rp.draw_offset = Vector2(0, -40)
	th.check("target top: draw offset on adds it", u._box_top(rp).distance_to(stand_top + Vector2(0, -40)) < 0.01, str(u._box_top(rp)))
	rp.draw_offset = Vector2.ZERO
	th.check("target top: draw offset off adds nothing", u._box_top(rp).distance_to(stand_top) < 0.01, str(u._box_top(rp)))
	rp.queue_free()
	# vt+0x9c 0x8232e238 takes the part's drawn point (position + bob / shake offset): the box moves with the picture
	var bo := _make(p, 0)
	bo._bob_offset = Vector2.ZERO
	var b0: Rect2 = bo.boxes()[0]
	bo._bob_offset = Vector2(0, 13)
	th.check_eq("the box bobs with the body", (bo.boxes()[0] as Rect2).position - b0.position, Vector2(0, 13))
	bo.queue_free()
	th.finish()
