# Headless test: godot --headless --path godot --script res://tests/survival/survival_replay_test.gd
# Survival online attack replay (docs/SURVIVAL.md RP-1..6, roadmap M5/28): the owner records an attack, the reliable ordered ATK message (at most 32 records per PLAYER tick, relayed
# by the host above 2 consoles) carries it, the receiver spawns the same class on the copy, judges it on the VICTIM's console (Pvp.victim_hit + PVP_REPORT), and breaks bones / scythes
# of other players locally. The Gergoth soul beam stops at another player's shield guard region in Survival only. Three consoles over localhost ENet in one SceneTree.
extends SceneTree
var th := TestHarness.new(self)
var port := 25100

func _round(p: int) -> Array:
	var t := [th.net_node("H%d" % p), th.net_node("C%d_1" % p), th.net_node("C%d_2" % p)]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "survival": true}, p)
	for i in 2:
		var c: NetSession = t[1 + i]
		c.char_id = 11 if i == 1 else 1
		c.join_lobby("127.0.0.1", p)
		await th.wait_until(func(): return t[0].roster.size() == 2 + i and c.in_team)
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
		StageSession.play_mode = n.play_mode()
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_00", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	return [t, ld]

func _bone(at: Vector2, power := 40.0) -> SomaSoulShot:
	var b := SomaSoulShot.new()
	b.position = at
	b.facing = 1
	b.type = 0
	b.power = power
	b.spin = 5.0
	return b

func _copies(l: StageLoader) -> Array:   # the replayed objects of this console's stage
	return l.objs.bones.filter(func(b): return is_instance_valid(b) and b.has_meta(AttackReplay.COPY))

func _swings(l: StageLoader) -> Array:   # replayed swings on the copy of A
	return l.players[0].get_children().filter(func(n): return n is ReplaySwing)

func _clear(l: StageLoader) -> void:
	for b in _copies(l):
		b.queue_free()
	l.objs.bones = l.objs.bones.filter(func(b): return is_instance_valid(b) and not b.is_queued_for_deletion())

func _heal(p: Player) -> void:   # the victim: no invincibility left, full HP
	p.damage.post_inv = 0.0; p.damage.rehit_list.clear()
	p.hurt_t = 0.0
	p.knock = false
	p.hp = p.max_hp

## Before a case: what is left of the last attack goes from B's world, then B is reset. A late second hit of it knocked B down in 1 of about 15 loaded runs,
## and the protection after that made the next attack miss.
func _settle(b: StageLoader, bp: Player) -> void:
	for n in b.objs.get_parent().find_children("*", "ReplayVictim", true, false):
		n.get_parent().queue_free()
	await th.step(2)
	_heal(bp)

func _swing(p: Player, type := WeaponTypes.SWORD) -> ItemDef:   # starts a swing with the first weapon of `type` that really swings (a casting row does not); returns it
	for r in 400:
		var d := ItemDef.of(51 + r)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == type and d.soma_opd() >= 0:
			p.attack.set_weapon(d)
			if p.attack.request(0) and p.attack.attacking:
				return d
			p.attack.cancel()
			p.attack.cooldowns = [0.0, 0.0]
	return null

func _in_world(l: StageLoader, cls: Script, copies: bool) -> Array:   # objects of one class in this console's world: replayed copies, or the owner's own
	return l.objs.get_parent().get_children().filter(func(n): return is_instance_valid(n) and n.get_script() == cls and n.has_meta(AttackReplay.COPY) == copies and not n.is_queued_for_deletion())

func _free_all(l: StageLoader) -> void:
	for n in l.objs.get_parent().get_children():
		if n is WeaponThrown or n is WeaponTomahawk or n is WeaponNunchaku or n is WeaponSlash or n is WeaponGunShot or n.has_meta(AttackReplay.OWNED) or n.has_meta(AttackReplay.COPY):
			n.queue_free()

func _on(p: Player, target: Rect2) -> void:   # steps the player's body onto a box
	p.position += target.get_center() - p.body_rect().get_center()

## One weapon cast class: A fires it, B spawns the same class from the record and is hurt on its own console only; A's attacker-side PvP walk skips the recorded object.
func _cast_case(label: String, cls: Script, fire: Callable, ld: Array, ends: bool, hold := -1.0) -> void:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	_free_all(a)
	_free_all(b)
	await _settle(b, bp)
	var hp0 := bp.hp
	fire.call()
	var mine := _in_world(a, cls, false)
	th.check("%s: A made its object" % label, not mine.is_empty())
	if mine.is_empty():
		return
	var o: Node2D = mine[0]
	var snap: Dictionary = o.get_meta("snap", {})
	th.check("%s: the owner's object is marked recorded (no VIS mirror, no PvP walk)" % label, o.has_meta(AttackReplay.OWNED) and bool(snap.get("replayed", false)))
	var pt: Rect2 = a.players[1].body_rect()
	th.check("%s: A's PvP walk skips it" % label, not ap.attack._apply_boxes([pt], {}, snap) and not ap.attack.skip_pvp)
	th.check("%s: B spawns the same class from the record" % label, await th.wait_for(func(): return not _in_world(b, cls, true).is_empty(), 120))
	var cp := _in_world(b, cls, true)
	if cp.is_empty():
		return
	var c: Node2D = cp[0]
	th.check("%s: the copy is the visible one" % label, c.visible and c.has_meta(NetVisuals.REPLICA))
	if label == "slash":
		c.t = 0.0   # the slash only hits for 0.09 s: keep its window open while the test walks B onto it
	if hold >= 0.0:   # a short-lived object: freeze its copy at this age while B walks onto it
		c.age = hold
		c.set_physics_process(false)
	th.check("%s: the copy has a hit region" % label, await th.wait_for(func(): return not c.hit_rects().is_empty(), 60))
	if not c.hit_rects().is_empty():
		_on(bp, c.hit_rects()[0])
	th.check("%s: B loses HP on its own console" % label, await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
	th.check("%s: A untouched" % label, ap.hp == ap.max_hp)
	var cref: WeakRef = weakref(c)   # the copy frees itself at its end: the wait must not capture the freed node
	if ends:
		th.check("%s: the copy ends on its first contact" % label, await th.wait_for(func(): return cref.get_ref() == null or cref.get_ref().hit_rects().is_empty(), 30))
	_free_all(a)
	_free_all(b)

func _box1_frame(p: Player) -> Array:   # [anim, frame] of the body sprite with an attack box (box 1), [] without
	var f := p.spr.sprite_frames
	for n in f.get_animation_names():
		for i in f.get_frame_count(n):
			if HitCheck.frame_boxes(f, n, i).size() > 1:
				return [n, i]
	return []

func _bodies(l: StageLoader, slot := 0) -> Array:
	return l.players[slot].get_children().filter(func(n): return n is ReplayBody and not n.is_queued_for_deletion())

func _fuma_body(c: StageLoader, b: StageLoader) -> void:
	var owner: Player = c.players[2]
	var victim: Player = b.players[1]
	th.check_eq("Fuma on C and his copy on B", [owner.def.key, b.players[2].def.key], ["Fuma", "Fuma"])
	owner.set_physics_process(false)
	for id in [0x20, 0x2d, 0x2e]:
		var spin: bool = id == 0x20
		var anim := StringName("a%03d" % owner.def.opd_of(id))
		owner.spr.animation = anim
		owner.spr.pause()
		owner.kick_vx = Player.KICK_VX if id == 0x2e else 0.0
		for f in owner.spr.sprite_frames.get_frame_count(anim):
			owner.spr.frame = f
			if owner.attack_rect() != null:
				break
		th.check("Fuma attack frame %s" % anim, owner.attack_rect() != null)
		_heal(victim)
		var hp := victim.hp
		victim.position = Vector2(-3000, -3000)
		owner._kick_touches(spin)
		owner._kick_touches(spin)
		var arrived := await th.wait_for(func(): return not _bodies(b, 2).is_empty(), 120)
		th.check("C through host to B %s" % anim, arrived)
		if not arrived:
			continue
		var box: ReplayBody = _bodies(b, 2)[0]
		var judge := box.get_child(0) as ReplayVictim
		th.check_eq("Fuma mask, power, owner and count %s" % anim, [judge.flags, judge.power, judge.attacker, _bodies(b, 2).size()], [0x80020024, float(int(owner.attack.strength) + 1) if spin else owner.kick_power(), 2, 1])
		th.check_near("Fuma cooldown %s" % anim, judge.rehit, 0.1668 if spin else 0.1, 0.00001)
		th.check("remote Fuma region %s" % anim, await th.wait_for(func(): return not box.rects().is_empty(), 60))
		if not box.rects().is_empty():
			_on(victim, box.rects()[0])
			th.check("remote Fuma hurts B %s" % anim, await th.wait_for(func(): return victim.hp < hp, 60))
		owner.spr.animation = &"a001"
		th.check("remote Fuma ends %s" % anim, await th.wait_for(func(): return _bodies(b, 2).is_empty(), 120))
	owner.set_physics_process(true)

## Batch A (docs/SURVIVAL.md "Build status"): the other weapon types, the weapon cast objects, the kick / spin box, VIS / sound suppression and the cut of a swing.
func _weapon_side(ld: Array, net_a: NetSession) -> void:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	if SkeletonForm.is_skeleton(ap):   # the skeleton test above left A in its bone-thrower form
		SkeletonForm.revive(ap)
	th.check("A has its weapon kit back", ap.attack != null)
	if ap.attack == null:
		return
	var atk: CharacterAttack = ap.attack
	# every weapon type swings through the same record: an axe (not a sword) with its drawn weapon, cut when the owner is hurt
	_heal(bp)
	var axe := _swing(ap, WeaponTypes.AXE)
	th.check("A starts an axe swing", axe != null)
	if axe != null:
		th.check("the axe swing was recorded (weapon sprite marked)", atk.replayed and atk.spr.has_meta(AttackReplay.OWNED))
		var n_with: int = net_a.vis.collect()[0].size()
		atk.spr.remove_meta(AttackReplay.OWNED)
		var n_without: int = net_a.vis.collect()[0].size()
		atk.spr.set_meta(AttackReplay.OWNED, true)
		th.check("the VIS stream no longer draws a recorded weapon sprite", n_without == n_with + 1, "%d vs %d" % [n_with, n_without])
		th.check("B spawns the axe swing on A's copy", await th.wait_for(func(): return not _swings(b).is_empty(), 120))
		var sw := _swings(b)
		if not sw.is_empty():
			var s: ReplaySwing = sw[0]
			th.check("the replayed weapon is drawn by the copy", s.spr != null and s.spr.sprite_frames == s.sf and s.item_id == atk.weapon_id)
			ap.hurt_t = 0.5   # the owner's code cuts a swing when the player is hurt
			var total := s._total()
			var sref: WeakRef = weakref(s)
			var last := [0.0]
			th.check("the cut reaches B", await th.wait_for(func(): last[0] = sref.get_ref().tick if sref.get_ref() != null else last[0]; return sref.get_ref() == null or sref.get_ref().is_queued_for_deletion(), 120))
			th.check("... before the weapon animation ran out", last[0] < total, "%s of %s" % [last[0], total])
			ap.hurt_t = 0.0
	atk.cancel()
	atk.cooldowns = [0.0, 0.0]
	th.check("a finished swing leaves nothing marked", not atk.replayed and not atk.spr.has_meta(AttackReplay.OWNED))
	await th.wait_for(func(): return _swings(b).is_empty(), 240)
	# sound: a recorded object's cue is not announced (its copy plays it on the other consoles), a plain object's is
	var echoes := [0]
	var on_sound := func(_c, _o): echoes[0] += 1
	ap.sound_made.connect(on_sound)
	var plain := Node2D.new()
	ap.get_parent().add_child(plain)
	Player.attack_cue(plain, "SE_PL_JUMP")
	th.check("an unrecorded object's cue is announced", echoes[0] == 1, str(echoes[0]))
	plain.set_meta(AttackReplay.OWNED, true)
	Player.attack_cue(plain, "SE_PL_JUMP")
	th.check("a recorded object's cue is local only", echoes[0] == 1, str(echoes[0]))
	plain.queue_free()
	ap.sound_made.disconnect(on_sound)
	# the weapon cast classes
	atk.cooldowns = [0.0, 0.0]
	await _cast_case("sickle", WeaponThrown, func(): atk.weapon_row = WeaponThrown.ROWS[0]; WeaponThrown.fire(atk), ld, true)
	await _cast_case("chakram", WeaponThrown, func(): atk.weapon_row = WeaponThrown.ROWS[1]; WeaponThrown.fire(atk), ld, true)
	await _cast_case("tomahawk", WeaponTomahawk, func(): atk.weapon_row = 0x47; WeaponCasts.fire(atk), ld, true)
	await _cast_case("nunchaku", WeaponNunchaku, func(): atk.weapon_row = 0x4c; WeaponCasts.fire(atk), ld, false)
	await _cast_case("gun shot", WeaponGunShot, func(): atk.weapon_row = 0x46; WeaponGunShot.fire(atk), ld, true)
	await _cast_case("slash", WeaponSlash, func(): atk._fire_slash(0, 0.0), ld, false)
	# the kick / spin / art body box: one record per run of the body animation, judged on B
	var fr := _box1_frame(ap)
	th.check("the body sprite has a frame with an attack box", not fr.is_empty())
	if not fr.is_empty():
		_heal(bp)
		var hp0 := bp.hp
		ap.set_physics_process(false)
		ap.spr.animation = StringName(fr[0])
		ap.spr.pause()
		ap.spr.frame = int(fr[1])
		ap._kick_touches()
		ap._kick_touches()
		th.check("the kick walk keeps the PvP skip only for its own walk", not atk.skip_pvp)
		th.check("B spawns one body-box replay on A's copy", await th.wait_for(func(): return not _bodies(b).is_empty(), 120))
		th.check("only one record per run of the animation", _bodies(b).size() == 1, str(_bodies(b).size()))
		if not _bodies(b).is_empty():
			var body: ReplayBody = _bodies(b)[0]
			var victim := body.get_child(0) as ReplayVictim
			th.check_eq("remote kick preserves the entire attack mask", victim.flags, 0x80020044)
			th.check("the copy shows the same box", await th.wait_for(func(): return not body.rects().is_empty(), 60))
			if not body.rects().is_empty():
				_on(bp, body.rects()[0])
			th.check("B loses HP to the kick box on its own console", await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
			th.check("A untouched by its own kick", ap.hp == ap.max_hp)
		ap.spr.animation = &"a001"
		th.check("the replay ends when the animation changes", await th.wait_for(func(): return _bodies(b).is_empty(), 120))
		ap.set_physics_process(true)

func _free_shots(l: StageLoader, classes: Array) -> void:
	for n in l.objs.get_parent().get_children():
		if classes.has(n.get_script()):
			n.queue_free()

## Batch B: one shot class through CharacterSpells._add_shot: A makes it, B spawns the same class from the record (the VISIBLE one, wired to B's stage, owned by A's copy)
## and is hurt on its own console only.
func _shot_case(label: String, cls: Script, make: Callable, ld: Array) -> Node2D:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	var host: CharacterSpells = ap.soul
	_free_shots(a, [cls])
	_free_shots(b, [cls])
	await _settle(b, bp)
	var hp0 := bp.hp
	var s: Node2D = make.call(ap.target_point() + Vector2(0, -3000))
	host._add_shot(s, 2, 0.4)
	th.check("%s: A's object is marked recorded (no VIS mirror, no attacker-side PvP hit)" % label, s.has_meta(AttackReplay.OWNED) and s.has_meta(AttackReplay.ReplayShots.ID))
	th.check("%s: B spawns the same class from the record" % label, await th.wait_for(func(): return not _in_world(b, cls, true).is_empty(), 120))
	var cp := _in_world(b, cls, true)
	if cp.is_empty():
		return null
	var c: Node2D = cp[0]
	th.check("%s: the copy is the visible one, wired to B's stage" % label, c.visible and c.has_meta(NetVisuals.REPLICA) and c.get_meta("rehit_time", 0.0) == 0.4)
	c.set_physics_process(false)   # hold the region still while B steps onto it
	th.check("%s: the copy has a hit region" % label, await th.wait_for(func(): return not c.hit_rects().is_empty(), 60))
	if not c.hit_rects().is_empty():
		_on(bp, c.hit_rects()[0])
	th.check("%s: B loses HP on its own console" % label, await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
	th.check("%s: A untouched" % label, ap.hp == ap.max_hp)
	return c

## Every Soma soul cast through the real `_push`: each recordable shot reaches B as the same class (no script error on either console); returns [souls, recorded, spawned].
func _soul_sweep(ld: Array, net_a: NetSession, net_b: NetSession) -> Array:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var soul: SomaSoulAttack = a.players[0].soul as SomaSoulAttack
	var world_a: Node = a.objs.get_parent()
	var out := [0, 0, 0, []]   # [souls, records, spawned, scripts left unrecorded]
	var consts: Dictionary = SomaSoulAttack.new().get_script().get_script_constant_map()
	var known: Array = consts["SHARED"].duplicate()   # the souls `_push` builds: the IDX_ constants and the shared Charlotte / Alucard objects
	for k in consts:
		if String(k).begins_with("IDX_") and k != "IDX_CAVE_TROLL" and not String(k).begins_with("IDX_LEGION"):
			known.append(consts[k])
	for row in SomaSouls.table():
		var id := int(row.id)
		if not known.has(SomaSouls.local_index(id)):
			continue
		soul.souls.absorbed[id] = 1
		soul.cast_pending = {"id": id, "slot": 0}
		var q0: int = net_a.replay.queue.size()
		var r0: int = net_b.replay.received
		var made: Array = soul._push()
		var n := net_a.replay.queue.size() - q0
		out[0] += 1
		out[1] += n
		await th.wait_for(func(): return net_b.replay.received - r0 >= n, 180)
		out[2] += net_b.replay.received - r0
		for m in made:
			if is_instance_valid(m):
				if not m.has_meta(AttackReplay.OWNED):
					out[3].append(String(m.get_script().resource_path.get_file()))
				m.queue_free()
		for n2 in world_a.get_children() + b.objs.get_parent().get_children():
			if n2.has_meta(AttackReplay.COPY):
				n2.queue_free()
		await process_frame
		if SomaSouls.local_index(id) == SomaSoulCharlotte.YORICK:   # Yorick: the skull starts on the caster's body and is listed in `stage.bones`; it must not hurt its owner
			th.check("Yorick sweep: the caster's own skull did not hurt it", a.players[0].hp == a.players[0].max_hp, str(a.players[0].hp))
	return out

func _mail_case(a: StageLoader, b: StageLoader) -> void:
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	ap.attack.cancel()
	_heal(ap)
	ap.apply_equip(EquipStats.fold([ItemDef.of(551 + 188)]))
	th.check("mail region reaches B", await th.wait_for(func(): return not _regions(b).is_empty(), 60))
	if not _regions(b).is_empty():
		var region: ReplayRegion = _regions(b)[0]
		th.check_eq("mail victim inputs", [region.victim.power, region.victim.flags, region.victim.rehit], [20.0, 0x80000084, 0.5])
		_heal(bp)
		_on(bp, region.boxes()[0])
		th.check("mail damages B on victim console", await th.wait_for(func(): return region.victim._cool > 0 and bp.hp < bp.max_hp, 30))
		th.check("mail never hits A", ap.hp == ap.max_hp)
		ap.spr.rotation = -PI / 3.0
		th.check("rotated mail reaches B as a quad", await th.wait_for(func(): return region.boxes()[0] is HitQuad, 60))
		ap.spr.rotation = 0.0
		th.check("ordinary mail clears previous rotation", await th.wait_for(func(): return region.boxes()[0] is Rect2, 60))
	ap.apply_equip({})
	th.check("mail region expires when unequipped", await th.wait_for(func(): return _regions(b).is_empty(), 60))

func _dragon_case(ld: Array, cls: Script, id: int, level: int, expected: float) -> void:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	var gd := SomaGuardian.new()
	a.objs.get_parent().add_child(gd)
	var souls := SomaSouls.new()
	souls.absorbed[id] = level
	gd.setup(ap, a.objs.get_parent(), souls)
	gd.stage = a.objs
	souls.guardian = id
	_heal(ap)
	ap.mp = ap.max_mp
	gd.frame(1.0 / 60.0, true)
	var source: Node2D = gd.bats[0]
	var label := "dragon %d level %d " % [id, level]
	th.check(label + "replicated", await th.wait_for(func(): return not _in_world(b, cls, true).is_empty(), 120))
	var copies := _in_world(b, cls, true)
	if copies.is_empty():
		gd.queue_free()
		return
	var copy: Node2D = copies[0]
	var judge: ReplayVictim
	for node in copy.get_children():
		if node is ReplayVictim: judge = node
	th.check(label + "victim cooldown", judge != null and is_equal_approx(judge.rehit, expected), str(copy.get_meta("rehit_time")))
	th.check(label + "passive hover", await th.wait_for(func(): return copy.state == 1 and source.state == 1, 120) and copy.hit_rects().is_empty())
	ap.attack.cancel()
	ap.attack.cooldowns = [0.0, 0.0]
	th.check(label + "owner swing", _swing(ap) != null)
	gd._step_bats(1.0 / 60.0)
	th.check(label + "local bite", source.state == 2)
	th.check(label + "remote bite", await th.wait_for(func(): return not copy.hit_rects().is_empty(), 60))
	if judge != null and not copy.hit_rects().is_empty():
		_heal(bp)
		_on(bp, copy.hit_rects()[0])
		th.check(label + "victim judges bite", await th.wait_for(func(): return judge._cool > 0.0 and bp.hp < bp.max_hp, 10))
		th.check(label + "returns to hover", await th.wait_for(func(): return copy.state == 1, 120))
		await physics_frame
		await physics_frame
		th.check(label + "no repeated bite", copy.state == 1 and copy.hit_rects().is_empty())
	gd._stop()
	gd.queue_free()
	for l in ld:
		_free_shots(l, [cls])
	await physics_frame

func _shot_side(ld: Array, t: Array) -> void:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var host: CharacterSpells = ap.soul
	th.check("A has a spell host", host != null and host.world != null)
	if host == null or host.world == null:
		return
	var c: Node2D = await _shot_case("subweapon (Belmont Cross)", BelmontCross, func(at: Vector2) -> Node2D:
		var s := BelmontCross.new()
		s.setup(3, 1, 1, 30.0, at)
		return s, ld)
	if c != null:
		th.check("the Cross copy is thrown by A's copy, with a host hook that drops child shots", c.thrower == b.players[0] and c.has_host())
	await _shot_case("spell (Charlotte Fireball)", CharlotteFireball, func(at: Vector2) -> Node2D:
		var s := CharlotteFireball.new()
		s.setup_spell(1, 30.0, at)
		return s, ld)
	c = await _shot_case("soul (Axe)", SomaSoulAxe, func(at: Vector2) -> Node2D:
		var s := SomaSoulAxe.new()
		s.setup_soul(1, 1, 30.0)
		s.position = at
		return s, ld)
	# a held shot is let go on the copy when the owner's cast ends
	_free_shots(a, [BelmontWreckingBall])
	_free_shots(b, [BelmontWreckingBall])
	var w := BelmontWreckingBall.new()
	w.setup(9, 1, 1, 30.0, ap.target_point() + Vector2(0, -3000))
	host.casting = true
	host.cast_held = [w]
	host._add_shot(w, 2, 0.4)
	th.check("B spawns A's Wrecking Ball", await th.wait_for(func(): return not _in_world(b, BelmontWreckingBall, true).is_empty(), 120))
	var wc := _in_world(b, BelmontWreckingBall, true)
	if not wc.is_empty():
		th.check("the copy follows A's copy and is held", wc[0].follow.is_valid() and not wc[0].released)
		host.cancel()
		th.check("A's cast end releases the copy too", await th.wait_for(func(): return wc[0].released, 120))
	_free_shots(a, [BelmontWreckingBall])
	_free_shots(b, [BelmontWreckingBall])
	# what is not replayed here keeps the VIS and attacker-side path
	var r: AttackReplay = ap.replay
	th.check("a bone has its own record, not a second shot record", not r.shots.can_record(_bone(Vector2.ZERO)))
	var again := BelmontCross.new()
	again.setup(3, 1, 1, 30.0, ap.target_point() + Vector2(0, -3000))
	th.check("a fresh shot can be recorded", r.shots.can_record(again))
	host._add_shot(again, 2, 0.4)
	th.check("an already recorded shot is not recorded again", not r.shots.can_record(again))
	var legion := DllShotRegionLaser.new()
	th.check("an enemy-script object outside the soul list (the Legion laser) stays unrecorded", not r.shots.can_record(legion))
	legion.free()
	var skull := EnemyYorickSkull.new()
	th.check("the Yorick skull is on the allow-list", r.shots.can_record(skull))
	skull.free()
	_free_shots(a, [BelmontCross, CharlotteFireball, SomaSoulAxe])
	_free_shots(b, [BelmontCross, CharlotteFireball, SomaSoulAxe])
	# the guardian driver: its Bat familiars are stepped by the driver here and by a stepper on B, and let go by the toggle
	var gd := SomaGuardian.new()
	a.objs.get_parent().add_child(gd)
	gd.setup(ap, a.objs.get_parent(), host.souls if host is SomaSoulAttack else SomaSouls.new())
	gd.stage = a.objs
	th.check("the Bat equips in the guardian slot", gd.souls.equip_guardian(48))
	ap.mp = ap.max_mp
	gd.frame(1.0 / 60.0, true)
	th.check("the guardian started its Bats", gd.active and not gd.bats.is_empty() and gd.bats.all(func(x): return x.has_meta(AttackReplay.OWNED)))
	th.check("B has the same number of Bats on A's copy", await th.wait_for(func(): return _in_world(b, SomaSoulBat, true).size() == gd.bats.size(), 120), str(_in_world(b, SomaSoulBat, true).size()))
	var bc := _in_world(b, SomaSoulBat, true)
	if not bc.is_empty():
		th.check("a copy Bat is stepped by a stepper and follows A's copy", bc[0].get_children().any(func(x): return x.get_script() == AttackReplay.ReplayShots.Stepper) and bc[0].owner_point.is_valid())
		gd.frame(1.0 / 60.0, true)
		th.check("the toggle lets the copies go", await th.wait_for(func(): return bc[0].leaving, 120))
	gd.queue_free()
	for x in a.objs.get_parent().get_children() + b.objs.get_parent().get_children():
		if x is SomaSoulBat:
			x.queue_free()
	var sw: Array = await _soul_sweep(ld, t[0], t[1])
	print("soul sweep: %d souls, %d records, %d spawned; unrecorded: %s" % sw)
	th.check("the soul sweep records shots and every record spawned on B", sw[1] > 0 and sw[2] >= sw[1], str(sw))

## Records the cast / art object `o` of A's weapon like AlucardAttack._spawn_cast / WeaponArts.register do, and adds it to A's world.
func _alu_cast(atk: CharacterAttack, o: Node2D) -> void:
	o.set_meta("snap", {"kind": atk.kind, "power": 30.0, "flags": atk.flags, "rehit_time": 0.4})
	AttackReplay.record_object(atk, o)
	atk.player.get_parent().add_child(o)

func _regions(l: StageLoader) -> Array:
	return l.players[0].get_children().filter(func(n): return n is ReplayRegion and not n.is_queued_for_deletion())

## A hit region that follows the body (held whip rope, shield bash): one record per two frames, the newest replaces the old one, B is hurt on its own console, it lapses on its own.
func _region_case(label: String, tag: int, ld: Array) -> void:
	var b: StageLoader = ld[1]
	var ap: Player = ld[0].players[0]
	var bp: Player = b.players[1]
	await _settle(b, bp)
	var rect := Rect2(ap.position + Vector2(20, -30), Vector2(16, 16))
	while Engine.get_physics_frames() % 2 != 0:
		await physics_frame
	th.check("%s: the owner records and skips its attacker-side walk" % label, AttackReplay.record_region(ap, tag, [rect], 30.0, 0x80000001, 0.3))
	th.check("%s: B spawns the region on A's copy" % label, await th.wait_for(func(): return not _regions(b).is_empty(), 120))
	if _regions(b).is_empty():
		return
	var g: ReplayRegion = _regions(b)[0]
	th.check("%s: the copy keeps the box relative to A's copy" % label, g.boxes().size() == 1 and (g.boxes()[0] as Rect2).position.is_equal_approx(b.players[0].position + Vector2(20, -30)))
	_heal(bp)
	var hp0 := bp.hp
	_on(bp, g.boxes()[0])
	th.check("%s: B loses HP on its own console" % label, await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
	th.check("%s: A untouched" % label, ap.hp == ap.max_hp)
	while Engine.get_physics_frames() % 2 != 0:
		await physics_frame
	AttackReplay.record_region(ap, tag, [rect, rect], 30.0, 0x80000001, 0.3)
	th.check("%s: a newer record replaces the region (one object, two boxes)" % label, await th.wait_for(func(): return _regions(b).size() == 1 and _regions(b)[0].boxes().size() == 2, 60))
	th.check("%s: the region lapses when the owner stops sending" % label, await th.wait_for(func(): return _regions(b).is_empty(), 120))

## The weapon-side leftovers (docs/SURVIVAL.md "Build status", batch C): katana wave, Laevatain flame, rocket + bursts, Nebula, rope / shield regions, Sonic Strike body box, art slots, the effect mute.
func _leftovers(ld: Array) -> void:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	var atk: CharacterAttack = ap.attack
	atk.cooldowns = [0.0, 0.0]
	await _cast_case("katana wave", AlucardKatanaWave, func():
		var o := AlucardKatanaWave.new()
		o.setup_wave(7, 1, Callable(ap, "target_point"), ap.target_point())
		_alu_cast(atk, o), ld, false, 0.1)
	await _cast_case("Laevatain flame", AlucardStreamChild, func():
		var o := AlucardStreamChild.new()
		o.setup_child(0x19, 1, ap.target_point() + Vector2(30, 0))
		_alu_cast(atk, o), ld, false, 0.1)
	await _cast_case("rocket", WeaponRocket, func(): atk.weapon_row = 0x44; WeaponRocket.fire(atk), ld, true)
	# the rocket's explosion = the owner's 5 burst records; the copy rocket makes none
	_free_all(a)
	_free_all(b)
	_heal(bp)
	atk.weapon_row = 0x44
	var rk := WeaponRocket.fire(atk)
	th.check("B has the copy rocket (silent: no bursts of its own)", await th.wait_for(func(): return not _in_world(b, WeaponRocket, true).is_empty(), 120) and _in_world(b, WeaponRocket, true)[0].silent)
	rk.struck()
	th.check("B gets the 5 recorded bursts of A's rocket", await th.wait_for(func(): return _in_world(b, WeaponRocketBurst, true).size() >= 5, 120))
	th.check("... and only those", _in_world(b, WeaponRocketBurst, true).size() == 5, str(_in_world(b, WeaponRocketBurst, true).size()))
	th.check("A's own bursts are marked recorded (no attacker-side PvP walk)", _in_world(a, WeaponRocketBurst, false).all(func(x): return x.get_meta("snap", {}).has("replayed")))
	var main_burst: Array = _in_world(b, WeaponRocketBurst, true).filter(func(x): return x.delay <= 0.0 or x.state == 1)
	if not main_burst.is_empty():
		var bu: WeaponRocketBurst = main_burst[0]
		th.check("the copy burst has its box", await th.wait_for(func(): return not bu.hit_rects().is_empty(), 60))
		bu.set_physics_process(false)
		var hp0 := bp.hp
		if not bu.hit_rects().is_empty():
			_on(bp, bu.hit_rects()[0])
		th.check("B loses HP to the burst on its own console", await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
	_free_all(a)
	_free_all(b)
	# Nebula: recorded when the chain is built, replayed with the owner's aim
	_heal(bp)
	atk.set_physics_process(false)
	atk.attacking = true
	var nb := WeaponNebula.start(atk)
	th.check("A's chain is built and recorded", await th.wait_for(func(): return nb.links.size() == WeaponNebula.LINKS and nb.has_meta(AttackReplay.OWNED), 120))
	th.check("B spawns the chain on A's copy", await th.wait_for(func(): return not _in_world(b, WeaponNebula, true).is_empty(), 120))
	var nc := _in_world(b, WeaponNebula, true)
	if not nc.is_empty():
		var n: WeaponNebula = nc[0]
		n.set_physics_process(false)
		th.check("the copy has the owner's aim angle and links", is_equal_approx(n.angle_deg, nb.angle_deg) and n.links.size() == WeaponNebula.LINKS and n.owner_node == b.players[0])
		var hp0 := bp.hp
		th.check("the copy has hit boxes", not n.hit_rects().is_empty())
		if not n.hit_rects().is_empty():
			_on(bp, n.hit_rects()[0])
		th.check("B loses HP to the chain on its own console", await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
		th.check("A untouched", ap.hp == ap.max_hp)
	atk.attacking = false
	atk.set_physics_process(true)
	_free_all(a)
	_free_all(b)
	# held whip links and the Alucard shield bash: body-relative regions
	await _region_case("held whip rope", AttackReplay.Region.ROPE, ld)
	await _region_case("shield bash", AttackReplay.Region.SHIELD, ld)
	# Sonic Strike's second box: the copy's body rect for 0.2669 s
	_heal(bp)
	while Engine.get_physics_frames() % 2 != 0:
		await physics_frame
	AttackReplay.record_body(ap, 30.0, 4, 0.3, 2, BelmontArts.STRIKE_BOX_TIME)
	th.check("B spawns the Sonic Strike body box on A's copy", await th.wait_for(func(): return not _bodies(b).is_empty(), 120))
	if not _bodies(b).is_empty():
		var body: ReplayBody = _bodies(b)[0]
		th.check("the box is the copy's whole body", body.whole_body and await th.wait_for(func(): return not body.rects().is_empty(), 60))
		var hp0 := bp.hp
		if not body.rects().is_empty():
			_on(bp, body.rects()[0])
		th.check("B loses HP to the strike box on its own console", await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
		th.check("the box ends by its own time", await th.wait_for(func(): return _bodies(b).is_empty(), 120))
	# weapon-art slot objects: the host's removal of a slot object ends the copy the same way
	for blocked in [false, true]:
		_free_all(a)
		_free_all(b)
		var fo := FistFlurryArt.new()
		fo.setup_art(1, Callable(ap, "target_point"), ap.target_point(), false)
		_alu_cast(atk, fo)
		th.check("B spawns the art object (blocked %s)" % blocked, await th.wait_for(func(): return not _in_world(b, FistFlurryArt, true).is_empty(), 120))
		var fc := _in_world(b, FistFlurryArt, true)
		if not fc.is_empty():
			var fref: WeakRef = weakref(fc[0])
			AttackReplay.record_release(ap, fo, blocked)
			th.check("the host's removal reaches the copy (blocked %s)" % blocked, await th.wait_for(func(): return fref.get_ref() == null or fref.get_ref().is_queued_for_deletion() or fref.get_ref().dead, 120))
	_free_all(a)
	_free_all(b)
	# the effect mute: effects of recorded / replayed objects are not tagged for the VIS stream
	var probe := Node2D.new()
	AttackFx.mute(1)
	AttackFx.tag(probe)
	var muted_tag := probe.has_meta(AttackFx.META)
	AttackFx.mute(-1)
	AttackFx.tag(probe)
	th.check("a muted effect is not tagged, an unmuted one is", not muted_tag and probe.has_meta(AttackFx.META))
	probe.free()
	var src := GDScript.new()
	src.source_code = "extends Node\nvar seen := -1\nfunc _physics_process(_d):\n\tseen = AttackFx.muted()\n"
	src.reload()
	var spy: Node = src.new()
	spy.process_physics_priority = AttackReplay.SCOPE_PRIO
	a.objs.get_parent().add_child(spy)
	th.check("the scope brackets the recorded objects' step", await th.wait_for(func(): return int(spy.seen) > 0, 60) and a.objs.get_parent().has_meta(AttackReplay.SCOPE))
	spy.free()
	await physics_frame
	th.check("the mute is lifted again outside the bracket", AttackFx.muted() == 0, str(AttackFx.muted()))

## One enemy-script object of Soma's souls: A casts it through `_add_shot` (marked recorded, no VIS mirror), B spawns the same class as the visible copy, owned by A's copy, and is hurt
## on its own console only. `live`: frames the copy runs before its region is looked at (a skull has none until its first launch step). Returns the copy.
func _soul_case(label: String, cls: Script, o: Node2D, flag_row: int, ld: Array) -> Node2D:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	var host: CharacterSpells = ap.soul
	_free_shots(a, [cls])
	_free_shots(b, [cls])
	await _settle(b, bp)
	var home := bp.position
	var hp0 := bp.hp
	SomaSoulCharlotte.tag(o, flag_row)
	host._add_shot(o, 2, 0.4)
	th.check("%s: A's object is recorded (no VIS mirror, no attacker-side PvP hit)" % label, o.has_meta(AttackReplay.OWNED) and o.has_meta(AttackReplay.ReplayShots.ID))
	th.check("%s: B spawns the same class from the record" % label, await th.wait_for(func(): return not _in_world(b, cls, true).is_empty(), 120))
	var cp := _in_world(b, cls, true)
	if cp.is_empty():
		return null
	var c: Node2D = cp[0]
	th.check("%s: the copy is the visible one, wired to B's stage" % label, c.visible and c.has_meta(NetVisuals.REPLICA) and c.get_meta("rehit_time", 0.0) == 0.4)
	th.check("%s: the copy has a hit region" % label, await th.wait_for(func(): return not c.hit_rects().is_empty(), 90))
	if c.hit_rects().is_empty():
		return c
	c.set_physics_process(false)   # hold the region still while B steps onto it
	_on(bp, c.hit_rects()[0])
	th.check("%s: B loses HP on its own console" % label, await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
	th.check("%s: A untouched" % label, ap.hp == ap.max_hp)
	bp.position = home
	c.set_physics_process(true)
	return c

func _freed(n: Node) -> bool:
	return n == null or not is_instance_valid(n) or n.is_queued_for_deletion()

## The four enemy-script objects Soma's souls cast (docs/SURVIVAL.md "Build status", batch C open item): record, copy on the victim console, damage judged there, the copy's end.
func _soul_objects(ld: Array) -> void:
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var ap: Player = a.players[0]
	var host: CharacterSpells = ap.soul
	var at := ap.target_point() + Vector2(0, -3000)
	var chk_flag := func(c: Node2D, want: int) -> bool: return c != null and int(c.get_meta("hit_flags", 0)) == want
	# Yorick skull: bounces on B's stage, the owner's slide / kick stays on the owner's console, 5 s life, an owner that is gone ends it
	var sk := EnemyYorickSkull.make_soul(1, 30.0, at)
	sk.owner_player = ap
	var yc: Node2D = await _soul_case("Yorick skull", EnemyYorickSkull, sk, SomaSoulCharlotte.YORICK, ld)
	th.check("Yorick: the copy is owned by A's copy and walks B's stage", yc != null and yc.player_owner and yc.owner_player == b.players[0] and yc.hit == b.objs.hit)
	th.check("Yorick: the flags of the soul row travel", chk_flag.call(yc, 0x80000042))
	if yc != null:
		var yref: WeakRef = weakref(yc)
		var gone := Node2D.new()
		yc.owner_player = gone
		gone.free()
		th.check("Yorick: the copy ends when its owner is gone", await th.wait_for(func(): return _freed(yref.get_ref()), 60))
	sk.destroy()
	th.check("Yorick: the owner's object ends the same way (5 s timer on both)", sk.dead)
	_free_shots(a, [EnemyYorickSkull])
	_free_shots(b, [EnemyYorickSkull])
	var sk2 := EnemyYorickSkull.make_soul(1, 30.0, at)
	sk2.owner_player = ap
	sk2.hit = a.objs.hit
	var yc2: Node2D = await _soul_case("Yorick skull (life)", EnemyYorickSkull, sk2, SomaSoulCharlotte.YORICK, ld)
	if yc2 != null:
		var y2: WeakRef = weakref(yc2)
		yc2.life_t = EnemyYorickSkull.PLAYER_LIFE - 0.05
		th.check("Yorick: the copy ends with its 5 s life", await th.wait_for(func(): return _freed(y2.get_ref()), 60))
	_free_shots(a, [EnemyYorickSkull])
	_free_shots(b, [EnemyYorickSkull])
	# Cave Troll tongue: held by the hold cast, the cast's end releases the copy
	var tg := EnemyCaveTrollTongue.make_soul(1, 30.0, ap.target_point(), 4)
	tg.follow = Callable(ap, "target_point")
	host.casting = true
	host.cast_held = [tg]
	var tc: Node2D = await _soul_case("Cave Troll tongue", EnemyCaveTrollTongue, tg, SomaSoulCharlotte.CAVE_TROLL, ld)
	th.check("Cave Troll: the copy follows A's copy, has max length 4 and the soul flags", tc != null and tc.follow.is_valid() and tc.max_len == 4.0 and chk_flag.call(tc, 0x80000082) and tc.spr.texture != null)
	if tc != null:
		var tref: WeakRef = weakref(tc)
		host.cancel()
		th.check("Cave Troll: the cast end releases the copy and frees it", await th.wait_for(func(): return _freed(tref.get_ref()), 120))
	host.casting = false
	host.cast_held = []
	_free_shots(a, [EnemyCaveTrollTongue])
	_free_shots(b, [EnemyCaveTrollTongue])
	# Mummy ribbon: follows the body, out and back in 0.35 s, then frees itself
	var mr := MumRibbon.make_soul(1, 0, 30.0, ap.target_point())
	mr.follow = Callable(ap, "target_point")
	var mc: Node2D = await _soul_case("Mummy ribbon", MumRibbon, mr, SomaSoulCharlotte.MUMMY, ld)
	th.check("Mummy: the copy follows A's copy, has the hand texture, material and sound hook", mc != null and mc.follow.is_valid() and mc.tex != null and mc.material != null and mc.on_se.is_valid() and chk_flag.call(mc, 0x80000042))
	if mc != null:
		var mref: WeakRef = weakref(mc)
		th.check("Mummy: the copy frees itself at the end of its throw", await th.wait_for(func(): return _freed(mref.get_ref()), 120))
	_free_shots(a, [MumRibbon])
	_free_shots(b, [MumRibbon])
	# Specter lantern: thrown, breaks on a tile; its fire is the damaging object and a record of its own; the copy's own burst makes no second fire
	var sl := SpecterLantern.make_soul(1, 30.0, ap.target_point())   # thrown in the open: it falls to the floor and breaks there on both consoles
	sl.on_fire = func(f: Node2D) -> void:
		SomaSoulCharlotte.tag(f, SomaSoulCharlotte.SPECTER)
		host._add_shot(f, 2, 0.4)
	_free_shots(a, [SpecterLantern, SpecterFire])
	_free_shots(b, [SpecterLantern, SpecterFire])
	_heal(b.players[1])
	SomaSoulCharlotte.tag(sl, SomaSoulCharlotte.SPECTER)
	host._add_shot(sl, 2, 0.4)
	var slref: WeakRef = weakref(sl)
	th.check("Specter: A's lantern and its glow trail are recorded", sl.has_meta(AttackReplay.OWNED) and sl.glow != null and sl.glow.has_meta(AttackReplay.OWNED))
	th.check("Specter: B spawns the thrown lantern with its sprite and glow trail", await th.wait_for(func(): return not _in_world(b, SpecterLantern, true).is_empty(), 120))
	var lc := _in_world(b, SpecterLantern, true)
	if not lc.is_empty():
		var l: SpecterLantern = lc[0]
		th.check("Specter: the copy is thrown (not held), owned look built", l.thrown and not l.held and l.spr.texture != null and l.glow != null and l.on_fire.is_valid() and l.is_solid.is_valid())
		var lref: WeakRef = weakref(l)
		th.check("Specter: A's lantern breaks on the floor and its fire is recorded", await th.wait_for(func(): return _freed(slref.get_ref()), 240))
		th.check("Specter: B gets A's fire as the copy", await th.wait_for(func(): return not _in_world(b, SpecterFire, true).is_empty(), 120))
		var fc := _in_world(b, SpecterFire, true)
		if not fc.is_empty():
			fc[0].pause()   # hold its animation frame while B is judged
		th.check("Specter: the copy lantern ends after its own burst, which made no second fire", await th.wait_for(func(): return _freed(lref.get_ref()), 240) and _in_world(b, SpecterFire, false).is_empty() and _in_world(b, SpecterFire, true).size() == 1)
		if not fc.is_empty():
			var bp: Player = b.players[1]
			var f: SpecterFire = fc[0]
			var hp0 := bp.hp
			var home := bp.position
			th.check("Specter: the fire copy has its frames, material and an armed box", f.sprite_frames != null and f.material != null and f.armed and chk_flag.call(f, 0x80000102))
			th.check("Specter: the fire has a box on some frame", await th.wait_for(func(): return not f.hit_rects().is_empty(), 60))
			if not f.hit_rects().is_empty():
				f.pause()
				_on(bp, f.hit_rects()[0])
			th.check("Specter: B loses HP to the fire on its own console", await th.wait_for(func(): return bp.hp < hp0, 60), "%s -> %s" % [hp0, bp.hp])
			th.check("Specter: A untouched", ap.hp == ap.max_hp)
			bp.position = home
			var fref: WeakRef = weakref(f)
			f.age = SpecterFire.LIFE
			th.check("Specter: the fire copy ends with its life", await th.wait_for(func(): return _freed(fref.get_ref()), 60))
	_free_shots(a, [SpecterLantern, SpecterFire])
	_free_shots(b, [SpecterLantern, SpecterFire])

func _init() -> void:
	await th.setup()
	SaveData.set_current(SaveData.new())
	var r: Array = await _round(port)
	var t: Array = r[0]
	var ld: Array = r[1]
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var c: StageLoader = ld[2]
	var ap: Player = a.players[0]
	var bp: Player = b.players[1]
	var cp: Player = c.players[2]
	for l in ld:
		l.hud.timer_started = true
	th.check("the own player of each console records, the copies do not", ap.replay == t[0].replay and bp.replay == t[1].replay and a.players[1].replay == null and a.players[2].replay == null)
	# ---- RP-1 framework: 40 records in one go, 32 per tick at most, the host relays to the third console
	for i in 40:
		AttackReplay.record_bone(ap, _bone(Vector2(-4000, -4000)), 0.4, 2)
	th.check("40 records queued on A, none lost", t[0].replay.queue.size() == 40)
	th.check("B received all 40 as copies of A's bones", await th.wait_for(func(): return _copies(b).size() == 40, 240), str(_copies(b).size()))
	if not _copies(b).is_empty():
		var copy_bone: SomaSoulShot = _copies(b)[0]
		var judge: ReplayVictim = null
		for child: Node in copy_bone.get_children():
			if child is ReplayVictim:
				judge = child
		th.check_eq("Survival bone contact", [copy_bone.flags, judge.flags if judge != null else 0], [0x8000004a, 0x8000004a])
	th.check("C received all 40 too (relayed by the host)", await th.wait_for(func(): return _copies(c).size() == 40, 240), str(_copies(c).size()))
	th.check("no batch above 32 records", t[1].replay.max_batch <= AttackReplay.MAX_PER_TICK and t[1].replay.max_batch > 0, str(t[1].replay.max_batch))
	th.check("A's queue is empty", t[0].replay.queue.is_empty())
	_clear(b)
	_clear(c)
	# ---- RP-2: A's replayed bone on B's console hits B (judged there), the report scores A, nothing else is touched
	_heal(bp)
	var hp0 := bp.hp
	var power := 40.0
	var want := CvDamage.enemy_hits_player(power, 0, bp.defense(), bp.magic_defense(), bp.max_hp, [])
	want = floorf(maxf(want * bp.damage_taken_mult(), 1.0))
	var kill0: int = a.session.kill
	AttackReplay.record_bone(ap, _bone(bp.body_rect().get_center(), power), 0.4, 2)
	th.check("B (victim console) loses HP to A's replayed bone", await th.wait_for(func(): return bp.hp < hp0, 120), "%s -> %s" % [hp0, bp.hp])
	th.check("damage = the bone's power through B's defence (%s)" % want, int(round(hp0 - bp.hp)) == int(want), str(hp0 - bp.hp))
	th.check("hit report: A scores 10 x damage", await th.wait_for(func(): return a.session.kill == kill0 + int(want) * 10, 120), "%s" % a.session.kill)
	th.check("A and C untouched", ap.hp == ap.max_hp and cp.hp == cp.max_hp)
	th.check("A's copy of B took no damage by itself (only B's packet changes it)", a.players[1].hp == bp.hp or a.players[1].hp == a.players[1].max_hp)
	_clear(b)
	_clear(c)
	# ---- RP-1 / RP-2 plain sword swing
	_heal(bp)
	th.check("A starts a sword swing", _swing(ap) != null)
	th.check("the swing was recorded: no attacker-side PvP targets for it", ap.attack.replayed and ap.attack._targets().filter(func(e): return e is PvpTarget).is_empty())
	th.check("B spawns the replayed swing on A's copy", await th.wait_for(func(): return not _swings(b).is_empty(), 120))
	var sw := _swings(b)
	if not sw.is_empty():
		var s: ReplaySwing = sw[0]
		th.check("the swing has weapon boxes at some frame", await th.wait_for(func(): return not s.boxes().is_empty(), 60))
		var hp1 := bp.hp
		if not s.boxes().is_empty():
			bp.position += (s.boxes()[0] as Rect2).get_center() - bp.body_rect().get_center()   # B steps into the swing
		th.check("B loses HP to A's swing (judged on B)", await th.wait_for(func(): return bp.hp < hp1, 60), "%s -> %s" % [hp1, bp.hp])
		th.check("A's HP untouched", ap.hp == ap.max_hp)
	th.check("the swing replay ends with the weapon animation", await th.wait_for(func(): return _swings(b).is_empty(), 240))
	# ---- RP-3: B's own attacks break A's replayed bone and scythe locally, nothing is sent
	_heal(bp)
	var bone_at := Vector2(-3000, -3000)
	AttackReplay.record_bone(ap, _bone(bone_at), 0.4, 2)
	var sc := CharlotteDeathscythe.new()
	sc.variant = 1
	sc.heading = Vector2.RIGHT
	sc.power = 30.0
	sc.position = Vector2(-3000, -3100)
	AttackReplay.record_scythe(ap, sc, 0.5)
	th.check("B has A's replayed bone and scythe", await th.wait_for(func(): return _copies(b).size() == 2, 120))
	var cb: Array = _copies(b)
	var bone: Node = cb.filter(func(n): return n is SomaSoulShot)[0]
	var scy: Node = cb.filter(func(n): return n is ReplayScythe)[0]
	th.check("the replayed scythe is a variant-1 scythe owned by A's copy", scy.variant == 1 and scy.owner_node == b.players[0])
	th.check("Survival: a player-side bone can be struck down", EnemyBone.survival)
	bp.attack.hit_targets([(bone as SomaSoulShot).rect()], {}, 10.0, 0, {}, 0.5)
	th.check("B's weapon breaks A's replayed bone on B's console", bone.dead)
	bp.attack.hit_targets([(scy as ReplayScythe).rect()], {}, 10.0, 0, {}, 0.5)
	th.check("B's weapon bursts A's replayed scythe on B's console", scy.state == 4)
	th.check("nothing was sent: A's own scythe is not broken", sc.state != 4 and not sc.is_queued_for_deletion())
	_clear(b)
	_clear(c)
	# ---- the skeleton bone end to end: A (skeleton form) throws, B gets the same bone
	SkeletonForm.become(ap, ap.get_parent(), a.objs)
	var thr: SkeletonThrow = ap.soul
	thr._xy = true
	th.check("the skeleton throw starts", thr._request(0))
	thr.cast_t = SkeletonThrow.PUSH_AT
	var made: Array = thr._push()
	th.check("A made a bone and marked it as recorded", not made.is_empty() and (made[0] as Node).has_meta(AttackReplay.OWNED))
	th.check("B spawned the same bone for A's copy", await th.wait_for(func(): return _copies(b).size() == 1, 120))
	var cbone: SomaSoulShot = _copies(b)[0]
	th.check("same tier, facing and power", cbone.type == made[0].type and cbone.facing == made[0].facing and is_equal_approx(cbone.power, made[0].power), "%s %s" % [cbone.power, made[0].power])
	for m in made:
		m.queue_free()
	_clear(b)
	_clear(c)
	# ---- RP-4: the Gergoth soul beam stops at another player's shield guard region, in Survival only
	var gid := int(SomaSouls.table()[1].id)
	var beam := SomaSoulGergoth.new()
	beam.setup_soul(1, 1, 10.0)
	beam.position = Vector2(100, 100)
	beam.width = 0.5
	beam.state = 3
	beam._trace()
	th.check("no guard: the beam runs its full length", beam.length >= SomaSoulGergoth.MAX_LEN - 1.0, str(beam.length))
	var guard := Rect2(300, 60, 24, 100)
	beam.guard_regions = func() -> Array: return [guard]
	beam._trace()
	th.check("a guard region ahead cuts the beam at its near edge", absf(beam.length - 200.0) < 1.0, str(beam.length))
	beam.facing = -1
	beam._trace()
	th.check("a guard region behind the beam does nothing", beam.length >= SomaSoulGergoth.MAX_LEN - 1.0, str(beam.length))
	beam.free()
	# the real wiring: a Soma soul cast of Gergoth in Survival gets the other players' guard regions (the copy's sent region), in Co-op it does not
	b.players[0].remote_guard = Rect2(400, 60, 24, 100)
	a.players[1].remote_guard = Rect2(400, 60, 24, 100)
	var soul: SomaSoulAttack = ap.soul if ap.soul is SomaSoulAttack else null
	th.check("A has a soul cast host", soul != null)
	if soul != null:
		th.check("_other_guards lists B's guard region, not A's own", soul._other_guards().size() == 1 and soul._other_guards()[0] == Rect2(400, 60, 24, 100))
		soul.souls.absorbed[gid] = 1
		soul.cast_pending = {"id": gid, "slot": 0}
		var beams: Array = soul._push()
		th.check("Survival: the player-owned beam gets the guard source", not beams.is_empty() and beams[0] is SomaSoulGergoth and beams[0].guard_regions.is_valid())
		for m in beams:
			m.queue_free()
		StageSession.play_mode = StageSession.MODE_COOP
		soul.cast_pending = {"id": gid, "slot": 0}
		beams = soul._push()
		th.check("Co-op: the beam has no guard source", not beams.is_empty() and not beams[0].guard_regions.is_valid())
		for m in beams:
			m.queue_free()
		StageSession.play_mode = StageSession.MODE_SURVIVAL
	# open item (e), the boss side: Gergoth's own state 6 beam stops at the guard region of every player in every mode
	var boss := EnemyGergoth.new()
	boss.players = [b.players[0], b.players[1]]
	boss.spawn_shot = func(n: Node) -> void: n.queue_free()
	boss.beam_row = func(_x: float, _y: float, _d: int) -> float: return 500.0
	b.players[0].remote_guard = Rect2(400, 60, 24, 100)
	b.players[1].remote_guard = Rect2()
	var lz := GergothLaser.new(boss)
	th.check("the boss beam's guard source lists the living players' guard regions", lz._guards() == [Rect2(400, 60, 24, 100)], str(lz._guards()))
	lz._make_hbeam()
	th.check("the boss beam is made with that guard source", boss.hbeam != null and boss.hbeam.soul.guard_regions.is_valid())
	if boss.hbeam != null:
		boss.hbeam.soul.position = Vector2(100, 100)
		boss.hbeam.soul.width = 0.5
		boss.hbeam.soul.state = 3
		boss.hbeam.soul._trace()
		th.check("it is cut at the guard region", absf(boss.hbeam.soul.length - 300.0) < 1.0, str(boss.hbeam.soul.length))
	b.players[0].remote_guard = Rect2()
	boss.free()
	# open item (e): Charlotte's Bound Spells field is a guard-type box while its state runs: it rides the PLAYER packet like a shield and stops the other consoles' beams
	var old_skill := ap.skill
	var bd := CharlotteBound.new()
	bd.player = ap
	ap.skill = bd
	th.check("an idle Bound Spells state has no guard region", ap.guard_region().size == Vector2.ZERO)
	bd.active = true
	th.check("the running Bound Spells field is the player's guard region", ap.guard_region().size != Vector2.ZERO and ap.guard_region() == bd.field_rect())
	bd.active = false
	ap.skill = old_skill
	bd.free()
	await _weapon_side(ld, t[0])
	await _shot_side(ld, t)
	await _leftovers(ld)
	await _soul_objects(ld)
	await _dragon_case(ld, SomaSoulWhiteDragon, int(SomaSouls.table()[43].id), 1, 15.0 / 59.94)
	await _dragon_case(ld, SomaSoulSkeleDragon, SomaSouls.DLC_KEY + 72, 1, 0.75)
	await _dragon_case(ld, SomaSoulSkeleDragon, SomaSouls.DLC_KEY + 72, 9, 0.35)
	await _mail_case(a, b)
	await _fuma_body(c, b)
	for n in t:
		n.shutdown()
	StageSession.play_mode = StageSession.MODE_SOLO
	th.finish()
