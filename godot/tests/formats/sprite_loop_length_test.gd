# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/formats/sprite_loop_length_test.gd
# The sprite clock 0x823d3330: end = (sum of the steps - 1) ticks; a loop subtracts exactly that, so an N tick clip repeats every N - 1 ticks. Expected pictures below come from a plain
# integer walk of the steps in object.json, not from the classes under test. Candles (engine sprite), opdObject, spike ceiling, last bomb, menu marker (built 2026-12-28).
extends SceneTree
var th := TestHarness.new(self)

func _steps(dir: String, anim: int) -> Array:
	return JsonCache.read(dir + "/object.json").anims[anim].steps

func _total(st: Array) -> int:
	return st.reduce(func(a: int, s: Dictionary) -> int: return a + int(s.dur), 0)

## Step index the exe shows at tick k of a loop started at 0.
func _want(st: Array, k: int) -> int:
	var m := k % (_total(st) - 1)
	for i in st.size():
		m -= int(st[i].dur)
		if m < 0: return i
	return -1

func _init() -> void:
	create_timer(60.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	await process_frame
	# every looping candle: the engine sprite's length and its pictures
	var bad := []
	var n := 0
	for k in 37:
		var dir := "res://assets/gimmicks/candle/dest%02d" % k
		if not FileAccess.file_exists(dir + "/object.json"): continue
		var anims: Array = JsonCache.read(dir + "/object.json").anims
		for a in anims.size():
			var st := _steps(dir, a)
			if st.size() < 2: continue
			var c: Node2D = load("res://stage/stage_candle.gd").new()   # the real build path: entry = [x, dest, anim b2, b3, flags b4, glow count, radius]
			c.entry = [0, k, a, 0, 0, 0, 0]
			root.add_child(c)
			c.build()
			var sf: SpriteFrames = c.spr.sprite_frames
			var an := "a%03d" % a
			n += 1
			var len_t := 0.0
			for i in sf.get_frame_count(an): len_t += sf.get_frame_duration(an, i)
			if not is_equal_approx(len_t, _total(st) - 1.0) or not sf.get_animation_loop(an) or not c.spr.is_playing(): bad.append([k, a, len_t])
			c.free()
	th.check_eq("all %d candle flames repeat one tick early" % n, bad, [])
	var again := OpdLoader.load_object("res://assets/gimmicks/candle/dest01")
	th.check_eq("the shared clip itself is untouched", OpdLoader.clock_end_ticks(again, "a000"), 3.0)
	# opdObject: pictures over 3 loops, read in the middle of each tick
	var dir := "res://assets/gimmicks/opdobj/p_opdobj04_01"
	var o := GimmickOpdObject.new()
	for s in _steps(dir, 0):
		o.steps_s.append(float(s.dur) / OpdLoader.TICK_RATE)
		o.total += float(s.dur) / OpdLoader.TICK_RATE
	var got := []
	var want := []
	for k in 60:
		got.append(o.step_at((k + 0.5) / OpdLoader.TICK_RATE))
		want.append(_want(_steps(dir, 0), k))
	th.check_eq("opdObject: pictures of 60 ticks", got, want)
	o.free()
	# spike ceiling
	var p := GimmickCeilingPocky.new()
	p.anim_play = true
	p.anim_t = 0.5
	got = []; want = []
	var toge := _steps("res://assets/gimmicks/needleCeil/toge", 0)
	for k in 80:
		got.append(int(p.anim_t / GimmickCeilingPocky.TICKS))
		want.append(_want(toge, k))
		p.anim_t = fmod(p.anim_t, 1000.0)
		p.step(1.0 / 60.0)
	th.check_eq("spike ceiling: pictures of 80 ticks", got, want)
	p.free()
	# menu marker: the engine sprite in the tree
	if MenuMarker.available():
		var m := MenuMarker.make(MenuMarker.UP, Vector2.ZERO, root)
		var an := m.sprite.animation
		var st := _steps(MenuMarker.DIR, int(String(an).substr(1)))
		var len_t := 0.0
		for i in m.sprite.sprite_frames.get_frame_count(an): len_t += m.sprite.sprite_frames.get_frame_duration(an, i)
		th.check_eq("menu marker loop", len_t, float(_total(st) - (1 if st.size() > 1 else 0)))
	th.finish()
