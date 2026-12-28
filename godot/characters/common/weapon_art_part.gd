## One OPD anim of a weapon art object (docs/attacks/art/): a pivot Node2D (position / rotation / scale of the part) holding the frame sprite, offset by the frame origin and
## mirrored with the facing. Same job as AlucardArPart, but for any OPD folder (weapon/wp, weapon/ar, common/com00, skill/ub), with a rotating pivot.
class_name WeaponArtPart extends RefCounted

const WP := "res://assets/fx/weapon/wp/"
const AR := "res://assets/fx/weapon/ar/"
const COM := "res://assets/fx/common/"
const UB := "res://assets/fx/skill/ub/"
const PL := "res://assets/players/"

var base := ""
var part := ""
var steps: Array = []
var step := 0
var tick := 0.0
var speed := 1.0
var dir := 1
var box := Rect2()
var boxes: Array = []
var pivot: Node2D = null
var sprite: Sprite2D = null
var loop := false
## Draw each frame with its OPD pivot (object.json px / py) on the origin: sprite offsets and boxes minus the pivot (frame draw 0x823d2648, SPRITES.md "Frame pivot").
var use_pivot := false
## Exe sprite blend mode of the part (OpdLoader.BLEND_*; BLEND_ADD = additive), set before play / play_frame.
var blend := OpdLoader.BLEND_NORMAL

## Starts anim `n` of OPD `p_part` (folder `p_base`) as a child pivot of `host`. Returns false when the OPD or anim is missing (tests without assets).
func play(host: Node2D, p_base: String, p_part: String, n: int, facing: int, p_loop := false) -> bool:
	base = p_base
	part = p_part
	dir = facing
	loop = p_loop
	var o := BelmontShot.opd(part, base)
	steps = o.anims[n].steps if not o.is_empty() and n < o.anims.size() else []
	step = 0
	tick = 0.0
	clk = 0.0
	if pivot == null:
		pivot = Node2D.new()
		sprite = Sprite2D.new()
		sprite.centered = false
		if FileAccess.file_exists(base + part + "/object.json"):
			sprite.material = OpdLoader.make_material(base + part, blend)
		pivot.add_child(sprite)
		pivot.z_index = DrawOrder.FRONT   # every art object sets layer 5
		host.add_child(pivot)
	if steps.is_empty():
		return false
	_show(int(steps[0].frame))
	return true

## Shows one static OPD frame `n` (the static-frame loader 0x82483918, not an anim) as a child pivot of `host`. False when the OPD or frame is missing.
func play_frame(host: Node2D, p_base: String, p_part: String, n: int, facing: int) -> bool:
	base = p_base
	part = p_part
	dir = facing
	loop = false
	steps = []
	if pivot == null:
		pivot = Node2D.new()
		sprite = Sprite2D.new()
		sprite.centered = false
		if FileAccess.file_exists(base + part + "/object.json"):
			sprite.material = OpdLoader.make_material(base + part, blend)
		pivot.add_child(sprite)
		pivot.z_index = DrawOrder.FRONT   # every art object sets layer 5
		host.add_child(pivot)
	var o := BelmontShot.opd(part, base)
	if o.is_empty() or n >= o.frames.size():
		return false
	_show(n)
	return true

func _show(n: int) -> void:
	var o := BelmontShot.opd(part, base)
	if o.is_empty() or n >= o.frames.size():
		return
	var f: Dictionary = o.frames[n]
	var bs: Array = f.get("boxes", [])
	boxes = []
	for b in bs:
		boxes.append(Rect2(b.x, b.y, b.w, b.h))
	var pv := Vector2(float(f.get("px", 0)), float(f.get("py", 0))) if use_pivot else Vector2.ZERO
	if use_pivot:
		for i in boxes.size():
			var r: Rect2 = boxes[i]
			boxes[i] = Rect2(r.position - pv, r.size)
	box = boxes[0] if boxes.size() > 0 else Rect2()
	if f.get("png") == null:
		sprite.texture = null
		return
	sprite.texture = OpdLoader.held(base + part + "/" + f.png)
	sprite.flip_h = dir < 0
	sprite.position = Vector2((f.ox - pv.x) if dir > 0 else -((f.ox - pv.x) + f.w), f.oy - pv.y)

## The boxes of the current frame as world rects (mirrored with the facing, unscaled), for a part drawn at `at`.
func world_boxes(at: Vector2) -> Array:
	var out := []
	for b in boxes:
		var r: Rect2 = b
		if dir < 0:
			r = Rect2(-(b.position.x + b.size.x), b.position.y, b.size.x, b.size.y)
		out.append(Rect2(at + r.position, r.size))
	return out

## Exe anim clock (AL-P3-4, weapon-art-alucard.md "Animated parts", 0x823d3330): ticks at 59.94 / s x speed; the loop length is L = total ticks - 1 (a looping clock wraps
## at clock - L, a non-looping one holds at L); the frame shown is the step holding int(clock ticks).
const TICK_RATE := 59.94
var clk := 0.0   # clock in ticks

func loop_len() -> float:
	return maxf(ticks() - 1.0, 0.0)

## Advances the anim (speed-scaled); true at the end of a non-looping anim.
func advance(dt: float) -> bool:
	if steps.is_empty():
		return true
	var L := loop_len()
	var old := step
	clk += dt * TICK_RATE * speed
	var done := false
	if clk >= L:
		if loop and L > 0.0:
			clk = fmod(clk, L)
		else:
			clk = L
			done = not loop
	_sync()
	if step != old:
		_show(int(steps[step].frame))
	return done

func _sync() -> void:
	var tk := int(clk)
	var i := 0
	var acc := 0.0
	while i < steps.size() - 1 and tk >= acc + float(steps[i].dur):
		acc += float(steps[i].dur)
		i += 1
	step = i
	tick = clk - acc

## Seconds on the part's anim clock (part anim state +0x68).
func clock() -> float:
	return clk / TICK_RATE

## Shows the frame at `sec` seconds into the anim (clamped), for reversed playback (anim mode 2).
func seek(sec: float) -> void:
	if steps.is_empty():
		return
	clk = clampf(maxf(sec, 0.0) * TICK_RATE, 0.0, loop_len())
	_sync()
	_show(int(steps[step].frame))

## Total ticks of the anim.
func ticks() -> float:
	var t := 0.0
	for s in steps:
		t += float(s.dur)
	return t

## Palette row of the part (part vt+0x6c = sprite +0x54, not a frame change).
func set_row(n: int) -> void:
	if sprite != null and sprite.material is ShaderMaterial:
		var m := sprite.material as ShaderMaterial
		m.set_shader_parameter("palette_offset", n)
		m.set_shader_parameter("shift_all", n != 0)

func set_visible(on: bool) -> void:
	if pivot != null:
		pivot.visible = on

func free_part() -> void:
	if pivot != null and is_instance_valid(pivot):
		pivot.queue_free()
	pivot = null
	sprite = null

## --- afterimage trail of the part (0x822509c0 copy + 0x82233d28(life, scale0, interval)) ---
var trail: AfterimageTrail = null

func trail_on(host: Node2D, life: float, scale0: float, interval: float, colour := Color(1, 1, 1, 0.5), additive := false) -> void:
	if trail == null:
		trail = AfterimageTrail.new()
		trail.top_level = true
		trail.z_index = DrawOrder.FRONT - 1
		trail.colour = colour
		if sprite != null:
			trail.material = sprite.material
		if additive:   # byte +0x56 = 1 of the trail object
			trail.material = _additive()
		host.add_child(AttackFx.tag(trail))
	trail.start(life, scale0, interval)

func _additive() -> Material:
	if sprite == null or not sprite.material is ShaderMaterial:
		return OpdLoader.blend_material(OpdLoader.BLEND_ADD)
	var m: ShaderMaterial = sprite.material.duplicate()
	m.shader = OpdLoader.SHADERS[OpdLoader.BLEND_ADD]
	return m

## One sample per update at the part's world point and angle.
func trail_record() -> void:
	if trail == null or not trail.shown or sprite == null or sprite.texture == null or pivot == null:
		return
	trail.set_frame_source(sprite.texture, sprite.position, sprite.flip_h, false)
	trail.record_frame(pivot.global_position, pivot.rotation)

func trail_stop() -> void:
	if trail != null:
		trail.stop()
