# Headless test: godot --headless --path godot --script res://tests/enemies/zombi_exe_test.gd   (docs/enemies/zombi.md, roadmap M1)
# Exe values of the Zombie ("zombi"): spawn (HP 8, hidden, wait rand(1,20) x 0.1 s), the rise (anim 0, face the target, sounds), the rising walk
# (anim 1, vx 30), the walk sink conditions (room, 10 s timer, edge), the death scatter (7 parts) and that the parts free themselves with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _make(target: Node2D, x: float) -> EnemyZombie:
	var z := EnemyZombie.new()
	z.position = Vector2(x, 200)
	z.hit = _grid()
	z.is_solid = z.hit.point
	root.add_child(z)
	z.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")), target)
	return z

var hit: StageHit
func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 120
	h.h = 40
	h.data.resize(120 * 40 * 2)
	for x in 120:
		for y in 40:
			h.data[(y * 120 + x) * 2] = 0
			h.data[(y * 120 + x) * 2 + 1] = 3 if y >= 13 else 0
	return h

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(400, 200)
	root.add_child(p)

	# ---- spawn
	var z := _make(p, 100)
	await _frames(2)
	th.check("hp 8 from EnemyParam", z.stats.record.o06 == 8, str(z.stats.record.o06))
	# the hidden wait counts down every physics frame: the 2 frames awaited above already took up to 2 x DT off a rolled 0.1 (rand = 1, 1 in 20)
	th.check("state 4 hidden, wait rand(1,20) x 0.1 in [0.1, 2.0] (minus the 2 elapsed frames)", z.state == EnemyZombie.S_HIDDEN and z.timer >= 0.1 - 2.0 * DT - 1e-6 and z.timer <= 2.0, str(z.state, z.timer))

	# ---- rise: set the wait to 0 and tick (state 0 rise is transient -> state 1 rising same frame)
	z.timer = 0.0
	await _frames(2)
	th.check("rises: anim 0 deru, past the transient rise state", z.spr.animation == &"a000" and z.state == EnemyZombie.S_RISING, str(z.state, z.spr.animation))
	await _until(func(): return z.hurt_boxes().size() == 1, 120)   # the first steps of the rise have no box
	th.check_eq("rising: he can be hit, touching him does no harm (0x40000008)", [z.state, z.hurt_boxes().size(), z.contact_boxes().size()], [EnemyZombie.S_RISING, 1, 0])
	th.check("faces the target (right)", z.facing > 0)
	th.check("visible while rising", z.visible)

	# ---- rising -> walk
	var walked := await _until(func(): return z.state == EnemyZombie.S_WALK, 120)
	th.check_eq("walking: his one box hurts too", [z.hurt_boxes().size(), z.contact_boxes().size()], [1, 1])
	th.check("rising -> walk (anim 1 aruki, vx 30)", walked and z.spr.animation == &"a001" and absf(z.vel.x) == 30.0, str(z.state, z.spr.animation, z.vel))

	# ---- 10 s walk timer -> sink
	z.walk_t = 9.99
	await _frames(3)
	th.check("walked > 10 s -> sink (state 3, anim 2 kaeru)", z.state == EnemyZombie.S_SINK and z.spr.animation == &"a002", str(z.state, z.spr.animation))
	var hidden := await _until(func(): return z.state == EnemyZombie.S_HIDDEN, 120)
	th.check("sink ends: hidden, moved back to spawn, wait rand(1,10) x 0.1", hidden and z.position == z.spawn_pos and z.timer >= 0.1 and z.timer <= 1.0, str(z.position, z.spawn_pos, z.timer))
	z.queue_free()

	# ---- death scatter
	await _frames(1)
	z = _make(p, 100)
	await _frames(5)
	z.kill()
	await _frames(3)
	th.check("OnDeath: state 5, body hidden, 7 parts", z.state == EnemyZombie.S_DEAD and not z.spr.visible and z.parts.size() == 7, str(z.state, " ", z.parts.size()))
	var hi_ok := true   # no attacker record: high mode, no knock: parts 0, 1, 2, 4 drop in place spinning +-frand(pi / 2, 3 pi / 2), fade step 2
	for i in [0, 1, 2, 4]:
		hi_ok = hi_ok and absf(z.parts[i][1].x) < 0.001 and absf(z.parts[i][2]) >= PI * 0.5 - 0.001 and absf(z.parts[i][2]) <= PI * 1.5 + 0.001 and z.parts[i][4] == 2
	th.check("high hit: parts 0 1 2 4 fall in place (spin +-frand(pi/2, 3pi/2), step 2)", hi_ok)
	th.check("no boxes while dying", z.hurt_boxes().is_empty() and z.contact_boxes().is_empty())
	var gone := await _until(func(): return z.removed, 400)
	th.check("parts faded (part 3 after the 1 s wait) -> removed", gone and z.removed)
	z.queue_free()
	# low hit (contact below position.y - 20) with a knock speed: parts 0 1 2 4 flung at 200 x frand(0.5, 1.2), parts 3 5 6 spin +-pi with a 1 s delay
	await _frames(1)
	z = _make(p, 100)
	await _frames(5)
	HitCheck.mark_attack(z, z.position + Vector2(-20, -4), 200.0, Vector2(1, 0))
	z.receive_hit(0.0)
	z.hp = 0.0
	z.kill()
	var lo_ok := z.parts.size() == 7
	if lo_ok:
		for i in 7:
			var q: Array = z.parts[i]
			if i in [3, 5, 6]:
				lo_ok = lo_ok and q[1] == Vector2.ZERO and is_equal_approx(absf(q[2]), PI) and q[5] == 1.0 and q[4] == 2
			else:
				var sp: float = (q[1] as Vector2).length()
				lo_ok = lo_ok and (q[1] as Vector2).x > 0.0 and sp >= 99.9 and sp <= 240.1 and q[4] >= 2 and q[4] <= 4
	th.check("low hit, knock 200 right: 0 1 2 4 flung, 3 5 6 spin +-pi with a 1 s delay", lo_ok)
	# high hit pointing up: every part flung at 200 x frand(0.8, 1.2)
	z.queue_free()
	await _frames(1)
	z = _make(p, 100)
	await _frames(5)
	HitCheck.mark_attack(z, z.position + Vector2(0, -80), 200.0, Vector2(0.3, -1))
	z.receive_hit(0.0)
	z.hp = 0.0
	z.kill()
	var up_ok := z.parts.size() == 7 and z.parts.all(func(q): return (q[1] as Vector2).length() >= 159.9 and (q[1] as Vector2).length() <= 240.1)
	th.check("high hit pointing up: all 7 parts flung at 200 x frand(0.8, 1.2)", up_ok)
	z.queue_free()
	await _frames(10)
	var left := 0
	for c in root.get_children():
		if c is EnemyZombie: left += 1
	th.check("owner removed: the death parts freed themselves", left == 0, str(left))

	# PH-3b: a part contact (not parts 3 / 5 / 6, first contact) makes the additive p_com00 puff: anim 8, palette row 5, 0.417 s, fading over the last 0.1 s
	z = _make(p, 100)
	await _frames(5)
	z.receive_hit(0.0)
	z.hp = 0.0
	z.kill()
	var puff: FxSprite = null
	for i in 240:
		await physics_frame
		for c in root.get_children():
			if c is FxSprite:
				puff = c
		if puff != null:
			break
	th.check("a part contact spawns the p_com00 puff", puff != null)
	if puff != null:
		var m := puff.material as ShaderMaterial
		th.check("puff: anim 8, palette row 5, additive, life 25 of its 26 ticks (0x823d3460)", puff.animation == &"a008" and m != null and int(m.get_shader_parameter("palette_offset")) == 5 and m.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD] and absf(puff.life - 25.0 / 60.0) < 0.001, "%s %s" % [puff.animation, puff.life])
		var full := puff.modulate.a
		await _frames(40)
		th.check("puff held at full alpha, then freed itself by 0.5 s", full == 1.0 and not is_instance_valid(puff), str(full))
	z.queue_free()

	th.finish()
