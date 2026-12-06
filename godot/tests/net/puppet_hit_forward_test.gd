# Headless test: godot --headless --path godot/godot --script res://tests/net/puppet_hit_forward_test.gd
# A client's hit on a puppet reaches the host (M5/35 build results 2026-12-06): every receive_hit override must forward before it touches HP or
# the marked part (EnemyBase.forward_hit), and the host's copy runs the class's hit rule on the same part (EnemyBase.apply_net_hit). The exe runs the
# hit rule on the attacker's console and pools only the HP sum (NETCODE.md 4; Gergoth 0x8228fd28 with the 50 % floor, Menace 0x8229e898).
# Pairs = a host copy and a client copy (puppet) whose net_hit calls the host's apply path the way NetSession HIT does (minus the transport).
extends SceneTree
var th := TestHarness.new(self)

# --- 1. every enemy script: an overridden receive_hit starts with the puppet forward (catches the next override that forgets it)
func _scripts(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for s in d.get_directories():
		_scripts(dir.path_join(s), out)

func _lint() -> void:
	var files: Array = []
	_scripts("res://enemies", files)
	var bad: Array = []
	var n := 0
	for p: String in files:
		var lines := FileAccess.get_file_as_string(p).split("\n")
		for i in lines.size():
			if not lines[i].begins_with("func receive_hit("):
				continue
			n += 1
			var j := i + 1
			while j < lines.size() and lines[j].strip_edges() == "":
				j += 1
			var first := lines[j].strip_edges() if j < lines.size() else ""
			var ok := first.begins_with("if puppet: return forward_hit(") or first.begins_with("if own.puppet: return own.forward_hit(")
			if p.ends_with("common/enemy_base.gd"):   # the base checks removed first, then forwards
				ok = lines[j + 2].strip_edges().begins_with("if puppet: return forward_hit(") if j + 2 < lines.size() else false
			var gd := load(p) as GDScript
			if not ok or gd == null or not gd.can_instantiate():
				bad.append("%s:%d" % [p, i + 1])
	th.check("every enemy receive_hit (%d) forwards a puppet's hit to the host first" % n, n >= 20 and bad.is_empty(), str(bad))

# --- helpers
func _pair(make: Callable) -> Array:   # [host, client, sent infos]
	var h: EnemyBase = make.call()
	var c: EnemyBase = make.call()
	var sent: Array = []
	c.puppet = true
	c.net_hit = func(_e: EnemyBase, p: float, f: int, info: Array) -> float:
		sent.append(info)
		EnemyBase.remote_slot = 1
		EnemyBase.apply_net_hit(h, p, f, info, null)
		EnemyBase.remote_slot = -1
		return 0.0
	return [h, c, sent]

func _floor_hit(y: float) -> StageHit:
	var w := StageHit.new()
	w.w = 200
	w.h = 130
	w.data.resize(w.w * w.h * 2)
	for tx in w.w:
		for ty in range(int(y) >> 4, w.h):
			w.data[(ty * w.w + tx) * 2 + 1] = 3
	return w

# --- 2. Gergoth: a client's leg hit lowers the host's HP and the host's leg pool; the 50 % floor clamp runs on the host
func _gergoth(target: Node2D) -> void:
	const DIR := "res://assets/enemies/boss_fafni_00"
	var make := func() -> EnemyGergoth:
		var e := EnemyGergoth.new()
		e.position = Vector2(700, 300)
		e.is_solid = func(p: Vector2) -> bool: return p.y >= 300.0
		root.add_child(e)
		e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
		e.set_physics_process(false)
		return e
	var r := _pair(make)
	var h: EnemyGergoth = r[0]
	var c: EnemyGergoth = r[1]
	h.broken = true
	c.broken = true
	var hp0 := h.hp
	c.receive_hit(60.0)
	var body_d := hp0 - h.hp
	th.check("Gergoth: a client's body hit lowers the HOST's HP", body_d > 0.0, "host %s -> %s" % [hp0, h.hp])
	th.check("Gergoth: the client copy's HP is not changed locally (comes back in the snapshot)", c.hp == c.max_hp, str(c.hp))
	var hp1 := h.hp
	c.hit_part = EnemyGergoth.LEG_A
	c.receive_hit(60.0)
	var leg_d := hp1 - h.hp
	th.check("Gergoth: the part index goes with the hit (LEG_A) and is consumed on the client", r[2].back()[0] == EnemyGergoth.LEG_A and c.hit_part == -1, str(r[2].back()))
	th.check("Gergoth: a client's leg hit takes leg A's pool on the HOST (about half a body hit)", h.armour_a == 120.0 - leg_d and h.armour_b == 120.0 and leg_d > 0.0 and leg_d < body_d, "%s %s d=%s" % [h.armour_a, h.armour_b, leg_d])
	th.check("Gergoth: the client's leg pool is untouched", c.armour_a == 120.0 and c.armour_b == 120.0)
	th.check("Gergoth: the host's hit_part is reset after the hit", h.hit_part == -1)
	h.broken = false   # phase rule on the host: HP stays at 50 % until the floor break
	h.hp = h.max_hp * EnemyGergoth.FLOOR_HP + 5.0
	c.receive_hit(9999.0)
	th.check("Gergoth: the host clamps a client's hit at the 50 % floor (0x8228fd28)", is_equal_approx(h.hp, h.max_hp * EnemyGergoth.FLOOR_HP), str(h.hp))
	th.check("Gergoth: a remote hit is not the host's own (kill credit MA-2)", not h.own_hit)
	h.queue_free()
	c.queue_free()

# --- 3. Menace: a client's weak-point hit lowers the host's part HP and boss HP by the same amount; asleep forces 1 on the host
func _menace(target: Node2D) -> void:
	const DIR := "res://assets/enemies/last"
	var make := func() -> EnemyMenace:
		var e := EnemyMenace.new()
		e.position = Vector2(2400, 1904)
		var w := _floor_hit(1904.0)
		e.hit = w
		e.is_solid = w.point
		root.add_child(e)
		e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
		e.set_physics_process(false)
		e.jp.set_physics_process(false)
		for i in 3:   # Init 0x8229e148 runs on the first update (weak parts at half HP)
			e._physics_process(1.0 / 60.0)
			e.jp._physics_process(1.0 / 60.0)
		return e
	var r := _pair(make)
	var h: EnemyMenace = r[0]
	var c: EnemyMenace = r[1]
	c.hit_part = 0
	c.receive_hit(300.0)
	th.check("Menace asleep: a client's hit deals the forced 1 on the HOST", h.hp == h.max_hp - 1.0 and c.hp == c.max_hp, "%s %s" % [h.hp, c.hp])
	h.state = EnemyMenace.S_READY   # awake on the host
	h.awake = true
	h.def = 50.0
	var hp0 := h.hp
	var w0: float = h.weak_hp[0]
	c.hit_part = 0
	c.receive_hit(300.0)
	var want: float = CvDamage.player_hits_enemy(300.0, 0, 0.0, h.max_hp, h.resist, [], [], false) * 3.0
	th.check("Menace: a client's chest hit lowers the HOST's part 0 HP (DEF 0 x 3)", is_equal_approx(w0 - h.weak_hp[0], want) and want > 1.0, "%s %s" % [w0 - h.weak_hp[0], want])
	th.check("Menace: ...and the HOST's boss HP by the same amount", is_equal_approx(hp0 - h.hp, want), str(hp0 - h.hp))
	th.check("Menace: the client copy's part HP is untouched", is_equal_approx(c.weak_hp[0], c.max_hp * 0.5))
	var w1: float = h.weak_hp[1]
	c.hit_part = 1
	c.receive_hit(300.0)
	th.check("Menace: part 1 goes to the host's part 1 only", h.weak_hp[1] < w1 and is_equal_approx(h.weak_hp[0], w0 - want))
	h.queue_free()
	c.queue_free()

# --- 4. attacker record: the host's copy gets the client's attacker centre and knock speed (skeleton hit direction 0x82246df0)
func _skeleton(target: Node2D) -> void:
	var make := func() -> EnemySkeleton:
		var s := EnemySkeleton.new()
		s.position = Vector2(400, 160)
		s.hit = _floor_hit(160.0)
		root.add_child(s)
		s.setup("res://assets/enemies/ya_skl", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ya_skl/enemy.json")), target)
		s.set_physics_process(false)
		return s
	var r := _pair(make)
	var h: EnemySkeleton = r[0]
	var c: EnemySkeleton = r[1]
	h.max_hp = 1000.0
	h.hp = 1000.0
	c.max_hp = 1000.0
	c.hp = 1000.0
	var hb: Array = h.hurt_boxes()
	var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else h.position
	HitCheck.mark_attack(c, vc + Vector2(-60, 0), 120.0)
	c.receive_hit(10.0)
	th.check("skeleton: the host gets the client's knock speed", h._hit_power == 120.0, str(h._hit_power))
	th.check("skeleton: the host's hit direction points away from the client's attacker", h._hit_dir.x > 0.9, str(h._hit_dir))
	th.check("skeleton: the host's HP falls, the client's not", h.hp < 1000.0 and c.hp == 1000.0)
	h.queue_free()
	c.queue_free()

# --- 5. wire guard: a well-formed record passes, garbage is dropped (the hit then applies without a part)
func _wire() -> void:
	th.check("HIT record of net_hit_info passes the packet guard", NetSession._hit_info_ok([2, Vector2.INF, 0.0, Vector2.ZERO]))
	th.check("garbage HIT record is dropped", not NetSession._hit_info_ok(["x", 1, 2]) and not NetSession._hit_info_ok([1, 2, 3, 4]))

func _init() -> void:
	await th.setup()
	SePlayer.enabled = false
	var target := Node2D.new()
	root.add_child(target)
	_lint()
	_gergoth(target)
	_menace(target)
	_skeleton(target)
	_wire()
	th.finish()
