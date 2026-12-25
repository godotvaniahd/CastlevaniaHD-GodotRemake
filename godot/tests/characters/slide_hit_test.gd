# Headless test: godot --headless --path godot --script res://tests/characters/slide_hit_test.gd
# The slide's OPD box 1 is an attack box (0x8244a450 box 1, no hand in use -> DLL vt+0x3e4): anim ids 0x17..0x1b flags 0x80100004 | element 0x40 | blow 0x20000,
# power int((1 + 0.01 Spiked Boots) x (0.25 STR + 1)), re-hit 0.5 s; Fuma slashes, and his look-up pose (anim 6) has a box too. All ten characters by their own frames.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
class Dummy extends EnemyBase:
	var hits: Array = []
	var rect := Rect2(-1000, 0, 10, 10)
	func receive_hit(power: float, flags := 0, _dragon_helm: Array = [], _berserker: Array = []) -> float:
		hits.append([power, flags, hit_vec, hit_knock])
		return power
	func boxes() -> Array:
		return [rect]

func _init() -> void:
	create_timer(60.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	GameInput.setup()
	var ej = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json"))
	for id in range(1, 12):
		var kit := CharacterRegistry.kit(id)
		if kit == null:
			continue
		var p := Player.new()
		p.def = kit.player_def()
		p.hit = h
		p.use_script = true
		p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
		p.position = Vector2(480, FLOOR)
		root.add_child(p)
		kit.build(p, null, SaveData.new())
		p.apply_equip({})
		var z := Dummy.new()
		z.setup("res://assets/enemies/zombi", ej)
		root.add_child(z)
		var a: CharacterAttack = p.attack
		a.enemies = [z]
		a.strength = 21.0
		await physics_frame
		p.script_in = Vector3(0, 0, 1); await physics_frame
		p.script_in = Vector3(0, 1, 1)
		z.rect = Rect2(300, 380, 360, 110)
		var with_box := 0
		var first := -1
		for i in 60:
			await physics_frame
			p.script_in = Vector3.ZERO
			if p.slide_t < 0.0:
				break
			if p.attack_rect() != null:
				with_box += 1
				if first < 0:
					first = i
		var key := String(p.def.key) if p.def != null else "Soma"
		var fuma := key == "Fuma"
		print(key, " box frames ", with_box, " hits ", z.hits)
		if with_box == 0:
			th.check_eq(key + ": a slide without box 1 does not hurt", z.hits.size(), 0)
			th.check_eq(key + ": is the one without a slide box", key, "Maria")
		else:
			var fl := 0x80100000 | 0x20000 | 4 | (0x20 if fuma else 0x40)
			th.check(key + ": the slide hurts", z.hits.size() >= 1, str(z.hits.size()))
			th.check(key + ": at most twice (re-hit 0.5 s)", z.hits.size() <= 2, str(z.hits.size()))
			if not z.hits.is_empty():
				th.check_eq(key + ": power, flags, direction, blow", z.hits[0], [6.0, fl, Vector2(p.facing, 0), 50.0])
		if fuma:   # the raised blade of the look-up pose (OPD 0, box 1 -8,-64 10x16)
			for i in 40:
				await physics_frame
			z.hits.clear()
			p.script_up = true
			for i in 10:
				await physics_frame
				if p.look_up: break
			print("look up ", p.look_up, " ", p.spr.animation, " ", z.hits)
			z.rect = Rect2(p.position + Vector2(-6, -62), Vector2(4, 4))
			z.hits.clear()
			for i in 64: await physics_frame
			th.check_eq("Fuma's look-up hurts once per 0.5 s", z.hits.map(func(x): return [x[0], x[1]]), [[6.0, 0x80020024], [6.0, 0x80020024]])
		p.queue_free(); z.queue_free()
		await physics_frame
	th.finish()
