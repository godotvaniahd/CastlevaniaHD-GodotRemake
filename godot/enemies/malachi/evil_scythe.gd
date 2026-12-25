# Malachi MAGIC CIRCLE (the old "scythe"; "evil" child effect, ctor 0x822decc0, update 0x822dee60, draw 0x822df010, vtable 0x821e34b8, PS3 CEffect_EvilMagicCircle).
# Made by the cast entry at part 0 + (32 toward the facing, 0) (0x821bf808 / 0x821bf810), p_evil anim 7 once, then anim 8 looped, at that FIXED position (the update never
# writes it: no velocity, no gravity, no spin) until the cast releases it (sub 6, 2.0 s after the shot): then the scale grows 1 -> 1.5 (0.5 / s, 0x82103838) and the
# level (colour alpha) falls 1 -> 0 over 1 s; below 0 the effect ends. Rule 9: NOT breakable (no region, no hit response). Frees with the Malachi while it is held.
class_name EvilScythe extends Node2D

const OFFSET := 32.0                     # 0x821bf808
const GROW := 0.5                        # 0x82103838
const ANIM_ONCE := 7                     # A_EVIL7, played once
const ANIM_LOOP := 8                     # A_EVIL8, looped while held

var alpha := 1.0                         # +0x50 level
var scale_v := 1.0                       # +0x4c scale
var released := false                    # +0xac
var dead := false
var face_left := false
var sf: SpriteFrames
var mat: Material
var spr := StepSprite.new()

## `part0` = the Malachi's part 0 position, `left` = the exe direction (flip clear): the circle appears 32 px toward that side.
static func make(part0: Vector2, left: bool, frames: SpriteFrames, material: Material) -> EvilScythe:
	var s := EvilScythe.new()
	s.face_left = left
	s.position = part0 + Vector2(-OFFSET if left else OFFSET, 0.0)
	s.sf = frames
	s.mat = material
	s.spr.sprite_frames = frames
	s.spr.material = material
	s.spr.centered = false
	s.add_child(s.spr)
	s.spr.animation_finished.connect(s._on_anim_end)
	s.spr.frame_changed.connect(s._snap)   # with the step: placed in the own process it would show each new picture at the old one's offset
	s.play(ANIM_ONCE, false)
	return s

func play(anim: int, looped: bool) -> void:
	var n := "a%03d" % anim
	if sf == null or not sf.has_animation(n):
		return
	sf.set_animation_loop(n, looped)
	spr.play(n)
	_snap()

func _on_anim_end() -> void:
	if spr.animation == &"a007" and not dead:
		play(ANIM_LOOP, true)

# Frame at its OPD offset from its pivot (px, py) = the object point; the art faces left, a right circle is mirrored about the point.
func _snap() -> void:
	if sf == null or not sf.get_meta("steps").has(spr.animation):
		return
	var f: Dictionary = sf.get_meta("frames")[sf.get_meta("steps")[spr.animation][spr.frame]]
	SpriteFlip.place(spr, Vector2(float(f.ox) - float(f.px), float(f.oy) - float(f.py)), not face_left)

## Released by the cast (+0xac): the fade / grow phase starts.
func release() -> void:
	released = true

func _physics_process(dt: float) -> void:
	if dead:
		return
	_fade(minf(dt, Player.DT_MAX))
	scale = Vector2(scale_v, scale_v)
	modulate.a = alpha
	_snap()

# Sub 4 (released): scale += 0.5 dt, level -= dt; the effect ends when the level is below 0.
func _fade(dt: float) -> void:
	scale_v += GROW * dt * float(released)
	alpha -= dt * float(released)
	if alpha < 0.0:
		free_now()

func free_now() -> void:
	dead = true
	visible = false
	queue_free()
