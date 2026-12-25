# Every enemy body is drawn with the frame pivot on its part point and mirrored about that point: draw 0x823d2648 / 0x823d69e0 (part point + (frame offset - pivot), x negated for
# flip 2) and the box walk 0x823d34e0 (box - pivot, mirrored: pivot - box - w). Expected values come from the OPD's own pivots (object.json px / py), for every frame of the body's anims
# and both facings; the boxes the same. Godot had mirrored about the body box's centre: up to 48 px off on the Minotaur's attack frames, 33 px on the Succubus's dive.
extends SceneTree

# class -> body anims (null = every anim whose frames have the class's own pivot), exe point y above the Godot position
const BODY := {"minoHD": 40.0, "mum": 0.0, "pros": 0.0, "sakyu": 0.0, "mimi00": 0.0, "oferia": 30.0, "cyupa": 25.0, "succ": 19.0, "evil": 0.0, "sf_une": 0.0, "frank": 45.0, "harpy": 0.0,
	"axe_am": 25.0, "ya_skl": 19.0, "YA_SK7": 19.0, "fm68": 27.0, "puppet": 0.0, "grasha": 0.0, "matan0": 0.0, "halfh": 0.0, "amala": 0.0}
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(120.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for n: String in BODY:
		_class(n)
	# the White Dragon's head (frames 0..4, pivot (72, 64)) on the neck's end, the Spittle Bone's crawling body (frame pivot (15, 37))
	th.check_eq("White Dragon head: frame pivot (72, 64)", EnemyWhiteDragon.new().origin_shift, Vector2(-72, -64))
	th.check_eq("Spittle Bone body: frame pivot (15, 37)", EnemySpittleBone.new().origin_shift, Vector2(-15, -37))
	th.finish()

func _class(n: String) -> void:
	var e: EnemyBase = StageObjects.STATIC_CLASSES[n].new()
	var d: String = StageObjects._enemy_dir(StageObjects.SPRITE_OF.get(n, n))
	root.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.setup(d, JSON.parse_string(FileAccess.get_file_as_string(d + "/enemy.json")), null, false)
	e._ensure_init()
	e.position = Vector2(1000, 500)
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(d + "/object.json"))
	var by := {}
	for f: Dictionary in js.frames:
		if f.png is String:
			by[String(f.png).get_file()] = f
	var body: Dictionary = js.frames[int(js.anims[0].steps[0].frame)]
	var up: float = BODY[n]
	var frames := 0
	var bad := []
	var bad_box := []
	for a: String in e.sf.get_animation_names():
		if not e.sf.get_meta("offsets").has(a):
			continue
		for i in e.sf.get_frame_count(a):
			var tex := e.sf.get_frame_texture(a, i)
			if tex == null or not by.has(tex.resource_path.get_file()):
				continue
			var fr: Dictionary = by[tex.resource_path.get_file()]
			if fr.px != body.px or fr.py != body.py:   # a shot or an effect of the class, drawn by its own object
				continue
			for face in [-1, 1]:
				e.facing = face
				e.spr.animation = a
				e.spr.frame = i
				e._place_sprite()
				frames += 1
				var want := Vector2(fr.ox - fr.px, fr.oy - fr.py - up)
				if e.spr.flip_h:
					want.x = -want.x - tex.get_width()
				var got: Vector2 = e.spr.position + e.spr.offset
				if absf(got.x - want.x) > 0.01:
					bad.append([a, i, face, got.x - want.x])
				var got_b: Array = SpriteFlipBoxes.of(e)
				for k in mini(got_b.size(), fr.boxes.size()):
					var b: Dictionary = fr.boxes[k]
					var bx: float = b.x - fr.px
					if e.spr.flip_h:
						bx = -bx - b.w
					if absf(got_b[k].position.x - e.position.x - bx) > 0.01:
						bad_box.append([a, i, face, got_b[k].position.x - e.position.x - bx])
	th.check("%s: %d pictures on the pivot in both facings" % [n, frames], frames > 0 and bad.is_empty(), "%d wrong, e.g. %s" % [bad.size(), bad.slice(0, 3)])
	th.check("%s: boxes the same" % n, bad_box.is_empty(), "%d wrong, e.g. %s" % [bad_box.size(), bad_box.slice(0, 3)])
	e.free()

class SpriteFlipBoxes:
	static func of(e: EnemyBase) -> Array:   # the shared box walk of the shown frame
		return HitCheck.frame_boxes(e.sf, e.spr.animation, e.spr.frame).map(func(b): return SpriteFlip.box(b, e.position, e.facing != e.art_dir, e._pivot_x(), e.origin_shift))
