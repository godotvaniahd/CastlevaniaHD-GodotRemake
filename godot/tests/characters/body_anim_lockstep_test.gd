# Headless test: godot --headless --path godot --script res://tests/characters/body_anim_lockstep_test.gd
# The player's body anim advances on the physics step (PlayerBodyAnim), the same fixed step as the weapon tick: a long frame (hitch) must not
# desync them, and render frames alone must not move the body. Body ticks (sum of frame durations) = weapon clock minus one physics step at 60.0 ticks/s: the
# weapon shows its frame and then adds one tick inside the same physics step.
extends SceneTree
var th := TestHarness.new(self)
var p: Player
var a: SomaAttack

func _body_ticks() -> float:
	var bf := p.spr.sprite_frames
	var el := 0.0
	for i in p.spr.frame:
		el += bf.get_frame_duration(p.cur_anim, i)
	return el + p.spr.frame_progress * bf.get_frame_duration(p.cur_anim, p.spr.frame)

func _swing_frames(tag: String, frames: int) -> void:
	for i in frames:
		await process_frame   # after all physics steps of this loop iteration, before the render delta could matter
		if a.attacking and a.tick >= 2.0 and p.cur_anim == a.body_anim():
			th.check_near(tag + " body clock follows weapon clock", _body_ticks(), a.tick - OpdLoader.TICK_RATE / 60.0, 0.01)

func _init() -> void:
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in 30:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 200.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	a = SomaAttack.new()
	p.add_child(a)
	a.setup(p, SomaAttack.WEAPON_OPD, {"o1c": 8, "o1e": 8, "o24": 0}, 5.0, [])
	p.attack = a
	a.set_weapon(ItemDef.of(55))
	th.check("the body anim is a PlayerBodyAnim walking the paused sprite", p._body is PlayerBodyAnim and not p.spr.is_playing())
	await th.step(5)
	for hitch_ms in [0, 40, 100, 200, 500, 1500]:
		await th.step(80)
		th.check("swing accepted (hitch %d)" % hitch_ms, a.request())
		await th.step(4)
		OS.delay_msec(hitch_ms)   # one long frame in the middle of the swing
		await _swing_frames("hitch %d ms" % hitch_ms, 12)
		th.check("still swinging after the hitch (%d)" % hitch_ms, a.attacking)
	# Physics steps with no render frame in between: the body follows the steps, nothing else.
	await th.step(80)
	a.request()
	await th.step(2)
	var b0 := _body_ticks()
	for i in 10:
		p._physics_process(1.0 / 60.0)
		a._physics_process(1.0 / 60.0)
	th.check_near("10 manual physics steps = 10 body ticks", _body_ticks() - b0, 10.0 * OpdLoader.TICK_RATE / 60.0, 0.01)
	# Render frames with physics off: the body holds (it no longer runs on render time).
	p.set_physics_process(false)
	a.set_physics_process(false)
	var b1 := _body_ticks()
	OS.delay_msec(100)
	await th.step_process(5)
	th.check_near("body holds across render-only frames", _body_ticks(), b1, 0.0001)
	# speed_scale keeps its meaning: 0 holds, 2 doubles the rate.
	p.spr.speed_scale = 2.0
	var b2 := _body_ticks()
	p._body.step(1.0 / 60.0)
	th.check_near("speed_scale 2 = two ticks per step", _body_ticks() - b2, 2.0 * OpdLoader.TICK_RATE / 60.0, 0.01)
	p.spr.speed_scale = 0.0
	var b3 := _body_ticks()
	p._body.step(1.0 / 60.0)
	th.check_near("speed_scale 0 holds", _body_ticks(), b3, 0.0001)
	th.finish()
