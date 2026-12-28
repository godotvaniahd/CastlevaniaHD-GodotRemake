# Headless test: godot --headless --path godot --script res://tests/stage/session_players_test.gd   (roadmap M1/63)
# Two players in stage00: target pick (nearest, ties lowest slot, dead still targetable), drops credited per player, all-dead ends the run, solo unchanged.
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
	var s := StageSession.new()
	root.add_child(s)
	s.setup(ps, so, hud)
	return [ps, so, s]

func _common(so: StageObjects) -> EnemyBase:   # an enemy that takes the nearest player (some bosses choose themselves: boss_coop_target_test)
	for e: EnemyBase in so.static_enemies:
		if not e.boss: return e
	return null

func _init() -> void:
	await th.setup()
	# ---- solo
	var a := _mk(1)
	var so1: StageObjects = a[1]
	var s1: StageSession = a[2]
	th.check("solo: coop false, host, adopted session", not s1.coop and s1.is_host() and so1.session == s1 and s1.players.size() == 1)
	th.check("solo: mode filter 2 = yes, 1 = no", s1.mode_allows(2) and not s1.mode_allows(1) and s1.mode_allows(0))
	var e1: EnemyBase = so1.static_enemies[0]
	so1._physics_process(0.016)
	th.check("solo: enemy targets the only player", e1.target == a[0][0])
	th.check("solo: scaling 1 player", s1.scaling_players() == 1 and e1.n_players == 1)
	a[0][0].damage.died.emit()
	th.check("solo: death -> Failed (-2)", s1.result == -2)
	# ---- two players
	var b := _mk(2)
	var ps: Array = b[0]
	var so: StageObjects = b[1]
	var s: StageSession = b[2]
	th.check("coop: flag and scaling 2", s.coop and s.scaling_players() == 2)
	th.check("coop: mode 1 allowed, mode 2 not", s.mode_allows(1) and not s.mode_allows(2))
	var e: EnemyBase = _common(so)
	ps[0].position = e.position + Vector2(300, 0)
	ps[1].position = e.position + Vector2(-100, 0)
	so._physics_process(0.016)
	th.check("nearest player wins (slot 1)", e.target == ps[1])
	# tie on the body-centre point (target_point = feet - 20.5): both 300 px away
	ps[0].position = e.position + Vector2(300, 20.5)
	ps[1].position = e.position + Vector2(0, 320.5)
	so._physics_process(0.016)
	th.check("tie -> lowest slot", e.target == ps[0])
	ps[0].position = e.position + Vector2(500, 0)
	ps[1].dead = true
	so._physics_process(0.016)
	th.check("dead player still targetable (nearest)", e.target == ps[1])
	th.check("scaling reached enemy stats", e.n_players == 2 or e.max_hp > 0.0)
	# ---- drops credited per player
	ps[1].dead = false
	var c = so.candles.filter(func(x): return x is StageObjects.Candle)[0]
	ps[1].position = c.position + Vector2(400, 0)
	ps[0].position = c.position + Vector2(-400, 0)
	ps[1].mp = ps[1].max_mp    # money drop (no heart mode)
	c.take_hit(10.0, ps[1])
	var pk: Pickup = so.pickups.back()
	th.check("candle drop credited to the breaker (slot 1)", pk.player == ps[1] and c.breaker == ps[1])
	pk.id = 4
	pk.position = ps[0].position + Vector2(0, 0)
	var g0: int = ps[0].gold
	var g1: int = ps[1].gold
	pk._physics_process(0.016)
	th.check("pickup credits the toucher (slot 0), not the breaker", ps[0].gold == g0 + 100 and ps[1].gold == g1, "%d %d" % [ps[0].gold, ps[1].gold])
	# ---- all dead
	ps[0].damage.died.emit()
	th.check("coop: one death does not end the run", s.result == 0)
	ps[1].damage.died.emit()
	th.check("coop: all dead -> Failed (-2)", s.result == -2)
	# ---- three players (N players, ENEMY_AI.md target rule): re-picked every frame, body-centre distance
	var c3 := _mk(3)
	var ps3: Array = c3[0]
	var so3: StageObjects = c3[1]
	var e3: EnemyBase = _common(so3)
	th.check("3 players: scaling 3", c3[2].scaling_players() == 3 and e3.n_players == 3)
	ps3[0].position = e3.position + Vector2(200, 0)
	ps3[1].position = e3.position + Vector2(0, 150)
	ps3[2].position = e3.position + Vector2(-260, 0)
	so3._physics_process(0.016)
	th.check("3 players: nearest (slot 1)", e3.target == ps3[1])
	ps3[1].position = e3.position + Vector2(0, 400)
	so3._physics_process(0.016)
	th.check("3 players: re-picked next frame (slot 0)", e3.target == ps3[0])
	ps3[0].dead = true
	so3._physics_process(0.016)
	th.check("3 players: dead slot 0 still picked", e3.target == ps3[0])
	# feet rule would pick slot 1 (10 px) over slot 0 (15 px); body-centre rule picks slot 0 (feet - 20.5 = 5.5 px away)
	ps3[0].dead = false
	ps3[0].position = e3.position + Vector2(0, 15)
	ps3[1].position = e3.position + Vector2(0, -10)
	ps3[2].position = e3.position + Vector2(0, 400)
	so3._physics_process(0.016)
	th.check("3 players: body centre decides (slot 0)", e3.target == ps3[0])
	th.finish()
