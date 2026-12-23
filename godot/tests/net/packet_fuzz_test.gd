# Headless test: godot --headless --path godot --script res://tests/net/packet_fuzz_test.gd
# What a guest can send to the host (ours, M5/36 B): garbage of every message type raises no script error, a guest speaks only for its own slot, and a guest
# listens to the host alone. Two consoles on a real stage; errors are counted through an engine Logger.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25560
const ROUNDS := 120   # garbage messages per type

class Errors extends Logger:
	var n := 0
	var seen := {}
	func _log_error(f: String, file: String, l: int, _c: String, r: String, _en: bool, _t: int, _bt: Array[ScriptBacktrace]) -> void:
		n += 1
		seen["%s:%d %s %s" % [file.get_file(), l, f, r.left(70)]] = true
	func _log_message(_m: String, _e: bool) -> void:
		pass

var rng := RandomNumberGenerator.new()

func _junk(depth := 0) -> Variant:
	var pool := [0, 1, -1, 7, 255, 1 << 40, 0.5, NAN, INF, true, "", "a000", "res://x.gd", null, Vector2(3, 4), Vector2.INF, Rect2(1, 2, 3, 4), PackedFloat32Array([1.0])]
	if depth < 2 and rng.randf() < 0.3:
		var a := []
		for i in rng.randi() % 6:
			a.append(_junk(depth + 1))
		return a
	if depth < 2 and rng.randf() < 0.05:
		return {"x": _junk(depth + 1)}
	return pool[rng.randi() % pool.size()]

func _init() -> void:
	await th.setup()
	rng.seed = 11
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, PORT)
	t[1].char_id = CharacterRegistry.ALUCARD
	t[1].join_lobby("127.0.0.1", PORT)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	var guest: int = t[1].net.my_id()
	var errs := Errors.new()
	OS.add_logger(errs)
	var N := NetSession
	for tag: int in [N.HELLO, N.CHAR, N.READY, N.REQUEST]:
		for i in ROUNDS:
			var m := [tag]
			for k in rng.randi() % 7:
				m.append(_junk())
			t[0]._on_packet(guest, m)
	th.check_eq("lobby: garbage raises no script error", errs.n, 0)
	if errs.n > 0:
		print("  ", errs.seen.keys())
	th.check("lobby: the member is still there", t[0].roster.size() == 2 and t[0].slot_of(guest) == 1)
	OS.remove_logger(errs)
	t[1].set_ready(false)
	t[1].set_character(CharacterRegistry.ALUCARD, 0)
	await th.step(20)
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
		l.build(n.get_parent(), "00_00", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	await th.step(20)

	# Real messages, one field spoilt at a time: these get deeper than random ones
	var good: Array = []
	var catch_ := func(_f: int, m: Array) -> void: good.append(m.duplicate(true))
	t[0].net.packet.connect(catch_)
	await th.step(12)
	t[0].net.packet.disconnect(catch_)
	th.check("sample messages", good.size() >= 4, str(good.size()))
	errs = Errors.new()
	OS.add_logger(errs)
	for tag: int in [N.HELLO, N.START, N.PLAYER, N.ENEMIES, N.HIT, N.HIT_DONE, N.CHEST_REQ, N.CHEST, N.VIS, N.CLOCK, N.END, N.WORLD_REQ, N.WORLD, N.GIM, N.GIM_REQ, N.GIM_VARS,
			N.SHOT_NEW, N.SHOT_DEL, N.PVP_HIT, N.PVP_REPORT, N.GONE, N.WATER, N.SOUND, N.SOUND_LOOP, N.GLYPH, N.ATK, N.STAGE_END, N.PHRASE, N.STAGE_READY, N.GO, N.DUAL,
			N.BOSS_COMPLETE, N.BOSS_FLOOR, N.MIMIC_OPEN, N.UNION, N.HOLD, N.DRAIN, N.HOLD_STOP, N.ENEMY_SE, N.ENEMY_LOOP, 99]:
		for i in ROUNDS:
			var m := [tag]
			for k in rng.randi() % 17:
				m.append(1 if k == 0 and rng.randf() < 0.6 else _junk())
			t[0]._on_packet(guest, m)
	for g: Array in good:
		for k in range(1, g.size()):
			for i in 12:
				var m: Array = g.duplicate(true)
				m[k] = _junk()
				t[0]._on_packet(guest, m)
	await th.step(6)
	th.check_eq("stage: garbage raises no script error", errs.n, 0)
	if errs.n > 0:
		for e in errs.seen.keys().slice(0, 30):
			print("  ", e)
	OS.remove_logger(errs)
	th.check("the stage goes on", ld[0].session.result == 0 and ld[0].objs.all_enemies().all(func(e): return is_finite(e.hp)))
	th.check("the copy stands somewhere real", ld[0].players[1].position.is_finite() and is_finite(ld[0].players[1].hp))

	# A guest speaks for its own slot, and listens to the host only
	var host_p: Player = ld[0].players[0]
	var hp0 := host_p.hp
	t[0]._on_packet(guest, [N.PLAYER, 0, 1.0, 1.0, "a000", 0, 1, 1.0, 1.0, true, 0.0, 0.0])
	SePlayer.played.clear()
	t[0]._on_packet(guest, [N.PHRASE, 0, 3])
	t[0]._on_packet(guest, [N.STAGE_END, 0, 999, 3])
	th.check_eq("the host's own slot is untouched", [host_p.hp, host_p.dead, t[0].end_wait.reports.has(0)], [hp0, false, false])
	var result0: int = ld[1].session.result
	t[1]._on_packet(12345, [N.END, -1])
	t[1]._on_packet(12345, [N.GONE, 0])
	th.check("a guest ignores END and GONE that are not from the host", ld[1].session.result == result0 and ld[1].session.is_present(0))
	await th.step(12)
	th.check("play goes on: the copy follows its owner again", await th.wait_for(func(): return ld[0].players[1].position.distance_to(ld[1].players[1].position) < 4.0, 90))
	for n in t:
		n.shutdown()
	th.finish()
