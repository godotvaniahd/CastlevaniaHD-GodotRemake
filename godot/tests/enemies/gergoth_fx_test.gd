# Headless test: godot --headless --path godot --script res://tests/enemies/gergoth_fx_test.gd   (docs/roadmap/M7/04)
# Foot event -> SE_BS_GEGOS_FOOT, charge / slide dust every 10 frames, sleep bubbles every 0.5 s (4, then clear), fafniFloor dust counts.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0
const DIR := "res://assets/enemies/boss_fafni_00"

func _make(target: Node2D, x := 200.0) -> EnemyGergoth:
	var e := EnemyGergoth.new()
	e.position = Vector2(x, FLOOR)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(1000, FLOOR)
	root.add_child(target)

	# Sleep bubbles: one per 0.5 s, four in a row, the fifth tick clears them and restarts.
	var e := _make(target)
	e._enter(EnemyGergoth.S_ASLEEP)
	var counts := []
	for i in 6:
		e._sleep_bubbles(0.5)
		counts.append(e.bubbles.size())
	th.check("bubbles 1, 2, 3, 4, then cleared, then 1 again", counts == [1, 2, 3, 4, 0, 1], str(counts))
	e._sleep_bubbles(0.2)
	th.check("no bubble before 0.5 s have passed", e.bubbles.size() == 1)
	var bz: int = e.bubbles[0].z_index + (e.z_index if e.bubbles[0].z_as_relative else 0) if e.bubbles[0] != null else 0
	th.check_eq("the bubbles lie in the front layer (holder +0xf430, layer 5)", bz, DrawOrder.FRONT)
	e._wake()
	th.check("waking clears the bubbles", e.bubbles.is_empty())

	# Foot events: walk contact steps 1 and 5 play SE_BS_GEGOS_FOOT once each; other steps are silent.
	var w := _make(target, 400.0)
	w._enter(EnemyGergoth.S_WALK)
	w.sounds.clear()
	var heard := []
	for st in [0, 1, 1, 2, 4, 5, 6, 7, 0, 1]:
		w.jp.step = st
		w._foot_events()
		heard.append(w.sounds.size())
	th.check("walk: foot sound on steps 1 and 5 only, once per entry into the step", heard == [0, 1, 1, 1, 1, 2, 2, 2, 2, 3], str(heard))
	th.check("walk: foot sound id is SE_BS_GEGOS_FOOT (0x147)", w.sounds.all(func(s): return s == 0x147))
	var b := _make(target, 500.0)
	b._enter(EnemyGergoth.S_BACK)
	b.sounds.clear()
	b.jp.step = 4
	b._foot_events()
	th.check("step back: foot sound on its contact step", b.sounds == [0x147], str(b.sounds))
	var idle := _make(target, 600.0)
	idle._enter(EnemyGergoth.S_IDLE)
	idle.sounds.clear()
	idle.jp.step = 1
	idle._foot_events()
	th.check("no foot event outside walk / step back", idle.sounds.is_empty())

	# Floor-break run (0x82295d68): footfall on steps 2 and 5 = 3 dust puffs + SE 0x147.
	var r := _make(target, 650.0)
	r._enter(EnemyGergoth.S_SHATTER)
	r.sounds.clear()
	r.dust_n = 0
	r._foot_step = -1
	for st in [0, 2, 2, 3, 5, 6]:
		r.jp.step = st
		r._states_h._run_footfall()
	th.check("floor-break run: two footfalls, sound and dust each", r.sounds == [0x147, 0x147] and r.dust_n == 6, "%s %d" % [str(r.sounds), r.dust_n])

	# Charge / slide dust: every 10 frames (1/6 s).
	var c := _make(target, 700.0)
	for i in 60:
		c._run_dust(1.0 / 60.0)
	th.check("run dust: 3 puffs per call, 6 calls per second (every 10 frames)", c.dust_n == 18, str(c.dust_n))

	# fafniFloor dust: 4 on a stomp, 2 per piece when it starts to fall.
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var f0: GimmickFafniFloor = so.nodes_by_index.get(74)
	var f1: GimmickFafniFloor = so.nodes_by_index.get(75)
	f0.message(1, Vector2(3200, 368))
	th.check("stomp: 11 debris pieces x 4 dust effects (0x823b47c0, fix 14efd0fd)", f0.dust_n == 44, str(f0.dust_n))
	f1.message(0, Vector2(3200, 816))
	th.check("cracked: no dust until a piece falls", f1.dust_n == 0)
	for i in 120:
		f1.step(0.01)   # 1.2 s: every piece's wait (0.1..0.6 s) is over
	th.check("cracked: 2 dust effects per falling piece (11 pieces)", f1.dust_n == 22, str(f1.dust_n))

	th.finish()
