# firePillar (class 17, vtable 0x821e6270, ctor 0x8238ffc0), docs/gimmicks/firePillar.md. Exe 0.0.2.4, CONFIRMED unless tagged.
# set.dat params: p0 type 0..3 = flame direction up/down/left/right (table 0x821d6c74, else 0), p1 length px (0 = scan for the first
# non-empty 16 px tile, max ~512), p2 mode 0..3 (0 timed on/off, 1 timed on + switch off, 2 switch pulse, 3 follows the switch, else 0),
# p3 starts on, p4 (float) on time s, p5 (float) off/delay s. Defaults: p4 <= 0 -> 1.0 s in mode 0/2, p5 <= 0 -> 1.0 s in mode 0/1.
# States (+0xe4): 0 load, 1 set up, 2 ready, 3 ON, 4 OFF, 5 switching on (after p5), 6 switching off (after p4). Messages 0x20a(byte).
# Flame = particles of 20 px spacing that stream outward at 300 px/s and respawn at the base; the damage zone spans the visible
# particles (lo = 10 px while on, else the trailing particle; hi = leading edge), 28 px wide (0x82390eb0: the 28.0 splat 0x821f9140 halved
# by 0x82583368), attack power 10, flags 0x30101 (bit 0x10000 = percent attack, damage.gd), registered every frame.
# Draw (0x82390850 / placement 0x82390bf0): the base = still frame 0 in layer 5 FRONT; every particle its own instance in layer 3 (ORTHO2D) at depth
# [0x829223f0] = 20000 + i x 65.536, so later particles draw on top (same z, index order): in front of the players, behind shots.
# SE loop 0x114 SE_GM_HIBASIRA_FIRE at the origin while ON, refreshed every 1.0 s, stopped when OFF / freed.
# Length scan 0x8239031c: stops on any non-zero tile type (0x823c31d8), movers ignored.
class_name GimmickFirePillar extends Node2D
const DIR := "res://assets/gimmicks/fire00"
const DIRS := [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
const SPEED := 300.0          # particle speed px/s (0x821d9470)
const SPACING := 20.0         # 0x820f8cdc
const FADE := 64.0            # tip fade length (0x821d6c94)
const HALF_W := 14.0          # 28 px wide box: 0x821f9140 28 splat halved by 0x82583368
const LO_MIN := 10.0          # 0x82103b00
const SE_LOOP := 0x114        # SE_GM_HIBASIRA_FIRE
const LOOP_REFRESH := 1.0
const Z_BASE := DrawOrder.FRONT        # layer 5: the pedestal
const Z_FLAME := DrawOrder.WEAPON + 1  # layer_depth(3, 20000.0): the particles (depth 20000 + i x 65.536 = tree order)
var _loop: AudioStreamPlayer2D = null
var _loop_t := 0.0
var started := false          # stage_start() called: vt+0x50 false (only the SE loop waits for it; states, flame and damage run from the load)
var type := 0
var mode := 0
var length := 0
var d := Vector2(0, -1)
var origin := Vector2.ZERO    # object position + 8 px along the direction (+0xfc/+0x100)
var init_on := true           # +0x118
var on := true                # +0x119
var want := true              # +0x15c
var t_on := 0.0               # +0x110
var t_off := 0.0              # +0x114
var state := 0
var timer := 0.0
var segs: Array = []
var atk := 10.0
var flags := 0x30101
var player_rehit := 0.5   # 0x823c4c40 float 0.5 = the victim's re-hit time (COMBAT.md; PlayerDamage re-hit list)
var harmful := true
var dead := false
var hit: StageHit = null
var frames: SpriteFrames = null
var mat: ShaderMaterial = null
var base_spr: AnimatedSprite2D = null
var _rng := RandomNumberGenerator.new()   # one generator for respawns (was a new randomized one per call)
var _base := Vector2.ZERO     # origin - position, set in build()
var _perp := Vector2.ZERO
var _rot := 0.0
var lo := 0.0                 # +0x128
var hi := -1.0                # +0x124

class Seg:
	var pos := 0.0
	var anim := 0
	var flip := false
	var jit := 0
	var alpha := 1.0
	var sc := 1.0
	var vis := false
	var spr: AnimatedSprite2D = null
	var set_vis := false   # last values written to the sprite (writes are skipped when unchanged)
	var set_alpha := -1.0
	var set_sc := -1.0
	var set_flip := false

static func add_to(so: Node, o: Dictionary) -> GimmickFirePillar:
	var p: Array = o.params
	var g := GimmickFirePillar.new()
	g.position = Vector2(int(o.x), int(o.y))
	g.type = int(p[0]) if int(p[0]) >= 0 and int(p[0]) < 4 else 0
	g.mode = int(p[2]) if int(p[2]) >= 0 and int(p[2]) < 4 else 0
	g.d = DIRS[g.type]
	g.length = int(p[1])
	g.init_on = int(p[3]) != 0
	g.on = g.init_on
	g.want = g.init_on
	var a := GimmickPendulum._f32(p[4])
	var b := GimmickPendulum._f32(p[5])
	if a > 0.0:
		g.t_on = a
	elif g.mode == 0 or g.mode == 2:
		g.t_on = 1.0
	if b > 0.0:
		g.t_off = b
	elif g.mode == 0 or g.mode == 1:
		g.t_off = 1.0
	g.hit = so.hit
	g.origin = g.position + g.d * 8.0
	so.add_child(g)
	so.bones.append(g)
	g.setup_length()
	g.build()
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)   # the particle update plays the SE loop only while vt+0x50 is false
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50
	started = true

# 0x8239031c: first tile with a non-zero type along the direction, counted from the tile boundary; stays 0 -> 16.
func setup_length() -> void:
	if length == 0:
		var x := int(origin.x)
		var y := int(origin.y)
		var r := 0
		match type:
			0: r = y % 16
			1: r = 16 - y % 16
			2: r = x % 16
			3: r = 16 - x % 16
		if r < 0x200:
			var px := x
			var py := y
			while true:
				px += int(d.x) * 16
				py += int(d.y) * 16
				if hit != null and (hit.tile_px(px, py) & 0xff) != 0:   # any type (one-way, water, slope too)
					break
				r += 16
				if r >= 0x200:
					break
		length = r if r != 0 else 16

func build() -> void:
	_rng.randomize()
	_base = origin - position
	_perp = Vector2(-d.y, d.x)
	_rot = d.angle() + PI / 2.0
	if FileAccess.file_exists(DIR + "/object.json"):
		frames = OpdLoader.load_object(DIR)
		mat = OpdLoader.make_material(DIR)
		base_spr = _make_sprite(4)   # a004 = the one-frame OPD anim (frame 0, 32x16 pedestal), INFERRED draw
		base_spr.position = Vector2.ZERO
		base_spr.rotation = d.angle() + PI / 2.0
		base_spr.z_index = Z_BASE
		base_spr.z_as_relative = false   # an absolute layer (the host's own z is not added)
	mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD) if mat != null else null   # the flames 0x82390bf0: sprite +0x8c = 1; the pedestal keeps the normal blend
	_make_segments()   # states 0/1 (0x82390ae0, 0x82390bf0) are folded in; the 3-frame start is kept by `state`

func _make_sprite(anim: int) -> AnimatedSprite2D:
	var s := StepSprite.new()
	s.sprite_frames = frames
	s.material = mat
	s.centered = false
	var n := "a%03d" % anim
	if frames.has_animation(n):
		var off: Vector2 = frames.get_meta("offsets")[n][0]
		s.offset = off
		s.play(n)
	add_child(s)
	return s

func _make_segments() -> void:
	var n := int((length + 19) / 20)
	for i in n:
		var s := Seg.new()
		s.pos = i * SPACING
		_respawn(s, s.pos, _rng)
		segs.append(s)
		if frames != null:
			s.spr = _make_sprite(s.anim)
			s.spr.sprite_frames = frames
			s.spr.visible = false
			s.spr.z_index = Z_FLAME   # children in index order = depth + i x 65.536
			s.spr.z_as_relative = false   # an absolute layer (the host's own z is not added)
			s.spr.set_meta("seg", s)
			_apply(s)
		s.vis = false
		if on and s.pos < float(length):
			s.vis = true

# 0x82390da0: new anim 0..3, flip, jitter -2..3 (INFERRED: upper bounds exclusive), alpha/scale ramps.
func _respawn(s: Seg, pos: float, rng: RandomNumberGenerator) -> void:
	s.pos = pos
	s.anim = rng.randi_range(0, 3)
	s.flip = rng.randi() % 2 == 1
	s.jit = rng.randi_range(-2, 2)
	s.vis = false
	_ramps(s)
	if s.spr != null:
		s.spr.play("a%03d" % s.anim)

func _ramps(s: Seg) -> void:
	var tail := float(length) - FADE
	if s.pos >= tail:
		var t := (s.pos - tail) / FADE
		s.alpha = 1.0 - t
		s.sc = 1.0 - 0.9 * t
	elif s.pos < 25.6:
		s.alpha = s.pos / 25.6 * 0.8 + 0.2
		s.sc = 1.0
	else:
		s.alpha = 1.0
		s.sc = 1.0

func _apply(s: Seg) -> void:
	if s.spr == null:
		return
	if s.vis != s.set_vis:
		s.set_vis = s.vis
		s.spr.visible = s.vis
	s.spr.position = _base + d * s.pos + _perp * float(s.jit)
	if s.spr.rotation != _rot:
		s.spr.rotation = _rot
	if s.sc != s.set_sc:
		s.set_sc = s.sc
		s.spr.scale = Vector2(s.sc, s.sc)
	if s.flip != s.set_flip:
		s.set_flip = s.flip
		s.spr.flip_h = s.flip
	if s.alpha != s.set_alpha:
		s.set_alpha = s.alpha
		s.spr.modulate.a = clampf(s.alpha, 0.0, 1.0)

# 0x82390a28: 0x20a(byte). Mode 0 ignores it; v = (byte != start state).
func message(pressed: bool) -> void:
	if mode == 0:
		return
	var v := pressed != init_on
	match mode:
		1:
			if not v:
				want = false
		2:
			if v:
				want = true
		3:
			want = v

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:
	match state:
		0:
			state = 1
		1:
			state = 2
		2:
			if started:   # 0x82390790: the clock waits for vt+0x50 false (stage started)
				timer = 0.0
				state = 3 if on else 4
		3:
			timer += dt
			match mode:
				0, 2:
					if timer >= t_on:
						on = false
						timer = fmod(timer, t_on) if mode == 0 else 0.0
						state = 4
				1:
					if want != on:
						on = false; state = 4; timer = 0.0
				3:
					if want != on:
						state = 6; timer = 0.0
		4:
			timer += dt
			match mode:
				0, 1:
					if timer >= t_off:
						on = true
						timer = fmod(timer, t_off) if mode == 0 else 0.0
						state = 3
				2:
					if want != on:
						on = true; state = 3; timer = 0.0
				3:
					if want != on:
						state = 5; timer = 0.0
		5:
			timer += dt
			if timer >= t_off:
				on = true; state = 3; timer = 0.0
		6:
			timer += dt
			if timer >= t_on:
				on = false; state = 4; timer = 0.0
	if state >= 2:
		_move_segments(dt)
	_loop_step(dt)

# SE loop 0x114 while ON (and ready), refreshed every 1.0 s; stopped when OFF.
func _loop_step(dt: float) -> void:
	if on and state >= 3 and started:   # 0x82391448: on and vt+0x50 false; vt+0x50 true stops it
		_loop_t -= dt
		if _loop_t <= 0.0:
			_loop_t = LOOP_REFRESH
			if _loop == null or not is_instance_valid(_loop) or not _loop.playing:
				_loop = SePlayer.play_loop(SE_LOOP, origin)
	else:
		_loop_t = 0.0
		if _loop != null:
			SePlayer.stop(_loop)
			_loop = null

func _exit_tree() -> void:
	if _loop != null:
		SePlayer.stop(_loop)
		_loop = null

# 0x82391448
func _move_segments(dt: float) -> void:
	var rng := _rng
	var mx := -1.0
	var mn := 99999.0
	for s in segs:
		s.pos += dt * SPEED
		if s.pos >= float(length):
			_respawn(s, s.pos - float(length), rng)
			if on:
				s.vis = true
		else:
			_ramps(s)
		if s.vis:
			mx = maxf(mx, s.pos + s.sc * FADE)
			mn = minf(mn, s.pos)
		_apply(s)
	hi = minf(mx, float(length)) if mx > float(length) else mx
	lo = 0.0 if on else mn
	if lo < LO_MIN:
		lo = LO_MIN

func hit_rects() -> Array:
	if state < 3 or not (lo < hi):
		return []
	var a := origin + d * lo
	var b := origin + d * hi
	var perp := Vector2(-d.y, d.x) * HALF_W
	var r := Rect2(a - perp, Vector2.ZERO).expand(a + perp).expand(b - perp).expand(b + perp)
	return [r]
