# Headless test: godot --headless --path godot --script res://tests/characters/attack_cancel_test.gd
# Swing cancels: 0x830abc10 preserves the body clock after phase1 on landing;
# host 0x824478ec/0x82447a98 forwards that restart flag to0x823d3248.
# Back-dash and hurt cancel it; body completion ends an uninterrupted attack.
extends SceneTree
var th := TestHarness.new(self)

func _wait(ticks: int) -> void:
	await create_timer(ticks / 60.0, true, true).timeout

func _until(cond: Callable, max_ticks := 300) -> void:
	var n := 0
	while not cond.call() and n < max_ticks:
		await physics_frame
		n += 1

func _init() -> void:
	create_timer(60.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog: test did not finish in 60 s")
		quit(2))
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in 30:   # floor row y=480 for x < 480 (ledge at 480)
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 200.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup(p, SomaAttack.WEAPON_OPD, {"o1c": 8, "o1e": 8, "o24": 0}, 5.0, [])
	p.attack = a
	await _wait(3)
	# 1. air swing -> lands mid-swing -> still running to the end
	p.fy = 440.0; p.on_ground = false; p.vel.y = 0.0
	await physics_frame
	th.check("airborne before swing", not p.on_ground)
	a.request()
	th.check("air swing started", a.attacking and a.air)
	await _until(func(): return p.on_ground or not a.attacking)
	th.check("landed mid-swing, swing still running", p.on_ground and a.attacking and a.tick < SomaAttack.BODY_TICKS, "tick %s" % a.tick)
	await _wait(2)
	th.check("landed air swing plays the stand swing anim (V 2026-10-26: the jump pose stayed on the floor)", a.attacking and p.cur_anim == "a054", p.cur_anim)
	var x0 := p.fx
	p.script_in = Vector3(-1, 0, 0)   # axe locks movement after landing (V-OBSERVED)
	await _wait(10)
	th.check("axe: landed swing blocks walking", a.attacking and is_equal_approx(p.fx, x0), "%s -> %s" % [x0, p.fx])
	await _until(func(): return not a.attacking)
	await _wait(10)
	th.check("axe: walking works after the swing", p.fx < x0 - 1.0, "%s -> %s" % [x0, p.fx])
	p.script_in = Vector3.ZERO
	await _wait(5)
	th.check("landed air swing ends at the retained body endpoint without replay", is_equal_approx(a.tick, SomaAttack.BODY_TICKS - 2.0), "tick %s" % a.tick)
	await _wait(5)
	# 2. ground swing + jump / walk input -> not cancelled
	a.request()
	await _wait(5)
	p.script_in = Vector3(1, 1, 0)
	await _wait(20)
	th.check("ground swing survives jump + walk input", a.attacking and p.on_ground and p.cur_anim == "a054", "%s %s" % [p.on_ground, p.cur_anim])
	p.script_in = Vector3.ZERO
	await _until(func(): return not a.attacking)
	th.check("ground swing ends at body completion before the weapon update", is_equal_approx(a.tick, (ceili((SomaAttack.BODY_TICKS - 1.0) / (OpdLoader.TICK_RATE / 60.0)) - 1) * OpdLoader.TICK_RATE / 60.0), "tick %s" % a.tick)
	await _wait(5)
	# 3. floor lost mid ground swing -> keeps running
	p.fx = 470.0; p.fy = 480.0
	await _wait(2)
	a.request()
	await _wait(3)
	p.fx = 500.0   # floor gone under the feet
	await _wait(3)
	th.check("floor lost: falling, swing still running", not p.on_ground and a.attacking, "%s %s" % [p.on_ground, a.attacking])
	await _until(func(): return not a.attacking)
	th.check("falling swing ends at body completion before the weapon update", is_equal_approx(a.tick, (ceili((SomaAttack.BODY_TICKS - 1.0) / (OpdLoader.TICK_RATE / 60.0)) - 1) * OpdLoader.TICK_RATE / 60.0), "tick %s" % a.tick)
	p.fx = 200.0; p.fy = 480.0; p.vel.y = 0.0; p.on_ground = true
	await _wait(10)
	# 4. back-dash cancels
	a.request()
	await _wait(10)
	p.script_dash = true
	await _wait(2)
	p.script_dash = false
	th.check("back-dash cancels the swing", not a.attacking and a.tick < SomaAttack.BODY_TICKS, "tick %s" % a.tick)
	await _wait(40)
	# 5. hurt cancels
	a.request()
	await _wait(10)
	p.hurt_t = 0.3
	await _wait(2)
	th.check("hurt cancels the swing", not a.attacking and a.tick < SomaAttack.BODY_TICKS, "tick %s" % a.tick)
	p.hurt_t = 0.0
	th.finish()
