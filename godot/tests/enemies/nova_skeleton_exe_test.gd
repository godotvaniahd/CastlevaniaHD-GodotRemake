# Headless test: godot --headless --path godot --script res://tests/enemies/nova_skeleton_exe_test.gd   (docs/enemies/YA_SK7.md, roadmap M4)
# Exe values of the Nova Skeleton ("YA_SK7"): HP 36, asleep until the 500 x 200 box or a hit (sensed at loop ends of the idle anim), the 60 px/s walk keeping
# 70..130 px, the cast (kind-3 glyph at part - (0, 50), anim 1 held), glyph done -> the Nitesco beam (length 100, not breakable) and anims 2 / 3, glyph
# absorbed -> hop and never again, the death (SE 0xa8, five frame-23 pieces fading over 2 s), zone wait from the kill.
extends SceneTree
var th := TestHarness.new(self)

const STUB := """extends Node2D
var on := false
var lck := 0.0
var save = self
func absorbs_glyphs() -> bool: return on
func target_point() -> Vector2: return global_position + Vector2(0, -20.5)
func acquire(_id: int, _d: int) -> void: pass
"""

## Measure the same simulation time with real-time or accelerated headless rendering.
func _secs(s: float) -> void:
	for tick: int in ceili(s * Engine.physics_ticks_per_second):
		await physics_frame

func _until(cond: Callable, s: float) -> bool:
	for tick: int in ceili(s * Engine.physics_ticks_per_second):
		await physics_frame
		if cond.call():
			return true
	return false

var shots: Array = []

func _make(stage: Node, target: Node2D, x: float) -> EnemyNovaSkeleton:
	var m := EnemyNovaSkeleton.new()
	m.position = Vector2(x, 300)
	m.facing = 1
	m.spawn_shot = func(s: Node) -> void:
		shots.append(s)
		stage.add_child(s)
	stage.add_child(m)
	m.setup("res://assets/enemies/ya_sk7", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ya_sk7/enemy.json")), target)
	m._ensure_init()
	return m

func _init() -> void:
	SePlayer.enabled = false
	var stage := Node2D.new()
	root.add_child(stage)
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var pl: Node2D = gs.new()
	pl.position = Vector2(1000, 300)   # far outside the 500 x 200 box
	stage.add_child(pl)

	var m := _make(stage, pl, 100)
	await _secs(0.1)
	th.check("hp 36 from EnemyParam, ATK 17", m.stats.record.o06 == 36 and int(m.atk) == 17, str(m.stats.record.o06, " ", m.atk))
	th.check("state 0 -> 1, idle anim 4 (A_SK7_TAIKI)", m.state == EnemyNovaSkeleton.S_WAIT and m.spr.animation == &"a004", str(m.state, m.spr.animation))
	th.check("body box 8 x 37 (hurt)", m.hurt_boxes().size() == 1 and m.hurt_boxes()[0].size.x == 8.0 and m.hurt_boxes()[0].size.y == 37.0, str(m.hurt_boxes()))
	th.check("pivot (69, 77): exe point = 19 px above the feet", is_equal_approx(m._pt().y, 300.0 - 19.0), str(m._pt()))

	# ---- asleep: a far player does nothing; a hit wakes it at the next loop end
	await _secs(1.5)
	th.check("asleep while the player is outside the box", m.state == EnemyNovaSkeleton.S_WAIT and m.vel == Vector2.ZERO, str(m.state))
	m._on_hit_alive()
	var woke := await _until(func(): return m.state == EnemyNovaSkeleton.S_WALK, 2.0)
	th.check("a hit wakes it (latch +0xf460) at a loop end: walk anim 0, timer 3.5", woke and m.spr.animation == &"a000" and m.timer >= 3.5, str(m.state, " ", m.timer))
	th.check("walk velocity is exactly +-60 px/s", absf(absf(m.vel.x) - 60.0) < 0.001 and m.vel.y == 0.0, str(m.vel))
	th.check("faces the player (right: x greater)", m.facing == 1)

	# ---- distance keeping at the next loop ends: far (>= 130) forwards, near (<= 70) backwards
	pl.position = Vector2(400, 215)   # 86 px above: inside the wake box, outside the cast box (60 up)
	await _secs(1.2)
	th.check("player 300 px away: walks toward it (+60)", m.vel.x == 60.0, str(m.vel))
	m.position.x = 360.0
	await _secs(1.2)
	th.check("player 40 px away: walks away from the facing (-60)", m.vel.x == -60.0 and m.facing == 1, str(m.vel, " ", m.facing))
	m.queue_free()

	# ---- cast: player in the 130 x [-60, +1] box (feet 300 -> body centre 279.5, part point 281)
	var m2 := _make(stage, pl, 300)
	m2.hit_latch = true
	pl.position = Vector2(400, 300)   # 100 px: inside the 130 box, dy = -1.5
	var cast := await _until(func(): return m2.state == EnemyNovaSkeleton.S_CAST, 3.0)
	th.check("armed + loop end: cast state, anim 1, vel 0", cast and m2.spr.animation == &"a001" and m2.vel == Vector2.ZERO, str(m2.state))
	th.check("the glyph is kind 3 at part - (0, 50)", m2.glyph != null and m2.glyph.kind == 3 and absf(m2.glyph.position.y - (281.0 - 50.0)) < 0.01 and absf(m2.glyph.position.x - m2.position.x) < 0.01, str(m2.glyph.position if m2.glyph else null))
	var fired := await _until(func(): return m2.state == EnemyNovaSkeleton.S_SHOT, 4.0)
	th.check("glyph done (no absorber) -> anim 2 + the beam", fired and m2.spr.animation == &"a002" and shots.size() == 1, str(m2.state, " ", shots.size()))
	var beam: EnemyGlyphShot = shots[0] if shots.size() > 0 else null
	th.check("the beam is Nitesco (glyph id 2064), owner ATK, length 100", beam != null and beam.id == ShanoaGlyphShot.NITESCO and beam._beam_len() == 100.0 and beam.atk == m2.atk, str(beam.id if beam else -1))
	th.check("beam point = part + (16, -12), facing right", beam != null and beam.position.is_equal_approx(Vector2(m2.position.x + 16.0, 269.0)), str(beam.position if beam else null))
	th.check("rule 9: the beam is not breakable (no hurt box)", beam != null and beam.hurt_rect().size == Vector2.ZERO, str(beam.hurt_rect() if beam else null))
	var hopped := await _until(func(): return m2.state == EnemyNovaSkeleton.S_HOP, 3.0)
	th.check("anim 2 ends -> anim 3 (A_SK7_JUMP) state 6", hopped and m2.spr.animation == &"a003", str(m2.state))
	var back := await _until(func(): return m2.state == EnemyNovaSkeleton.S_WALK, 3.0)
	th.check("anim 3 ends -> walk again, timer 0 (next cast needs 3.5 s)", back and m2.timer < 1.0 and not m2.armed, str(m2.state, " ", m2.timer))

	# ---- absorbed by a Shanoa (vt+0x254) within 400 px: hop back, never casts again
	pl.on = true
	m2.timer = 3.5
	var cast2 := await _until(func(): return m2.state == EnemyNovaSkeleton.S_CAST, 3.0)
	th.check("second cast", cast2)
	var hop2 := await _until(func(): return m2.state == EnemyNovaSkeleton.S_HOP, 6.0)
	th.check("absorbed (result 3): hop (anim 3), +0xf467 set, no beam", hop2 and m2.failed and shots.size() == 1, str(m2.state, " ", m2.failed, " ", shots.size()))
	var shots_before := shots.size()
	m2.timer = 3.5
	await _secs(4.0)
	th.check("never casts again after an absorbed glyph", m2.state != EnemyNovaSkeleton.S_CAST and shots.size() == shots_before, str(m2.state))

	# ---- death: SE 0xa8, five pieces fading over 2 s, removed, zone wait from the kill
	pl.on = false
	HitCheck.mark_attack(m2, m2.position + Vector2(-20, -30), 200.0, Vector2(1, 0))   # 0x82246df0: +0x1b4 = unit(region vector), +0x1cc = knock speed
	m2.receive_hit(0.0)
	th.check("marked hit: +0x1b4 / +0x1cc from the attack", m2._hit_dir == Vector2(1, 0) and m2._hit_power == 200.0, "%s %s" % [m2._hit_dir, m2._hit_power])
	m2.kill()
	var fly := m2.parts.all(func(p): return (p[1] as Vector2).x > 0.0 and (p[1] as Vector2).y < 0.0 and (p[1] as Vector2).length() >= 99.9 and (p[1] as Vector2).length() <= 240.1 and p[2] > 0.0)
	th.check("pieces fly up-right at 200 x frand(0.5, 1.2), spin clockwise (exe negative)", fly)
	th.check("OnDeath: state 8, body hidden, 5 frame-23 pieces, killed flag", m2.state == EnemyNovaSkeleton.S_DIE and not m2.spr.visible and m2.parts.size() == 5 and m2.killed and m2.zone_wait_from_kill, str(m2.state, " ", m2.parts.size()))
	th.check("no boxes while dying", m2.hurt_boxes().is_empty() and m2.contact_boxes().is_empty())
	await _secs(1.0)
	var a: float = m2.parts[0][0].modulate.a if m2.parts.size() > 0 else -1.0
	th.check("pieces half faded at 1 s", a > 0.35 and a < 0.65, str(a))
	var gone := await _until(func(): return m2.state == EnemyNovaSkeleton.S_END, 1.6)
	th.check("after 2 s the pieces are gone, state 9, object hidden", gone and m2.parts.is_empty() and m2.removed, str(m2.state))
	var left := 0
	for c in m2.get_children():
		if c is Sprite2D and c != m2.spr and not c.is_queued_for_deletion():
			left += 1
	th.check("no effect node outlives the death", left == 0, str(left))
	# effects free themselves with the owner
	var m3 := _make(stage, pl, 600)
	m3.kill()
	var n := m3.parts.size()
	m3.queue_free()
	await process_frame
	await process_frame
	th.check("owner removal frees the pieces", n == 5 and not is_instance_valid(m3))
	for s in shots:
		if is_instance_valid(s):
			s.queue_free()

	th.finish()
