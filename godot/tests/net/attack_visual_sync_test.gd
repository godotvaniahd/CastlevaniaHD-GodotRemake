# Headless test: godot --headless --path godot --script res://tests/net/attack_visual_sync_test.gd
# Attack visuals that draw in _draw() and shared combat effects reach the other console (M5/34 "VIS gaps", INFERRED, ours): one _draw node per character
# family and an AfterimageTrail are replicated with their script state, a tagged HitSpark shows as a world-anchored sprite (an enemy's untagged one does not),
# and everything is gone when the owner frees it / leaves.
extends SceneTree
var th := TestHarness.new(self)
var port := 25012

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 2}, port)
	t[1].char_id = 2
	t[1].join_lobby("127.0.0.1", port)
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
		l.build(n.get_parent(), "00_01", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	var own: Player = ld[0].players[0]
	var level: Node = own.get_parent()
	var vis: NetVisuals = t[1].vis
	# a _draw node per character family (Shanoa: only inner-class drawers, no bare fixture; Gungner stands for those: it has driven children) arrives with its script variables
	var fams := {
		"alucard": AlucardBlueKnuckles.new(), "belmont": BiblePages.new(), "charlotte": CharlotteBoundField.new(), "soma": SomaSoulFinalGuard.new(),
		"soma_art": GungnerArt.new(), "common": WeaponNebula.new()}
	for k in fams:
		level.add_child(fams[k])
		fams[k].position = own.position + Vector2(30, -10)
		fams[k].process_mode = Node.PROCESS_MODE_DISABLED   # bare nodes: nobody runs them, only the state matters
	var bk: AlucardBlueKnuckles = fams["alucard"]
	bk.discs = [{"off": Vector2(5, 7), "age": 0.1}, {"off": Vector2(9, 3), "age": 0.2}]
	bk.age = 0.15
	th.check("every family's _draw node has a replica on the other console", await th.wait_for(func(): return vis.replicas(0).size() >= fams.size(), 180), str(vis.replicas(0).map(func(r): return r.get_script().resource_path.get_file())))
	var rb: AlucardBlueKnuckles = null
	for r in vis.replicas(0):
		if r is AlucardBlueKnuckles:
			rb = r
	th.check("the Blue Knuckles replica holds the discs", rb != null and rb.discs.size() == 2 and rb.discs[0].off == Vector2(5, 7) and is_equal_approx(rb.age, 0.15))
	th.check("the replica does not process (no hit, no free) and is shown", rb != null and rb.process_mode == Node.PROCESS_MODE_DISABLED and rb.visible)
	bk.discs.append({"off": Vector2(1, 1), "age": 0.0})
	th.check("a changed variable follows", await th.wait_for(func(): return rb.discs.size() == 3, 120))
	# The host's own effects and its enemies' effects are two messages with one delta table: neither may make the other send everything again
	var ghost := AfterimageTrail.new()
	level.add_child(ghost)
	t[0].vis._add_world_root(ghost)
	var sent := {"n": 0, "full": 0, "world": 0}
	var count := func(_f: int, m: Array) -> void:
		if int(m[0]) == NetSession.VIS and int(m[1]) == 0:
			for e: Array in m[2][2]:
				if int(e[0]) == bk.get_instance_id():
					sent.n += 1
					sent.full += 1 if e[2] else 0
		elif int(m[0]) == NetSession.VIS and int(m[1]) == NetVisuals.WORLD:
			sent.world += 1
	t[1].net.packet.connect(count)
	await th.wait_until(func(): return sent.n >= 42, 240, "42 effect messages")
	t[1].net.packet.disconnect(count)
	ghost.queue_free()
	th.check("full state once per keyframe interval while enemy effects are streamed too", sent.world > 0 and sent.full >= 1 and sent.full <= 3, str(sent))
	# A small update that left before the last keyframe but arrives after it (reliable and unreliable packets overtake each other)
	var kept: int = rb.get_instance_id()
	t[0].net.send(t[1].net.my_id(), [NetSession.VIS, 0, [[], [], []], 0], false)
	await th.wait_seconds(0.2)
	th.check("an older message does not free the replica", is_instance_id_valid(kept) and vis.replicas(0).any(func(r): return r.get_instance_id() == kept))
	for r in vis.replicas(0):
		if r is AlucardBlueKnuckles:
			rb = r
	th.check("the replica sits where the owner's node is (world anchor)", rb.global_position.distance_to(bk.global_position) < 0.01)
	th.check("the echo is not collected again (the other console lists no replica)", await th.wait_seconds(0.2) == null and t[0].vis.replicas(1).is_empty())
	# an AfterimageTrail child of the owner (textures cross as path + region)
	# A keyframe that arrives late: its replica is still wanted, one the newest message no longer lists is not
	t[0].vis._sent_n.clear()
	var late: Array = t[0].vis.collect()
	var reps: Dictionary = vis._reps[0]
	vis._free_replica(reps, bk.get_instance_id())
	vis.receive(0, late, 0)
	th.check("a late keyframe builds a missing replica", is_instance_valid(reps.get(bk.get_instance_id())))
	vis._free_replica(reps, bk.get_instance_id())
	(vis._listed[0] as Dictionary).erase(bk.get_instance_id())
	vis.receive(0, late, 0)
	th.check("a late keyframe does not bring back an ended one", not reps.has(bk.get_instance_id()))
	var tr := AfterimageTrail.new()
	own.add_child(tr)
	var fr: Texture2D = own.spr.sprite_frames.get_frame_texture(own.spr.animation, own.spr.frame)
	tr.samples = [{"t": 0.0, "pos": own.global_position, "tex": fr, "off": Vector2.ZERO, "m": false, "pv": 0.0}, {"t": 0.1, "pos": own.global_position, "tex": fr, "off": Vector2.ZERO, "m": false, "pv": 0.0}]
	tr.clock = 0.2
	tr.life = 1.0
	var got := [null]
	await th.wait_for(func():
		for r in vis.replicas(0):
			if r is AfterimageTrail and r.samples.size() == 2:
				got[0] = r
		return got[0] != null, 120)
	th.check("the trail's samples arrive with their textures", got[0] != null and got[0].samples[0].tex is Texture2D and got[0].ghosts().size() >= 1)
	# combat effects: tagged (an attack's) shows, untagged (an enemy's) does not
	var sprites: Node = vis._holder(0).get_node("sprites")
	var base_n := sprites.get_children().filter(func(s): return s.visible).size()
	var sp := AttackFx.hit_spark(level, own.position + Vector2(60, 0), 0)
	th.check("the attack's HitSpark is spawned", sp != null)
	th.check("it shows on the other console, anchored in the world", await th.wait_for(func(): return sprites.get_children().filter(func(s): return s.visible).size() > base_n, 60))
	HitSpark.spawn(level, own.position + Vector2(90, 0), 0)
	var shown := sprites.get_children().filter(func(s): return s.visible).size()
	await th.wait_seconds(0.1)
	th.check("an untagged one is not mirrored", sprites.get_children().filter(func(s): return s.visible).size() <= shown)
	# lifetime: freed owner node -> replica gone; owner leaves -> all gone
	bk.queue_free()
	th.check("the replica goes when the owner's node is freed", await th.wait_for(func(): return not vis.replicas(0).any(func(r): return r is AlucardBlueKnuckles), 120))
	t[1]._on_peer_left(int(t[1].roster[0][0]))
	th.check("when the owner leaves nothing of its attacks stays", vis.replicas(0).is_empty() and sprites.get_children().all(func(s): return not s.visible))
	for n in t:
		n.shutdown()
	th.finish()
