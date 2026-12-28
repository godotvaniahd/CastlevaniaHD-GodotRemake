# Small drawing helpers shared by the Soma soul objects of batch 2 (SO-B2-*): one static frame of a baked OPD sheet placed by its own pivot.
# The sprite node sits on the object's point, so a rotation of the node turns the frame about its pivot (the exe part rotation pivot).
# Some sheets (p_es02) keep ox / oy and the boxes in image space with the pivot in (px, py): the pivot is subtracted everywhere.
class_name SomaSoulFx extends RefCounted

static var _json := {}

static func data(dir: String) -> Dictionary:
	if not _json.has(dir):
		var t := FileAccess.get_file_as_string(dir + "/object.json")
		_json[dir] = JSON.parse_string(t) if t != "" else {}
	return _json[dir]

## A Sprite2D showing frame `frame` of `dir` by its frame pivot (mirrored about the pivot when `flip`); null when the sheet is missing.
static func frame_sprite(dir: String, frame: int, flip := false, additive := false) -> Sprite2D:
	var d := data(dir)
	if d.is_empty() or frame < 0 or frame >= d.frames.size():
		return null
	var s := Sprite2D.new()
	s.centered = false
	s.material = OpdLoader.make_material(dir, OpdLoader.BLEND_ADD) if additive else OpdLoader.make_material(dir)
	set_frame(s, dir, frame, flip)
	return s

static func set_frame(s: Sprite2D, dir: String, frame: int, flip: bool) -> void:
	var d := data(dir)
	if d.is_empty() or frame < 0 or frame >= d.frames.size():
		s.texture = null
		return
	var f: Dictionary = d.frames[frame]
	if f.png == null:
		s.texture = null
		return
	s.texture = OpdLoader.held(dir + "/" + f.png)
	s.flip_h = flip
	var ox := float(f.ox) - float(f.get("px", 0))
	var oy := float(f.oy) - float(f.get("py", 0))
	s.offset = Vector2(-(ox + float(f.w)) if flip else ox, oy)

## The frame's boxes mirrored by `flip`, as world rects at `at`.
static func frame_rects(dir: String, frame: int, at: Vector2, flip := false) -> Array:
	var d := data(dir)
	var out: Array = []
	if d.is_empty() or frame < 0 or frame >= d.frames.size():
		return out
	var f: Dictionary = d.frames[frame]
	for b in f.get("boxes", []):
		var x := float(b.x) - float(f.get("px", 0))
		var y := float(b.y) - float(f.get("py", 0))
		if flip:
			x = -(x + float(b.w))
		out.append(Rect2(at + Vector2(x, y), Vector2(float(b.w), float(b.h))))
	return out

## The frame of anim `anim` at `ticks` (native OPD ticks), looped or clamped on the last step.
static func anim_frame(dir: String, anim: int, ticks: float, loop := true) -> int:
	var d := data(dir)
	if d.is_empty() or anim >= d.anims.size():
		return 0
	var steps: Array = d.anims[anim].steps
	var total := 0.0
	for s in steps:
		total += float(s.dur)
	var end := maxf(total - 1.0, 0.0)
	var t := (fposmod(ticks, end) if end > 0.0 else 0.0) if loop else minf(ticks, end)
	var acc := 0.0
	for s in steps:
		acc += float(s.dur)
		if t < acc:
			return int(s.frame)
	return int(steps[-1].frame)
