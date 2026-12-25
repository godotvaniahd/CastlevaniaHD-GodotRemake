# Every picture of an anim is drawn at its own frame offset (0x823d2648: part offset minus pivot, looked up at the draw), never at the offset of the picture before it.
# The StepSprite walks after the owner's _physics_process, so an owner that places it there is one picture late unless it also listens to frame_changed.
extends SceneTree

const SO := """extends Node2D
var cbs := []
func on_stage_start(c: Callable) -> void: cbs.append(c)
"""
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var w := Node2D.new()
	root.add_child(w)
	var gs := GDScript.new()
	gs.source_code = SO
	gs.reload()
	var so: Node2D = gs.new()
	w.add_child(so)
	for flip in 2:
		for a in [20, 21]:
			var g = GimmickGearDeco.add_to(so, {"x": 100, "y": 100, "params": [a + 4, flip]})
			for c in so.cbs: c.call()
			so.cbs.clear()
			await _walk("gear deco anim %d flip %d" % [a, flip], g, g.sprite_frames, flip == 1, 40, func() -> void: pass)
			g.free()
	var sf := OpdLoader.load_object("res://assets/enemies/evil", false)
	for left in [true, false]:
		var s := EvilScythe.make(Vector2(100, 100), left, sf, null)
		w.add_child(s)
		await _walk("Malachi's magic circle, left %s" % left, s.spr, sf, not left, 60, func() -> void: pass, true)
		s.free()
	var m := GimmickIronMaiden.new()
	w.add_child(m)
	m.set_physics_process(false)
	if m.parts.is_empty(): m._make_sprites()
	for a in [3, 4]:
		m._play(2, a, true)
		await _walk("iron maiden door anim %d" % a, m.parts[2], m.sf, false, 70, func() -> void: m._place(m.parts[2]))
	var e := _enemy("asyu", "boss_asyu")
	for a in [12, 42, 50]:
		e.pair(a, true)
		await _walk("Astarte's cape, anim %d" % (a + 1), e.spr2, e.sf, e.facing != e.art_dir, 80, e._place_cape)
	e.free()
	_flips(w)
	await _first_picture()
	th.finish()

# The first picture of a new enemy: the part starts on anim 0, so a class whose first anim is 0 changes nothing, and only the start itself can place the sprite
# (Persephone on foot, set.dat param 0, waited 44 px too low; a rising zombie showed one picture beside its point).
func _first_picture() -> void:
	for n: String in ["pros", "zombi", "ya_skl", "axe_am", "nirus", "bat", "boosk"]:
		var cls = StageObjects.CLASSES.get(n, StageObjects.STATIC_CLASSES.get(n, null))
		if cls == null: continue
		var e: EnemyBase = cls.new()
		if n == "pros": e.param = 0
		var d: String = StageObjects._enemy_dir(StageObjects.SPRITE_OF.get(n, n))
		root.add_child(e)
		e.position = Vector2(100, 100)
		e.setup(d, JSON.parse_string(FileAccess.get_file_as_string(d + "/enemy.json")), null, false)
		for k in 3:
			await process_frame
			var tex := e.spr.sprite_frames.get_frame_texture(e.spr.animation, e.spr.frame)
			var o: Vector2 = e.sf.get_meta("offsets")[e.spr.animation][e.spr.frame] + e.origin_shift
			var want := Vector2(SpriteFlip.mirror_x(o.x, tex.get_width(), e.facing != e.art_dir), o.y)
			if k != 1: th.check("%s: %s picture at its place" % [n, "first" if k == 0 else "third"], e.spr.position == want, "%s, not %s" % [e.spr.position, want])
		e.free()

# Flip 2 mirrors a part about its point (0x823d2648): the scythe that forms, the hearts, the ground blade, the Fleaman soul and the rope tip, one frame each whose art is not centred.
func _flips(w: Node2D) -> void:
	var c := CharlotteDeathscythe.new()
	c.flipped = true
	w.add_child(c)
	_about_point("forming scythe", c.part_anim.spr, c.part_anim.frames[c.part_anim.cur], Vector2.ZERO)
	var h := AsyuHeart.new()
	h.heading = Vector2(-1, 0)
	w.add_child(h)
	_about_point("Astarte's heart flying left", h.part.spr, h.part.frames[h.part.cur], Vector2.ZERO)
	for f in [8, 9, 10]:
		for sd in [1.0, -1.0]:
			var s := SomaSoulFleaman.new()
			s.s = sd
			w.add_child(s)
			s._set_frame(f)
			var fr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SomaSoulFleaman.SPR_DIR + "/object.json")).frames[f]
			_about_point("Fleaman soul frame %d facing %d" % [f, sd], s.spr, fr, Vector2(fr.px, fr.py))

func _about_point(what: String, s: Sprite2D, f: Dictionary, pivot: Vector2) -> void:
	var x := float(f.ox) - pivot.x
	var want := Vector2(-(x + float(f.w)) if s.flip_h else x, float(f.oy) - pivot.y)
	var got := s.offset - (s.texture.get_size() * 0.5 if s.centered else Vector2.ZERO)
	th.check(what + " mirrored about its point", got == want, "%s, not %s" % [got, want])

func _enemy(cls: String, dir: String) -> Node2D:
	var c = StageObjects.CLASSES.get(cls, StageObjects.STATIC_CLASSES.get(cls, null))
	var e = c.new()
	var d := "res://assets/enemies/" + dir
	root.add_child(e)
	e.set_physics_process(false)
	e.setup(d, JSON.parse_string(FileAccess.get_file_as_string(d + "/enemy.json")), null, false)
	return e

# n physics steps; at each one: is the picture that was just drawn at its own offset?
func _walk(what: String, s: AnimatedSprite2D, sf: SpriteFrames, mirror: bool, n: int, place: Callable, pivoted := false) -> void:
	var worst := 0.0
	var at := ""
	var seen := {}
	for i in n:
		await physics_frame
		if i > 0:
			var f: Dictionary = sf.get_meta("frames")[sf.get_meta("steps")[s.animation][s.frame]]
			var want: Vector2 = sf.get_meta("offsets")[s.animation][s.frame] - (Vector2(f.px, f.py) if pivoted else Vector2.ZERO)
			if mirror: want.x = -want.x - float(f.w)
			var got: Vector2 = s.offset + (s.position if s.get_parent() is EnemyBase or s.get_parent() is EvilScythe else Vector2.ZERO)
			seen[s.frame] = true
			if (got - want).length() > worst:
				worst = (got - want).length()
				at = "frame %d: %s, not %s" % [s.frame, got, want]
		place.call()
	th.check("%s: %d pictures, each at its own offset" % [what, seen.size()], worst == 0.0 and seen.size() > 1, "%s (%d seen)" % [at, seen.size()])
