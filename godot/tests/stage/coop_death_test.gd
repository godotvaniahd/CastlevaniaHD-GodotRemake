# Headless test: godot --headless --path godot --script res://tests/stage/coop_death_test.gd   (roadmap M5/08, 09, 10)
# Co-op first death -> grave once -> skeleton after 2.0 s; skeleton form (100 HP, bonuses cleared, skl_pl sprite, bone throw, no items); skeleton death ->
# respawn at its grave (else the start point) with the 3:00 penalty; Water of Life pickup / range / revive. Two local players stand in for the network layer.
extends SceneTree
var th := TestHarness.new(self)

func _mk(n: int) -> Array:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var ps: Array = []
	for i in n:
		var p := Player.new()
		p.hit = hit
		root.add_child(p)
		p.set_physics_process(false)
		ps.append(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", ps)
	for p in ps:
		var pd := PlayerDamage.new()
		p.add_child(pd)
		pd.setup(p, so)
		pd.set_physics_process(false)
		p.damage = pd
	var hud := Hud.create(ps)
	root.add_child(hud)
	var s := StageSession.new()
	root.add_child(s)
	s.setup(ps, so, hud)
	return [ps, so, s, hud, hit]

func _place(p: Player, at: Vector2) -> void:
	p.position = at
	p.fx = at.x
	p.fy = at.y
	p.on_ground = true
	p.vel = Vector2.ZERO

func _kill(p: Player) -> void:
	p.damage.take_hit(100000.0, 0.0, false, 0x40000009, false)
	for _i in 200:
		p._physics_process(1.0 / 60.0)
		if p.down:
			return

func _run(cd: CoopDeath, secs: float) -> void:
	for _i in int(secs * 60.0):
		cd.step(1.0 / 60.0)

func _initialize() -> void:
	_go()

func _go() -> void:
	await process_frame
	await th.setup()
	# ---- solo: no co-op node, no skeleton
	var a := _mk(1)
	th.check("solo: no CoopDeath, is_skeleton false", a[2].coop_death == null and not a[2].is_skeleton(a[0][0]))
	# ---- co-op
	var b := _mk(2)
	var ps: Array = b[0]
	var s: StageSession = b[2]
	var hud: Hud = b[3]
	var hit: StageHit = b[4]
	var so: StageObjects = b[1]
	var cd: CoopDeath = s.coop_death
	th.check("coop: CoopDeath exists", cd != null)
	cd.local_slots = [0, 1]
	var st := so.start_point(0)
	_place(ps[0], st)
	_place(ps[1], st + Vector2(200, 0))
	ps[0]._physics_process(1.0 / 60.0)   # settle on the floor
	var p0: Player = ps[0]
	var death_spot: Vector2
	_kill(p0)
	death_spot = p0.position
	th.check("first death: down, not a skeleton, run not over", p0.down and not SkeletonForm.is_skeleton(p0) and s.result == 0)
	_run(cd, 0.5)
	th.check("grave spawned once at down", cd.graves.size() == 1 and cd.graves[0].player == 0)
	_run(cd, 1.0)
	th.check("still one grave, still down before 2.0 s", cd.graves.size() == 1 and p0.down and not SkeletonForm.is_skeleton(p0))
	var pen0 := hud.penalty_true
	_run(cd, 0.6)
	th.check("2.0 s after down: skeleton, HP = max = 100, alive", SkeletonForm.is_skeleton(p0) and p0.hp == 100.0 and p0.max_hp == 100.0 and not p0.dead and not p0.down, str(p0.hp))
	th.check("normal death cost no time", hud.penalty_true == pen0)
	th.check("respawn where it died (normal-death branch)", p0.position.distance_to(death_spot) < 1.0, str(p0.position, death_spot))
	th.check("equipment bonuses cleared", p0.equip_stat.is_empty() and p0.equip_def == 0.0)
	th.check("skl_pl sprite", p0.spr.sprite_frames.has_animation("a008") and p0.spr.sprite_frames.get_animation_names().size() == 9, str(p0.spr.sprite_frames.get_animation_names().size()))
	th.check("post-respawn invulnerable", p0.damage.invincible())
	# anim mapping (0x8244a250)
	th.check("anim map: jump 0x1c/0x22 -> 6, crouch 0x14 -> 8, slide 0x17 -> 7, walk 9 -> 0, throw 0x49 -> 5, other -> 2",
		SkeletonForm.skl_anim(0x1c) == 6 and SkeletonForm.skl_anim(0x22) == 6 and SkeletonForm.skl_anim(0x14) == 8 and SkeletonForm.skl_anim(0x17) == 7
		and SkeletonForm.skl_anim(9) == 0 and SkeletonForm.skl_anim(0x49) == 5 and SkeletonForm.skl_anim(1) == 2)
	# ---- bone throw
	var thr: SkeletonThrow = p0.soul as SkeletonThrow
	th.check("soul host is the throw", thr != null and p0.attack == null)
	th.check("B does nothing", not thr.request(0) and not thr.casting)
	thr._xy = true
	var ok := thr.request(0)
	thr._xy = false
	th.check("X / Y starts the throw (anim 5, 50 ticks)", ok and thr.casting and thr.cast_opd == 5 and thr.cast_ticks == 50.0)
	thr._cast_step(0.05)
	th.check("no bone before 0.1 s", thr.shots.is_empty())
	thr._cast_step(0.06)
	th.check("one bone at 0.1 s", thr.shots.size() == 1)
	var bone = thr.shots[0]
	th.check("bone is the level-1 skeleton soul bone: damage 6 + 0.34375 x 5", bone is SomaSoulShot and absf(bone.power - 7.71875) < 0.01, str(bone.power))
	th.check("bone type 0, vx +-60, vy -179.6", bone.type == 0 and absf(absf(bone.vel.x) - 60.0) < 0.01 and absf(bone.vel.y + 179.6) < 0.01, str(bone.vel))
	th.check("re-hit 0.417 s", absf(float(bone.get_meta("rehit_time")) - 25.0 / 59.94) < 0.01, str(bone.get_meta("rehit_time")))
	th.check("bone cast from the body centre", bone.position.distance_to(p0.target_point()) < 1.0)
	for _i in 12:
		thr._cast_step(0.1)
	th.check("throw ends at the anim end", not thr.casting)
	# ---- items refused
	th.check("item use refused for a skeleton", not UseItem.use(p0, p0.save, 1))
	# ---- skeleton death: grave, penalty, respawn at the grave
	_place(p0, death_spot + Vector2(300, 0))
	p0.damage.post_inv = 0.0; p0.damage.rehit_list.clear()
	var grave: Grave = cd.graves[0].grave
	for _i in 120:
		grave.step(1.0 / 60.0)
	th.check("grave landed with a valid respawn point", grave.is_valid() and grave.parts[grave.active].landed and grave.respawn_point() != Vector2.INF)
	var gp := grave.respawn_point()
	var pen := hud.penalty_true
	p0.damage.take_hit(100000.0, 0.0, false, 0x40000009, false)
	for _i in 200:
		p0._physics_process(1.0 / 60.0)
		if p0.down:
			break
	_run(cd, 0.1)
	th.check("skeleton death: 3:00 penalty", absf(hud.penalty_true - pen - 180.0) < 0.01, str(hud.penalty_true - pen))
	_run(cd, 2.1)
	th.check("skeleton death: respawn at its grave, still a skeleton, HP 100", SkeletonForm.is_skeleton(p0) and p0.position.distance_to(gp) < 1.0 and p0.hp == 100.0 and not p0.dead, str(p0.position, gp))
	th.check("no second grave for a skeleton", cd.graves.size() == 1)
	# ---- grave with no ground falls back to the start point
	var g2 := Grave.new()
	g2.setup(hit, 0, Vector2(500, hit.h * 16 + 400), Vector2(500, hit.h * 16 + 400), 0)
	th.check("grave without ground is off (no respawn point)", not g2.is_valid() and g2.respawn_point() == Vector2.INF)
	cd.graves.append({"player": 0, "grave": g2})   # newest grave is invalid: 0x82378650 skips it and takes the older valid one
	th.check("an invalid newer grave is skipped", cd.grave_point(0) == gp)
	cd.graves.clear()
	cd.graves.append({"player": 0, "grave": g2})
	th.check("no valid grave -> none", cd.grave_point(0) == Vector2.INF)
	_place(p0, death_spot + Vector2(300, 0))
	cd.respawn(0, p0, true)
	th.check("respawn without a valid grave = start point slot % count", p0.position == so.start_point(0), str(p0.position))
	# look rule
	th.check("grave look: 2 every 13th / char 0xb, 1 DLC, else 0", Grave.look_for(12, 1, false) == 2 and Grave.look_for(0, 0xb, false) == 2 and Grave.look_for(3, 1, true) == 1 and Grave.look_for(3, 1, false) == 0)
	# merge of part B
	var g3 := Grave.new()
	g3.setup(hit, 0, st, st + Vector2(10, 0), 0)
	th.check("part B within 24 px of A is off", g3.parts[0].on and not g3.parts[1].on)
	# ---- Water of Life
	var p1: Player = ps[1]
	th.check("pickup sets the flag (non-skeleton)", cd.pick_up(p1, CoopDeath.WATER_ID) and SkeletonForm.holds_water(p1))
	th.check("a skeleton's pickup is lost", not cd.pick_up(p0, CoopDeath.WATER_ID) and not SkeletonForm.holds_water(p0))
	_place(p1, Vector2(1000, 1000))
	_place(p0, Vector2(1000, 1000) + Vector2(25, 0))
	th.check("out of range 25 px: no target", cd.water_target(1) == -1)
	_place(p0, Vector2(1000, 1000) + Vector2(24, 8))
	th.check("range 24 / 8: target slot 0", cd.water_target(1) == 0)
	cd._show_prompt(0)
	th.check("prompt: RT bubble over the target", cd.prompt != null and cd.prompt.visible and cd.prompt.target == p0)
	_place(p0, Vector2(1000, 1000) + Vector2(24, 9))
	th.check("dy 9: no target", cd.water_target(1) == -1)
	cd._show_prompt(-1)
	th.check("prompt hides without a target", not cd.prompt.visible)
	_place(p0, Vector2(1010, 1000))
	p0.mp = 37.0
	p0.damage.post_inv = 0.0; p0.damage.rehit_list.clear()
	var used := []
	cd.water_used.connect(func(u, t): used.append([u, t]))
	SePlayer.played.clear()
	cd.use_water(1, 0)
	th.check("use: SE 0x187 (SE_PL_REVIBE) played", "SE_PL_REVIBE" in SePlayer.played, str(SePlayer.played))
	th.check("use: flag cleared, message sent, target revived", used == [[1, 0]] and not SkeletonForm.holds_water(p1) and not SkeletonForm.is_skeleton(p0))
	th.check("revive: full max HP, normal sprite, MP unchanged, bonuses restored path", p0.hp == p0.max_hp and p0.max_hp > 100.0 and p0.spr.sprite_frames.get_animation_names().size() > 9 and p0.mp == 37.0, str(p0.max_hp))
	th.check("revive: attack and soul host back, no stay-behind throw", p0.attack == null and p0.soul == null)
	th.check("revive stays where it stands", p0.position == Vector2(1010, 1000))
	th.check("the revive's voice is due in 1.0 s", is_equal_approx(cd.recs[0].voice_t, 1.0))
	SePlayer.played.clear()
	p0.dead = true
	cd._death_step(0, p0, 1.1)
	p0.dead = false
	cd._death_step(0, p0, 1.1)
	th.check("dead when it is due: silent, and not made up for", not SePlayer.played.any(func(c): return c.contains("REVIV")), str(SePlayer.played))
	th.check("no second use without the flag", (func(): cd.use_water(1, 0); return used.size() == 1).call())
	# blue chest delivery: the open anim's give puts the flag on a living collector, not in the inventory; a skeleton's pickup is lost
	var chest := GimmickChest.new()
	chest._give(p1, GimmickChest.WATER_OF_LIFE)
	th.check("chest give: flag set, no inventory entry", SkeletonForm.holds_water(p1) and p1.get("inventory") == null)
	SkeletonForm.become(p0)
	chest._give(p0, GimmickChest.WATER_OF_LIFE)
	th.check("chest give to a skeleton: lost", not SkeletonForm.holds_water(p0))
	# skeleton hooks: the skl_pl frame offsets are kept (0x82449c30 zeroes the palette row, not the offsets; V 2026-11-29: zeroed = sunk into the floor), no pause menu
	p0.facing = 1
	p0._place_sprite()
	var sk_off: Vector2 = p0.spr.sprite_frames.get_meta("offsets")[p0.spr.animation][p0.spr.frame]
	var tx := p0.spr.sprite_frames.get_frame_texture(p0.spr.animation, p0.spr.frame)
	th.check("skeleton: frame offset kept, feet on the floor", p0.spr.position.y == sk_off.y and absf(sk_off.y + tx.get_image().get_used_rect().end.y) <= 2.0, str(p0.spr.position))
	var sm := StageMenu.new()
	root.add_child(sm)
	sm.setup(p0, null)
	th.check("skeleton: pause menu does not open", sm.open_pause() == null)
	sm.setup(p1, null)
	var pm := sm.open_pause()
	th.check("living player: pause menu opens", pm != null)
	if pm != null:
		pm.queue_free()
	# boss chest: stage result 1 revives every local skeleton (0x824470b8), result -2 / 0 does not
	SkeletonForm.become(p1)
	p1.position = Vector2(1100, 1000)
	cd.local_slots = [0, 1]
	cd.session.result = 0
	cd.step(1.0 / 60.0)
	th.check("no clear: skeleton stays", SkeletonForm.is_skeleton(p1))
	cd.session.result = 1
	cd.step(1.0 / 60.0)
	th.check("result 1 (boss chest): skeleton revived at full HP where it stands", not SkeletonForm.is_skeleton(p1) and p1.hp == p1.max_hp and p1.position == Vector2(1100, 1000))
	# game over: everyone dead or skeleton
	var c := _mk(2)
	var s2: StageSession = c[2]
	s2.coop_death.local_slots = [0, 1]
	SkeletonForm.become(c[0][1])
	c[0][0].dead = true
	th.check("all dead or skeleton -> all_dead()", s2.all_dead())
	th.finish()
