# Headless test: godot --headless --path godot --script res://tests/gimmicks/foot_gate_test.gd
# 00_04's gate (docs/gimmicks/footSwitch.md, shutterV.md): foot switch 67 drives shutterV 68 at (2800, 2040), the only shutter on a foot switch (0x82392c40 -> 0x823a5ce0),
# and is locked while the gate moves (0x20b / 0x20c -> vt+0x64 / +0x68, states 1 and 3 skipped).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
var so: StageObjects
var sw: FootSwitch
var gate: GimmickShutter
var free_pt := Vector2(2808, 2090)

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _go(sec: float, on: bool) -> void:
	sw.contact = on
	for i in int(round(sec / DT)):
		sw.step(DT, [])
		gate.step(DT)

func _solid() -> bool:
	return so.hit.mover_solid(int(free_pt.x), int(free_pt.y))

func _run() -> void:
	await th.setup()
	for hard in [false, true]:
		var hit := StageHit.load_bin("res://assets/stage00_04/stage00_04_hit.bin")
		so = StageObjects.new()
		root.add_child(so)
		so.setup(hit, "00_04", [], hard)
		so.process_mode = Node.PROCESS_MODE_DISABLED
		sw = so.nodes_by_index[67]
		gate = so.nodes_by_index[68]
		var nm := "Hard" if hard else "Normal"
		th.check_eq(nm + ": closed at y 2040, the opening is blocked", [gate.y, _solid()], [2040.0, true])
		_go(0.3, false)
		_go(1.25, true)
		th.check_eq(nm + ": a press opens it 96 px in 0.1 + 1.0 s", [gate.y, _solid()], [2136.0, false])
		_go(1.25, false)
		th.check_eq(nm + ": stepping off closes it", [gate.y, _solid()], [2040.0, true])
		_go(0.4, true)
		_go(0.3, false)   # stepped off while it still moves
		th.check(nm + ": stepped off in mid-move: it goes on opening, the switch stays down", gate.y > 2040.0 and gate.dir and sw.state == 3, "%s %d" % [gate.y, sw.state])
		_go(2.2, false)
		th.check_eq(nm + ": ... and closes once afterwards", [gate.y, gate.dir, sw.state], [2040.0, false, 1])
		_go(0.4, true)
		_go(0.2, false)
		_go(2.0, true)   # off and on again within the move
		th.check_eq(nm + ": off and on again within the move: it stays open", [gate.y, gate.requested, sw.down], [2136.0, false, true])
		so.queue_free()
		await process_frame
	th.finish()
