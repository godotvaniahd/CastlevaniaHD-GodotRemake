# Headless test: godot --headless --path godot --script res://tests/enemies/succubus_exe_test.gd   (docs/enemies/sakyu.md checklist 2026-11-02)
# Values read from the exe: cooldown counter, anim freeze / end windows, backstep anim speed 3, body box flags (0x8234bda8), wake hit rule (0x82348420),
# touch needs a 2nd box, wall probe (ledge segment + wall ray), kiss blood emitter, kiss snap ghost, death dissolve + petals, everything frees itself.
extends SceneTree
var th := TestHarness.new(self)

const STUB := """extends Node2D
var held_by: Node = null
var dead := false
var max_hp := 100.0
var hp := 100.0
var damage = self
func defense() -> float: return 0.0
func magic_defense() -> float: return 0.0
func elem_resist() -> Array: return []
func body_rect() -> Rect2: return Rect2(position - Vector2(8, 40), Vector2(16, 40))
func drain(d: float) -> bool:
	hp -= d
	return false
"""

class ContactFixture extends EnemySuccubus:
	func boxes() -> Array:
		return [Rect2(0, 0, 12, 12), Rect2(8, 0, 12, 12)]

func _check_contact() -> void:
	var enemy: ContactFixture = ContactFixture.new()
	enemy.atk = 100.0
	enemy.state = EnemySuccubus.FLY
	var outer: Rect2 = Rect2(14, 2, 1, 1)
	var both: Rect2 = Rect2(9, 2, 1, 1)
	var neutral: float = enemy.contact_damage(both, 0.0, 0.0, 300.0, [25])
	th.check_eq("first box wins overlap", enemy.contact_flags(), 0x40000009)
	var slash: float = enemy.contact_damage(outer, 0.0, 0.0, 300.0, [25])
	th.check_eq("outer box selects slash", enemy.contact_flags(), 0x40000029)
	th.check("slash resistance reduces only outer contact", slash < neutral)
	enemy.state = EnemySuccubus.HIDDEN
	th.check_eq("disguise neutral damage", enemy.contact_damage(outer, 0.0, 0.0, 300.0, [25]), neutral)
	th.check_eq("disguised box is contact only", enemy.contact_flags(), 0x40000001)
	enemy.latching = true
	th.check_eq("latch does no damage", enemy.contact_damage(outer, 0.0, 0.0, 300.0), 0.0)
	enemy.free()

func _init() -> void:
	_check_contact()
	SePlayer.enabled = false
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = Vector2(2000, 300)
	root.add_child(p)
	var stage := Node2D.new()
	root.add_child(stage)
	var s := EnemySuccubus.new()
	s.position = Vector2(400, 300)
	s.facing = 1
	stage.add_child(s)
	s.setup("res://assets/enemies/sakyu", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sakyu/enemy.json")), p)
	s.rng.seed = 7
	for i in 5: await physics_frame
	# set.dat param byte (vt+0x4c): 0 = disguised (anim 8), nonzero = waits (anim 1)
	th.check("param 0: disguised", s.state == EnemySuccubus.HIDDEN)
	# body boxes: disguised -> box 0 hurt only, box 1 contact only; 1-box frames: hurt only
	var nb := s.boxes().size()
	th.check("disguised hurt boxes = box 0 only", s.hurt_boxes().size() == 1)
	th.check("disguised contact boxes: box 1 only (none for a 1-box frame)", s.contact_boxes().size() == (1 if nb >= 2 else 0), str(nb))
	# hit rule: wake with no damage; the first wake state ignores every hit
	var hp0 := s.hp
	s.receive_hit(5.0)
	th.check("a hit wakes her, no damage", s.state == EnemySuccubus.WAKE and s.hp == hp0)
	s.receive_hit(5.0)
	th.check("hits during the first wake state are ignored", s.hp == hp0 and s.state == EnemySuccubus.WAKE)
	for i in 120: await physics_frame
	th.check("wake 0.8 s + 0.85 s then fly", s.state == EnemySuccubus.WAKE2 or s.state == EnemySuccubus.FLY, str(s.state))
	for i in 60: await physics_frame
	th.check("flying", s.state == EnemySuccubus.FLY)
	# normal state: both boxes hurt + contact (0x40000009 / 0x40000029)
	s._go(EnemySuccubus.FLY, 1)
	s.mt = 0.0
	await physics_frame
	var nb2 := s.boxes().size()
	th.check("flying: hurt boxes = all (<= 2)", s.hurt_boxes().size() == mini(nb2, 2))
	th.check("flying: contact boxes = all (<= 2)", s.contact_boxes().size() == mini(nb2, 2))
	s.latching = true
	th.check("latching: no contact boxes", s.contact_boxes().is_empty())
	th.check("latching: hurt boxes stay", s.hurt_boxes().size() == mini(s.boxes().size(), 2))
	s.latching = false
	# cooldown counter: set -> 0 -> 1 (timer 0) -> counts > 2.0 -> 2 -> clear
	s.cool = true
	s.cool_idx = 0
	var n := 0
	while s.cool and n < 400:
		await physics_frame
		n += 1
	th.check("cooldown lasts about 2.0 s + 2 frames", n >= 120 and n <= 130, str(n))
	# claw: freeze at anim time 0.65, leave when time is outside [0.65, 0.7), afterimage kind 2, cooldown after
	s.state = EnemySuccubus.FLY
	s.vel = Vector2.ZERO
	s._go(EnemySuccubus.CLAW, 2)
	var froze := false
	var trail_kind := ""
	var maxmt := 0.0
	var was_shown := false
	var left_n := -1
	for i in 150:
		await physics_frame
		if was_shown and not s.trail.shown and left_n < 0: left_n = s.trail.samples.size()
		was_shown = s.trail.shown
		if s.state != EnemySuccubus.CLAW:
			break
		if s.frozen:
			froze = true
		if s.trail.shown:
			trail_kind = String(s.trail.anim)
		maxmt = maxf(maxmt, s.mt)
	th.check("claw: afterimage kind 2 while the lunge runs", trail_kind == "a002", trail_kind)
	th.check("claw: anim paused during the lunge", froze)
	th.check("claw: back to fly with the cooldown", s.state == EnemySuccubus.FLY and s.cool)
	th.check("claw: recording stops with the lunge, its ghosts stay until they expire", not s.trail.shown and left_n > 0, str(left_n))
	# backstep: speed 3, freeze at 0.48, no cooldown
	s.cool = false
	s.cool_idx = 0
	s._go(EnemySuccubus.RETREAT, 5, 3.0)
	await physics_frame
	th.check("backstep anim speed 3", is_equal_approx(s.spr.speed_scale, 3.0) or s.frozen)
	var bt := 0
	while s.state == EnemySuccubus.RETREAT and bt < 200:
		await physics_frame
		bt += 1
	th.check("backstep ends without a cooldown", s.state == EnemySuccubus.FLY and not s.cool, "%d frames" % bt)
	th.check("anim speed back to 1", is_equal_approx(s.spr.speed_scale, 1.0))
	# touch needs a frame with 2+ boxes
	p.position = s.position + Vector2(5, 0)
	s._go(EnemySuccubus.LATCH, 4)
	s.sub = 2
	await physics_frame
	var two := s.boxes().size() >= 2
	th.check("touch is false on a 1-box frame", two or not s._touch_player(), str(s.boxes().size()))
	# kiss: blood emitter + ghost on a far snap; follows the player; cooldown after
	s.state = EnemySuccubus.FLY
	s.latching = false
	p.position = s.position + Vector2(300, 0)
	s._go(EnemySuccubus.KISS, 6)
	var ghosts_before := stage.get_child_count()
	for i in 4: await physics_frame
	th.check("kiss holds the player", p.held_by == s)
	th.check("kiss: her depth 25000 (in front of the held player)", s.z_index == DrawOrder.EFFECT_ORTHO, str(s.z_index))
	th.check("kiss snaps beside the player (x -+ 15)", absf(s.position.x - (p.position.x - 15.0 * s.facing)) < 0.5, str(s.position))
	th.check("a 300 px snap leaves a fading copy of her (her current anim, depth 9999)", stage.get_children().any(func(c): return c is AnimatedSprite2D and c.z_index == DrawOrder.layer_depth(3, 9999.0)))
	# PS3-sakyu-1: the copy is never mirrored (the exe never writes the flip byte +0x5a), whichever way she faces
	var gh_ok := true
	var saved_facing := s.facing
	for fc in [1, -1]:
		s.facing = fc
		s._place_sprite()
		var n0 := stage.get_child_count()
		s._ghost(s.position)
		var gnode = stage.get_child(stage.get_child_count() - 1)
		if stage.get_child_count() != n0 + 1 or gnode.flip_h: gh_ok = false
	s.facing = saved_facing
	s._place_sprite()
	th.check("kiss ghost copy is not mirrored, both facings (PS3-sakyu-1)", gh_ok)
	for i in 24: await physics_frame
	th.check("kiss blood at her mouth, red", s.hearts != null and is_instance_valid(s.hearts) and s.hearts.color == Color8(255, 0, 0, 255) and s.hearts.speed == 100.0)
	th.check("kiss blood centre angle (facing right -2.356)", is_equal_approx(s.hearts.center, -2.356194496154785))
	var guard := 0
	while s.state == EnemySuccubus.KISS and guard < 400:
		await physics_frame
		guard += 1
	th.check("kiss over: player released, fly with cooldown", p.held_by == null and s.state == EnemySuccubus.FLY and s.cool)
	th.check("after the push-off: depth 10000 (enemy band)", s.z_index == DrawOrder.ENEMY, str(s.z_index))
	# death: dissolve parts vanish in 0.24 s, petals spawn for 1.5 s, all free themselves
	s.cool = false
	s.kill()
	for i in 4: await physics_frame
	th.check("death: dissolve node, body sprite hidden", s.dissolve != null and not s.spr.visible)
	# 0x8234bc68: 1 x 100 strips over the whole die frame, n = int(33.33 t), strips 0 .. n - 2 hidden: about a third erased after 1 s, all at 3 s
	for i in 56: await physics_frame
	var hs: int = s.dissolve.hidden_strips()
	th.check("death dissolve: strips erased from the top at 33.3 / s (about 32 after 1 s), x squashed to 1 - t / 3", hs >= 28 and hs <= 36 and absf(s.dissolve.scale.x - (1.0 - s.dissolve.t / 3.0)) < 0.02, "hidden %d t %.2f" % [hs, s.dissolve.t])
	var petals := stage.get_children().filter(func(c): return c is SuccubusPetal)
	th.check("death: petals spawn", petals.size() >= 3, str(petals.size()))
	# petal orbit (0x8234c908 listing): a horizontal ring seen from the side: scale 1 + 0.2 cos a, brightness 155 + 100 cos a, behind her (depth
	# 10000) when cos a < 0 else 25000; it rises (accel rand(-140, -80)) while it circles
	var pt: SuccubusPetal = petals[0]
	var ca := cos(pt.theta)
	var pz := DrawOrder.layer_depth(3, 10000.0 if ca < 0.0 else 25000.0)
	th.check("petal ring: scale / brightness / depth from cos a, rising", absf(pt.scale.x - (1.0 + 0.2 * ca)) < 0.01 and absi(pt.bright - (155 + int(100.0 * ca))) <= 1 and pt.z_index == pz and pt.accel.y <= -80.0 and pt.accel.y >= -140.0, "a %.2f s %.3f c %d z %d acc %.0f" % [pt.theta, pt.scale.x, pt.bright, pt.z_index, pt.accel.y])
	s.queue_free()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6500:
		await physics_frame
	var left := stage.get_children().filter(func(c): return c is SuccubusPetal or c is Sprite2D or c is AnimatedSprite2D or c is BloodEffect or c is SuccubusDissolve)
	th.check("effects free themselves after the owner is removed", left.is_empty(), str(left.size()))
	_check_wall_ahead()
	th.finish()

# RQ-sakyu-1: no ledge or wall test in the air; the ray at y - 32 stops at walls only (mode 2), a one-way cell there does not block.
func _check_wall_ahead() -> void:
	var h := StageHit.new()
	h.w = 40
	h.h = 40
	h.data.resize(40 * 40 * 2)
	for tx in 40:
		h.set_type(tx, 20, 3)
	var q := EnemySuccubus.new()
	q.hit = h
	q.facing = 1
	q.position = Vector2(200, 320)
	q.exe_terrain.in_air = false
	th.check("floor ahead: free", not q._wall_ahead())
	h.set_type(13, 18, 1)
	th.check("a one-way cell at y - 32 does not block", not q._wall_ahead())
	h.set_type(13, 18, 3)
	th.check("a wall cell there does", q._wall_ahead())
	h.set_type(13, 18, 0)
	for tx in range(13, 40):
		h.set_type(tx, 20, 0)
	th.check("a gap ahead blocks on the ground", q._wall_ahead())
	q.exe_terrain.in_air = true
	th.check("but not in the air", not q._wall_ahead())
	q.free()
