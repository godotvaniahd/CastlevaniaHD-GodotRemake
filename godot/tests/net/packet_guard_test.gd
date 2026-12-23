# Headless test: godot --headless --path godot/godot --script res://tests/net/packet_guard_test.gd
# Packet guards of the newer net handlers (M10/01 audit c): a short / garbage ATK, STAGE_END or Dullahan part-sync packet from a modified client is dropped
# (not relayed, nothing changed) without a script error; a well-formed one still applies. Errors are counted through an engine Logger.
extends SceneTree
var th := TestHarness.new(self)


class Errors extends Logger:
	var n := 0
	func _log_error(_f: String, _file: String, _l: int, _c: String, _r: String, _en: bool, _t: int, _bt: Array[ScriptBacktrace]) -> void:
		n += 1
	func _log_message(_m: String, _e: bool) -> void:
		pass

var errs := Errors.new()


func _out_of_bounds(a: Array) -> int:
	return int(a[3])

func _init() -> void:
	await th.setup()
	OS.add_logger(errs)
	_out_of_bounds([])
	th.check_eq("the logger sees a script error (control)", errs.n, 1)
	errs.n = 0
	_atk_and_stage_end()
	await _dullahan()
	OS.remove_logger(errs)
	th.check_eq("all guard cases completed without unexpected errors", errs.n, 0)
	th.finish()

func _session() -> NetSession:
	var n := NetSession.new()
	n.players = [Player.new(), Player.new()]
	n.roster = [[1, 0], [2, 0]]
	n.local_slot = 0
	n.objs = StageObjects.new()
	n.replay.net = n
	return n

func _atk_and_stage_end() -> void:
	var n := _session()
	var A := NetSession.ATK
	var cut := AttackReplay.CUT
	for m: Array in [[A], [A, 1], [A, "1", []], [A, 1, "x"], [A, 1, null], [A, [], []]]:
		n._on_packet(1, m)
	n._on_packet(1, [A, 1, [[0, cut], "x", 5, null, [0, "a", 0, 1, []], [0, cut, 0, 1, "args"], [0, cut, [], 1, []]]])
	th.check_eq("ATK: short / garbage packets and records dropped, no script error", [n.replay.received, errs.n], [0, 0])
	n._on_packet(1, [A, 1, [[0, cut], [0, cut, 99, 1, []]]])
	th.check_eq("ATK: a well-formed record of a mixed batch still applies", [n.replay.received, errs.n], [1, 0])

	var E := NetSession.STAGE_END
	for m: Array in [[E], [E, 1, 70], [E, "x", 70, 1], [E, 1, [], 1], [E, null, null, null], [E, 1, 70, {}]]:
		n._on_packet(1, m)
	th.check_eq("STAGE_END: short / garbage packets dropped, no script error", [n.end_wait.reports.has(1), errs.n], [false, 0])
	n._on_packet(1, [E, 1, 70, 1])
	th.check_eq("STAGE_END: a well-formed report is kept", [n.end_wait.reports.get(1), errs.n], [[70, 1], 0])

	n._host = true   # host of 3: a bad packet is dropped before the relay (no transport here, so a relay attempt would script-error)
	n.roster.append([3, 0])
	n._on_packet(2, [A, 1])
	n._on_packet(2, [E, 2])
	th.check_eq("host: bad ATK / STAGE_END dropped before the relay", errs.n, 0)
	for p: Player in n.players:
		p.spr.free()   # parented only in _ready, and these players never enter the tree
		p.free()
	n.objs.free()
	n.free()

func _dullahan() -> void:
	var target := Node2D.new()
	target.position = Vector2(900, 304)
	root.add_child(target)
	var m := EnemyDullahan.new()
	m.position = Vector2(400, 304)
	m.hit = TestHarness.flat_floor(304)
	m.is_solid = m.hit.point
	m.on_se = func(_id: int, _p: Vector2) -> void: pass
	m.spawn_shot = func(s: Node) -> void: s.queue_free()
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")), target)
	for i in 3: await physics_frame
	m.set_physics_process(false)
	m.set_process(false)
	var snap: Array = m.net_extra()
	var before := [m.sub, m.hstate, m.head_pos, m._pieces.size()]
	# Pose and reference use four fields. The piece list exists only during scatter.
	var base: Array = snap.slice(0, 4)
	var bad: Array = [base.slice(0, 3), base + [[], []]]
	var piece: Array = [0, 0.0, 0.0, 0.0, 1.0, 1, 0, 0, 0]
	for edit: Array in [[0, "x"], [2, "x"], [3, "x"], [1, [1, 2]], [0, int(base[0]) ^ (1 << 20)]]:
		var a: Array = base.duplicate(true)
		a[edit[0]] = edit[1]
		bad.append(a)
	for pieces: Variant in ["str", [1, 2], piece + ["x"], [99999] + piece.slice(1),
			[-1] + piece.slice(1), [0, Vector2.ZERO] + piece.slice(2)]:
		bad.append(base + [pieces])
	for a: Array in bad:
		m.net_apply_extra(a)
	th.check_eq("Dullahan part sync: short / garbage packets change nothing, no script error",
		[[m.sub, m.hstate, m.head_pos, m._pieces.size()], errs.n], [before, 0])
	var good: Array = base.duplicate(true)
	good[1][0] = 123.0
	good.append(PackedFloat32Array(piece))
	m.net_apply_extra(good)
	th.check_eq("Dullahan part sync: a well-formed packet applies (head x, one piece)", [m.head_pos.x, m._pieces.size(), errs.n], [123.0, 1, 0])
	m.queue_free()
	target.queue_free()
	await process_frame
