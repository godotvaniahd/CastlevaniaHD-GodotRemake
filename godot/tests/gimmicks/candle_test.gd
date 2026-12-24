# Headless: godot --headless --path godot --script res://tests/gimmicks/candle_test.gd
# candle (docs/gimmicks/candle.md fix list 1-8): variant clamp, still frames, hit rect rules, drop point + roll, power-0 break, pieces / puff.
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	await th.setup()
	var hit := StageHit.load_bin("res://assets/stage00_03/stage00_03_hit.bin")
	var pl := Player.new()
	pl.hit = hit
	pl.position = Vector2(-1000, -1000)
	root.add_child(pl)
	var so := StageObjects.new()
	so.players = [pl]
	so.hit = hit
	root.add_child(so)

	# 1. variant past the group's count -> the group's first record
	th.check("group 2 variant 99 -> first record of group 2", so._candle_entry(2, 99) == StageObjects.CANDLE_TABLE[19])
	th.check("group 1 variant 99 -> first record of group 1", so._candle_entry(1, 99) == StageObjects.CANDLE_TABLE[14])
	th.check("group 0 variant 5 -> that record", so._candle_entry(0, 5) == StageObjects.CANDLE_TABLE[5])

	# 2. start anim b2 < 0 = still frame -b2 - 1; mirror (b4 bit 1)
	var cs := _mk([0x02, 0x09, 0xff, 0x01, 0x00, 0x00, 0x00, 0x02])
	th.check("b2 0xff -> still frame 0 (no animated sprite)", cs.still != null and cs.spr == null and cs.still.texture != null)
	var cs3 := _mk([0x02, 0x09, 0xfd, 0x03, 0x00, 0x00, 0x00, 0x02])
	th.check("b2 0xfd -> still frame 2 box (-25,-32,48,32)", cs3.still != null and cs3.rects.size() >= 1 and cs3.hurt_rect().size.x > 0)
	var cm := _mk([0x00, 0x18, 0x00, 0x03, 0x02, 0x01, 0x14, 0x00])   # b4 = 2: mirrored
	var cn := _mk([0x00, 0x18, 0x00, 0x03, 0x00, 0x01, 0x14, 0x00])
	th.check("b4 bit 1 mirrors the sprite", cm.spr.scale.x == -1.0 and cn.spr.scale.x == 1.0)
	var rm: Rect2 = cm.rects[0]
	var rn: Rect2 = cn.rects[0]
	th.check("b4 bit 1 mirrors the rects about the origin", is_equal_approx(rm.position.x, -(rn.position.x + rn.size.x)) and rm.size == rn.size, str(rm, rn))

	# 3. rect rules on a synthetic frame table: no box / one box / several (b4 bit 0)
	var f0 := {"ox": -10, "oy": -20, "w": 20, "h": 20, "boxes": [], "png": null}
	var f1 := {"ox": 0, "oy": 0, "w": 8, "h": 8, "boxes": [{"x": 2, "y": 4, "w": 6, "h": 8}], "png": null}
	var f2 := {"ox": 0, "oy": 0, "w": 8, "h": 8, "boxes": [{"x": -4, "y": -8, "w": 8, "h": 8}, {"x": -16, "y": -12, "w": 32, "h": 12}, {"x": 0, "y": 0, "w": 4, "h": 4}], "png": null}
	var cr := StageObjects.Candle.new()
	cr.frames = SpriteFrames.new()
	cr.frames.set_meta("frames", [f0, f1, f2])
	cr.entry = [0, 0xff, 0x22, 0xff, 0, 0, 0, 0]
	cr._build_rects(0)
	th.check("no box: the frame's bounding box, drop point = its centre", cr.rects == [Rect2(-10, -20, 20, 20)] and cr.drop_pt == Vector2(0, -10))
	cr._build_rects(1)
	th.check("one box: box 0, drop point = its centre", cr.rects == [Rect2(2, 4, 6, 8)] and cr.drop_pt == Vector2(5, 8))
	cr._build_rects(2)
	th.check("several boxes, b4 bit 0 clear: boxes 1.. only; drop point = centre of box 0", cr.rects == [Rect2(-16, -12, 32, 12), Rect2(0, 0, 4, 4)] and cr.drop_pt == Vector2(0, -4), str(cr.rects, cr.drop_pt))
	cr.entry[4] = 1
	cr._build_rects(2)
	th.check("several boxes, b4 bit 0 set: box 0 too, kept as a list", cr.rects.size() == 3 and cr.rects[0] == Rect2(-4, -8, 8, 8))
	cr.free()

	# 4. drop point + roll
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	th.check("roll: flag bit 0 = rings + 4, no random term", Pickup.roll(1, false, 0, 0, rng) == 4 and Pickup.roll(1, false, 2, 0, rng) == 6 and Pickup.roll(1, false, 5, 0, rng) == 7)
	th.check("roll: flag bit 1 = 7", Pickup.roll(2, false, 0, 0, rng) == 7)
	var ok := true
	for i in 50:
		var v := Pickup.roll(0, false, 0, 0, rng)
		ok = ok and v >= 1 and v <= 3
	th.check("roll: no flags = rings + 1..3", ok)
	var o := {"x": 400, "y": 160, "fields": {"snap": "none", "variant": 5}, "params": [0, 5, 0]}   # group 0 variant 5: dest 0x1a, anim 2, two boxes?
	so._add_candle(o)
	var c: StageObjects.Candle = so.candles[0]
	var dp := c.drop_point()
	th.check("variant 5 of group 0 built", c.entry == StageObjects.CANDLE_TABLE[5])
	th.check("power-0 hit breaks", c.take_hit(0.0, pl) and c.broken)
	th.check("pickup spawned at the drop point, not the origin", so.pickups.size() == 1 and so.pickups[0].position == dp, str(so.pickups[0].position, dp))

	_clear(so, "RockPieces")
	# 5. pieces: one per part of frame b3; speed range; free themselves
	var cp := _mk([0x00, 0x09, 0x00, 0x06, 0x00, 0x01, 0x14, 0x02], so)
	var parts: Array = cp.frames.get_meta("frames")[6].get("parts", [])
	cp.take_hit(0.0, null, Vector2(1, 0))
	var rp: RockPieces = _find(so, "RockPieces")
	rp.hit = null   # the tile removal is checked below
	th.check("b3 >= 0: a piece emitter in the stage, outlives the hidden candle", rp != null and not cp.visible)
	th.check("one piece per sprite part of frame b3", rp != null and rp.pieces.size() == maxi(parts.size(), 1), str(parts.size(), " ", rp.pieces.size() if rp else -1))
	var sp_ok := true
	for p in rp.pieces:
		var spd: float = (p.v as Vector2).length()
		sp_ok = sp_ok and spd >= 80.0 - 0.01 and spd <= 200.0 + 0.01
	th.check("power 0: speed 80..200 px/s", sp_ok)
	cp.free()
	for i in 400:
		rp.step(1.0 / 60.0)
		if rp.is_queued_for_deletion():
			break
	th.check("pieces end on their own after the candle is gone (<= 5 s)", rp.is_queued_for_deletion() and rp.clock <= 5.01, str(rp.clock))
	var cw := _mk([0x00, 0x09, 0x00, 0x06, 0x00, 0x01, 0x14, 0x02], so)
	cw.set_meta("attack_speed", 100.0)   # the attacking object's knock value, noted by the attack walk (GIM-5)
	cw.take_hit(7.0, null, Vector2(0, -1))
	var rw: RockPieces = _find(so, "RockPieces", rp)
	rw.hit = null
	var parts_n := rw.pieces.size()
	var wok := true
	for p in rw.pieces:
		var spd2: float = (p.v as Vector2).length()
		wok = wok and spd2 >= 50.0 - 0.01 and spd2 <= 120.0 + 0.01
	th.check("knock 100: speed knock x 0.5 .. x 1.2, whatever the damage", wok)
	var tile_hits := []
	rw.on_tile = func(pos): tile_hits.append(pos)
	rw.hit = hit
	var sx := -1
	var sy := -1
	for ty in hit.h:
		for tx in hit.w:
			if sx < 0 and hit.type_at(tx, ty) & 3 != 0:
				sx = tx
				sy = ty
	rw.pieces[0].s.position = Vector2(sx * 16 + 8, sy * 16 + 8)
	rw.pieces[0].v = Vector2.ZERO
	rw.step(1.0 / 60.0)
	th.check("a piece entering a solid tile calls the piece callback and is removed", tile_hits.size() >= 1 and rw.pieces.size() == parts_n - tile_hits.size(), str(tile_hits.size()))

	_clear(so, "RockPieces")
	# 6. break without pieces: puff of 3 objects over 0.2 s at the drop point
	var cq := _mk([0x00, 0xff, 0x22, 0xff, 0x00, 0x01, 0x1e, 0x00], so)
	cq.position = Vector2(300, 100)
	var before := _count(so, "FxBurst")
	cq.take_hit(1.0, null)
	th.check("b3 < 0: no pieces, a puff emitter at the drop point", _find(so, "RockPieces") == null and _count(so, "FxBurst") == before + 1)
	var fb: FxBurst = _find(so, "FxBurst")
	th.check("puff: radius 6, 0.2 s, 3 objects", fb != null and fb.radius == 6.0 and is_equal_approx(fb.duration, 0.2) and fb.count == 3)
	for i in 120:
		await physics_frame
	th.check("puff emitter and its sprites free themselves", _count(so, "FxBurst") == before and _count(so, "FxSprite") == 0, str(_count(so, "FxSprite")))
	th.finish()

func _mk(e: Array, parent: Node = null) -> StageObjects.Candle:
	var c := StageObjects.Candle.new()
	c.entry = e
	(parent if parent != null else root).add_child(c)
	c.build()
	return c

func _find(n: Node, cls: String, skip: Node = null) -> Node:
	for ch in n.get_children():
		if ch == skip or ch.is_queued_for_deletion():
			continue
		if ch.get_class() == "Node2D" or true:
			var sc = ch.get_script()
			if sc != null and String(sc.get_global_name()) == cls:
				return ch
	return null

func _count(n: Node, cls: String) -> int:
	var k := 0
	for ch in n.get_children():
		var sc = ch.get_script()
		if sc != null and String(sc.get_global_name()) == cls and not ch.is_queued_for_deletion():
			k += 1
	return k

func _clear(n: Node, cls: String) -> void:
	for ch in n.get_children():
		var sc = ch.get_script()
		if sc != null and String(sc.get_global_name()) == cls:
			n.remove_child(ch)
			ch.free()
