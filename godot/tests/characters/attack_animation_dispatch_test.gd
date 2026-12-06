# Xbox TU2 0x830abc10 + host 0x824478ec/0x82447a98/0x823d3248:
# after phase1 landing selects the stand clip WITHOUT restarting its clock;
# host animation completion, not the independent weapon clock, ends the state.
extends SceneTree
var th := TestHarness.new(self)
func _clock(p: Player) -> float:
	var f := p.spr.sprite_frames
	var t := f.get_frame_duration(p.spr.animation, p.spr.frame) * p.spr.frame_progress
	for i in p.spr.frame: t += f.get_frame_duration(p.spr.animation, i)
	return t
func _init() -> void:
	GameInput.setup()
	var h := StageHit.new()
	h.w = 60; h.h = 40; h.data.resize(h.w * h.h * 2)
	for tx in h.w: h.set_grid_type(tx, 30, 3)
	var p := Player.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.use_script = true; p.hit = h
	p.fx = 480; p.fy = 300; p.position = Vector2(480, 300)
	root.add_child(p)
	await process_frame
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup(p, SomaAttack.WEAPON_OPD, {"o1c": 8, "o1e": 8, "o24": 0}, 5.0, [])
	p.attack = a
	p.on_ground = false; p.air = Player.Air.FALL
	th.check("air axe request accepted", a.request())
	for i in 12:
		p._physics_process(Player.DT); a._physics_process(Player.DT)
	var before := a.tick
	var before_body := p._body_clock_ticks()
	p.fx = 480; p.fy = 480; p.position = Vector2(480, 480)
	p.on_ground = true; p.air = Player.Air.NONE; p.land = 0
	a._physics_process(Player.DT)
	p._physics_process(Player.DT)
	th.check("landing converts the continuing axe swing to stand", a.attacking and not a.air)
	# The next host draw publishes the tick advanced at the previous end_frame.
	th.check_near("landed stand draw continues one host tick without replay", _clock(p), before_body + 1.0, 0.0001)
	th.check("weapon clock is retained across the body change", a.tick > before)
	p.spr.speed_scale = 0.0
	for i in 120:
		p._physics_process(Player.DT); a._physics_process(Player.DT)
	th.check("weapon clock passing its end cannot terminate a paused body clip", a.attacking and a.body_clock_owned)
	p.spr.speed_scale = 1.0
	var n := 0
	while a.attacking and n < 120:
		p._physics_process(Player.DT); a._physics_process(Player.DT); n += 1
	th.check("body completion ends the attack state", not a.attacking and n < 120)
	th.check("only the remaining stand animation runs after landing", n > 0 and n < a.body_ticks - before_body + 2.0)
	p.queue_free(); await process_frame
	th.finish()
