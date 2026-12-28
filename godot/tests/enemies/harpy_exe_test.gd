# Headless test: godot --headless --path godot --script res://tests/enemies/harpy_exe_test.gd   (docs/enemies/harpy.md, checklist 2026-11-02)
# Spawn (step 2): facing from set.dat (+0x78), no floor drop (flier), no sound group; the anim start offset (k % 7) x 0.1 s is applied.
# Shots (step 6, rule 9): the knife and the Featherblade are NOT breakable by the player (base ctor 0x82481d60 / load 0x824d6ea0, no bit 8).
# Effects (step 7): the 15 death feathers + the trail spawn on death and free themselves when the owner is removed.
extends SceneTree
var th := TestHarness.new(self)

func _make(target: Node2D, at: Vector2) -> EnemyHarpy:
	var m := EnemyHarpy.new()
	m.position = at
	m.facing = -1
	root.add_child(m)
	m.spawn_shot = func(s) -> void: root.add_child(s)
	m.setup("res://assets/enemies/harpy", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/harpy/enemy.json")), target)
	return m

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(1200, 300)
	root.add_child(target)
	# Spawn (step 2): no set.dat param (vt+0x4c base stub); the go-right latch comes from set.dat x (+0x78); no floor drop (flier).
	var m := _make(target, Vector2(400, 300))
	await physics_frame
	await physics_frame
	th.check("spawn: no set.dat param (vt+0x4c base stub)", not ("param" in m), "")
	th.check("spawn: go-right latch from set.dat facing", m.go_right == (m.facing > 0), "go_right=%s facing=%d" % [str(m.go_right), m.facing])
	th.check("spawn: flier starts in INIT -> PATROL, no floor drop", m.state == EnemyHarpy.S_PATROL, "state=%d" % m.state)
	# anim start offset (k % 7) x 0.1 s: k = int((x + y) x 0.1) = int(700 x 0.1) = 70; offset = 70 % 7 = 0 -> frame 0. Use a point with k % 7 != 0.
	var m2 := _make(target, Vector2(402, 300))   # k = int(702 x 0.1) = 70 -> still 0; use 403
	m2.queue_free()
	await physics_frame
	var m3 := _make(target, Vector2(405, 301))   # k = int(706 x 0.1) = 70 -> 0; try a clear one
	m3.queue_free()
	await physics_frame
	var m4 := _make(target, Vector2(410, 300))   # k = int(710 x 0.1) = 71 -> 71 % 7 = 1 -> 6 ticks into the fly anim (frame 0 dur 10)
	await physics_frame
	th.check("anim start offset (k % 7) x 0.1 s applied", m4.spr.frame != 0 or m4.spr.frame_progress > 0.0, "frame=%d" % m4.spr.frame)
	m4.queue_free()
	await physics_frame
	# Shots (rule 9): not breakable (no bit 8 = 8 in the flags, no hurt_rect / take_player_hit / hp).
	var k := EnemyHarpyKnife.make(Vector2.ZERO, Vector2(1, 1), 10.0)
	root.add_child(k)
	th.check("knife: not breakable (no bit 8, no hurt_rect / take_player_hit / hp)", (k.flags & 8) == 0 and not k.has_method("hurt_rect") and not k.has_method("take_player_hit") and not ("hp" in k), "flags=%x" % k.flags)
	var fb := EnemyFeatherblade.make(Vector2.ZERO, 0.2618, 1, 3, 1.0, 10.0)
	root.add_child(fb)
	th.check("featherblade: not breakable (no bit 8)", (fb.flags & 8) == 0 and not fb.has_method("hurt_rect") and not fb.has_method("take_player_hit") and not ("hp" in fb), "flags=%x" % fb.flags)
	k.queue_free()
	fb.queue_free()
	# Effects (step 7): the 15 death feathers + the trail spawn on death; every one frees itself after the owner is removed.
	m.receive_hit(9999.0)
	await physics_frame
	await physics_frame
	th.check("death: 15 feathers spawn at the burst", m.fx_n >= 15, "fx_n=%d" % m.fx_n)
	var feather_seen := 0
	for i in 240:
		await physics_frame
		feather_seen = maxf(feather_seen, m.fx_n)
		if m.removed and m.fx_n >= 15:
			break
	th.check("death: trail feathers spawn too", feather_seen > 15, "fx_n=%d" % feather_seen)
	# 5 s after the body is gone: every feather freed itself (fade end <= 1.0 s).
	var left := 0
	for i in 360:
		await physics_frame
		left = root.get_children().filter(func(c): return c is EnemyHarpyFeather).size()
		if left == 0:
			break
	th.check("death feathers free themselves when the owner is removed", left == 0, "left=%d" % left)
	var hf := EnemyHarpyFeather.make(Vector2.ZERO, Vector2.RIGHT, RandomNumberGenerator.new())
	root.add_child(hf)
	th.check("death feather: always mirrored (update 0x822d6800, +0x5a = 2)", hf.spr.flip_h and hf.spr.offset.x == -12.0, str(hf.spr.offset))
	hf.free()
	th.finish()
