# Builds a centred Sprite2D for one frame of a baked OPD sheet (indexed bake + palette material), used by the enemy shot classes.
# Sprite centre = the frame's own centre; the OPD offset (ox, oy) is ignored because shots rotate about their centre (INFERRED).
class_name ShotSprite
static func make(dir: String, frame: int) -> Sprite2D:
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	var f = data.frames[frame]
	var s := Sprite2D.new()
	s.texture = load(dir + "/" + f.png)
	s.material = OpdLoader.make_material(dir)
	return s

## Puts frame `frame` of `dir` on the shot's point as the exe draws it (part offset minus frame pivot, 0x823d2648), mirrored about that point: for art that is not centred on it.
static func place(s: Sprite2D, dir: String, frame: int, mirror: bool) -> void:
	var f: Dictionary = BelmontShot.opd(dir.get_file(), dir.get_base_dir() + "/").frames[frame]
	s.texture = load(dir + "/" + f.png)
	s.centered = false
	s.flip_h = mirror
	var ox := float(f.ox) - float(f.get("px", 0))
	s.offset = Vector2(-(ox + float(f.w)) if mirror else ox, float(f.oy) - float(f.get("py", 0)))
