# ceilingPocky: spiked stick that drops out of the ceiling. Vtable 0x821e6ee0, create 0x8239f130, Load 0x8239f1a8, Draw 0x8239f1f8. docs/gimmicks/ceilingPocky.md.
# Exe 0.0.2.4, CONFIRMED. Subclass of GimmickCeiling: top offset 0 (top = y), flags = base 0x30081, box x +-8 / (ref - 64 .. ref) (pose 0x8239f308),
# SE 0x113 fall start (0x8239e080 shared with ceilingEgypt), 0x112 first and second landing (0x8239f420 / 0x8239f5c8), first-landing dust 3 puffs (x - 12 .. x + 12, floor - 4).
# Draw: OPD p_toge anim 0 `toge` (9 frames x 4 ticks at 60/s, 16 x 192, pivot bottom centre) at (x, top + drop); the anim flag +0x14c is set at arming (+0x78) and at the
# rise start (+0x88) and cleared at the second landing (+0x84): the frame holds on the floor.
class_name GimmickCeilingPocky extends GimmickCeiling

const SE_FALL := 0x113           # SE_GM_TENJO_FALL
const SE_LAND := 0x112           # SE_GM_TENJO_CHAKUTI
const OPD := "res://assets/gimmicks/needleCeil/toge"
const TICKS := 4.0               # per frame
const FRAMES := 9
var frames: SpriteFrames = null
var anim_t := 0.0                # ticks played (60 / s while the flag is on)

static func add_to(so: Node, o: Dictionary) -> GimmickCeilingPocky:
	return GimmickCeiling._make(so, o, GimmickCeilingPocky.new())

func _load() -> void:   # 0x8239f1a8: base OPD loader 0x82372ae8
	if FileAccess.file_exists(OPD + "/object.json"):
		frames = OpdLoader.load_object(OPD)
		material = OpdLoader.make_material(OPD)

func _pose() -> void:   # 0x8239f308
	var r := ref_y()
	box = Rect2(x0 - 8.0, r - 64.0, 16.0, 64.0)

func _on_armed() -> void:   # +0x78
	anim_play = true

func _on_fall_start() -> void:
	se(SE_FALL)

func _on_land1() -> void:   # 0x8239f420
	se(SE_LAND)
	dust(Vector2(x0 - 12.0, floor_y - 4.0), Vector2(x0 + 12.0, floor_y - 4.0), 3)

func _on_land2() -> void:   # 0x8239f5c8
	se(SE_LAND)
	anim_play = false

func _on_rise_start() -> void:   # +0x88 (same function as +0x78)
	anim_play = true

func step(dt: float) -> void:
	super.step(dt)
	if anim_play:
		anim_t = fmod(anim_t + dt * 60.0, TICKS * FRAMES - 1.0)   # the clock 0x823d3330 wraps one tick early

func frame_index() -> int:
	return int(anim_t / TICKS) % FRAMES

func _draw() -> void:   # 0x8239f1f8: part 0 at (x, top + drop)
	if frames == null:
		return
	var i := frame_index()
	var t := frames.get_frame_texture("a000", i)
	if t != null:
		draw_texture(t, frames.get_meta("offsets")["a000"][i])
