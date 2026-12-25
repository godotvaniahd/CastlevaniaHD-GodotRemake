# Candle glow: draw 0x82381c10 translates the quads by (+0x144, -(+0x148)) = the drop point (the centre of the hit rect, 0x823c66d8), not by the object's origin at the candle's foot;
# the renderer is y up, so the -9 px shift of quads 1 and 2 (0x821d62a8) goes 9 px down on the screen. Half size b6.
extends SceneTree
var th := TestHarness.new(self)

func _still(c: StageObjects.Candle) -> int:   # b2 < 0: the still frame shown
	return clampi(-c.sb(int(c.entry[2])) - 1, 0, c.frames.get_meta("frames").size() - 1)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var bad := []
	var n := 0
	var tall := 0.0
	for e: Array in StageObjects.CANDLE_TABLE:
		if int(e[5]) == 0: continue
		var c := StageObjects.Candle.new()
		c.entry = e
		root.add_child(c)
		c.build()
		var st: String = c.spr.animation if c.spr != null else ""   # the start frame: box 0's centre, without boxes the picture's
		var fr: Dictionary = c.frames.get_meta("frames")[c.frames.get_meta("steps")[st][0] if st != "" else _still(c)]
		var b: Dictionary = fr.boxes[0] if not fr.boxes.is_empty() else {"x": fr.ox, "y": fr.oy, "w": fr.w, "h": fr.h}
		var mid := Vector2(float(b.x) + float(b.w) * 0.5, float(b.y) + float(b.h) * 0.5)
		if c.mirrored: mid.x = -mid.x
		tall = maxf(tall, -mid.y)
		for i in c.glows.size():
			n += 1
			var g: Sprite2D = c.glows[i]
			var want := mid + Vector2(0, 9.0 if i == 1 or i == 2 else 0.0)
			if (g.position - want).length() > 0.01: bad.append("%s quad %d at %s, not %s" % [e.slice(0, 4), i, g.position, want])
		c.free()
	th.check("%d glow quads on the middle of their candle" % n, bad.is_empty() and n > 20, "%d wrong, e.g. %s" % [bad.size(), bad.slice(0, 3)])
	th.check("that is well above the foot of a tall candle", tall > 20.0, str(tall))
	th.finish()
