## One Holy Water flame (ctor 0x8252a900, vtable 0x821ef220): its own shot (category 1, row 2 = the Holy Water damage and re-hit), part
## uy01 anim 0 (12 frames x 3 ticks), hurts with each frame's box and is gone when the anim ends (5 s cap); sound 0xab when it starts.
## Flames pierce; the target re-hit list (key = slot) is shared by all flames of the throw. JONATHAN.md 4.
## Look (start 0x8252ab08, update 0x8252acf0, read 2026-12-25): additive, alpha 128, mirrored for a left throw; its height is 1 + 3 t (part vt+0x58), and with the byte +0x15a = 1
## (ctor 0x8252a99c) the hit box grows with it.
class_name BelmontFlame extends BelmontShot

const LIFE := 5.0
const STRETCH := 3.0
const ALPHA := 128.0 / 255.0

func _start() -> void:
	set_anim("uy01", 0)
	_look()
	Player.attack_se(self, 0xab, position)   # SE_EN_FIRE_OUT

func height() -> float:
	return 1.0 + STRETCH * age

func _look() -> void:
	if spr.texture != null:
		spr.material = OpdLoader.make_material(base_dir + part, OpdLoader.BLEND_ADD)
	spr.modulate.a = ALPHA
	var o := opd(part, base_dir)
	if o.is_empty():
		return
	var f: Dictionary = o.frames[frame]
	spr.scale.y = height()
	spr.position.y = float(f.oy) * height()
	var bs: Array = f.get("boxes", [])
	_box = Rect2(bs[0].x, bs[0].y * height(), bs[0].w, bs[0].h * height()) if bs.size() > 0 else Rect2()

func _update(dt: float) -> void:
	_anim_step(dt, false)
	_look()
	if anim_done or age > LIFE:
		remove()
