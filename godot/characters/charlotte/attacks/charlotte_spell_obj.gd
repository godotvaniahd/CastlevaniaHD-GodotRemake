## Shared base of the Charlotte spell objects built from the exe's category-8 classes (CHARLOTTE.md 3b): the shot contract CharacterSpells uses
## (dead, harmful, power, hit_rects, on_hit) and an OPD anim player for one sprite part (`0x82483720(part, path, n)` = anim n; frames drawn at their OPD
## offset about the object position, so rotation and scale act about the object origin like the host sprite). Subclasses implement `step(dt)`.
class_name CharlotteSpellObj extends Node2D

var power := 0.0
var dead := false
var harmful := true
var dir := 1                     # facing sign of the cast
var age := 0.0

## One animated part: {spr: Sprite2D, steps: [{frame, dur}], t: ticks, tex: {frame: Texture2D}, frames: json frames}
func make_part(asset_dir: String, anim: int, loop := true) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(asset_dir + "/object.json")) if FileAccess.file_exists(asset_dir + "/object.json") else null
	var p := {"spr": Sprite2D.new(), "steps": [], "t": 0.0, "loop": loop, "dir": asset_dir, "frames": [], "cur": -1}
	var s: Sprite2D = p.spr
	s.centered = false
	if data != null:
		p.frames = data.frames
		if anim < data.anims.size():
			p.steps = data.anims[anim].steps
		s.material = OpdLoader.make_material(asset_dir)
	add_child(s)
	_show(p, 0.0)
	return p

func _show(p: Dictionary, t: float) -> void:
	if p.steps.is_empty():
		return
	var total := 0.0
	for st in p.steps:
		total += float(st.dur)
	var end := maxf(total - 1.0, 0.0)
	var tt := (fposmod(t, end) if end > 0.0 else 0.0) if p.loop else minf(t, end)
	var acc := 0.0
	var fr := int(p.steps[-1].frame)
	for st in p.steps:
		acc += float(st.dur)
		if tt < acc:
			fr = int(st.frame)
			break
	if fr == p.cur or fr >= p.frames.size():
		return
	p.cur = fr
	var f = p.frames[fr]
	var s: Sprite2D = p.spr
	s.texture = load(p.dir + "/" + f.png) if f.png != null else null   # an empty OPD frame draws nothing
	s.offset = Vector2(SpriteFlip.mirror_x(float(f.ox), float(f.w), s.flip_h), f.oy)   # flip 2 mirrors about the part point

## The part flip vt+0x70(0 / 2): the picture shown is mirrored about the part point at once.
func flip_part(p: Dictionary, on: bool) -> void:
	p.spr.flip_h = on
	p.cur = -1
	_show(p, p.t)

## Advances a part by dt seconds (anims count native 60.0 Hz ticks).
func tick_part(p: Dictionary, dt: float) -> void:
	p.t += dt * OpdLoader.TICK_RATE
	_show(p, p.t)

func hit_rects() -> Array:
	return []

func on_hit(_e: Node2D) -> void:
	pass

func step(_dt: float) -> void:
	pass

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	step(dt)
	if dead:
		queue_free()
