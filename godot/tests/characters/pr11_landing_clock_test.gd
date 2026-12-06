extends SceneTree
var th := TestHarness.new(self)
class MissingLanding extends CharacterDef:
	func opd_of(id: int) -> int:
		return -1 if id in [0x26, 0x27] else super(id)
class Sniper extends SomaSoulSniper:
	var arrows := 0
	func _fire() -> void: arrows += 1

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	SePlayer.enabled = false
	var sniper := Sniper.new()
	sniper.state = 2
	sniper.tick = 39.0
	sniper.step(0.5 / 60.0)
	th.check("Sniper integer39 does not sound at fractional39.5", not sniper.se_done)
	sniper.step(0.5 / 60.0)
	th.check("Sniper sounds after integer tick39", sniper.se_done)
	sniper.tick = 80.0
	sniper.step(0.5 / 60.0)
	th.check("Sniper integer80 does not fire at fractional80.5", sniper.arrows == 0)
	sniper.step(0.5 / 60.0)
	th.check("Sniper fires after integer tick80", sniper.arrows == 1)
	sniper.free()
	var sprite := AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	frames.add_animation("loop")
	frames.set_animation_speed("loop", 60)
	frames.set_animation_loop("loop", true)
	frames.add_frame("loop", null, 4)
	frames.add_frame("loop", null, 4)
	sprite.sprite_frames = frames
	var clock := PlayerBodyAnim.new(sprite)
	clock.play("loop")
	clock.step(6.0 / 60.0)
	th.check("loop has no completion before endpoint", not clock.completed and clock.playing)
	clock.step(1.0 / 60.0)
	th.check("loop wrap reports completion while still playing", clock.completed and clock.playing)
	clock.step(1.0 / 60.0)
	th.check("loop completion is a single-update event", not clock.completed and clock.playing)
	sprite.free()
	var p := Player.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.use_script = true
	var h := StageHit.new()
	h.w = 40; h.h = 40; h.data.resize(h.w * h.h * 2)
	for x in h.w: h.set_grid_type(x, 30, 3)
	p.hit = h
	p.position = Vector2(320, 480); p.fx = 320; p.fy = 480
	root.add_child(p)
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup_default(p, null)
	p.attack = a
	a.set_weapon(ItemDef.of(63))
	p.on_ground = false
	a._start()
	p._play(a.body_anim(), true)
	p._seek_ticks(7.5)
	a.fresh = false
	a.body_clock_owned = true
	a.tick = 20.0 # Weapon timing must not be substituted for the body clock.
	p.on_ground = true
	p.air = Player.Air.NONE
	a._land_as_stand_swing()
	p._player_update(Player.DT)
	th.check_near("landed swing retains body clock, not weapon tick", p._body_clock_ticks(), 7.5, 0.001)
	th.check("landing clock request consumed", not a.body_change_pending)
	p.on_ground = false
	a._start()
	p._seek_ticks(5.0)
	p.on_ground = true
	a._land_as_stand_swing()
	p._player_update(Player.DT)
	th.check_near("first-update swing still restarts", p._body_clock_ticks(), 0.0, 0.001)
	a.cancel()
	var missing := MissingLanding.new()
	missing.key = "Soma"
	p.def = missing
	for state in [0x13, 0x14]:
		p.land = state
		p._body.playing = true
		p._movement_animation_end()
		th.check("missing landing queues native completion %x" % state, p._movement_end_request == Vector2i(state, 8))
		p._consume_movement_animation_end()
		th.check("missing landing exits to crouch %x" % state, p.land == 0 and p.crouching)
	p.free()
	await process_frame
	th.finish()
