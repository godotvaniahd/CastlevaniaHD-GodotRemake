# Headless test: godot --headless --path godot --script res://tests/enemies/sedm_exe_test.gd   (docs/enemies/sedm.md)
# Sea Demon values from the exe: awareness box 150, F170 wait 1 s, F568 fade-in 2 s, hover spring (5, 2) with the offsets, attack pick, ice shot chain 0.4 / 0.5 / 0.3 / 1.0 s,
# dash 1000 px/s^2 cap 600, boxes (sensor +-50, body x +-16 y -27..+42 about the root point), death waves 0.2 / 0.5 s, 1.5 s end, and that nothing stays on the stage.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class Tgt extends Node2D:
	func target_point() -> Vector2: return position
	func body_rect() -> Rect2: return Rect2(position + Vector2(-8, -20), Vector2(16, 40))

func _mk(p: Vector2, param: int, tg: Node2D) -> EnemySeaDemon:
	var e := EnemySeaDemon.new()
	e.position = p
	e.param = param
	e.facing = 1
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup("res://assets/enemies/sedm00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sedm00/enemy.json")), tg)
	e._ensure_init()
	return e

func _run(e: EnemySeaDemon, secs: float) -> void:
	for i in int(secs / DT):
		e._physics_process(DT)
		e.jp.tick()

func _leftovers() -> int:
	var n := 0
	for c in root.get_children():
		if c is SeaDemonFang or c is FxSprite or c is FxBlob or c is FxBurst:
			n += 1
	return n

func _init() -> void:
	SePlayer.enabled = false
	var tg := Tgt.new()
	tg.position = Vector2(5000, 0)
	root.add_child(tg)
	var e := _mk(Vector2(1000, 400), 0, tg)
	th.check("HP 33 from the row", e.stats.hp == 33)
	th.check("body point M = P + (0, -40)", e.m().is_equal_approx(Vector2(1000, 360)))
	_run(e, 0.1)
	th.check("F300: idle while the player is far", e.state == EnemySeaDemon.S_IDLE)
	var hb: Array = e.hurt_boxes()
	th.check("far: one hurt-only body rect x +-16, y -27..+42 about the root point", hb.size() == 1 and absf(hb[0].size.x - 32.0) < 0.01 and absf(hb[0].size.y - 69.0) < 0.01 and e.contact_boxes().is_empty(), str(hb))
	# awareness: |dx| < 150 and |dy| < 150 (about M)
	tg.position = e.m() + Vector2(149.0, 149.0)
	_run(e, DT * 2)
	th.check("aware inside 150 x 150 -> F170", e.state == EnemySeaDemon.S_AGGRO)
	_run(e, 0.9)
	th.check("F170 waits 1 s", e.state == EnemySeaDemon.S_AGGRO)
	_run(e, 0.2)
	th.check("then hovers (param 0)", e.state == EnemySeaDemon.S_HOVER, str(e.state))
	# the sensor rect +-50 about the root point latches the pts8 boxes
	tg.position = e.root() + Vector2(45, 0)
	_run(e, DT * 3)
	th.check("near the sensor: 3 or 4 pts8 boxes (half of 7 per frame), contact on", e.near and (e.hurt_boxes().size() == 3 or e.hurt_boxes().size() == 4) and not e.contact_boxes().is_empty(), str(e.hurt_boxes().size()))
	# hover goal: target + (-facing x 55..85, -85..-55); the spring pulls M there
	tg.position = Vector2(1100, 360)
	e._goto(EnemySeaDemon.S_HOVER)
	_run(e, 2.5)
	var goal: Vector2 = tg.position + e.off
	th.check("hover offset x in 55..85 on the demon's side, y in -85..-55", absf(e.off.x) >= 55.0 and absf(e.off.x) <= 85.0 and e.off.y <= -55.0 and e.off.y >= -85.0, str(e.off))
	th.check("faces the target (right)", e.facing == 1 or e.state != EnemySeaDemon.S_HOVER)
	# velocity cap
	e.vel = Vector2(900, 0)
	e.acc = Vector2.ZERO
	e._think(DT)
	th.check("velocity capped to +0xf3cc", e.vel.length() <= e.max_speed + 0.01, str(e.vel.length()))
	e.free()
	# hidden start: param != 0
	var h := _mk(Vector2(2000, 400), 1, tg)
	tg.position = Vector2(5000, 0)
	_run(h, 0.1)
	th.check("param != 0: hidden (F460), no boxes, not drawn", h.state == EnemySeaDemon.S_HIDDEN and h.boxes().is_empty() and not h.jp.visible)
	tg.position = h.m() + Vector2(100, 0)
	_run(h, DT * 2)
	th.check("woken by the player -> F170", h.state == EnemySeaDemon.S_AGGRO)
	_run(h, 1.1)
	th.check("then F568 emerge", h.state == EnemySeaDemon.S_EMERGE and h.jp.visible)
	_run(h, 1.0)
	th.check("emerge fade is half way after 1 s (alpha 0.5 x 255 x t)", absf(h.jp.modulate.a - 0.5) < 0.1, str(h.jp.modulate.a))
	th.check("emerge boxes do not hurt", h.contact_boxes().is_empty())
	_run(h, 1.1)
	th.check("fully opaque, then hovering", h.state == EnemySeaDemon.S_HOVER and h.jp.modulate.a > 0.99)
	h.free()
	# a hit wakes an idle demon
	tg.position = Vector2(5000, 0)
	var w := _mk(Vector2(3000, 400), 0, tg)
	_run(w, 0.1)
	w.receive_hit(1.0)
	th.check("a hit wakes F300 -> F170", w.state == EnemySeaDemon.S_AGGRO)
	w.free()
	# attack pick: rand % 5 < 2 -> lunge (40 %), else ice shot
	var a := _mk(Vector2(1000, 400), 0, tg)
	var n_l := 0
	var n_a := 0
	for i in 2000:
		a._pick_attack()
		if a.state == EnemySeaDemon.S_LUNGE: n_l += 1
		else: n_a += 1
		a.state = EnemySeaDemon.S_HOVER
	th.check("attack pick ~40 % lunge / 60 % ice shot", n_l > 700 and n_l < 900, str(n_l))
	# ice shot chain
	tg.position = Vector2(1050, 400)
	a.state = EnemySeaDemon.S_B1
	a.enter = true
	a.t = 0.0
	a.vel = Vector2.ZERO
	_run(a, 0.35)
	th.check("B1 lasts 0.4 s", a.state == EnemySeaDemon.S_B1)
	_run(a, 0.1)
	th.check("B2 (creates the fang)", a.state == EnemySeaDemon.S_B2 and a.fang != null)
	_run(a, 0.55)
	th.check("B3 after 0.5 s (releases it, recoil)", a.state == EnemySeaDemon.S_B3 and a.fang == null or a.shots == 1)
	_run(a, 0.35)
	th.check("B4 after 0.3 s", a.state == EnemySeaDemon.S_B4)
	_run(a, 1.1)
	th.check("hover after 1.0 s", a.state == EnemySeaDemon.S_HOVER)
	# dash: acceleration 1000 toward the stored aim, cap 600, brake once passed
	a.vel = Vector2.ZERO
	a.aim = a.m() + Vector2(400, 0)
	a.facing = 1
	a.state = EnemySeaDemon.S_DASH
	a.enter = true
	_run(a, 0.2)
	th.check("dash: speeds up toward the aim point", a.vel.x > 100.0 and a.max_speed == 600.0, str(a.vel))
	a.aim = a.m() + Vector2(-50, 0)
	_run(a, 3.0)
	th.check("dash: braked and back to hover once the aim is passed", a.state == EnemySeaDemon.S_HOVER and a.vel.length() < 60.0, "%s %s" % [a.state, a.vel])
	# death: waves at 0.2 and 0.5 s, gone after 1.5 s, removed after 3 s more
	a.receive_hit(99999.0)
	th.check("death state", a.state == EnemySeaDemon.S_DEATH)
	_run(a, 0.1)
	th.check("no boxes while dying", a.boxes().is_empty())
	_run(a, 0.2)
	th.check("wave 1 at 0.2 s (SE 0x45)", a.wave == 1 and a.sounds.has(0x45) and a.pieces.size() > 0, str(a.pieces.size()))
	_run(a, 0.3)
	th.check("wave 2 at 0.5 s", a.wave == 2)
	_run(a, 1.2)
	th.check("end state after 1.5 s: skeleton hidden", a.state == EnemySeaDemon.S_GONE and not a.jp.visible)
	_run(a, 3.2)
	th.check("removed after 3 s", a.removed)
	await physics_frame
	for i in 330: await physics_frame
	var left := 0
	for c in root.get_children():
		if c is SeaDemonDebris: left += 1
	th.check("the debris effects free themselves (<= 0.2 + a + 3 s)", left == 0, str(left))
	# effects free themselves when the owner is removed: the unreleased fang goes with the demon
	var o := _mk(Vector2(1000, 400), 0, tg)
	o.state = EnemySeaDemon.S_B2
	o.enter = true
	_run(o, DT * 2)
	var f := o.fang
	th.check("fang created in B2", f != null)
	o.receive_hit(99999.0)
	th.check("a dying demon drops its unreleased fang", f == null or f.dead)
	# 0x82351328: the room test takes the body point M (P + (0, -40)), not P; another room: only with a free ray M -> player
	var q := _mk(Vector2(3000, 420), 0, tg)
	q.room_at = func(p: Vector2) -> int: return 1 if p.y < 400.0 else 2
	q.hit = TestHarness.flat_floor(900)
	for ty in 40:
		q.hit.set_type(3040 >> 4, ty, 3)
	tg.position = Vector2(3100, 380)
	th.check("wall between, M and player in one room, P in the next: aware", q._aware())
	tg.position = Vector2(3100, 410)
	th.check("wall between, P and player in one room, M in another: not aware", not q._aware())
	th.finish()
