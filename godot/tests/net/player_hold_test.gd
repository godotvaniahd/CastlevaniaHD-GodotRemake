# Headless test: godot --headless --path godot --script res://tests/net/player_hold_test.gd
# An enemy on the host takes hold of a guest's player (Imp possession, Succubus kiss, Asyu's charm). The guest's own console must obey it: the original
# sends the Imp's latch and stop as net messages (0x8232a738 -> 0x82441518, 0x8232aee8; PS3 Imp::SendBrainwashData / SendBrainwashStopData), and the player
# acts, takes damage and breaks free on the console that controls it (NETCODE.md 4).
extends SceneTree
var th := TestHarness.new(self)
var t: Array = []
var ld: Array = []

func _team(port: int, stage: String) -> void:
	t = [th.net_node("H%d" % port), th.net_node("C%d" % port)]
	ld = []
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	t[1].char_id = CharacterRegistry.ALUCARD
	t[1].join_lobby("127.0.0.1", port)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), stage, specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	await th.step(30)

func _find(cls: Script) -> Array:   # [the host's enemy, the guest's puppet of it]
	var es: Array = ld[0].objs.all_enemies()
	for i in es.size():
		if es[i].get_script() == cls and not es[i].removed:
			return [es[i], ld[1].objs.all_enemies()[i]]
	return []

func _alone(e: EnemyBase) -> void:   # only this enemy thinks on the host
	for o in ld[0].objs.all_enemies():
		if o != e:
			o.process_mode = Node.PROCESS_MODE_DISABLED

func _press(a: StringName) -> void:
	Input.action_press(a)
	await th.step(2)
	Input.action_release(a)
	await th.step(2)

func _close() -> void:
	for n in t:
		n.shutdown()
	for n in t:
		n.get_parent().queue_free()
	await th.step(3)

func _imp(stage: String) -> void:
	await _team(25500, stage)
	var pair := _find(EnemyImp)
	th.check("an Imp on both consoles", pair.size() == 2)
	if pair.size() < 2:
		return
	var imp: EnemyImp = pair[0]
	_alone(imp)
	var own: Player = ld[1].players[1]
	var copy: Player = ld[0].players[1]
	imp.target = copy
	imp.position = copy.position + Vector2(0, -60)
	imp.state = EnemyImp.S_POSSESS
	imp.held = null
	imp.esc_n = 0
	imp._latch()
	th.check("Imp: the guest's console has its player possessed by the same Imp", await th.wait_for(func(): return own.possessed_by == pair[1], 60), str(own.possessed_by))
	th.check("... pushed to the side the host drew", await th.wait_for(func(): return own.forced_dir == imp.force_side, 30), str([own.forced_dir, imp.force_side]))
	var x0 := own.position.x
	await th.step(30)
	th.check("... so it walks although its pad is at rest", own.position.x != x0 or not imp.held == copy, str([x0, own.position.x]))
	# The two consoles share this process's pad: the presses count once, on the guest's console.
	imp.t = 0.0
	for i in 9:
		await _press(&"attack")
	await th.step(6)
	th.check_eq("nine presses do not free it", [imp.held == copy, own.possessed_by == pair[1], imp.esc_n], [true, true, 0])
	await _press(&"attack")
	th.check("the tenth does, on both consoles", await th.wait_for(func(): return imp.held == null and copy.possessed_by == null and own.possessed_by == null, 60), str([imp.held, own.possessed_by]))
	th.check_eq("free: no forced side", own.forced_dir, 0)
	# The hold's own end
	imp.target = copy
	imp.state = EnemyImp.S_POSSESS
	imp._latch()
	await th.wait_until(func(): return own.possessed_by == pair[1], 60, "possessed again")
	th.check("the hold runs out: the guest is free", await th.wait_for(func(): return own.possessed_by == null, 300))
	# The Imp dies while it holds the guest
	imp.target = copy
	imp.state = EnemyImp.S_POSSESS
	imp._latch()
	await th.wait_until(func(): return own.possessed_by == pair[1], 60, "possessed a third time")
	imp.kill()
	th.check("the Imp dies: the guest is free", await th.wait_for(func(): return own.possessed_by == null, 200))
	await _close()

func _succubus(stage: String) -> void:
	await _team(25510, stage)
	var pair := _find(EnemySuccubus)
	th.check("a Succubus on both consoles", pair.size() == 2)
	if pair.size() < 2:
		return
	var s: EnemySuccubus = pair[0]
	_alone(s)
	var own: Player = ld[1].players[1]
	var copy: Player = ld[0].players[1]
	var hp_: Player = ld[0].players[0]   # out of the way: she takes the nearest player
	hp_.set_physics_process(false)
	hp_.position.x += 700.0
	hp_.fx = hp_.position.x
	s.position = copy.position + Vector2(20, 0)
	own.max_hp = 1000.0
	own.hp = 1000.0
	await th.step(6)
	s.target = copy
	s.active = true
	s._go(EnemySuccubus.KISS, 6)
	s.sub = 0
	var drains := {"n": 0}
	own.damage.hurt.connect(func(_d): drains.n += 1)
	th.check("Succubus: the guest's console locks its player", await th.wait_for(func(): return own.held_by == pair[1], 60), str([s.state, s.sub, own.held_by]))
	th.check("... and lets it go after the kiss", await th.wait_for(func(): return own.held_by == null, 120))
	var each := CvDamage.enemy_hits_player(s.atk, 0x40000009, own.defense(), own.magic_defense(), own.max_hp, [])
	th.check("the kisses cost the guest HP on its own console", drains.n >= 3 and is_equal_approx(1000.0 - own.hp, drains.n * floorf(maxf(each, 1.0))), str([drains.n, own.hp, each]))
	th.check("the copy shows the same HP", await th.wait_for(func(): return copy.hp == own.hp, 60), str([copy.hp, own.hp]))
	# The guest leaves in the middle of a kiss
	s.target = copy
	s._go(EnemySuccubus.KISS, 6)
	s.sub = 0
	await th.wait_until(func(): return s.held == copy, 60, "she holds the copy")
	t[1].shutdown()
	th.check("the guest leaves: she lets go", await th.wait_for(func(): return s.held == null and copy.held_by == null, 60))
	await th.wait_seconds(3.0)
	th.check("... and does not follow the hidden copy", s.position.x > -5000.0, str(s.position))
	await _close()

func _asyu(stage: String) -> void:
	await _team(25520, stage)
	var pair := _find(EnemyAsyu)
	th.check("Asyu on both consoles", pair.size() == 2)
	if pair.size() < 2:
		return
	var a: EnemyAsyu = pair[0]
	_alone(a)
	var own: Player = ld[1].players[1]
	var copy: Player = ld[0].players[1]
	a.catch_player(copy)
	th.check("Asyu: the charmed guest loses its input", await th.wait_for(func(): return own.possessed_by == pair[1] and own.forced_dir == 0, 60))
	a.release_all()
	th.check("... and gets it back", await th.wait_for(func(): return own.possessed_by == null, 60))
	await _close()

func _init() -> void:
	await th.setup()
	await _imp("00_01")
	await _succubus("00_01")
	await _asyu("00_04")
	th.finish()
