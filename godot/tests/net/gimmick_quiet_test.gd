# Headless test: godot --headless --path godot --script res://tests/net/gimmick_quiet_test.gd
# Two idle consoles must not repair each other's gimmicks (StageObjects.gimmick_digest, ours). Values that are each console's own (decoration, test counters, frame
# numbers) were compared too: on 00_02 a guest asked for some 68 nodes with every digest, 12.5 KB/s, and got its cell walls set back each time.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var port := 25630
	for stage: String in ["00_00", "00_02", "00_03", "00_08"]:
		port += 1
		var t := [th.net_node("H%d" % port), th.net_node("C%d" % port)]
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
		var seen := {"digests": 0}
		var asked := {}
		t[1].net.packet.connect(func(_f: int, m: Array) -> void:
			if int(m[0]) == NetSession.GIM:
				seen.digests += 1)
		t[0].net.packet.connect(func(_f: int, m: Array) -> void:
			if int(m[0]) == NetSession.GIM_REQ:
				for i in m[1]:
					var file: String = ld[0].objs.world_node(ld[0].objs.gimmick_addresses()[i]).get_script().resource_path.get_file()
					asked[file] = int(asked.get(file, 0)) + 1)
		th.check("%s: three digests" % stage, await th.wait_for(func(): return seen.digests >= 3, 600))
		await th.wait_seconds(0.3)
		th.check("%s: an idle guest asks for no repair" % stage, asked.is_empty(), str(asked))
		if stage == "00_02":   # what is shared still heals
			var cells: Array = ld[0].objs.gimmick_addresses().filter(func(id): return ld[0].objs.world_node(id) is GimmickCell)
			if not cells.is_empty():
				ld[1].objs.world_node(cells[0]).broken = true
				th.check("a cell broken by mistake on the guest heals", await th.wait_for(func(): return not ld[1].objs.world_node(cells[0]).broken, 240))
		for n in t:
			n.shutdown()
			n.get_parent().queue_free()
		await th.step(3)
	# the book pedestal belongs to each player: an open book, its sequence and the sparkle never enter the comparison (2026-12-28)
	var fo := GimmickFountain.new()
	var so := StageObjects.new()
	fo.menu_open = true
	fo.kira_flag = true
	th.check_eq("book pedestal: only `visible` is compared", so.gimmick_vars(fo).keys(), ["visible"])
	fo.free()
	so.free()
	th.finish()
