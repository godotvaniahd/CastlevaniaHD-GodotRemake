# One sprite part of Death (docs/enemies/death.md "Parts"): an anim part (`0x82242600(this, anim)`, played by `0x8225cec0`) or a frame part (`0x82242c88(this, frame)`)
# of the p_sgami00 set. The part sits at the boss point + `extra` (the exe `vt+0x38` offset call) and mirrors about the frame origin (all p_sgami00 pivots are (0, 0)).
# `busy` = part byte +0x49: set when an anim starts, cleared when a one-shot anim ends or, for a looping anim, when its first cycle wraps.
class_name DeathPart extends StepSprite

var extra := Vector2.ZERO          # offset from the boss point (world px, already carries the facing)
var mirror := false
var busy := false
var alpha := 1.0
var rot := 0.0

static func make(frames: SpriteFrames, mat: Material, a: float, z: int) -> DeathPart:
	var p := DeathPart.new()
	p.sprite_frames = frames
	p.material = mat
	p.centered = false
	p.alpha = a
	p.modulate.a = a
	p.z_index = z
	p.visible = false
	p.frame_changed.connect(p.place)
	p.animation_changed.connect(p.place)
	p.animation_finished.connect(p._ended)
	p.animation_looped.connect(p._ended)
	return p

func _ended() -> void:
	busy = false

## 0x8225cec0(start 0, part, anim, loop, force, mode): mode 1 forward, 2 reversed (the vanish).
func play_anim(n: int, loop := false, force := true, reverse := false) -> void:
	var an := "a%03d" % n
	if not force and animation == an and is_playing():
		return
	sprite_frames.set_animation_loop(an, loop)
	busy = true
	if reverse:
		play_from_end(an)   # the engine's own backwards play does nothing on a StepSprite
	else:
		if force:
			stop()   # restart, although the same clip is running
		backwards = false
		play(an)
	place()

func show_frame(fid: int) -> void:
	var an := "f%03d" % fid
	if not sprite_frames.has_animation(an):
		var f = sprite_frames.get_meta("frames")[fid]
		sprite_frames.add_animation(an)
		sprite_frames.add_frame(an, OpdLoader.held(sprite_frames.get_meta("asset_dir") + "/" + f.png) if f.png != null else null)
		sprite_frames.get_meta("offsets")[an] = [Vector2(f.ox, f.oy)]
		sprite_frames.get_meta("steps")[an] = [fid]
	animation = an
	place()

func place() -> void:
	if sprite_frames == null or not sprite_frames.get_meta("offsets").has(animation):
		return
	var arr: Array = sprite_frames.get_meta("offsets")[animation]
	if frame >= arr.size():
		return
	SpriteFlip.place(self, arr[frame], mirror, 0.0)
	offset = position   # SpriteFlip.place leaves the mirrored art-space offset in `position`; the node origin is the frame origin (rotation pivot)
	position = extra
	modulate.a = alpha
