# Afterimage trail: the sprite effect object 0x82250a78 (124 bytes, built from an enemy's own sprite set; its +0x3c component holds the
# trail) and its 3-float start 0x82233d28(life, scale0, interval) (each only set when > 0; clears the samples and starts recording).
# Read 2026-10-31 (CONFIRMED): every frame while shown, the draw slot (0x82234738) records a sample {clock, position, the effect's
# current frame, colour +0x68 (default 0xffffff80), flags} (0x822341c8); samples older than clock - life are dropped (0x82234278).
# The trail draw 0x82233de8 places ghosts at clock - k x interval (k = 1, 2, ...) along the recorded path, the position interpolated
# between the two samples around that time, the frame of the older one; with f = (ghost time - (clock - life)) / life clamped to
# 0..1 (0.5 when life ~ 0): scale = (1 - scale0) f + scale0, colour channel = sample channel x (tint + (255 - tint) f) / 255 with the
# tint +0x14 = 0xffffff00 (component ctor 0x8222ff60; corrected 2026-11-09, was read as 0): rgb kept, alpha x f. Each ghost takes the older
# sample's angle (record +0x10 -> sprite +0x38) and flip byte; blend = component +0x1a (0 normal; 1 additive: the weapon arts, by `material`). Hiding the object (+0x54 = 0) stops
# recording; the draw 0x82234830 still draws the recorded ghosts until they expire (`stop`); `hide_trail` also drops them at once.
# Godot: a child Node2D of the owner, drawn behind it (samples are global positions, drawn through to_local); it plays its own anim (the object's type = an anim index of the owner's sprite
# set, e.g. Persephone 0x10) from its start. Frame source (the 0x74-byte class 0x821e1a5c, ctor 0x822509c0, draw 0x82234830: a fixed FRAME +0x70
# with angle +0x28 and flip +0x6c, e.g. the Final Guard's mace / halberd): `set_frame_source` + `record_frame`.
class_name AfterimageTrail extends Node2D

const NET_SKIP := ["sf"]   # online replica (NetVisuals): not read by _draw
var sf: SpriteFrames
var anim := ""
var life := 0.3
var scale0 := 1.0
var interval := 0.05
var colour := Color8(255, 255, 255, 0x80)   # +0x68
var free_when_done := false                  # the owner stopped the trail (stop()) and the last ghost expired: free the node (Zhu Que bird)
var shown := false                           # +0x54
var clock := 0.0
var anim_t := 0.0
var _drawn := false                          # the last redraw had samples
var samples: Array = []                      # {t, pos (global), tex, off, m, pv, rot, fh, fv}
var frame_tex: Texture2D = null              # frame source: +0x70 frame drawn with its offset (flip applied)
var frame_off := Vector2.ZERO
var frame_fh := false                        # +0x6c flip byte
var frame_fv := false
var tint_blue := false                       # tint +0x50 = 0x0000ff00 (player event 1): r, g and alpha scale with f, blue stays

func setup(p_sf: SpriteFrames, p_anim: int, mat: Material) -> void:
	sf = p_sf
	anim = "a%03d" % p_anim
	material = mat

func start(p_life: float, p_scale0: float, p_interval: float) -> void:   # 0x82233d28
	if p_life > 0.0: life = p_life
	if p_scale0 > 0.0: scale0 = p_scale0
	if p_interval > 0.0: interval = p_interval
	samples.clear()
	anim_t = 0.0
	shown = true

func set_anim(p_anim: int) -> void:   # +0x70 = anim index: the draw restarts the new anim from its start
	anim = "a%03d" % p_anim
	anim_t = 0.0

func hide_trail() -> void:   # +0x54 / +0x55 = 0, ghosts dropped
	shown = false
	samples.clear()
	queue_redraw()

func stop() -> void:   # +0x54 / +0x55 = 0: no more samples; the recorded ghosts are drawn until they expire (life)
	shown = false

# Frame source (class 0x821e1a5c): tex / off = the frame and its draw offset (flip already applied), fh / fv = the flip byte +0x6c.
func set_frame_source(tex: Texture2D, off: Vector2, fh: bool, fv: bool) -> void:
	frame_tex = tex
	frame_off = off
	frame_fh = fh
	frame_fv = fv

func record_frame(at: Vector2, rot: float) -> void:   # draw 0x82234830 -> 0x822341c8: global point, the object's angle (Godot rotation)
	if not shown or frame_tex == null:
		return
	samples.append({"t": clock, "pos": at, "tex": frame_tex, "off": frame_off, "m": false, "pv": 0.0, "rot": rot, "fh": frame_fh, "fv": frame_fv})

func _frame() -> int:
	var n := sf.get_frame_count(anim)
	var t := 0.0
	var fps := sf.get_animation_speed(anim)
	for i in n:
		t += sf.get_frame_duration(anim, i) / fps
		if anim_t < t:
			return i
	return n - 1

func record(at: Vector2, mirror := false, pivot := 0.0) -> void:   # global position, called by the owner each frame after it moved; mirror about x = pivot (SpriteFlip)
	if not shown or sf == null or not sf.has_animation(anim):
		return
	var i := _frame()
	var off: Vector2 = sf.get_meta("offsets")[anim][i]
	samples.append({"t": clock, "pos": at, "tex": sf.get_frame_texture(anim, i), "off": off, "m": mirror, "pv": pivot})

func _process(dt: float) -> void:
	clock += dt
	anim_t += dt
	var tmin := clock - life
	while not samples.is_empty() and samples[0].t < tmin:
		samples.pop_front()
	if not samples.is_empty() or _drawn:   # an idle trail is not redrawn every frame
		_drawn = not samples.is_empty()
		queue_redraw()
	if free_when_done and not shown and samples.is_empty():
		queue_free()

func ghosts() -> Array:   # [{pos, tex, off, f}] newest first
	var out: Array = []
	if samples.size() < 2:
		return out
	var tmin := clock - life
	var tg := clock - interval
	var i := samples.size() - 1
	while tg >= samples[0].t and tg >= tmin:
		while i > 0 and samples[i - 1].t > tg:
			i -= 1
		if i == 0:
			break
		var a: Dictionary = samples[i - 1]
		var b: Dictionary = samples[i]
		var u := 0.5 if absf(b.t - a.t) < 0.00001 else clampf((tg - a.t) / (b.t - a.t), 0.0, 1.0)
		var f := 0.5 if absf(clock - tmin) < 0.00001 else clampf((tg - tmin) / (clock - tmin), 0.0, 1.0)
		out.append({"pos": a.pos.lerp(b.pos, u), "tex": a.tex, "off": a.off, "f": f, "m": a.m, "pv": a.pv, "rot": a.get("rot", 0.0), "fh": a.get("fh", false), "fv": a.get("fv", false)})
		tg -= interval
	return out

func ghost_colour(f: float) -> Color:   # tint 0xffffff00: channel x (tint + (255 - tint) f) / 255 -> rgb kept, alpha x f
	if tint_blue:
		return Color(colour.r * f, colour.g * f, colour.b, colour.a * f)
	return Color(colour.r, colour.g, colour.b, colour.a * f)

## A mirrored ghost: first mirrored about x = pivot, then turned about its point like the sprite itself (record +0x10 and flip byte).
static func mirrored_xf(at: Vector2, rot: float, pivot: float) -> Transform2D:
	return Transform2D(rot, at) * Transform2D(Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(2.0 * pivot, 0.0))

func _draw() -> void:
	for g in ghosts():
		var f: float = g.f
		var s := (1.0 - scale0) * f + scale0
		var c := ghost_colour(f)
		var tex: Texture2D = g.tex
		if tex == null:
			continue
		var at := to_local(g.pos)
		if g.m:   # mirrored art: x' = 2 pivot - x about the sample position (SpriteFlip.mirror_x)
			var sz := tex.get_size() * s
			var off: Vector2 = g.off * s
			draw_set_transform_matrix(mirrored_xf(at, g.rot, g.pv))
			draw_texture_rect(tex, Rect2(off, sz), false, c)
			draw_set_transform(Vector2.ZERO)
		else:
			var r := Rect2(g.off, tex.get_size())
			var xf := Transform2D(g.rot, Vector2(s, s), 0.0, at)
			if g.fh or g.fv:   # as Sprite2D.flip_h / flip_v: the texture mirrored inside its own rect
				var c0 := r.get_center()
				xf = xf * Transform2D(0.0, Vector2(-1.0 if g.fh else 1.0, -1.0 if g.fv else 1.0), 0.0,
					Vector2(2.0 * c0.x if g.fh else 0.0, 2.0 * c0.y if g.fv else 0.0))
			draw_set_transform_matrix(xf)
			draw_texture_rect(tex, r, false, c)
			draw_set_transform(Vector2.ZERO)
