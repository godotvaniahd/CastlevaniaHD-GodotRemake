# Headless test: godot --headless --path godot --script res://tests/formats/additive_effects_test.gd
# Effects whose exe class switches the sprite to additive (part vt+0xb8(1) or sprite +0x8c = 1), docs/SPRITES.md "Who is additive".
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(30.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _add(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]

func _still(o: Node) -> Node:
	root.add_child(o)
	o.set_physics_process(false)
	o.set_process(false)
	return o

func _sprites(n: Node, out: Array = []) -> Array:   # every shown or hidden sprite below n that has an OPD material
	if (n is Sprite2D or n is AnimatedSprite2D) and n.material is ShaderMaterial: out.append(n)
	for c in n.get_children(): _sprites(c, out)
	return out

func _all(what: String, n: Node) -> void:
	var s := _sprites(n)
	th.check(what, not s.is_empty() and s.all(func(q): return _add(q.material)), "%d sprites, %d additive" % [s.size(), s.filter(func(q): return _add(q.material)).size()])

func _go() -> void:
	var w := Node2D.new()
	root.add_child(w)
	for g in 3:
		var sh := ShanoaGlyphShot.new()
		sh.setup_glyph(ShanoaGlyphShot.ID0 + g, 1, 1.0, Vector2.ZERO)
		_all("glyph %s" % ["Ignis 0x824dd7d8", "Grando 0x824d42b8", "Fulgur 0x824fe740"][g], _still(sh))
	var hf := AlucardHellfire.new()
	_all("Hellfire flame 0x824d8640", _still(hf))
	var ne := CharlotteIceNeedle.new()
	_all("Ice Needle 0x824d0060", _still(ne))
	_all("its frost crystals 0x824d10a8", _still(CharlotteIceNeedle.FrostCrystal.make(11, Vector2.ZERO)))
	_all("Holy Lightning chain 0x82546230", _still(YokoChainSeg.make(214, Vector2.ZERO, Vector2(10, 0))))
	_all("Heaven's Sword afterimage 0x82582e70", _still(AlucardSwordGhost.make(Vector2.ZERO, 0.0, 1, 0)))
	var sf := OpdLoader.load_object(CharlotteFireball.DIR)
	var holder := Node2D.new()
	root.add_child(holder)
	var d := EnemyFireball.build_draws(holder, sf, OpdLoader.make_material(CharlotteFireball.DIR), 1)
	th.check("fireball, both draws 0x824da3b0", _add(d[0].material) and _add(d[1].material))
	var b := CharlotteSummonShot.make_bullet(1, 1.0, Vector2.ZERO)
	_all("Summon Gunman's bullet 0x824d63f8", _still(b))
	for r in 3:
		var y := YokoShot.new()
		y.setup_spirit(r, 1, 1.0, Vector2.ZERO, 4)
		_all("Yoko %s" % ["Holy Flames 0x825425b8", "Blue Splash 0x82540760", "Holy Lightning 0x82543d78"][r], _still(y))
	var bu := EnemyBuer.new()
	root.add_child(bu)
	bu.set_physics_process(false)
	bu.setup("res://assets/enemies/buer", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/buer/enemy.json")))
	th.check("Buer: flames and spark flare additive, body and death picture not (0x822c97d8)", bu.flame_nodes.all(func(f): return _add(f.spr.material)) and _add(bu.hib_spr.material) and not _add(bu.body_spr.material) and not _add(bu.die_spr.material))
	bu.free()
	th.finish()
