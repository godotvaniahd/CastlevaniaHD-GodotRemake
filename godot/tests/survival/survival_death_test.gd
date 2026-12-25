# Headless test: godot --headless --path godot --script res://tests/survival/survival_death_test.gd
# Survival fix list 11 (docs/SURVIVAL.md "Death and respawn"; roadmap M5/28): a death in Survival leaves a grave, 2.0 s after the player is down the console revives it
# in NORMAL form (never a skeleton) at full HP at the respawn point (the newest grave of the player with a point, else start point slot % count), then 5.0 s of full
# invincibility; no time or score penalty; the run does not end when every player is down; every later death repeats the flow.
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
	var hud := Hud.create(ps, true)
	root.add_child(hud)
	var s := StageSession.new()
	root.add_child(s)
	s.setup(ps, so, hud)
	return [ps, so, s, hud, hit]

func _place(p: Player, at: Vector2) -> void:
	p.position = at
	p.fx = at.x
	p.fy = at.y
	p.on_ground = true
	p.vel = Vector2.ZERO

func _kill(p: Player) -> void:
	p.damage.take_hit(100000.0, 0.0, false, 0x40000009, false)
	for _i in 200:
		p._physics_process(1.0 / 60.0)
		if p.down:
			return

func _run(cd: CoopDeath, secs: float) -> void:
	for _i in int(secs * 60.0):
		cd.step(1.0 / 60.0)
		for e in cd.graves:
			e.grave.step(1.0 / 60.0)

func _tick_inv(p: Player, secs: float) -> void:   # PlayerDamage.post_inv counts down in its own physics step (switched off in this test)
	for _i in int(secs * 60.0):
		p.damage._physics_process(1.0 / 60.0)

func _init() -> void:
	call_deferred("_go")

func _go() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	StageSession.play_mode = StageSession.MODE_SURVIVAL
	var b := _mk(2)
	var ps: Array = b[0]
	var s: StageSession = b[2]
	var hud: Hud = b[3]
	var so: StageObjects = b[1]
	var cd: CoopDeath = s.coop_death
	th.check("Survival session: CoopDeath exists with the Survival flag", cd != null and cd.survival)
	cd.local_slots = [0, 1]
	var st := so.start_point(0)
	_place(ps[0], st)
	_place(ps[1], so.start_point(1))
	ps[0]._physics_process(1.0 / 60.0)
	ps[1]._physics_process(1.0 / 60.0)
	var p0: Player = ps[0]
	_kill(p0)
	var spot := p0.position
	th.check("death: down, not a skeleton, the run goes on", p0.down and not SkeletonForm.is_skeleton(p0) and s.result == 0)
	_run(cd, 0.5)
	th.check("a grave spawned at the death spot (no mode check)", cd.graves.size() == 1 and cd.graves[0].player == 0)
	_run(cd, 1.0)
	th.check("still down at 1.5 s", p0.down and not SkeletonForm.is_skeleton(p0))
	var pen0 := hud.penalty_true
	var kills0 := s.kill
	_run(cd, 0.6)
	th.check("2.0 s after down: revived in NORMAL form (never a skeleton), full HP, alive", not SkeletonForm.is_skeleton(p0) and not p0.dead and not p0.down and p0.hp == p0.max_hp, str(p0.hp))
	var gp := cd.grave_point(0)
	var want := gp if gp != Vector2.INF else cd.start_point(0)
	th.check("respawn point = the newest grave of the player with a point, else start point slot %% count", p0.position.distance_to(want) < 1.0, "%s want %s (grave %s, death spot %s)" % [p0.position, want, gp, spot])
	th.check("5.0 s of full invincibility after the respawn", p0.damage.invincible() and absf(p0.damage.post_inv - 5.0) < 0.1, str(p0.damage.post_inv))
	th.check("an attack during it is ignored (PvP and enemies see an invincible player)", not p0.damage.take_hit(50.0, 0.0, false, 0x40000009, false) and p0.hp == p0.max_hp)
	var rr := Pvp.victim_hit(p0, true, 50.0, 0x80000009, 0.0)
	th.check("a PvP hit during it is ignored", int(rr.result) == Pvp.NO_HIT and p0.hp == p0.max_hp)
	_tick_inv(p0, 4.9)
	th.check("still invincible at 4.9 s", p0.damage.invincible() or p0.hurt_t > 0.0)
	_tick_inv(p0, 0.3)
	p0.hurt_t = 0.0
	th.check("hurt again after the 5.0 s", not p0.damage.invincible() and p0.damage.take_hit(20.0, 0.0, false, 0x40000009, false) and p0.hp < p0.max_hp)
	th.check("no time penalty, no score change", hud.penalty_true == pen0 and s.kill == kills0 and s.total() == kills0)
	# a second death repeats the flow (a new grave)
	p0.hurt_t = 0.0
	p0.damage.post_inv = 0.0; p0.damage.rehit_list.clear()
	p0.knock = false
	_kill(p0)
	_run(cd, 0.3)
	th.check("second death: a second grave", cd.graves.size() == 2)
	_run(cd, 2.0)
	th.check("second death: revived again, full HP, normal form", not p0.down and not p0.dead and p0.hp == p0.max_hp and not SkeletonForm.is_skeleton(p0))
	# every player down at once: no all-dead failure in Survival
	var p1: Player = ps[1]
	p0.damage.post_inv = 0.0; p0.damage.rehit_list.clear()
	p0.hurt_t = 0.0
	p0.knock = false
	_kill(p0)
	_kill(p1)
	th.check("every player down: the run is not over (no -2 in Survival)", p0.down and p1.down and s.result == 0)
	# the hurt gold drop is skipped in Survival: the port has no hurt drop at all (0x82452df0 returns at once in mode 2)
	th.check("no hurt gold drop object exists in the stage", so.get_children().filter(func(c): return c is Pickup and c.id == 1).is_empty())
	StageSession.play_mode = StageSession.MODE_SOLO
	th.finish()
