## The objects a glyph cast pushes (SHANOA.md 3a): queue entry type 6 -> factory `Function_82487EF8` case 3 (`0x824893a8`, ids 0..3 = glyphset rows Ignis, Grando, Fulgur,
## Nitesco; damage category 3 = the 62-byte glyph table). Cast point = the caster body centre (0x82448730). CONFIRMED from the decompile unless tagged; INFERRED: the trail sign
## of Ignis, the Nitesco hand offset, the jitter of Fulgur's bolt, all particles / shards left out, sprite rotation details.
## - Ignis (`0x82534c58` -> setup `0x82535308`, three `ram00` fireballs `0x824dd590`): a fan at -45 / 0 / +45 deg from (30 dir, -10) off the body centre, speed 400 px/s falling at
##   900 px/s^2, waits 0.2 s at the muzzle, 0.2 s at full alpha then fades at 500 /s, boxes (15 x 12) only while the fade counter <= 127.5, first hit or wall -> fade out, sound 0x162 (index 1).
## - Grando (`0x824d3e10`, `ram02`): one ice lance, grows 0.567 s (anim "O"), then flies horizontally 60 px/s +5 px/s per frame up to 400, box 53 x 16, first hit or wall ends it.
## - Fulgur (`0x824fe520`, `ram04`): a jagged bolt from the cast point to the nearest enemy within 256 px (else straight to a wall or 472 px), appears after 0.1 s, damages ~0.16 s
##   (boxes along the polyline), pierces (no after-hit response).
## - Nitesco (`0x8250c130`, `ram0b`): a beam that follows the caster for 1 s (+ fade), length 60 + 7.5 x type, box growing from 0 to 16 px high, pierces, re-hit 0.5 s.
class_name ShanoaGlyphShot extends Node2D

const DIR := "res://assets/fx/skill/ram/"
const IGNIS := 2061
const GRANDO := 2062
const FULGUR := 2063
const NITESCO := 2064
const NITESCO_OFFSET := Vector2(33.0, -15.0)   # NI-O1
const OFFSET := Vector2(30.0, -10.0)    # cast point off the body centre (x by facing): 0x821bfa84 x dir, 0x821f8a60
const ID0 := 2061

# Ignis (0x824dd928)
const IGNIS_ANGLES := [-45.0, 0.0, 45.0]   # 8248d... loop r29 = -45, 0, 45 (0x2d step)
const IGNIS_SPEED := 400.0                 # 0x821eb7e0
const IGNIS_DECEL := 900.0                 # 0x821bd808
const IGNIS_WAIT := 0.2                    # 0x82103d38 (state 1)
const IGNIS_SHOW := 0.03                   # 0x821beebc: the fireball sprites appear
const IGNIS_FADE_AT := 0.2                 # state 2 time after which the fade counter runs
const IGNIS_FADE_RATE := 500.0             # 0x821cbb08
const IGNIS_BOX_UNTIL := 127.5             # 0x821ec750
const IGNIS_TRAIL := 7.0                   # 0x821d87bc, grows at 24 /s (0x821cba90)
const IGNIS_BOX := Rect2(-9, -6, 15, 12)   # ram00 frames 0..3 box
# Grando (0x824d4418)
const GRANDO_FIRE_AT := 0.5                # 0x82103838, and the 34 tick anim "O" must have ended
const GRANDO_ANIM_TICKS := 34.0
const GRANDO_V0 := 60.0                    # 0x821c3000
const GRANDO_V_MAX := 400.0                # 0x821eb7e0
const GRANDO_ACCEL := 5.0                  # 0x821d8700, added per update (no dt)
const GRANDO_LIFE := 10.0                  # 0x82103b00
const GRANDO_BOX := Rect2(0, -9, 53, 16)   # ram02 frame 0
const GRANDO_MIST_AT := 0.2                # 0x82103d38: the growing lance gives off mist from here on
# Fulgur (0x824fe9c0 / 0x824fffa0)
const FULGUR_WAIT := 0.1                   # 0x821037d8
const FULGUR_RANGE := 256.0                # 0x100 of 0x82533fa0
const FULGUR_SCAN := 500                   # 0x821cbb08
const FULGUR_SCAN_BACK := 28
const FULGUR_ALPHA_RATE := 800.0           # 0x821d64c4
const FULGUR_SEG := 35.0                   # 1 / 0x821dfe24
const FULGUR_STEP := 16.0                  # 1 / 0x821d6564
const FULGUR_BOW := 40.0                   # FU-V1: the push of vertices m .. n - 2 toward a target (0x821d8f34)
const FULGUR_SEG_W := 28.0                 # FU-S1: segment sprite x scale = length / 28
const FULGUR_SECOND := Color8(0x33, 0x33, 0xff)
# Nitesco (0x8250c730 / 0x8250daa0)
const NITESCO_BASE := 60.0                 # 0x821c3000
const NITESCO_PER_TYPE := 7.5              # 0x821c7f00
const NITESCO_W := 128.0                   # beam frame 1 width
const NITESCO_HOLD := 1.0                  # 0x82102fdc
const NITESCO_ALPHA_RATE := 800.0
const NITESCO_BOX_ALPHA := 0.2             # 51 / 255 (0x821dfc44)
const NITESCO_HALF_H := 8.0                # 0x821c0328
const NITESCO_BACK := 18.0                 # NI-W1: the wall scan starts 18 px behind the origin (0x821035d8)
const NITESCO_THIRD := 128.0 / 3.0         # W / 3 = 42.67

var id := IGNIS
var kind := 0
var dir := 1
var power := 0.0
var dead := false
var age := 0.0
var count := 1
var index := 0
var typ := 0                                # level byte = level - 1 (Nitesco length)
var is_solid := Callable()
var follow := Callable()                    # () -> caster body centre
var targets_fn := Callable()                # () -> enemy nodes (Fulgur)
var hit: StageHit = null                    # SH-P1-3: room map for the search scope (null / no .hit2 data: no room filter)

var state := 0
var t := 0.0
var speed := 0.0
var vel := Vector2.ZERO
var heading := Vector2.RIGHT                # Ignis direction vector
var fade := 0.0                             # Ignis fade counter [0x188]
var trail := 0.0
var spent := false                          # hit disabled ([0xc0] = 0)
var sf: SpriteFrames
var mat: ShaderMaterial
var body: Node2D                            # sprite holder
var spr: AnimatedSprite2D
var fx: Array = []                          # extra sprites
var pts: Array = []                         # Fulgur main strand: n vertices (world), drifting in state 2
var pts2: Array = []                        # FU-S1 second (blue) strand: n vertices (world)
var drift: Array = []                       # FU-V1 per vertex {dir, speed, brake}, shared by both strands
var segs: Array = []                        # FU-S1 {spr, strand, i}: one ram04 sprite per segment of both strands
var orb: AnimatedSprite2D                   # FU-O1 part 0 (anim 0 `j`, then anim 2)
var orb2: AnimatedSprite2D                  # FU-O1 part 1 (anim 1 `pp`)
var impact: AnimatedSprite2D                # FU-O1 part 2 (anim 4 at the end point)
var aimed := false                          # the bolt was aimed at an enemy
var target_pt := Vector2.ZERO
var alpha := 255.0
var ramp := 0.0                             # Nitesco [0x4ac]
var reach := 0.0                            # Nitesco [0x4a8]
## Charlotte Piercing Beam = the same object, variant 2 (piercing-beam.md "Exe read", PB-1..PB-4): her own offset, no use counter; PB-2 origin ease, PB-3 cut, PB-4 draw.
var origin_offset := NITESCO_OFFSET         # (33 d, -15) Nitesco / (30 d, -5) Charlotte
var feet_mode := Callable()                 # PB-2 / PB-2b: () -> true while the caster is in DLL state 7 / 8 / 0xa / 0x13 / 0x18 / 0x1b (Player.beam_feet_state)
var feet_point := Callable()                # PB-2: () -> (body-box centre x, feet y)
var _easing := false
var block_t := 0.0                          # PB-3: no wall scan for 0.1 s after a blocking contact
var block_len := -1.0                       # PB-3 beam end distance (px) set by the contact
var streaks: Array = []                     # PB-4: {spr, x, a, out}
var _streak_t := 0.0
var _streak_n := 0
var _sparkle_t := 0.0
var sparkle_count := 0
var body_node: Node2D = null                # PB-5: draws the three body quads
var flashes: Array = []                     # PB-6: {spr, angle, t, state} x 3 (started 0.05 s apart, 3 per cast)
var _flash_t := 0.0
var _flash_n := 0
var reach_to := 0.0
var wall := -1.0                            # NI-W1: first scanned wall i (counted from 18 px behind the origin), -1 = none
var scan_signed := 0.0                      # exe +0x45c: signed distance (i x dir) of the scanned wall / contact cut
var squeeze := 1.0                          # NI-K1: exe +0x4b8, the start-cap factor k
var unblocked := true
var _frames_n := 0
var _sound := false
var _impact_done := false
var _spark_tick := -1                       # IG-S1: last 60 Hz tick of state 2 that spawned sparks
# Grando GR-S1 (six shards of the shatter, 0x824d4418 state 3)
const SHARD_COUNT := 6
const TIP_FRAME := 17                      # GR-T1: the tip glow = the six chunks of ram02 frame 17 (frames/017_pK.png)
const TIP_ANGLES := [-15.0, -50.0, -60.0, 30.0, 20.0, -10.0]   # degrees, y down (0x821e0060..0x821e0088)
const TIP_STEP := 4.5                      # px per 60 Hz update (5 - 0.5, no dt)
const SHARD_FRAME := 1                     # GR-S2: the pieces are the six OPD chunks of ram02 frame 1 (frames/001_pK.png, opd2godot --part-pngs)
const SHARD_BURST_ANIM := 2                # ram02 anim 2 `jU` (frames 33..41, 29 t): the landing burst
const SHARD_BURST_MIN := 10                # settle counter > 10 before the burst part is hidden (0x82103b00)
const SHARD_LIFE := 3.0                    # 0x821be748: removed 3 s after the shatter
const SHARD_FACTOR_DECAY := 1.2            # 0x821e0090, while the factor > 0.1 (0x821037d8)
const SHARD_FALL := 300.0                  # 0x821d9470
var shards: Array = []                     # {spr, pos, vel, off, factor, spin, fall, timer, landed, settled, count, burst}
var shatter_speed := 0.0
# Grando GR-C1 / GR-P1
const CRYSTAL_SLOTS := 20
var tip_chunks: Array = []                  # GR-T1 {spr, pos, dir}
var crystals: Array = []                    # {spr, frame, vel(a, b, s), age, fade, on}
var _crystal_counter := 0
var _crystal_acc := 0.0
var _mist_acc := 0.0                       # updates owed to the mist (one puff each)
var glow_c := 1                             # GR-P1 ping-pong 1..14
var glow_dir := 1
var glow_mat: ShaderMaterial = null         # the crystals' own material (they keep glowing after the lance ends)

## PB-2b: bind the origin's feet mode to the caster (Player.beam_feet_state / beam_feet_point).
func bind_feet(p: Node) -> void:
	if p != null and p.has_method("beam_feet_state") and p.has_method("beam_feet_point"):
		feet_mode = Callable(p, "beam_feet_state")
		feet_point = Callable(p, "beam_feet_point")

## Ignis spawns three objects (i = 0..2), the others one.
static func object_count(glyph_id: int) -> int:
	return 3 if glyph_id == IGNIS else 1

func setup_glyph(glyph_id: int, facing: int, dmg: float, at: Vector2, n := 1, i := 0, type := 0) -> void:
	id = glyph_id
	kind = clampi(glyph_id - ID0, 0, 3)
	dir = -1 if facing < 0 else 1
	power = dmg
	count = n
	index = i
	typ = type
	z_index = [DrawOrder.FRONT, DrawOrder.EFFECT_ORTHO, DrawOrder.FRONT, DrawOrder.FRONT][kind]   # Ignis 0x824dd7d8, Fulgur 0x824fe740 and Nitesco 0x8250c570 layer 5, Grando 0x824d42b8 depth 25000
	position = at + (origin_offset if kind == 3 else OFFSET) * Vector2(dir, 1.0)   # NI-O1: Nitesco body centre + (33 dir, -15)
	if kind == 0:
		var a := deg_to_rad(float(IGNIS_ANGLES[clampi(i, 0, 2)]))
		heading = Vector2(cos(a) * dir, sin(a))
		speed = IGNIS_SPEED
	elif kind == 1:
		speed = GRANDO_V0

func _ready() -> void:
	var path: String = _dir()
	sf = OpdLoader.load_object(path)
	mat = OpdLoader.make_material(path, OpdLoader.BLEND_ADD)   # every part of all four glyphs: Ignis 0x824dd7d8, Grando 0x824d42b8, Fulgur 0x824fe740, Nitesco
	body = Node2D.new()
	add_child(body)
	match kind:
		0:
			body.rotation = deg_to_rad(float(IGNIS_ANGLES[clampi(index, 0, 2)])) * dir
			body.scale.x = float(dir)
			for k in 3:
				var s := _anim_sprite("a000")   # anim 0: the fireball (frames 0..3, box on each)
				s.visible = false
				s.position = Vector2(-24.0, -8.0)
				body.add_child(s)
				fx.append(s)
			sf.set_animation_loop("a001", false)
			spr = _anim_sprite("a001")   # the muzzle puff (anim 1: frames 4..11)
			add_child(spr)
		1:
			spr = _anim_sprite("a000")   # "O" growth
			add_child(spr)
			SpriteFlip.place(spr, sf.get_meta("offsets")["a000"][0], dir < 0)
			var lance := _frame_sprite(0)
			lance.visible = false
			add_child(lance)
			fx.append(lance)
			var shat := _frame_sprite(1)
			shat.visible = false
			add_child(shat)
			fx.append(shat)
			shat.material = OpdLoader.make_material(_dir(), OpdLoader.BLEND_ADD)   # the burst frame keeps palette row 0
			glow_mat = OpdLoader.make_material(_dir(), OpdLoader.BLEND_ADD)
			for s: Sprite2D in fx:
				s.flip_h = dir < 0
				s.position.x = SpriteFlip.mirror_x(s.position.x, s.texture.get_width(), dir < 0)
		2:
			for an in ["a000", "a001", "a002", "a004"]:
				sf.set_animation_loop(an, false)
			spr = _anim_sprite("a000")   # FU-O1 part 0: the orb at the cast point (plays from its first frame when first shown)
			orb = spr
			orb2 = _anim_sprite("a001")
			impact = _anim_sprite("a004")
			for a in [spr, orb2, impact]:
				(a as AnimatedSprite2D).stop()
				(a as AnimatedSprite2D).visible = false
				add_child(a)
			_build_bolt()
		3:
			var beam := _frame_sprite(1)
			mat = OpdLoader.make_material(_dir(), OpdLoader.BLEND_ADD)   # PB-4: every part of the beam is additive (sprite +0x8c = 1)
			beam.material = mat
			add_child(beam)
			fx.append(beam)
			beam.visible = false   # the texture holder: the body is drawn by BeamBody (PB-5 thirds)
			body_node = BeamBody.new()
			body_node.shot = self
			body_node.material = mat
			body_node.visible = false
			add_child(body_node)

func _anim_sprite(an: String) -> AnimatedSprite2D:
	var s := StepSprite.new()
	s.sprite_frames = sf
	s.material = mat
	s.centered = false
	s.animation = an
	s.play()
	return s

func _frame_sprite(frame: int) -> Sprite2D:
	var f: Dictionary = (sf.get_meta("frames") as Array)[frame]
	var s := Sprite2D.new()
	s.texture = OpdLoader.held("%s/frames/%03d.png" % [_dir(), frame])
	s.material = mat
	s.centered = false
	s.position = Vector2(float(f.ox), float(f.oy))
	return s

func _dir() -> String:
	return DIR + ["ram00", "ram02", "ram04", "ram0b"][kind]

# --- shared -------------------------------------------------------------------------------------------------------

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func hit_rects() -> Array:
	if dead or spent:
		return []
	match kind:
		0:
			return _ignis_boxes()
		1:
			return _grando_boxes()
		2:
			return _fulgur_boxes()
	return _nitesco_boxes()

## Ignis and Grando end on a hit. Fulgur and Nitesco pierce ordinary enemies.
func on_hit(_e: Node2D) -> void:
	if kind == 3:
		block_at(_e)
	if (kind == 0 or kind == 1) and state == 2:
		_burst()

## Guards cut the beam at the touched region. Other glyphs keep their enemy response.
func _on_solid() -> void:
	if kind != 3:
		on_hit(null)
	elif state == 1 and has_meta("guard_shape"):
		_cut_beam(HitCheck.contact_point(_nitesco_boxes()[0], get_meta("guard_shape")).x)

func _burst() -> void:   # state 3: hit disabled, speed 0, fade
	spent = true
	state = 3
	t = 0.0
	vel = Vector2.ZERO
	if kind == 1:
		Player.attack_se(self, 0x43, position)
		for s: Sprite2D in fx:
			s.visible = false
		shatter_speed = speed   # GR-S2: frame 1 is drawn only as its six chunks (one per shard), the whole-frame draw is skipped
		_spawn_shards()

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	age += dt
	match kind:
		0:
			_ignis_step(dt)
		1:
			_grando_step(dt)
		2:
			_fulgur_step(dt)
		3:
			_nitesco_step(dt)
	queue_redraw()

func _end() -> void:
	dead = true
	queue_free()

# --- Ignis ------------------------------------------------------------------------------------------------------

func _ignis_boxes() -> Array:
	if state != 2 or fade > IGNIS_BOX_UNTIL:
		return []
	var out := []
	for k in 3:
		if not (fx[k] as CanvasItem).visible:
			continue
		var c := position - heading * (trail * float(k))   # child 1 / 2 trail behind (0x824dddb8..0x824ddeec: -heading x trail, x 2)
		out.append(SpriteFlip.box({"x": IGNIS_BOX.position.x, "y": IGNIS_BOX.position.y, "w": IGNIS_BOX.size.x, "h": IGNIS_BOX.size.y}, c, dir < 0))
	return out

## IG-S1: in state 2, one spark on every third 60 Hz tick while the fade counter is under 76.5 (0x821ec7..): p_com00 0xb0 + rand(0, 1), sideways rand(-10, 10), opposite to the flight.
func _ignis_sparks() -> void:
	var tick := int(t * 60.0)
	if tick == _spark_tick or tick % 3 != 0 or fade >= 76.5 or get_parent() == null:
		return
	_spark_tick = tick
	var d := (-heading).normalized()
	var sp := ShanoaSpark.make(0xb0 + randi_range(0, 1), position + Vector2(-d.y, d.x) * randf_range(-10.0, 10.0), d.angle() + randf_range(-0.7, 0.7), randf_range(50.0, 100.0), randf_range(600.0, 1000.0))
	if sp != null:
		get_parent().add_child(sp)

func _ignis_step(dt: float) -> void:
	match state:
		0:
			if index == 1:
				Player.attack_se(self, 0x162, position)   # [0x194] == 1: the middle fireball
			state = 1
			t = 0.0
		1:
			t += dt
			if t > IGNIS_WAIT:
				state = 2
				t = 0.0
		2, 3:
			if state == 2:
				vel = heading * speed   # stored before the brake (0x824ddbe8..0x824ddcbc): 92 px in all
				speed = speed - IGNIS_DECEL * dt if speed > 0.0 else 0.0
				position += vel * dt
				if t > IGNIS_SHOW:
					for s: CanvasItem in fx:
						s.visible = true
				_ignis_sparks()
				if trail < IGNIS_TRAIL:
					trail = minf(trail + 24.0 * dt, IGNIS_TRAIL)
				if t > IGNIS_FADE_AT:
					fade += IGNIS_FADE_RATE * dt
				if ShotTileHit.touch(is_solid, position + heading.normalized() * 10.0, false) != 0:   # 0x824de280 (types 1 and 8 pass), IG-P1: the tile probe is 10 px ahead of the head
					_burst()
			else:
				fade += 1000.0 * dt
			t += dt
			for k in 3:
				var s: AnimatedSprite2D = fx[k]
				s.position = Vector2(-24.0 - trail * float(k), -8.0)
				var a := (255.0 if k == 0 else 153.0) - fade
				s.modulate.a = clampf(a / 255.0, 0.0, 1.0)
				if a < 0.0:
					s.visible = false
			if fade > 255.0:
				_end()
	if not spr.is_playing():
		spr.visible = false
	SpriteFlip.place(spr, sf.get_meta("offsets")["a001"][spr.frame], dir < 0)

# --- Grando -----------------------------------------------------------------------------------------------------

func _grando_boxes() -> Array:
	if state != 2:
		return []
	return [SpriteFlip.box({"x": GRANDO_BOX.position.x, "y": GRANDO_BOX.position.y, "w": GRANDO_BOX.size.x, "h": GRANDO_BOX.size.y}, position, dir < 0)]

## 0x824d5a30: one puff of cold mist per update, ahead of the lance's point (further with its speed) and the closer the more scattered in height.
func _mist_step(dt: float) -> void:
	_mist_acc += dt * 60.0
	while _mist_acc >= 0.999:
		_mist_acc -= 1.0
		var d := absf(0.05 * vel.x + randf_range(20.0, 40.0))
		var at := position + Vector2(d * dir, randf_range(-250.0, 250.0) / maxf(d, 0.001) - 2.0)
		FxSprite.smoke(get_parent(), at, randf_range(0.5, 1.0), 0.2, 1.0, randf_range(0.0, 6.0), 0x26, Color.WHITE, 5)

func _grando_step(dt: float) -> void:
	_glow_step(dt)
	match state:
		0:
			Player.attack_se(self, 0x45, position)
			state = 1
			t = 0.0
		1:
			t += dt
			spr.frame = clampi(spr.frame, 0, spr.sprite_frames.get_frame_count("a000") - 1)
			SpriteFlip.place(spr, sf.get_meta("offsets")["a000"][spr.frame], dir < 0)
			if t > GRANDO_FIRE_AT and t * 60.0 >= GRANDO_ANIM_TICKS:
				state = 2
				t = 0.0
				spr.visible = false
				(fx[0] as Sprite2D).visible = true
				_spawn_tip()
				Player.attack_se(self, 0x50, position)
			elif t > GRANDO_MIST_AT:
				_mist_step(dt)
		2:
			t += dt
			vel = Vector2(float(dir) * speed, 0.0)   # stored before the speed grows (0x824d470c)
			speed = minf(speed + GRANDO_ACCEL * dt * 60.0, GRANDO_V_MAX)
			position += vel * dt
			_mist_step(dt)
			var tip := position + Vector2(45.0 * float(dir), 0.0)   # tile probe +0x34 = unit(v) x 45 (0x824d4848)
			var tile := ShotTileHit.touch(is_solid, tip)
			if tile != 0:
				ShotTileHit.once(self, tip)
			if tile != 0 and tile != 1 and tile != 8:   # 0x824d5d00
				_burst()
			elif t > GRANDO_LIFE:
				_end()
		3:
			t += dt
			(fx[1] as Sprite2D).modulate.a = clampf(1.0 - t * 4.0, 0.0, 1.0)
			_shards_step(dt)
			if t >= SHARD_LIFE:
				_end()

## GR-S1 spawn (0x824d4418 state 3, first update): six records at the lance position; velocity = (lance unit direction + rand(-0.5, 0.5) per axis), spin rand(-0.4, 0.4) rad per
## update, speed factor = the lance's speed. GR-S2 (pass 3): shard k draws chunk k of ram02 frame 1 (frames/001_pK.png) centred on its shard point, turned by its angle, mirrored with the
## lance; the piece offset (chunk centre - pivot, x negated when mirrored, 0x823d5918) is used by the floor probe only.
func _spawn_shards() -> void:
	var fr: Dictionary = (sf.get_meta("frames") as Array)[SHARD_FRAME]
	var chunks: Array = fr.get("parts", [])
	for k in mini(SHARD_COUNT, chunks.size()):
		var c: Array = chunks[k]   # [x, y, w, h] inside the frame png, the png at (ox, oy)
		var s := Sprite2D.new()
		var path := "%s/frames/%03d_p%d.png" % [_dir(), SHARD_FRAME, k]
		if ResourceLoader.exists(path):
			s.texture = load(path)
		s.material = mat
		s.centered = true
		s.top_level = true
		s.flip_h = dir < 0
		add_child(s)
		var cx := float(fr.ox) + float(c[0]) + float(c[2]) * 0.5 - float(fr.get("px", 0))
		var cy := float(fr.oy) + float(c[1]) + float(c[3]) * 0.5 - float(fr.get("py", 0))
		var off := Vector2(cx * float(dir), cy)
		var rec := {"spr": s, "pos": global_position, "vel": Vector2(float(dir) + randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)),
			"off": off, "size": Vector2(float(c[2]), float(c[3])), "factor": shatter_speed, "spin": randf_range(-0.4, 0.4), "fall": 0.0, "timer": 0.0,
			"landed": false, "settled": false, "count": 0, "burst": null}
		s.global_position = global_position
		shards.append(rec)

func _shards_step(dt: float) -> void:
	for r in shards:
		if r.settled:
			_shard_burst(r, dt)
			continue
		if r.factor > 0.1:
			r.factor = maxf(r.factor - SHARD_FACTOR_DECAY * dt, 0.0)
		r.fall += SHARD_FALL * dt
		var v: Vector2 = r.vel
		r.pos += Vector2(v.x * r.factor, v.y * r.factor + r.fall) * dt
		var sp: Sprite2D = r.spr
		sp.rotation += r.spin * dt * 60.0   # per update, no dt
		r.timer += float(randi_range(100, 299)) * dt
		sp.global_position = r.pos
		if _solid(r.pos + r.off):   # floor probe 0x823c2d80 at position + piece offset
			r.landed = true
		if r.landed and r.timer < 255.0:
			r.settled = true   # the chunk stays where it lies until the object ends
			r.timer = 255.0

## Settled shard (byte R+0x34): counter +1 per update; at 0 the landing burst (ram02 anim 2 `jU`, hidden until now) is shown at the shard position; once it has ended and the
## counter is > 10 it is hidden.
func _shard_burst(r: Dictionary, _dt: float) -> void:
	if r.count == 0:
		var b := _anim_sprite("a%03d" % SHARD_BURST_ANIM)
		b.top_level = true
		sf.set_animation_loop("a%03d" % SHARD_BURST_ANIM, false)
		add_child(b)
		b.global_position = r.pos
		SpriteFlip.place(b, sf.get_meta("offsets")["a%03d" % SHARD_BURST_ANIM][0], dir < 0)
		b.frame_changed.connect(func() -> void: SpriteFlip.place(b, sf.get_meta("offsets")[b.animation][mini(b.frame, (sf.get_meta("offsets")[b.animation] as Array).size() - 1)], dir < 0))
		b.play("a%03d" % SHARD_BURST_ANIM)
		r.burst = b
	r.count += 1
	var bs: AnimatedSprite2D = r.burst
	if is_instance_valid(bs) and bs.visible and not bs.is_playing() and r.count > SHARD_BURST_MIN:
		bs.visible = false

## GR-T1 (launch, state 1 -> 2): six world-space sprites = the six chunks of ram02 frame 17, each centred on its record point, all starting at the lance position; every 60 Hz update chunk k
## moves by 4.5 x (s cos a_k, sin a_k) (s = the sign of the lance x velocity), palette shift 15 + c like the lance; kept (they fly off screen) until the object ends.
func _spawn_tip() -> void:
	var fr: Dictionary = (sf.get_meta("frames") as Array)[TIP_FRAME]
	var chunks: Array = fr.get("parts", [])
	for k in mini(SHARD_COUNT, chunks.size()):
		var sp := Sprite2D.new()
		var path := "%s/frames/%03d_p%d.png" % [_dir(), TIP_FRAME, k]
		if ResourceLoader.exists(path):
			sp.texture = load(path)
		sp.material = glow_mat
		sp.centered = true
		sp.top_level = true
		sp.flip_h = dir < 0
		sp.z_index = z_index
		add_child(sp)
		sp.global_position = global_position
		tip_chunks.append({"spr": sp, "pos": global_position, "dir": Vector2(float(dir) * cos(deg_to_rad(float(TIP_ANGLES[k]))), sin(deg_to_rad(float(TIP_ANGLES[k]))))})

func _tip_step() -> void:
	for r in tip_chunks:
		r.pos += (r.dir as Vector2) * TIP_STEP
		(r.spr as Sprite2D).global_position = r.pos

## GR-P1 + GR-C1 (60 Hz steps, no dt in the exe): the palette ping-pong and the trail crystals.
func _glow_step(dt: float) -> void:
	_crystal_acc += dt * 60.0 + 0.0001
	while _crystal_acc >= 1.0:
		_crystal_acc -= 1.0
		if glow_c < 2:
			glow_dir = 1
		elif glow_c >= 14:
			glow_dir = -1
		glow_c += glow_dir
		var row := 15 + glow_c
		if state < 3:
			mat.set_shader_parameter("palette_offset", row)   # lance, tip, growth anim
		else:
			mat.set_shader_parameter("palette_offset", 0)
		if glow_mat != null:
			glow_mat.set_shader_parameter("palette_offset", row)
		_crystal_frame()
		_tip_step()

func _crystal_frame() -> void:
	if crystals.is_empty() and get_parent() != null:
		for k in CRYSTAL_SLOTS:
			var fr := 2 + randi_range(0, 4)   # rand(0, 5) (0x824d41d4)
			var cs := _frame_sprite(fr)
			cs.top_level = true
			cs.material = glow_mat
			cs.visible = false
			cs.flip_h = dir < 0
			var fd: Dictionary = (sf.get_meta("frames") as Array)[fr]
			cs.offset = Vector2(float(fd.ox) if dir > 0 else -(float(fd.ox) + float(fd.w)), float(fd.oy))
			cs.position = Vector2.ZERO
			add_child(cs)
			crystals.append({"spr": cs, "a": 0.0, "b": 0.0, "s": 0.0, "age": 0, "fade": 0.0, "on": false})
	if state == 1 or state == 2:
		var k := _crystal_counter / 2
		var c: Dictionary = crystals[k] if k < crystals.size() else {}
		if not c.is_empty() and not c.on:
			var lance_dir := signf(vel.x) if vel.x != 0.0 else 1.0
			var cs: Sprite2D = c.spr
			cs.position = global_position + Vector2(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0))
			c.a = randf_range(0.0, 0.5) * lance_dir
			c.b = randf_range(0.5, 1.0)
			c.s = randf_range(2.0, 3.0)
			cs.rotation = deg_to_rad(float(randi_range(0, 359)))
			c.age = 0
			c.fade = 0.0
			c.on = true
			cs.modulate.a = 204.0 / 255.0
			cs.visible = true
		if _crystal_counter > 40:   # GR-C2: pick slot c / 2 (slot 20 = a no-op), then wrap past 40, then count: period 41
			_crystal_counter = 0
		_crystal_counter += 1
	for c in crystals:
		if not c.on:
			continue
		var cs: Sprite2D = c.spr
		cs.position.x -= c.a * c.s
		cs.position.y += 3.0 - c.b * c.s
		var al: float = (204.0 - c.fade) / 255.0
		c.age += 1
		if c.age > 3:
			c.fade += 8.0
		if al <= 0.0:
			c.on = false
			cs.visible = false
		else:
			cs.modulate.a = al

# --- Fulgur -----------------------------------------------------------------------------------------------------

func _target_ok(e: Node2D) -> bool:
	return e != null and is_instance_valid(e) and not e.removed and e.visible and e.hp > 0.0

func _target_point(e: Node2D) -> Vector2:   # FU-T1: the enemy aim point (+0xf37c / +0xf380)
	return EnemyAimPoint.of(e)

# What the search tests of a candidate: its hurt boxes, none when it cannot be a target (EnemyGlyphShot: a player's body).
func _search_boxes(e: Node2D) -> Array:
	return [] if e.removed or not e.visible else e.hurt_boxes()

func _dying(e: Node2D) -> bool:
	return e.hp <= 0.0

## FU-T1 (0x82533fa0): the search runs circles of radius 16 k px (k = 1 .. 16) around the cast point; the target is the enemy whose hurt box first meets the smallest circle
## (distance from the cast point to the nearest point of the box, in 16 px steps); inside one ring SH-P1-3: own room, its .hit2 list, room 0, then the list order. A dying enemy gives no target.
func _pick_target() -> Node2D:
	if not targets_fn.is_valid():
		return null
	var regions: Array = []
	for e in targets_fn.call():
		if e != null and is_instance_valid(e):
			for hb: Rect2 in _search_boxes(e):
				regions.append([hb, e])
	var c := RingSearch.pick(position, regions, hit)
	var best: Node2D = null if c.is_empty() else c[1]
	if best != null and _dying(best):
		return null
	return best

## FU-V1: n main vertices at i len / n (the last = the end point), interior jitter (FU-J1: perpendicular to the backward segment, side by parity, 4..20 px), with a target the vertices
## m .. n - 2 (m = max(1, int(0.33 n))) pushed 40 px along (backward angle + s pi / 2) (integer-division quirk), a second strand copies each vertex + (+-10, +-10), shared drift records.
func _build_bolt() -> void:
	var e := _pick_target()
	var tp := Vector2.ZERO
	aimed = e != null
	if e != null:
		tp = _target_point(e)
		# a wall on the way ends the bolt there (0x823c29c8 along the line)
		var span := tp - position
		var steps := int(span.length())
		for i in steps:
			var p := position + span * (float(i) / float(maxi(steps, 1)))
			if _solid(p):
				tp = position + span * (float(maxi(i - 1, 0)) / float(maxi(steps, 1)))
				break
	else:
		var x := position.x + float(dir) * float(FULGUR_SCAN - FULGUR_SCAN_BACK)
		for i in FULGUR_SCAN:
			var px := position.x + float(i - FULGUR_SCAN_BACK) * float(dir)
			if _solid(Vector2(px, position.y)):
				x = px - float(dir)
				break
		tp = Vector2(x, position.y)
	target_pt = tp
	var span2 := tp - position
	var n := clampi(int(span2.length() / FULGUR_SEG), 3, 15)
	var ang := span2.angle() if span2.length() > 0.0 else 0.0
	var step := span2.length() / float(n)
	var m := maxi(1, int(float(n) * 0.33))
	var s_sign := float(dir)
	if aimed and tp.y < position.y:
		s_sign = -s_sign
	pts = []
	drift = []
	for i in n:
		var p := position + Vector2.from_angle(ang) * step * float(i)
		if i == n - 1:
			p = tp
		elif i > 0:
			var back: Vector2 = (pts[i - 1] as Vector2) - p
			var ba := back.angle()
			var jit := float(randi_range(-80, 79)) * 0.1 + 12.0
			p += Vector2.from_angle(ba + (PI * 0.5 if i % 2 == 0 else -PI * 0.5)) * jit   # FU-J1
			if aimed and i >= m:
				p += Vector2.from_angle(ba + s_sign * PI * 0.5) * FULGUR_BOW   # FU-V1: the 40 px step
		pts.append(p)
		var sp := float(randi_range(-200, 199)) * 0.1 + 80.0
		drift.append({"dir": Vector2.from_angle(randf_range(0.0, TAU)), "speed": sp, "brake": 4.0 * sp})
	pts2 = []
	for i in n:
		var q: Vector2 = pts[i]
		if i > 0 and i < n - 1:
			q += Vector2(float(randi_range(-100, 99)) * 0.1, float(randi_range(-100, 99)) * 0.1)
		pts2.append(q)
	# FU-S1: one additive ram04 sprite (frame 14 + rand(0, 3)) per segment of both strands, hidden until state 2
	var seg_mat := OpdLoader.make_material(_dir(), OpdLoader.BLEND_ADD)
	var frames: Array = sf.get_meta("frames")
	for strand in 2:
		for i in n - 1:
			var fr := 14 + randi_range(0, 3)
			var fd: Dictionary = frames[fr]
			var sg := Sprite2D.new()
			sg.texture = OpdLoader.held("%s/frames/%03d.png" % [_dir(), fr])
			sg.centered = false
			sg.offset = Vector2(float(fd.ox), float(fd.oy))
			sg.material = seg_mat
			sg.visible = false
			add_child(sg)
			segs.append({"spr": sg, "strand": strand, "i": i})

func _fulgur_boxes() -> Array:
	if state != 2 or alpha <= IGNIS_BOX_UNTIL or pts.size() < 2:
		return []
	var out := []
	for i in pts.size():
		var h := 10.0 if (i == 0 or i == pts.size() - 1) else 5.0
		var p: Vector2 = pts[i]
		out.append(Rect2(p - Vector2(h, h), Vector2(h, h) * 2.0))
		if i < pts.size() - 1:
			var q: Vector2 = pts[i + 1]
			var len := p.distance_to(q)
			var m := maxi(int(len / FULGUR_STEP), 1)
			for k in range(1, m):
				var c := p.lerp(q, float(k) / float(m))
				out.append(Rect2(c - Vector2(5, 5), Vector2(10, 10)))
	return out

func _fulgur_step(dt: float) -> void:
	match state:
		0:
			state = 1
			t = 0.0
		1:
			t += dt
			if t >= FULGUR_WAIT:
				Player.attack_se(self, 0x81, position)
				_show_anim(orb, "a000")   # FU-O1: the orb at the cast point
				state = 2
				t = 0.0
		2:
			t += dt
			alpha -= FULGUR_ALPHA_RATE * dt
			_fulgur_drift(dt)
			_fulgur_parts(dt)
			if alpha <= 0.0:   # FU-E1: 0x824fefd8 leaves at alpha <= 0; its 2 s limit never comes first
				_end()

## FU-O1 / the draw slot of an anim part: it advances only while shown; mirrored (flip) for a left cast except the impact.
func _show_anim(a: AnimatedSprite2D, an: String, flip := true, base := Vector2.ZERO) -> void:
	a.visible = true
	a.play(an)
	_place_anim(a, flip, base)
	var cb := _place_anim.bind(a, flip, base)
	for c in a.frame_changed.get_connections():
		a.frame_changed.disconnect(c.callable)
	a.frame_changed.connect(cb)

func _place_anim(a: AnimatedSprite2D, flip: bool, base: Vector2) -> void:
	var offs: Array = sf.get_meta("offsets")[a.animation]
	SpriteFlip.place(a, offs[mini(a.frame, offs.size() - 1)], flip and dir < 0)
	a.position += base

## FU-V1 drift: every record except the first and last moves by direction x speed x dt, speed -= brake x dt (floor 0), both strands.
func _fulgur_drift(dt: float) -> void:
	for i in range(1, pts.size() - 1):
		var d: Dictionary = drift[i]
		var mv: Vector2 = (d.dir as Vector2) * float(d.speed) * dt
		pts[i] = (pts[i] as Vector2) + mv
		pts2[i] = (pts2[i] as Vector2) + mv
		d.speed = maxf(float(d.speed) - float(d.brake) * dt, 0.0)

func _fulgur_parts(dt: float) -> void:
	var col_a := clampf(alpha / 255.0, 0.0, 1.0)
	for sg in segs:
		var sp: Sprite2D = sg.spr
		var arr: Array = pts if sg.strand == 0 else pts2
		var a: Vector2 = arr[sg.i]
		var b: Vector2 = arr[sg.i + 1]
		sp.visible = alpha > 0.0
		sp.position = a - position
		sp.rotation = (b - a).angle()
		sp.scale = Vector2(a.distance_to(b) / FULGUR_SEG_W, 1.0)
		var c := Color.WHITE if sg.strand == 0 else FULGUR_SECOND
		sp.modulate = Color(c.r, c.g, c.b, col_a)
	# FU-O1: orb anim 0 -> anim 2 (+ the `pp` part), then both hidden; the impact anim 4 at the end point from 0.1 s
	if orb.visible and not orb.is_playing():
		if orb.animation == "a000":
			_show_anim(orb, "a002")
			_show_anim(orb2, "a001")
		elif orb.animation == "a002":
			orb.visible = false
			orb2.visible = false
	if t - dt > 0.1 and not impact.visible and not _impact_done:
		_impact_done = true
		_show_anim(impact, "a004", false, target_pt - position)
	if impact.visible and not impact.is_playing():
		impact.visible = false

# --- Nitesco ----------------------------------------------------------------------------------------------------

func _beam_len() -> float:
	return NITESCO_BASE + NITESCO_PER_TYPE * float(typ)

func _nitesco_boxes() -> Array:
	if state != 1:   # NI-G1: every update of state 1, no alpha / height gate
		return []
	var far := 23.0 + 42.0 * reach + (30.0 if unblocked else 0.0)
	var h := NITESCO_HALF_H * ramp
	var x0 := position.x - float(dir) * NITESCO_HALF_H   # NI-B1: from 8 px behind the origin
	var x1 := position.x + float(dir) * far
	return [Rect2(minf(x0, x1), position.y - h, absf(x1 - x0), h * 2.0)]

func _nitesco_step(dt: float) -> void:
	if follow.is_valid():
		var base: Vector2 = (follow.call() as Vector2) + origin_offset * Vector2(dir, 1.0)   # NI-O1
		if feet_mode.is_valid() and feet_mode.call() and feet_point.is_valid():   # PB-2: x snaps, y eases at 100 px/s to the feet point
			var fp: Vector2 = (feet_point.call() as Vector2) + origin_offset * Vector2(dir, 1.0)
			position.x = fp.x
			position.y = move_toward(position.y, fp.y, 100.0 * dt)
			_easing = true
		else:
			position.x = base.x
			if _easing:
				position.y = move_toward(position.y, base.y, 100.0 * dt)
				_easing = absf(position.y - base.y) > 0.01
			else:
				position.y = base.y
	match state:
		0:
			Player.attack_se(self, 0xcf, position)
			alpha = 255.0
			state = 1
			t = 0.0
			body_node.visible = true
		1:
			t += dt
			_frames_n += 1
				# NI-W1: wall scan one pixel at a time from 18 px behind the origin, i = 0 .. int(len) + 1 + 42.67 (0x823c2468 / 0x823c2720)
			var len := _beam_len()
			if block_t > 0.0:   # NI-C1: the contact cut stands for 0.1 s, no scan (scan_signed stays)
				block_t -= dt
			else:
				block_len = -1.0
				wall = -1.0
				var scan := int(float(int(len)) + 1.0 + NITESCO_THIRD)
				scan_signed = float(scan) * float(dir)
				for i in scan + 1:
					if _solid(position + Vector2(float(i) * float(dir) - float(dir) * NITESCO_BACK, 0.0)):
						wall = float(i)
						scan_signed = float(i) * float(dir)
						break
			var dd := absf(scan_signed)
			if dd < len + NITESCO_THIRD - 1.0:
				unblocked = false
				reach_to = maxf((dd - NITESCO_THIRD) / NITESCO_THIRD, 0.0)
				if dd <= NITESCO_THIRD:
					squeeze = maxf(1.0 + (dd - NITESCO_THIRD) / 30.0, 0.0)   # NI-K1
			else:
				unblocked = true
				reach_to = (len - NITESCO_THIRD) / NITESCO_THIRD
			if reach < reach_to:
				reach += reach_to * 0.05
			else:
				reach = reach_to
			if t <= NITESCO_HOLD:
				ramp = minf(ramp + t * t, 1.0)   # += t^2 per update (no dt), clamp 1.0
			else:
				alpha -= NITESCO_ALPHA_RATE * dt
				ramp = maxf(ramp - 3.0 * dt, 0.0)   # 0x821be748 per second
				if alpha <= 0.0:
					_end()
					return
			var far := 23.0 + 42.0 * reach + (30.0 if unblocked else 0.0)
			body_node.modulate.a = clampf(alpha / 255.0, 0.0, 1.0)   # NI-A1: the colour alpha only; the height ramp scales y in the draw
			body_node.queue_redraw()
			_flashes_step(dt)
			_streaks_step(dt, far)
			_sparkle_step(dt)

## Breakable projectiles cut the beam. A projectile without a shape uses equal weights.
func block_at(e: Node2D) -> void:
	if kind != 3 or state != 1 or e == null or not (e.has_method("take_player_hit") and not e.has_method("receive_hit")):
		return
	var beam: Rect2 = _nitesco_boxes()[0]
	if e.has_method("hurt_rect"):
		_cut_beam(HitCheck.contact_point(beam, e.hurt_rect()).x)
	else:
		_cut_beam(beam.get_center().lerp(e.global_position, 0.5).x)

## Set current reach immediately. Subsequent updates read the signed cut as a wall.
func _cut_beam(cx: float) -> void:
	scan_signed = (cx - position.x) + 30.0 * float(dir)
	block_len = absf(scan_signed)
	block_t = 0.1
	reach = absf(cx - position.x) / _beam_len()

## PB-4: 20 streaks (ram0b frame 0), one per 0.05 s: 300 px/s forward, alpha in 3000 / s to 127.5, out 3000 / s past the beam end, y scale = the height ramp.
func _streaks_step(dt: float, far: float) -> void:
	_streak_t += dt
	while _streak_t >= 0.05 and _streak_n < 20 and t <= NITESCO_HOLD:
		_streak_t -= 0.05
		_streak_n += 1
		var st := _frame_sprite(0)
		st.flip_h = dir < 0
		st.modulate.a = 0.0
		add_child(st)
		streaks.append({"spr": st, "x": 0.0, "a": 0.0, "out": false, "ox": st.position.x, "oy": st.position.y, "w": float(st.texture.get_width())})
	for sk in streaks:
		var sp: Sprite2D = sk.spr
		if not sp.visible:
			continue
		sk.x += 300.0 * dt
		if sk.x >= far:
			sk.out = true
		sk.a = maxf(sk.a - 3000.0 * dt, 0.0) if sk.out else minf(sk.a + 3000.0 * dt, 127.5)
		sp.position = Vector2(float(dir) * sk.x + (sk.ox if dir > 0 else -sk.ox - sk.w), sk.oy * ramp)
		sp.scale = Vector2(1.0, ramp)
		sp.modulate.a = minf(sk.a, alpha) / 255.0
		if sk.out and sk.a <= 0.0:
			sp.visible = false

## PB-7 / NI-S1 tip sparkle (class 0x8250e0a0): the timer runs on every state-1 update; when it is >= 0.05 and the beam is blocked, one sparkle (max one per update) at the origin +
## (scan value - 20 dir, 0) (2 px before a scanned wall pixel): p_com00 frame 171, scale 20 t^2 + 0.8, alpha 255 - 800 t, additive, freed at 0.32 s; left in the scene (not a child).
func _sparkle_step(dt: float) -> void:
	_sparkle_t += dt
	if unblocked or _sparkle_t < 0.05:
		return
	_sparkle_t -= 0.05
	sparkle_count += 1
	var host := get_parent()
	if host == null:
		return
	var sp := TipSparkle.make(position + Vector2(scan_signed - 20.0 * float(dir), 0.0))
	host.add_child(sp)

## PB-6 flashes (update 0x8250d628): one ram0b frame 2 (48 x 48) per 0.05 s, only 3 per cast, at the beam origin: angle += 30 dt, x scale (0.4 + 0.2 sin a)(1 + 3 t),
## y scale (0.4 - 0.2 cos a)(1 + 3 t), alpha 102 - 80 t (hidden for good at 1.275 s), additive.
func _flashes_step(dt: float) -> void:
	_flash_t += dt
	while _flash_t >= 0.05 and _flash_n < 3:
		_flash_t -= 0.05
		_flash_n += 1
		var fl := _frame_sprite(2)
		fl.visible = true
		fl.modulate.a = 102.0 / 255.0
		add_child(fl)
		flashes.append({"spr": fl, "angle": 0.0, "t": 0.0, "off": fl.position, "hidden": false})
	for f in flashes:
		if f.hidden:
			continue
		f.angle += 30.0 * dt
		f.t += dt
		var sp: Sprite2D = f.spr
		var k: float = 1.0 + 3.0 * f.t
		sp.scale = Vector2((0.4 + 0.2 * sin(f.angle)) * k, (0.4 - 0.2 * cos(f.angle)) * k)
		sp.position = Vector2(f.off.x * sp.scale.x, f.off.y * sp.scale.y)   # frame 2 is symmetric: no mirror
		var a: float = 102.0 - 80.0 * f.t
		if a <= 0.0:
			f.hidden = true
			sp.visible = false
		else:
			sp.modulate.a = a / 255.0

## PB-5: the Nitesco / Piercing Beam body = ram0b frame 1 (128 x 32, origin (-17, -16)) as three quads cut at equal texture thirds (draw slot 9 0x8250d890 /
## 0x823d46c8): quad 0 stays (local x -17 .. 25.67), quad 1 is 42 r wide (r = reach), quad 2 42 px wide only when unblocked; y scaled by the height ramp, mirrored about the
## origin for facing left. A wall inside quad 0 squeezes it to 42 |k| (k = wall / third, INFERRED: the exe's +0x4b8 is not read).
class BeamBody extends Node2D:
	var shot: Node2D

	func quads() -> Array:   # [[x, width], ...] in unmirrored local px
		var third := 128.0 / 3.0
		var w0 := third
		if shot.reach_to <= 0.0:
			w0 = 42.0 * clampf(shot.squeeze, 0.0, 1.0)   # NI-K1
		var w1: float = 42.0 * shot.reach
		var w2 := 42.0 if shot.unblocked else 0.0
		var x1 := -17.0 + third
		return [[-17.0, w0], [x1, w1], [x1 + w1, w2]]

	func _draw() -> void:
		var tex: Texture2D = (shot.fx[0] as Sprite2D).texture
		if tex == null:
			return
		var third := float(tex.get_width()) / 3.0
		var h := float(tex.get_height())
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(float(shot.dir), shot.ramp))
		var q := quads()
		for i in 3:
			if q[i][1] > 0.0:
				draw_texture_rect_region(tex, Rect2(q[i][0], -16.0, q[i][1], h), Rect2(third * i, 0.0, third, h))
		draw_set_transform(Vector2.ZERO)

## PB-7 tip sparkle object (see _sparkle_step).
class TipSparkle extends Sprite2D:
	var age := 0.0
	static func make(at: Vector2) -> TipSparkle:
		var sp := TipSparkle.new()
		sp.texture = OpdLoader.held("res://assets/fx/common/com00/frames/171.png") if FileAccess.file_exists("res://assets/fx/common/com00/frames/171.png") else null
		sp.centered = false
		sp.offset = Vector2(-16.0, -18.0)   # frame 171 (32 x 36) about its origin
		sp.position = at
		sp.material = OpdLoader.make_material("res://assets/fx/common/com00", OpdLoader.BLEND_ADD)
		sp.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 65535 (0x8250e0a0): behind the beam
		return sp

	func _physics_process(dt: float) -> void:
		age += dt
		var a := 255.0 - 800.0 * age
		if a <= 0.0:
			queue_free()
			return
		scale = Vector2.ONE * (20.0 * age * age + 0.8)
		modulate.a = a / 255.0

# --- draw -------------------------------------------------------------------------------------------------------
