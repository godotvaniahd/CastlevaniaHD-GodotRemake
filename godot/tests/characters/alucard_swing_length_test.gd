# Headless: godot --headless --path godot --script res://tests/characters/alucard_swing_length_test.gd
# suite-timeout: 60
# WEP-1: Alucard's body swing anim gets the weapon record's extra ticks (o44..o4e, 0x8244a068) on its first three steps: maces and rods 0, 7, 0, rapier and short swords
# 2, 1, 0. Real player, one update at a time: update on which body step 2 first shows and length of the swing.
extends SceneTree
var th := TestHarness.new(self)
var p: Player
var at: AlucardAttack

func _init() -> void:
	call_deferred("_run")

func _swing(id: int) -> Array:   # [update of step 2, swing length in ticks, tick of the first weapon box]
	at.set_hands(ItemDef.of(id), null)
	for i in 40:
		await physics_frame
	at.request()
	var step2 := -1
	var n := 0
	while at.attacking and n < 120:
		if step2 < 0 and p.spr.frame >= 2 and p.spr.animation == StringName(at.body_anim()):
			step2 = n
		await physics_frame
		n += 1
	return [step2, at.body_ticks]

func _run() -> void:
	await th.setup()
	SePlayer.enabled = false
	var hit := StageHit.new()
	hit.w = 60; hit.h = 40
	hit.data.resize(hit.w * hit.h * 2)
	for tx in hit.w:
		hit.data[(30 * hit.w + tx) * 2 + 1] = 3
	var world := Node2D.new()
	root.add_child(world)
	var kit := CharacterRegistry.kit(2)
	p = Player.new()
	p.def = kit.player_def()
	p.hit = hit
	p.use_script = true
	p.fx = 400.0; p.fy = 480.0; p.on_ground = true
	world.add_child(p)
	at = AlucardAttack.new()
	p.add_child(at)
	at.setup_alucard(p, null, p.def)
	p.attack = at
	var base := ItemCatalog.THRESHOLDS[2]
	var sf: SpriteFrames = p.spr.sprite_frames
	var body := "a%03d" % p.def.opd_of(AlucardAttack.SWORD_ANIM)
	var own: Array = range(sf.get_frame_count(body)).map(func(i): return sf.get_frame_duration(body, i))
	var plain: Array = await _swing(98)
	th.check_eq("Alucart Sword: the anim's own 27 ticks", plain[1], 27.0)
	var mace: Array = await _swing(base + 65)
	th.check_eq("Mace: 34 ticks", mace[1], 34.0)
	th.check_eq("Mace: the strike step comes 7 updates later", mace[0] - plain[0], 7)
	var rap: Array = await _swing(base + 119)
	th.check_eq("Rapier (2, 1, 0): 30 ticks, 3 updates later", [rap[1], rap[0] - plain[0]], [30.0, 3])
	th.check_eq("the anim has its own ticks again after the swing", range(sf.get_frame_count(body)).map(func(i): return sf.get_frame_duration(body, i)), own)
	at.set_hands(ItemDef.of(base + 109), null)
	at.air = true
	at.body_id = AlucardAttack.SWORD_ANIM
	th.check_eq("Combat Knife in the air: nothing extra (o4a..o4e = 0)", at._measure_body(), 27.0)
	at.air = false
	th.check_eq("Combat Knife on the ground: one extra tick on step 2", at._measure_body(), 28.0)
	at._end()
	# a body step lasts its own number of updates, whatever its length (float32 share of the step)
	var sf2 := SpriteFrames.new()
	sf2.set_animation_speed(&"default", OpdLoader.TICK_RATE)
	sf2.set_animation_loop(&"default", false)
	var wrong: Array = []
	for d in range(1, 61):
		sf2.clear(&"default")
		sf2.add_frame(&"default", null, float(d))
		sf2.add_frame(&"default", null, 5.0)
		var spr := AnimatedSprite2D.new()
		spr.sprite_frames = sf2
		var walk := PlayerBodyAnim.new(spr)
		walk.play(&"default")
		var n := 0
		while spr.frame == 0 and n < 100:
			walk.step(1.0 / 60.0)
			n += 1
		if n != d:
			wrong.append([d, n])
		spr.free()
	th.check_eq("steps of 1 to 60 ticks last 1 to 60 updates", wrong, [])
	th.finish()
