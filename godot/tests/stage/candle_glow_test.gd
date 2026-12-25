# Headless test: godot --headless --path godot --script res://tests/stage/candle_glow_test.gd
# Candle glow (table b5/b6) and break sound (b7), ATTACK_AND_CANDLES.md section 2.
extends SceneTree
var th := TestHarness.new(self)

func _mk(e: Array) -> StageObjects.Candle:
	var c := StageObjects.Candle.new()
	c.entry = e
	root.add_child(c)
	c.build()
	return c

func _init() -> void:
	var c := _mk([0x00, 0xff, 0x22, 0xff, 0x00, 0x01, 0x1e, 0x00])
	th.check("b5=1: one glow", c.glows.size() == 1)
	th.check("b6=30: glow 60 px square", c.glows[0].texture.get_size() * c.glows[0].scale == Vector2(60, 60))
	var c3 := _mk([0x00, 0x09, 0x04, 0x12, 0x00, 0x03, 0x14, 0x02])
	th.check("b5=3: three glows, 1 and 2 shifted 9 px down (y up in the exe: -9)", c3.glows.size() == 3 and c3.glows[0].position == c3.drop_pt and c3.glows[1].position == c3.drop_pt + Vector2(0, 9) and c3.glows[2].position == c3.glows[1].position)
	th.check("glow drawn additive (packet +0x170 = 0x82931b60)", c3.glows.all(func(g): return g.material is CanvasItemMaterial and g.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD))
	var c0 := _mk([0x00, 0x09, 0x01, 0x08, 0x00, 0x00, 0x00, 0x02])
	th.check("b5=0: no glow", c0.glows.is_empty())
	c.phase = PI / 2.0
	th.check("alpha at sin=1 = 114/255", absf(c.glow_alpha() - 114.0 / 255.0) < 0.001, str(c.glow_alpha() * 255.0))
	c.phase = 3.0 * PI / 2.0
	th.check("alpha at sin=-1 = 89/255", absf(c.glow_alpha() - 89.0 / 255.0) < 0.001, str(c.glow_alpha() * 255.0))
	c.take_hit(1.0, null)
	th.check("break sound b7=0 -> 0x108 SHOKUDAI_HAKAI", SePlayer.played.back() == "SE_GM_SHOKUDAI_HAKAI", str(SePlayer.played.back()))
	c3.take_hit(1.0, null)
	th.check("break sound b7=2 -> 0x19d GLASS", SePlayer.played.back() == "SE_GM_SHOKUDAI_GLASS")
	var c7 := _mk([0x02, 0x0d, 0x00, 0x00, 0x01, 0x01, 0x1e, 0x03])
	c7.take_hit(1.0, null)
	th.check("break sound b7=3 -> 0x19f STONE", SePlayer.played.back() == "SE_GM_SHOKUDAI_STONE")
	var c1 := _mk([0x02, 0x0f, 0x01, 0x11, 0x01, 0x01, 0x1e, 0x01])
	c1.take_hit(1.0, null)
	th.check("break sound b7=1 -> 0x19e WOOD", SePlayer.played.back() == "SE_GM_SHOKUDAI_WOOD")
	th.finish()
