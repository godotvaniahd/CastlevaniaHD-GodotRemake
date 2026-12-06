# Headless test: godot --headless --path godot --script res://tests/coop/coop_timer_test.gd   (roadmap M5/11, COOP.md "Stage timer")
# Co-op clock: limit 1800 s (the solo clock), +180 s per skeleton death (not the first death), result -1 at the limit, -2 all dead or skeleton,
# 1 boss chest, host lost (client: no result).
extends SceneTree
var th := TestHarness.new(self)

func _mk(n: int) -> Array:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var ps: Array = []
	for i in n:
		var p := Player.new()
		p.hit = hit
		root.add_child(p)
		p.set_physics_process(false)
		ps.append(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", ps)
	for p in ps:
		var pd := PlayerDamage.new()
		p.add_child(pd)
		pd.setup(p, so)
		pd.set_physics_process(false)
		p.damage = pd
	var hud := Hud.create(ps)
	root.add_child(hud)
	hud.timer_started = true
	hud.running = true
	var s := StageSession.new()
	root.add_child(s)
	s.setup(ps, so, hud)
	return [ps, so, s, hud]

func _initialize() -> void:
	_go()

func _go() -> void:
	await process_frame
	GameInput.setup()
	# ---- limit and penalty
	var a := _mk(2)
	var hud: Hud = a[3]
	var s: StageSession = a[2]
	var ps: Array = a[0]
	th.check("co-op limit is 1800 s (30:00), same as solo", hud.time_limit == 1800.0 and s.coop)
	hud.elapsed = 100.0
	th.check("remaining = limit - elapsed", is_equal_approx(hud.remaining(true), 1700.0))
	hud.add_skeleton_death()
	th.check("skeleton death adds 180 s", is_equal_approx(hud.remaining(true), 1520.0))
	SkeletonForm.become(ps[0])
	s.coop_death.local_slots = [0, 1]
	ps[0].dead = true
	s.coop_death.step(1.0 / 60.0)
	th.check("coop_death: skeleton dying counts once (+180 s)", is_equal_approx(hud.penalty_true, 360.0))
	s.coop_death.step(1.0 / 60.0)
	th.check("not counted twice", is_equal_approx(hud.penalty_true, 360.0))
	# first death of the other player: no penalty
	var pen := hud.penalty_true
	ps[1].dead = true
	th.check("first (normal) death: no penalty", hud.penalty_true == pen)
	# ---- -1 at the limit (elapsed + penalty >= limit)
	hud.elapsed = 1800.0 - hud.penalty_true - 0.5
	hud._process(0.01)
	th.check("below the limit: running", s.result == 0)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	hud._process(0.03)
	th.check("elapsed + penalty >= 1800 -> result -1", s.result == -1, str([s.result, hud.elapsed, hud.penalty_true, hud._fired, hud.net_clock, hud.running]))
	# ---- penalty alone can end the run
	var b := _mk(2)
	b[3].elapsed = 10.0
	b[3].penalty_true = 1790.0
	b[3]._process(0.1)
	th.check("penalty pushes the clock over the limit -> -1", b[2].result == -1)
	# ---- -2 all dead or skeleton
	var c := _mk(2)
	SkeletonForm.become(c[0][1])
	c[0][0].damage.died.emit()
	th.check("one player dead, the other a skeleton -> -2", c[2].result == -2, str(c[2].result))
	var d := _mk(2)
	d[0][0].damage.died.emit()
	th.check("one dead, one alive normal -> run goes on", d[2].result == 0)
	# ---- 1 boss chest
	var e := _mk(2)
	e[2].end(1)
	th.check("boss chest: result 1", e[2].result == 1)
	th.check("first result stays", (func(): e[2].end(-1); return e[2].result == 1).call())
	# ---- client lost the host: no result code, nothing can end the run afterwards (the notice follows, tests/net/host_loss_test.gd)
	var f := _mk(2)
	f[2].multiplayer.multiplayer_peer = null
	f[2].connection_lost()
	f[2].end(-2)
	th.check("host lost: no result on this console", f[2].result == 0 and f[2].net_lost and f[2].splash == null)
	th.finish()
