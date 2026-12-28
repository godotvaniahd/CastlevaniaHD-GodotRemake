# The set.dat candle object (inner class StageObjects.Candle until M10 P4; moved out unchanged, StageObjects keeps `const Candle`).
extends Node2D
var entry: Array = []
var breaker: Node2D = null   # player credited for the drop
var broken := false
var spr: AnimatedSprite2D    # start anim b2 >= 0
var still: Sprite2D          # start anim b2 < 0: the still frame -b2 - 1 (0x823d2648)
var box := Rect2(-8, -32, 16, 32)   # placeholder when no sprite
var obj_dir := ""            # the candle's OPD dir (dest sprite, or p_com00)
var frames: SpriteFrames = null
var rects: Array = []        # the static hit rects of 0x82382268, local Rect2s, built once in build() (state 0)
var drop_pt := Vector2.ZERO  # drop point +0x144 / +0x148, local: the centre of the single rect, or of box 0 (0x823c66d8)
var mirrored := false        # b4 bit 1
signal broke(candle)
# Glow (draw 0x82381c10, CONFIRMED values): b5 quads (1 or 3) of candle_light.dds, half-size b6 px (20/30/50), quads 1 and 2 shifted 9 px down (0x821d62a8 = -9, y up);
# colour 0xffb440 + alpha byte = (sin(phase) * 0.05 + 0.4) * 255 (0x821df804, 0x821c06c4, 0x821ddf30), phase += 2*pi*15*dt wrapped to 2*pi (0x82381638).
# Start phase +0x160 = frand(-1, 1) x pi (Load 0x823812a0). Drawn in front of the candle sprite (depth - 6.5536): children added after the sprite.
# Centre = the drop point +0x144 / +0x148 (the draw's translation (x, -y)), the middle of the hit rect, not the object origin at the foot (CONFIRMED 2026-12-26).
# INFERRED: x extent of the quad (VMX code) = +-b6.
# Blend: packet +0x198 |= 4 with +0x170 = 0x82931b60 (RB_BLENDCONTROL 0x00010106) = additive; |= 0x1c0 = alpha test / Z test / Z write off
# (0x82382184, docs/EFFECTS.md "Blend modes"; CONFIRMED 2026-11-08).
const GLOW_COLOR := Color8(0xff, 0xb4, 0x40)
const GLOW_SHIFT := 9.0
const BREAK_SE := [264, 414, 413, 415]   # b7 -> 0x108 / 0x19e / 0x19d / 0x19f sound ids via 0x82250ad8 (SHOKUDAI_HAKAI / WOOD / GLASS / STONE)
const SPEED_LO := 80.0       # piece speed range of a power-0 hit (0x821d64d0 / 0x821d7aa4); a hit with power: power x 0.5 .. power x 1.2 (0x82103838 / 0x821c0710)
const SPEED_HI := 200.0
const POWER_LO := 0.5
const POWER_HI := 1.2
var glows: Array = []
var phase := 0.0
static func sb(v: int) -> int:   # table bytes b2 / b3 are signed
	return v - 256 if v >= 128 else v
func glow_alpha() -> float:
	return floorf((sin(phase) * 0.05 + 0.4) * 255.0) / 255.0
func _process(dt: float) -> void:
	if glows.is_empty() or broken:
		return
	phase = phase + TAU * 15.0 * dt
	phase -= floorf(phase / TAU) * TAU
	for g in glows:
		g.modulate.a = glow_alpha()
# Stage start (0x8247c3b0 clears vt+0x50, StageObjects.on_stage_start): the start anim advances from now on (still frames and the glow are not gated).
func stage_start() -> void:
	if spr != null and not broken:
		spr.play()

func build() -> void:
	add_to_group("breakables")
	var d: int = entry[1]
	# dest 0xff: the original loads the default sprite p_com00.opd (string 0x821e0b7c); b2 = 0x22 is its anim "ani_cand"
	obj_dir = "res://assets/fx/common/com00" if d == 0xff else "%scandle/dest%02d" % [StageObjects.GIM, d]
	frames = OpdLoader.load_object(obj_dir)
	var mat := OpdLoader.make_material(obj_dir)
	mirrored = (int(entry[4]) & 2) != 0
	var b2 := sb(int(entry[2]))
	var start_frame := 0
	if b2 < 0:   # a still frame
		var fr: Array = frames.get_meta("frames")
		start_frame = clampi(-b2 - 1, 0, fr.size() - 1)
		var f: Dictionary = fr[start_frame]
		if f.png != null:
			still = Sprite2D.new()
			still.texture = load(obj_dir + "/" + String(f.png))
			still.material = mat
			still.centered = false
			still.position = Vector2(-float(f.ox) if mirrored else float(f.ox), float(f.oy))   # scale.x = -1 about the left edge: the mirrored frame spans [-(ox + w), -ox]
			if mirrored:
				still.scale.x = -1.0
			add_child(still)
	else:
		var n := frames.get_animation_names().size()
		var a := "a%03d" % (b2 if b2 < n else 0)
		frames.set_animation_loop(a, true)
		OpdLoader.exact_loop(frames, a)   # many flames are 4 ticks long: they repeat every 3
		var st: Array = frames.get_meta("steps")[a]
		start_frame = int(st[0]) if st.size() > 0 else 0
		spr = AnimatedSprite2D.new()
		spr.sprite_frames = frames
		spr.material = mat
		spr.centered = false
		if mirrored:
			spr.scale.x = -1.0
		spr.play(a)
		_random_start(a)
		add_child(spr)
		var so := get_parent()
		if so != null and so.has_method("on_stage_start"):
			spr.pause()   # Draw 0x82381c10: play flag = vt+0x50 == 0: the anim holds its first step until the stage start
			so.on_stage_start(stage_start)
		spr.frame_changed.connect(_place)
		_place()
	_build_rects(start_frame)
	if int(entry[5]) > 0:
		phase = randf_range(-1.0, 1.0) * PI   # Load 0x823812a0
		var tex := load("res://assets/gimmicks/candle/candle_light.png") as Texture2D
		var half := float(entry[6])
		for i in int(entry[5]):
			var g := Sprite2D.new()
			g.texture = tex
			g.scale = Vector2(half * 2.0, half * 2.0) / Vector2(tex.get_size())
			g.position = drop_pt + Vector2(0, GLOW_SHIFT if i == 1 or i == 2 else 0.0)
			g.modulate = Color(GLOW_COLOR, glow_alpha())
			g.material = OpdLoader.blend_material(OpdLoader.BLEND_ADD)
			add_child(g)   # after the sprite: in front of it
			glows.append(g)
# Hit rects 0x82382268 from the frame of the start anim (static): no box -> the bounding box of the frame's parts (= the baked frame box); one box -> box 0;
# several -> boxes 1.. always, box 0 only when b4 bit 0. Drop point = the centre of the single rect, or of box 0 in the several-box case.
func _random_start(a: String) -> void:   # 0x823822f0..0x82382320: the anim starts at frand(0, its length); the hit rects still come from its first step
	var t := 0.0
	for i in frames.get_frame_count(a):
		t += frames.get_frame_duration(a, i)
	t = randf_range(0.0, t)
	for i in frames.get_frame_count(a):
		var d := frames.get_frame_duration(a, i)
		if t < d:
			spr.set_frame_and_progress(i, t / d)
			return
		t -= d

func _build_rects(frame_idx: int) -> void:
	rects.clear()
	var fr: Array = frames.get_meta("frames")
	var f: Dictionary = fr[frame_idx]
	var bx: Array = f.boxes
	if bx.is_empty():
		rects.append(_mir(Rect2(float(f.ox), float(f.oy), float(f.w), float(f.h))))
		drop_pt = (rects[0] as Rect2).get_center()
	elif bx.size() == 1:
		rects.append(_box(bx[0]))
		drop_pt = (rects[0] as Rect2).get_center()
	else:
		if (int(entry[4]) & 1) != 0:
			rects.append(_box(bx[0]))
		for i in range(1, bx.size()):
			rects.append(_box(bx[i]))
		drop_pt = _box(bx[0]).get_center()
func _mir(r: Rect2) -> Rect2:
	return Rect2(-(r.position.x + r.size.x), r.position.y, r.size.x, r.size.y) if mirrored else r
func _box(b: Dictionary) -> Rect2:
	return _mir(Rect2(float(b.x), float(b.y), float(b.w), float(b.h)))
func _place() -> void:
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
	spr.position = Vector2(-o.x, o.y) if mirrored else o   # scale.x = -1 about the left edge: the mirrored frame spans [-(ox + w), -ox]
func drop_point() -> Vector2:   # world
	return position + drop_pt
func hurt_rects() -> Array:   # world rects of the static hit rect list
	var out := []
	for r in rects:
		out.append(Rect2(position + (r as Rect2).position, (r as Rect2).size))
	return out
func hurt_rect() -> Rect2:   # the union of the list (single-rect consumers)
	if rects.is_empty():
		return Rect2(position + box.position, box.size)
	var l := hurt_rects()
	var r: Rect2 = l[0]
	for i in range(1, l.size()):
		r = r.merge(l[i])
	return r
func net_vars_applied() -> void:   # gimmick state resync (StageObjects.gimmick_vars_apply): the breakables group follows `broken`
	if broken:
		remove_from_group("breakables")
	else:
		add_to_group("breakables")
func _draw() -> void:
	if spr == null and still == null and not broken:
		draw_rect(box, Color(1, 0.7, 0.2, 0.7), false, 1.0)
# Puff 0x82382900(duration, radius, pos, -, count): burst emitter {pos, radius, duration, count}, objects = p_com00 effect 0x8222d4d0 with type rand % 6 = anims 0..5
# (ani_fire00..05). Break without pieces: (0.2, 6, drop point, 3); the piece callback 0x82382d98: (0.1, 1, piece position, 1).
static func puff(parent: Node, at: Vector2, dur: float, radius: float, n: int) -> void:
	FxBurst.start(parent, at, radius, dur, n, func(p: Vector2): FxSprite.front(FxSprite.spark(parent, randi() % 6, p)))   # layer 5
# Breakable interface for player attacks. Break (state 2 of 0x82381638): SE by b7, then pieces of frame b3 (b3 >= 0) or the puff (b3 < 0).
# `burst`: the hit's push vector (the 0x20f packet carries it online); ~0 -> the vector between the two boxes' centres (candle - attacker: query 0x823c5098 rec[0] = found attacker region, rec[1] = the candle's rect; CONFIRMED 2026-12-06).
func take_hit(power: float, by: Node2D = null, burst := Vector2.ZERO) -> bool:
	if broken:
		return false
	broken = true
	breaker = by
	visible = false
	remove_from_group("breakables")
	SePlayer.play(BREAK_SE[int(entry[7]) & 3], global_position)
	broke.emit(self)
	var pw := maxf(float(get_meta("attack_speed", 0.0)), 0.0)   # +0x168 = the attacking object's knock value (its +0x18), not the damage; another console's hit = 0
	var parent := get_parent()
	if parent == null:
		return true
	var b3 := sb(int(entry[3]))
	if b3 < 0:
		puff(parent, drop_point(), 0.2, 6.0, 3)
		return true
	var dir_v := burst if burst != Vector2.ZERO else GimmickCell.noted_push(self, drop_point()).normalized()   # 0x82378fa0 normalizes it
	if absf(dir_v.x) <= 0.001 and absf(dir_v.y) <= 0.001 and by != null:
		dir_v = (drop_point() - by.global_position).normalized()
	var lo := SPEED_LO if pw <= 0.0 else pw * POWER_LO
	var hi := SPEED_HI if pw <= 0.0 else pw * POWER_HI
	var h: StageHit = parent.get("hit") if "hit" in parent else null
	RockPieces.burst_parts(parent, frames, obj_dir, b3, OpdLoader.make_material(obj_dir), position, dir_v, h, lo, hi, mirrored,
		func(p: Vector2): puff(parent, p, 0.1, 1.0, 1))
	return true
