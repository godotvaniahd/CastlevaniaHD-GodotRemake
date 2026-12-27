# Spawn clocks of the weapon art and cast objects, against the exe: the clock field starts at 0 and a child comes when it is strictly above the period
# (+0x180 0x82572ec0 / 0x82573198, +0x18c 0x82584264 / 0x825847dc, +0x180 0x8256b7ac / 0x8256bc7c, 0x8256c21c / 0x8256c4b0, +0x178 0x8256ef2c / 0x8256f380,
# 0x8256fa24 / 0x8256fcb8, +0x180 0x82584cf8 / 0x82585614); the time limit and the child's place use the age before the step (+0x170 is raised last).
# Expected rows from an independent run of that rule at 1 / 59.94 s: [update of the first child (1-based), number of children].
extends SceneTree

var th := TestHarness.new(self)

func _init() -> void:

	var world := Node2D.new()
	root.add_child(world)
	await process_frame
	var pt := func() -> Vector2: return Vector2(100, 100)
	var made := []
	var take := func(c): made.append(c.position); c.free()
	var rows := {
		"Great Sword wave": [func(): var o := GreatSwordWaveArt.new(); o.setup_art(1, pt, Vector2(100, 100)); return o, _exe(0.05, 0.35)],
		"Katana wave": [func(): var o := AlucardKatanaWave.new(); o.setup_wave(6, 1, pt, Vector2(100, 100)); return o, _exe(0.02, 0.25)],
		"Laevatain pillars": [func(): var o := LaevatainArt.new(); o.setup_art(1, pt, Vector2(100, 100), take); return o, [_exe(0.1, 1.0)[0], 24]],
		"Rahab ring": [func(): var o := RahabArt.new(); o.setup_art(1, pt, Vector2(100, 100), take); return o, _exe(1.0 / 120.0, 0.5)],
		"Agni charge": [func(): var o := ArtCharge.new(); o.setup_art(1, pt, Vector2(100, 100), ArtCharge.AGNI, take); return o, _exe(0.01, 0.1)],
		"Rahab charge": [func(): var o := ArtCharge.new(); o.setup_art(1, pt, Vector2(100, 100), ArtCharge.RAHAB, take); return o, _exe(0.0125, 0.1)],
		"Laevatain charge": [func(): var o := ArtCharge.new(); o.setup_art(1, pt, Vector2(100, 100), ArtCharge.LAEVATAIN, take); return o, _exe(0.02, 0.1)],
		"Laevatain stream": [func(): var o := AlucardStream.new(); o.setup_stream(0x19, 1, pt, Vector2(100, 100), false, false, take); return o, [_exe(0.025, 0.2)[0] + 1, _exe(0.025, 0.2)[1]]],
	}
	for n in rows:
		made.clear()
		var o: AlucardCastObject = rows[n][0].call()
		world.add_child(o)
		o.set_physics_process(false)
		var base := world.get_child_count()
		var first := 0
		for k in 70:
			if o.dead:
				break
			o.step(1.0 / 60.0)
			if first == 0 and made.size() + world.get_child_count() - base > 0:
				first = k + 1
				if n == "Agni charge" or n == "Laevatain stream":
					# x = 100 + 15 + age x 320 (charge, first child at age 0) or + age x 240 (stream, second update's age)
					var want := 115.0 if n == "Agni charge" else 115.0 + 240.0 / 60.0
					th.check_near(n + ": first child's x from the age before the step", made[0].x, want, 0.01)
		th.check_eq(n + ": update of the first child, count", [first, made.size() + world.get_child_count() - base], rows[n][1])
		for c in world.get_children():
			c.free()
	th.finish()

## The exe's rule: clock 0; per update while age < until: clock += dt, one child per full period above it; age += dt at the end.
static func _exe(every: float, until: float) -> Array:
	var dt := 1.0 / 59.94
	var age := 0.0
	var clock := 0.0
	var first := 0
	var n := 0
	var k := 0
	while age < until:
		k += 1
		clock += dt
		while clock > every:
			clock -= every
			n += 1
			if first == 0:
				first = k
		age += dt
	return [first, n]
