# Headless test: godot --headless --path godot --script res://tests/items/pickup_drop_test.gd   (roadmap M1/23, M1/24)
# Pickup motion / lifetime / sound ids (0x82374718, 0x82374440, 0x82374ed0), ring-driven candle roll, chest roll from the opener's stats.
extends SceneTree
var th := TestHarness.new(self)

class Floor extends StageHit:   # solid from y 208 down (tile row 13)
	func _init() -> void:
		w = 80
		h = 20
		data.resize(w * h * 2)
		for y in range(13, h):
			for x in w:
				data[(y * w + x) * 2 + 1] = 3

class Stub extends Node2D:
	var gold := 0
	var mp := 0.0
	var max_mp := 100.0
	var mp_recovery := 0.0
	var inventory := []
	var equip_stat := {}
	var lck := 5.0
	var lck_bonus := 0.0

func _make(id: int, flags := 0) -> Pickup:
	var pk := Pickup.new()
	pk.id = id
	pk.flags = flags
	pk.hit = Floor.new()
	pk.position = Vector2(100, 50)
	var p := Stub.new()
	p.position = Vector2(1000, 0)
	pk.player = p
	root.add_child(pk)
	return pk

func _run(pk: Pickup, secs: float) -> void:
	for i in int(secs * 60):
		pk._physics_process(1.0 / 60.0)

func _init() -> void:
	await process_frame
	# fall: lands on the floor row above y 208, no pop-out velocity (starts at vy 0)
	var pk := _make(3)
	pk._physics_process(1.0 / 60.0)
	th.check("money starts to fall slowly (gravity 500 from vy 0)", pk.position.y > 50.0 and pk.position.y < 52.0, str(pk.position.y))
	_run(pk, 3.0)
	th.check("money lands on the floor", absf(pk.position.y - 207.0) < 1.5 and pk._state == 4, str(pk.position.y))
	# lifetime 5 s then 0.5 s fade then removed
	pk._t = 0.0
	_run(pk, 4.8)
	th.check("still there before 5 s", is_instance_valid(pk) and pk._state == 4)
	_run(pk, 0.4)
	th.check("fading after 5 s", pk._state == 5)
	_run(pk, 0.3)
	th.check("alpha falls during the fade", pk.modulate.a < 1.0 and pk.modulate.a > 0.0, str(pk.modulate.a))
	_run(pk, 0.3)
	th.check("removed after the fade", pk.done)
	# flags: 4 = 30 s, 1 = never expires
	var p30 := _make(3, 4)
	_run(p30, 30.0)
	th.check("flag 4: still alive at 28 s", p30._state == 4)
	_run(p30, 3.0)
	th.check("flag 4: fading after ~31 s", p30._state == 5 or p30.done)
	var pf := _make(3, 1)
	_run(pf, 40.0)
	th.check("flag 1: never expires", pf._state == 4 and not pf.done)
	# small heart: sways +-16 around the start x, sinks 16 px/s
	var h := _make(0x29)
	_run(h, 0.5)
	th.check("small heart sways", absf(h.position.x - 100.0) > 8.0 and absf(h.position.x - 100.0) <= 16.01, str(h.position.x))
	th.check("small heart sinks 16 px/s", absf(h.position.y - (50.0 + 8.0)) < 1.0, str(h.position.y))
	# large heart falls like money
	var hl := _make(0x2a)
	_run(hl, 0.5)
	th.check("large heart falls with gravity", absf(hl.position.x - 100.0) < 0.01 and hl.position.y > 55.0, str(hl.position.y))
	# collect sound ids by category (0x82374ed0)
	th.check("sound ids", Pickup.collect_se(3) == 0x124 and Pickup.collect_se(0x29) == 0x23 and Pickup.collect_se(51) == 0x27 and Pickup.collect_se(551) == 0x27
		and Pickup.collect_se(1651) == 0x29 and Pickup.collect_se(2342) == 0x28 and Pickup.collect_se(7321) == 0x25)
	# candle roll with rings: heart mode brooches and money rings
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hearts_big := 0
	for i in 400:
		if Pickup.roll(0, true, 0, 4, rng) == 0x2a:
			hearts_big += 1
	th.check("4 Heart Brooches: always the large heart", hearts_big == 400)
	var lo := 9
	for i in 200:
		lo = mini(lo, Pickup.roll(0, false, 2, 0, rng))
	th.check("2 Gold Rings: money tier >= 3", lo >= 3, str(lo))
	# looks: coin anim 39 palette 2 for id 1, bag anim 38 for id 5, heart anims, item icon, popup text
	var k1 := _make(1)
	var k5 := _make(5)
	var k29 := _make(0x29)
	var k2342 := _make(2342)
	th.check("coin sprite", k1._spr != null and k1._spr.animation == "a039" and k1._spr.material.get_shader_parameter("palette_offset") == 2)
	th.check("bag sprite", k5._spr != null and k5._spr.animation == "a038" and k5.pick_rect().size.x == 20.0)
	th.check("small heart sprite", k29._spr != null and k29._spr.animation == "a042")
	th.check("item icon tile", k2342._icon != null and (k2342._icon.texture as AtlasTexture).region.size == Vector2(16, 16))
	th.check("pick-up line text", PhraseBubble.item_text(7) == "2000G" and PhraseBubble.item_text(0x29) == "" and PhraseBubble.item_text(2342) != "", PhraseBubble.item_text(2342))
	var near := Stub.new()
	root.add_child(near)
	var pop := PhraseBubble.show_item(near, 2342)
	th.check("pick-up line in the collector's bubble", pop != null and pop.get_parent() == root and pop.lines.size() == 1 and PhraseBubble.show_item(near, 0x29) == null)
	# chest roll reads the opener's stats
	var c := GimmickChest.new()
	c.type = 0
	var pl := Stub.new()
	pl.equip_stat = {0x0e: 2}
	pl.lck = 20.0
	pl.lck_bonus = 10.0
	c.players = [pl]
	c.position = Vector2.ZERO
	pl.position = Vector2.ZERO
	root.add_child(c)
	c.build()
	c.pairs = [[7, 250]]
	c.p2 = 34
	c.p3 = 10
	th.check("chest try_open reads stats", c.try_open(pl) and c.item > 0)
	th.finish()
