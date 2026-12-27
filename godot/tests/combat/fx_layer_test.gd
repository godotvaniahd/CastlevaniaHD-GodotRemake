# Headless test: godot --headless --path godot --script res://tests/combat/fx_layer_test.gd
# Render layer and depth of the shared effects (docs/EFFECTS.md "Layers of the shared effects", raw code 2026-12-27): the effect class 0x822334a8 starts on layer 3, a burst emitter gives its
# objects its own layer and depth (0x8222b508..0x8222b534), so only users that ask for layer 5 are in front of everything.
extends SceneTree
var th := TestHarness.new(self)
var world := Node2D.new()

# z of every node that appears under `world` while `f` runs (and the next frames)
func _made(f: Callable, frames := 12) -> Array:
	for c in world.get_children():
		c.free()
	f.call()
	var zs := {}
	for i in frames:
		for c in world.get_children():
			if c is FxSprite or c is FxBlob or c is PlayerDust:
				zs[(c as Node2D).z_index] = true
		await physics_frame
	return zs.keys()

func _init() -> void:
	SePlayer.enabled = false
	root.add_child(world)
	await physics_frame
	var at := Vector2(100, 100)
	var ortho := DrawOrder.EFFECT_ORTHO
	th.check_eq("effect default: layer 3 in front of the players (0x822334d0)", await _made(func() -> void: FxSprite.spawn(world, 1, at)), [ortho])
	th.check_eq("0x8222d4d0 fire: the same", await _made(func() -> void: FxSprite.spark(world, 0, at)), [ortho])
	th.check_eq("0x8222d4d0 with vt+0x38(5): front", await _made(func() -> void: FxSprite.spark(world, 0, at, 5)), [DrawOrder.FRONT])
	th.check_eq("fireball trail blobs: emitter 0x824d9eb0 layer 3", await _made(func() -> void: FxBlob.fire_trail(world, at)), [ortho])
	th.check_eq("player dust: its sprite keeps depth 0 (0x8222f5a0) = behind every character", await _made(func() -> void: PlayerDust.spawn_at(world, at, 0, 1.0)), [DrawOrder.ENEMY_BACK])
	th.check_eq("seed ball burst: depth 1 (0x824fad08)", await _made(func() -> void:
		var b := EnemySeedBall.new()
		b.position = at
		world.add_child(b)
		b._burst()), [DrawOrder.ENEMY_BACK])
	th.check_eq("skeleton's bone burst: depth 1 (0x8249e944)", await _made(func() -> void:
		var b := EnemyBone.new()
		b.position = at
		world.add_child(b)
		b._burst()), [DrawOrder.ENEMY_BACK])
	th.check_eq("candle puff: emitter 0x82382900 layer 5", await _made(func() -> void: preload("res://stage/stage_candle.gd").puff(world, at, 0.1, 6.0, 2)), [DrawOrder.EFFECT])
	th.check_eq("puppet puff: layer 5 (0x822b7aa8)", await _made(func() -> void: PuppetFx.puff(world, at)), [DrawOrder.EFFECT])
	# Grenade: the blast sound waits 0.05 s (+0x180, 0x82527734..0x82527770), so it starts three updates after the blast
	var g := BelmontGrenade.new()
	g.setup(11, 1, 1, 1.0, at)
	world.add_child(g)
	g.set_physics_process(false)
	g.fuse = 0.001
	SePlayer.enabled = true
	SePlayer.played.clear()
	g._update(1.0 / 60.0)
	var wait := 0
	while SePlayer.played.is_empty() and wait < 20:
		g._update(1.0 / 60.0)
		wait += 1
	SePlayer.played.clear()
	var wb := BelmontWreckingBall.new()
	wb.setup(10, 1, 1, 1.0, at)
	world.add_child(wb)
	wb.set_physics_process(false)
	wb._update(1.0 / 60.0)
	th.check("wrecking ball: the first whoosh comes with the first update (timer starts at 1, 0x82576528)", SePlayer.played.size() == 1, str(SePlayer.played))
	SePlayer.played.clear()
	var bird := MariaZhuQue.new()
	bird.setup_bird(0, 0, 1.0, at)
	world.add_child(bird)
	bird.set_physics_process(false)
	SePlayer.played.clear()
	bird.state = 3
	bird.snd_t = 0.199
	bird._update(1.0 / 60.0)
	th.check("Zhu Que: the wing sound goes on while the bird fades (no state test, 0x8254ab90..0x8254abc4)", SePlayer.played.size() == 1, str(SePlayer.played))
	SePlayer.enabled = false
	th.check("grenade: the blast sound comes 0.05 s after the blast", g.exploding and (wait == 3 or wait == 4), str(wait))
	# Pickups: layer 5, depth 20196.6 + 0.001 x index (0x82374e30): in front of the characters, behind everything else of that layer (25000)
	var pk := Pickup.new()
	world.add_child(pk)
	th.check("pickups: in front of layer 3, behind the other layer-5 objects", pk.z_index > DrawOrder.EFFECT_ORTHO + 1 and pk.z_index < DrawOrder.FRONT - 1, str(pk.z_index))
	# Damage numbers: their sprites are on layer 7 (0x825a7524): over every world effect
	# Gergoth's rocks and vacuum chunks: holder +0xf42c on layer 3, depth 25000 (Init 0x8228ed28), only the sleep bubbles' +0xf430 on layer 5
	var gr := GergothRocks.new()
	gr.setup(RandomNumberGenerator.new(), Callable())
	th.check_eq("Gergoth's rocks", gr.z_index, DrawOrder.EFFECT_ORTHO)
	gr.free()
	var chunk := Dust.frame_sprite(world, 5, at)
	th.check_eq("vacuum chunks", chunk.z_index if chunk != null else -1, DrawOrder.EFFECT_ORTHO)
	var dn := DamageNumber.spawn(world, at, 12)
	th.check("damage numbers: over every effect of the stage (layer 7)", dn != null and dn.z_index > DrawOrder.EFFECT + 5, str(dn.z_index if dn != null else null))
	world.queue_free()
	# classes that set their layer in their own on-load slot vt+0x40: maze orb spark (0x824eb680), Daybreak marker flash (0x8255a4d8) and its sparkles (0x8255a6f8): layer 5
	for c in world.get_children():
		c.free()
	var orb := EnemyMazeOrb.MazeOrbSpark.new()
	var sf := OpdLoader.load_object("res://assets/enemies/maze")
	orb.setup(sf, null, at)
	world.add_child(orb)
	th.check_eq("maze orb spark: front layer, not turned (its random angle +0x80 is never read)", [_abs_z(orb.spr), orb.spr.rotation], [DrawOrder.FRONT, 0.0])
	orb.free()
	var mk := DaybreakMarker.new()
	mk.setup_marker(at, 1, Callable())
	world.add_child(mk)
	mk.set_physics_process(false)
	for i in 6: mk.step(1.0 / 60.0)
	var zs := {}
	var stack: Array = world.get_children()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is Sprite2D and n.texture != null:
			zs[_abs_z(n)] = true
	th.check_eq("Daybreak marker: flash and sparkles in the front layer", zs.keys(), [DrawOrder.FRONT])
	th.finish()

func _abs_z(n: Node) -> int:
	var z := 0
	while n is CanvasItem:
		z += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return z
