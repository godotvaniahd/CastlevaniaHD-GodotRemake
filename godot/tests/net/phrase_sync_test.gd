# Headless test: godot --headless --path godot --script res://tests/net/phrase_sync_test.gd
# Phrase wheel online (docs/roadmap/M5/35 MA-11, NETCODE.md 2 ch 0x11): a phrase from one console shows its bubble and voice over that member's copy on
# every other console (the host relays a client's), once each. All consoles share this process, so SePlayer.played counts every console's voice.
extends SceneTree
var th := TestHarness.new(self)
var port := 25140

func _level(n: NetSession) -> TestLevel:
	var ps: Array = []
	for i in n.roster.size():
		var p := Player.new()
		p.def = CharacterRegistry.kit(int(n.roster[i][NetSession.R_CHAR])).player_def()
		ps.append(p)
	var lvl := TestLevel.new()
	n.get_parent().add_child(lvl)
	lvl.build(ps, false, n.local_slot)
	n.attach(ps, lvl.objs, lvl.session, [lvl.gold_chest, lvl.item_chest, lvl.boss_chest])
	return lvl

func _lines(p: Player) -> Array:
	var b := PhraseBubble.of(p)
	return [] if b == null else b.lines.map(func(l): return l.text)

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("C%d" % i)
		c.char_id = 2 + i
		c.join_lobby("127.0.0.1", port)
		t.append(c)
		await th.wait_until(func(): return t[0].roster.size() == t.size() and c.in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var lv := []
	for n in t:
		lv.append(_level(n))
	await th.wait_seconds(0.3)
	for sender in [1, 0]:   # a client (through the host), then the host
		var i: int = 3 if sender == 1 else 7
		var text: String = PhraseWheel.TEXTS[i]
		var cue := PhraseWheel.voice_cue(i)
		var menu := StageMenu.new()
		lv[sender].add_child(menu)
		menu.setup(lv[sender].session.players[sender], lv[sender].hud)
		SePlayer.played.clear()
		menu.say(i)
		var seen: Array = [0, 1, 2].map(func(c): return lv[c].session.players[sender])
		th.check("slot %d says it: bubble over that member on all 3 consoles" % sender, await th.wait_for(func(): return seen.all(func(p): return _lines(p) == [text]), 90), str(seen.map(_lines)))
		await th.wait_seconds(0.3)
		th.check_eq("voice once per console, bubble line once", [SePlayer.played.count(cue), seen.map(func(p): return _lines(p).size())], [3, [1, 1, 1]])
		var others_quiet: bool = [0, 1, 2].all(func(c): return [0, 1, 2].all(func(s): return s == sender or not text in _lines(lv[c].session.players[s])))
		th.check("no bubble over anyone else", others_quiet)
		menu.queue_free()
		await th.wait_seconds(2.5)
	for n in t:
		n.shutdown()
	th.finish()
