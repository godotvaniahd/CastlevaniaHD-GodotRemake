# Charlotte idle Enter chooses the recovery parameter; Update must not reselect
# idle every frame and restart recovery. Original handlers: 0x831ce1b0/0x831ce4b8.
extends SceneTree
var th := TestHarness.new(self)
func clock(p: Player) -> float:
	var sf := p.spr.sprite_frames
	var t := sf.get_frame_duration(p.spr.animation, p.spr.frame) * p.spr.frame_progress
	for i in p.spr.frame: t += sf.get_frame_duration(p.spr.animation, i)
	return t
func _init() -> void:
	GameInput.setup()
	var h := StageHit.new()
	h.w = 60; h.h = 40; h.data.resize(h.w * h.h * 2)
	for x in h.w: h.set_grid_type(x, 30, 3)
	var p := Player.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.def = CharacterRegistry.kit(7).player_def()
	p.use_script = true; p.hit = h; p.on_ground = true
	p.fx = 480; p.fy = 480; p.position = Vector2(480, 480)
	root.add_child(p); CharacterRegistry.kit(7).build(p, null, SaveData.new())
	await process_frame
	var a := p.attack
	th.check("Charlotte attack starts", a.request())
	for i in 150:
		p._physics_process(Player.DT); a._physics_process(Player.DT)
		if not a.attacking: break
	th.check("attack enters its authored recovery", not a.attacking and a.recovery != "")
	p._physics_process(Player.DT); a._physics_process(Player.DT)
	var before := clock(p)
	for i in 8:
		p._physics_process(Player.DT); a._physics_process(Player.DT)
	th.check("recovery pose advances instead of restarting at frame zero", clock(p) > before + 7.0)
	p.queue_free(); await process_frame
	th.finish()
