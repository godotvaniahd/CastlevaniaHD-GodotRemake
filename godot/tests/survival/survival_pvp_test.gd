# Headless test: godot --headless --path godot --script res://tests/survival/survival_pvp_test.gd
# Survival fix list 8-9 (docs/SURVIVAL.md "Player vs player damage"; roadmap M5/28): player attacks hurt other players' bodies in Survival only, never the attacker's own,
# the damage is judged on the victim's console (remote copies take none), power -> the normal player defence, the hit report scores the attacker
# (+10 x damage, +500 for the kill) and the damage counter. Three consoles over localhost ENet in one SceneTree (stub partners).
extends SceneTree
var th := TestHarness.new(self)
var port := 24900

func _round(p: int, survival: bool) -> Array:
	var t := [th.net_node("H%d" % p), th.net_node("C%d_1" % p), th.net_node("C%d_2" % p)]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "survival": survival}, p)
	for i in 2:
		var c: NetSession = t[1 + i]
		c.char_id = 1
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

func _swing(l: StageLoader, victim_slot: int, power: float, fl := 0x80000009) -> bool:   # the attacker's console: its attack box on the victim's copy
	var copy: Player = l.players[victim_slot]
	var me: Player = l.players[l.session.local_slot]
	return me.attack.hit_targets([copy.body_rect()], {}, power, fl, {}, 0.5)

func _init() -> void:
	await th.setup()
	SaveData.set_current(SaveData.new())
	var r: Array = await _round(port, true)
	var t: Array = r[0]
	var ld: Array = r[1]
	th.check("play mode 2 on all three consoles", StageSession.survival() and t.all(func(n): return n.play_mode() == 2))
	th.check("each console has a target per OTHER player, none for its own", ld.all(func(l): return l.objs.pvp_targets.size() == 2 and l.objs.pvp_targets.all(func(x): return x.slot != l.session.local_slot)))
	th.check("the targets are in all_enemies (the attack walks find them)", ld[0].objs.all_enemies().filter(func(e): return e is PvpTarget).size() == 2)
	# the clock runs (Kill Score only while it does)
	for l in ld:
		l.hud.timer_started = true
	# ---- A (slot 0, host) swings at B (slot 1): B's console judges it
	var a: StageLoader = ld[0]
	var b: StageLoader = ld[1]
	var c: StageLoader = ld[2]
	var bp: Player = b.players[1]
	var hp0 := bp.hp
	var power := 60.0
	var fl := 0x80000009
	var want := CvDamage.enemy_hits_player(power, fl, bp.defense(), bp.magic_defense(), bp.max_hp, [])
	want = floorf(maxf(want * bp.damage_taken_mult(), 1.0))
	th.check("A's attack box on B's copy touches a target", _swing(a, 1, power, fl))
	th.check("B (victim console) loses HP", await th.wait_for(func(): return bp.hp < hp0, 120), "%s -> %s" % [hp0, bp.hp])
	var dealt := int(round(hp0 - bp.hp))
	th.check("damage = the attacker's power through B's defence (power %s -> %s)" % [power, want], dealt == int(want), str(dealt))
	th.check("hit report: A scores +10 x damage", await th.wait_for(func(): return a.session.kill == dealt * 10, 120), "%s" % a.session.kill)
	th.check("A's own HP untouched (never your own attacks)", a.players[0].hp == a.players[0].max_hp)
	th.check("B's copy on A's console took no damage itself (the victim's console judges)", a.players[1].hp == a.players[1].max_hp or a.players[1].hp == bp.hp)
	th.check("C saw nothing", c.players[2].hp == c.players[2].max_hp)
	# ---- a client attacks the host (routed through the host to the victim)
	var ap: Player = a.players[0]
	var ahp := ap.hp
	_swing(c, 0, power, fl)
	th.check("client C -> host A: A loses HP", await th.wait_for(func(): return ap.hp < ahp, 120))
	th.check("C scored (10 x damage)", await th.wait_for(func(): return c.session.kill == int(round(ahp - ap.hp)) * 10, 120), "%s" % c.session.kill)
	# ---- client -> client through the host
	var chp: float = c.players[2].hp
	_swing(b, 2, power, fl)
	th.check("client B -> client C (relayed by the host)", await th.wait_for(func(): return c.players[2].hp < chp, 120))
	# ---- the kill: +500
	var kill_before: int = a.session.kill
	# B is invincible after its hit; clear its hurt state, then drop its HP to 1 and strike
	bp.damage.post_inv = 0.0; bp.damage.rehit_list.clear()
	bp.hurt_t = 0.0
	bp.knock = false
	bp.hp = 1.0
	th.check("B at 1 HP is struck again", _swing(a, 1, power, fl))
	th.check("B dies", await th.wait_for(func(): return bp.dead, 120))
	th.check("the killing hit scores +500 on top of 10 x damage", await th.wait_for(func(): return a.session.kill >= kill_before + 500 + 10, 120), "%s -> %s" % [kill_before, a.session.kill])
	# a dead player is not a target (A learns of the death through the player packet)
	await th.wait_until(func(): return a.players[1].dead, 120)
	th.check("a down player has no body region: no target touched", not _swing(a, 1, power, fl))
	# ---- no Survival, no PvP
	StageSession.play_mode = StageSession.MODE_COOP
	var rs := Pvp.victim_hit(ap, true, 50.0, fl, 0.0)
	th.check("Co-op: the damage gate ignores a player-owned attack", int(rs.result) == Pvp.NO_HIT)
	th.check("Co-op: all_enemies has no player targets", ld[0].objs.all_enemies().filter(func(e): return e is PvpTarget).is_empty())
	StageSession.play_mode = StageSession.MODE_SURVIVAL
	var rc := Pvp.victim_hit(a.players[1], false, 50.0, fl, 0.0)
	th.check("a remote copy takes no damage (-2)", int(rc.result) == Pvp.NOT_LOCAL)
	for n in t:
		n.shutdown()
	StageSession.play_mode = StageSession.MODE_SOLO
	th.finish()
