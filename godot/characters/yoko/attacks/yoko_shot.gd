## The objects Yoko's three spirit casts push (YOKO.md 3a; host spirit objects, category 6 factory case 6, ids 0..2). One shot node per object: Holy Flames
## one (0x82542440), Blue Splash n blades (0x825405d8) and Holy Lightning n bolts (0x82543880), n by the spirit level byte `type` (see blade_count / bolt_count).
## CONFIRMED from the decompile unless tagged; MEASURED = read from the live Xenia logs of 2026-10-29 (_scratch/yoko, YOKO.md 3b). Still INFERRED: the blade box offsets
## along the axis, the Blue Splash 1 s flight limit (never reached in a log), the Holy Lightning / Holy Flames left-facing offsets, cosmetic particles omitted.
## - Holy Flames: ub11 anim 0 twice (alpha 204 and 136, the second 5 px ahead), follows the caster at body centre + (0, 22) with a 1-tick lag (MEASURED), lives the 49 ticks of the anim,
##   hit boxes = the frame boxes of both sprites (empty frames 2..7 = 21 ticks of nothing), pierces (no after-hit response), sound 0x70 at tick 18.
## - Blue Splash blade i of n: appears at 0.14 s x rank (MEASURED: facing right the order is 0 / 60 / 120 / 180 deg, facing left 180 / 120 / 60 / 0), grows 0.2 s, hovers on a
##   50 px ring (angle fan 0..180 deg, opening UPWARD, MEASURED) round body centre + (7, 0) (MEASURED: +7 in x for both facings), all launch together at 0.14 n + 0.1 s, fly radially (accel 1500 to 1000 px/s, MEASURED) for 1 s, hit only in
##   flight by 3 squares (7 / 6 / 5) 0 / 15 / 30 px along the axis, first hit or a wall / ceiling -> bounce at +-100 px/s with gravity 1080 px/s^2, gone after 0.34 s.
## - Holy Lightning bolt i of n: appears after 0.4 s, fans out about the facing direction (spacing by n), accelerates 200 px/s^2 to 100 px/s, after 0.2 s homes on
##   an enemy within 256 px, 16 x 16 box, first hit or wall -> fades; 2 s life then fades (alpha -400 / s). Starts at body centre + (20 x facing, -12), MEASURED.
class_name YokoShot extends Node2D

const SPR_FIRE := "res://assets/fx/skill/ub/ub11"
const SPR_ICE := "res://assets/fx/skill/ub/ub12"
const TICK := 1.0 / 60.0

# Holy Flames (0x82542878 / 0x82542b80)
const FLAME_DY := 22.0          # 0x821f8ba0
const FLAME_ALPHA := [204, 136] # child colours 0xffffffcc / 0xffffff88
const FLAME_SECOND_DX := 5.0    # 0x821f8a10
const FLAME_SOUND_AT := 18      # ticks into the anim (state 1 gate 0x12), sound 0x70 (MEASURED: the played flag +0x184 is set at tick 19 of the log, i.e. after tick 18)
const FLAME_FADE_AT := 28       # 0x1c: alpha -= 1000 / s (MEASURED: the fade timer +0x180 starts at tick 28, +1/60 s per tick, 0.3356 s at the end; unit = ticks)
const FLAME_FADE_RATE := 1000.0 # 0x820f4e74
# Blue Splash (0x82540a90 / 0x82541648)
const ICE_RING := 50.0          # 0x821c4524
const ICE_DX := 7.0             # 0x821f8b80: MEASURED horizontal offset of the hover anchor, +7 in x for BOTH facings (yoko_blue2: right and left casts)
const ICE_STAGGER := 0.14       # 0x828f5590
const ICE_GROW := 5.0           # 0x821d8700, scale / s
const ICE_ACCEL := 1500.0       # 0x821efa6c
const ICE_SPEED_MAX := 1000.0   # 0x820f4e74
const ICE_FLIGHT := 1.0         # 0x82102fdc
const ICE_ALPHA := 170.0        # 0x821dab00
const ICE_FADE_RATE := 500.0    # 0x821cbb08
const ICE_BOUNCE := 100.0       # 0x821c4464
const ICE_GRAVITY := 1080.0     # MEASURED: vy += 18 per tick after the bounce
const ICE_BOXES := [[7.0, 0.0], [6.0, 15.0], [5.0, 30.0]]   # half size, distance (0x821c2210 table, 0x821c4528 step 15)
const ICE_RANK := {4: [3, 1, 0, 2], 5: [4, 2, 0, 1, 3], 6: [5, 3, 1, 0, 2, 4], 7: [6, 4, 2, 0, 1, 3, 5]}   # 0x821c21b8.. (rank j where table[j] == i)
# Holy Lightning (0x82544318 / 0x82545728)
const BOLT_DX := 20.0          # MEASURED: spawn = body centre + (20 x facing, -12), both bolts of a pair
const BOLT_DY := -12.0          # 0x821f9070
const BOLT_WAIT := 0.4          # 0x821c06c4
const BOLT_ACCEL := 200.0       # 0x821d7aa4
const BOLT_SPEED := 100.0       # 0x821c4464
const BOLT_LIFE := 2.0          # 0x821d8f38
const BOLT_FADE_RATE := 400.0   # 0x821eb7e0
const BOLT_GROW := 3.0          # 0x821be748
const BOLT_SEEK_AT := 0.2       # 0x82103d38
const BOLT_STEER := 0.1         # 0x821037d8, falls to 0 from 1.0 s (INFERRED unit: per tick)
const BOLT_BOX := Vector2(16, 16)   # ub12 frame boxes
const BOLT_WALL_AHEAD := 50.0   # 0x821f8b40

var row := 0
var dir := 1
var power := 0.0
var dead := false
var count := 1                  # n objects of the cast
var index := 0                  # i
var is_solid := Callable()      # tile test (StageHit.point), set by CharacterSpells._add_shot
var room_of := Callable()       # room id at a pixel (StageHit.room_px)
var overlay_at := Callable()    # AL-I-14: the overlay byte at a pixel (0x823c2230), set by CharacterSpells._add_shot
var follow := Callable()        # () -> caster body centre (0x82448730); set by YokoSpells
var targets_fn := Callable()    # () -> enemy nodes (Holy Lightning homing)

var age := 0.0                  # s since the object exists
var state := 0
var t := 0.0                    # state timer (+0x184 / +0x378)
var vel := Vector2.ZERO
var speed := 0.0
var theta := 0.0                # blade ring angle / bolt fan angle
var rank := 0
var anchor := Vector2.ZERO
var alpha := 255.0
var scl := 0.0
var fading := false
var fade_t := 0.0
var target: Node2D = null
var sf_fire: SpriteFrames
var sf_ice: SpriteFrames
var mat_fire: ShaderMaterial
var mat_ice: ShaderMaterial
var spr: Array = []             # AnimatedSprite2D (Holy Flames: two) / orb
var blade: Sprite2D = null
var _flame_sound := false
var _flame_owner := Vector2.ZERO   # owner body centre one tick ago (Holy Flames follows with a 1-tick lag, MEASURED)
var _spark_tick := 0
var _puff_t := 0.0
var room0 := -1                 # room id at the start (+0x38c)
var seek := false               # +0x38e: search before the next update
var shots_fn := Callable()      # () -> the stage's hittable objects (breakable enemy shots, HL-T1)
var stage_hit: StageHit = null  # PC-O1: set by CharacterSpells._add_shot
var launch_room := -1           # PC-O1: shell +0x15f, the room under the spawn point on the first update (before the state 0 wait)

## Blue Splash blades by level byte (0x825405d8): 4 / 5 / 6 / 7.
static func blade_count(type: int) -> int:
	return 4 if type < 2 else (5 if type < 4 else (6 if type < 6 else 7))

## Holy Lightning bolts by level byte (0x82543880): 2 / 3 / 4 / 5.
static func bolt_count(type: int) -> int:
	return 2 if type < 2 else (3 if type == 2 else (4 if type == 3 else 5))

func setup_spirit(spirit_row: int, facing: int, dmg: float, at: Vector2, n := 1, i := 0) -> void:
	row = clampi(spirit_row, 0, 2)
	dir = -1 if facing < 0 else 1
	power = dmg
	count = n
	index = i
	anchor = at
	var record: Dictionary = YokoSpells.spirit(YokoSpells.SPIRIT_BASE + row)
	CharacterSpells.set_shot_contact(self, int(record.o0c), int(record.o08))
	z_index = DrawOrder.WEAPON if row == 0 else DrawOrder.FRONT   # Blue Splash 0x82540880, Holy Lightning 0x82543e9c: layer 5; the Holy Flames set their own
	match row:
		0:
			_flame_owner = at
			position = at + Vector2(0.0, FLAME_DY)
		1:
			theta = _ice_angle()
			rank = _ice_rank()
			position = at
		2:
			theta = _bolt_angle()
			position = at + Vector2(BOLT_DX * dir, BOLT_DY)

# Blade angle for index i of n (0x82540a90 state 0, CONFIRMED arithmetic; the angle is the ring / flight direction (cos, -sin), sign INFERRED).
func _ice_angle() -> float:
	var n := count
	var i := index
	var half := PI * 0.5
	if n % 2 == 1:
		if i == 0:
			return half
		var step := PI / float(n - 1)
		return half + float((i + 1) / 2) * step if i % 2 == 1 else half - float((i + 1) / 2) * step
	var s := PI / float(n - 1)
	if i % 2 == 1:
		return PI - (float(i) * 0.5 + float(n - 1) * 0.5) * s
	return (float(i + 1) * 0.5 + float(n - 1) * 0.5) * s

# Appearance rank (0x821c21b8.. tables: rank j where table[j] == i). Flag +0x17c = 0 facing right, 1 facing left (MEASURED, yoko_blue2 2026-10-29; the first log was all left casts):
# right walks the table forward (n = 4: 0 / 60 / 120 / 180 deg), left backward (180 / 120 / 60 / 0): the blade in front of her comes first.
func _ice_rank() -> int:
	var tbl: Array = ICE_RANK[count]
	var r := 0
	for j in tbl.size():
		if tbl[j] == index:
			r = j
	return count - 1 - r if dir < 0 else r

# Bolt angle round the facing direction (0x82544318 state 1): base 0 (right) / PI (left), spacing by n.
func _bolt_angle() -> float:
	var n := count
	var i := index
	var base := 0.0 if dir > 0 else PI
	var a := 0.0
	if n % 2 == 0:
		var d := PI / float(n + 1) * 0.5
		a = float(i + 1) * d + base if i % 2 == 0 else base - float(i) * d
	else:
		var d := PI * 0.5 / float((n - 1) / 2 + 1)
		a = float(i) * 0.5 * d + base if i % 2 == 0 else -(float(i + 1) * 0.5 * d - base)
	return a

func _ready() -> void:
	match row:
		0:
			sf_fire = OpdLoader.load_object(SPR_FIRE)
			mat_fire = OpdLoader.make_material(SPR_FIRE, OpdLoader.BLEND_ADD)   # start 0x825425b8: every part additive
			for k in 2:
				var s := StepSprite.new()
				s.sprite_frames = sf_fire
				s.material = mat_fire
				s.centered = false
				s.animation = "a000"
				s.speed_scale = 0.0
				s.modulate.a = float(FLAME_ALPHA[k]) / 255.0
				# HF-P1-1 (0x825425b8 / 0x82542878): flame 0 depth 15065.536 (in front of the players), flame 1 depth 14934.464 (behind them, in front of the enemies), layer 3
				s.z_as_relative = false
				s.z_index = DrawOrder.layer_depth(3, 15065.536 if k == 0 else 14934.464)
				add_child(s)
				spr.append(s)
			_set_flame_frame(0)
			_place_flames()
		1:
			mat_ice = OpdLoader.make_material(SPR_ICE, OpdLoader.BLEND_ADD)   # start 0x82540760
			blade = Sprite2D.new()
			blade.texture = OpdLoader.held(SPR_ICE + "/frames/000.png")
			blade.material = mat_ice
			blade.centered = false
			# TR-1 (0x82540a90 state 0, 0x823d69e0): the blade turns / grows about the object point - (10, 0); image (-8, -12) + the sprite draw offset (10, 0)
			blade.position = Vector2(2.0, -12.0)
			var holder := Node2D.new()
			holder.name = "Axis"
			holder.position = Vector2(-10.0, 0.0)   # not mirrored, not turned
			holder.add_child(blade)
			add_child(holder)
			holder.rotation = -theta
			holder.scale = Vector2.ZERO
			modulate.a = ICE_ALPHA / 255.0
			visible = false
		2:
			sf_ice = OpdLoader.load_object(SPR_ICE)
			mat_ice = OpdLoader.make_material(SPR_ICE, OpdLoader.BLEND_ADD)   # start 0x82543d78
			var s := StepSprite.new()
			s.sprite_frames = sf_ice
			s.material = mat_ice
			s.centered = false
			s.animation = "a000"
			s.speed_scale = 0.0
			add_child(s)
			spr.append(s)
			visible = false
			scl = 0.0

# --- Holy Flames ---------------------------------------------------------------------------------

# Step of anim a000 at `ticks` into it (-1 past the end).
func _step_at(sf: SpriteFrames, ticks: float) -> int:
	var acc := 0.0
	for k in sf.get_frame_count("a000"):
		acc += sf.get_frame_duration("a000", k)
		if ticks < acc:
			return k
	return -1

func _flame_ticks() -> float:
	return age * 60.0

func _set_flame_frame(step: int) -> void:
	for s: AnimatedSprite2D in spr:
		s.visible = step >= 0
		if step >= 0:
			s.frame = step

func _place_flames() -> void:
	for k in spr.size():
		var s: AnimatedSprite2D = spr[k]
		if not s.visible:
			continue
		var o: Vector2 = sf_fire.get_meta("offsets")["a000"][s.frame]
		SpriteFlip.place(s, o, dir < 0)
		if k == 1:
			s.position.x += FLAME_SECOND_DX * dir

func _flame_boxes() -> Array:
	var out := []
	if sf_fire == null:
		return out
	var step := _step_at(sf_fire, _flame_ticks())
	if step < 0:
		return out
	var idx: int = sf_fire.get_meta("steps")["a000"][step]
	var frames: Array = sf_fire.get_meta("frames")
	for k in 2:
		for b in frames[idx].boxes:
			out.append(SpriteFlip.box(b, position + Vector2(FLAME_SECOND_DX * dir * float(k), 0.0), dir < 0))
	return out

func _flame_step(dt: float) -> void:
	# MEASURED (YOKO.md 3b): the object sits at the caster's position of the PREVIOUS tick (feet + (0, 1.5) = body centre + 22), also in the air; it never ends early.
	position = _flame_owner + Vector2(0.0, FLAME_DY)
	if follow.is_valid():
		_flame_owner = follow.call() as Vector2
	var ticks := _flame_ticks()
	var step := _step_at(sf_fire, ticks)
	while _spark_tick < mini(int(ticks), 27):   # HF-S1 (0x82542ec0): ticks 18..27, 0..2 sparks per tick
		_spark_tick += 1
		if _spark_tick >= 18:
			var n := randi_range(0, 2)
			for k in n:
				_flame_spark(n, position + Vector2(20.0 * dir, -35.0))
	if step < 0:
		dead = true
		queue_free()
		return
	_set_flame_frame(step)
	_place_flames()
	if ticks >= FLAME_SOUND_AT and not _flame_sound:
		_flame_sound = true
		Player.attack_se(self, 0x70, position + Vector2(0.0, -35.0))
	if ticks >= FLAME_FADE_AT:
		fade_t += dt
		for k in 2:
			(spr[k] as AnimatedSprite2D).modulate.a = clampf((float(FLAME_ALPHA[k]) - fade_t * FLAME_FADE_RATE) / 255.0, 0.0, 1.0)

# TR-2, one Holy Flames spark (start 0x82543188, update 0x82543660): drifts, turns along its way, grows to a random size and fades out additively.
static var _spark_mat: ShaderMaterial = null

func _flame_spark(anim: int, at: Vector2) -> void:
	if not _load_fx() or not FxSprite._sf.has_animation("a%03d" % anim):
		return
	if _spark_mat == null:
		_spark_mat = OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)
	var f := float(dir)
	var ang := (0.0 if f > 0.0 else PI) + 0.1 * float(randi_range(-31, 30))
	var d := Vector2(cos(ang) + 0.5 * f, sin(ang))   # not normalised
	var u := d.normalized()
	var point := at + Vector2((30.0 if u.x * f >= 0.0 else 0.0) * u.x, 20.0 * u.y)
	var s := AttackFx.fx_sprite_from(get_parent(), FxSprite._sf, _spark_mat, anim, point)
	if s == null:
		return
	s.vel = d * randf_range(20.0, 60.0)
	s.scale = Vector2.ONE * (0.5 + 0.1 * float(randi_range(-2, 1)))
	s.rotation = -atan2(d.y, d.x)   # FACTS "Sprite angle handedness"
	s.life = 255.0 / randf_range(600.0, 1000.0)
	s.fade_out = true
	s.alpha = 1.0
	s.z_as_relative = false
	s.z_index = DrawOrder.layer_depth(3, 14868.928)

# --- Blue Splash -------------------------------------------------------------------------------------

func _ring_pos() -> Vector2:
	return anchor + Vector2(cos(theta), -sin(theta)) * ICE_RING

func _ice_step(dt: float) -> void:
	if state < 5 and follow.is_valid():
		anchor = (follow.call() as Vector2) + Vector2(ICE_DX, 0.0)
	var axis: Node2D = get_node("Axis")
	match state:
		0:
			state = 1
			t = 0.0
		1:
			t += dt
			if t > float(rank) * ICE_STAGGER:
				state = 2
				t = 0.0
				visible = true
				position = _ring_pos()
				Player.attack_se(self, 0x45, position)
		2:
			t += dt
			scl = minf(scl + ICE_GROW * dt, 1.0)
			axis.scale = Vector2(scl, scl)
			position = _ring_pos()
			if scl >= 1.0:
				state = 3
		3:
			t += dt
			position = _ring_pos()
			if t > float(count - rank) * ICE_STAGGER + 0.1:
				state = 4
				t = 0.0
				speed = 0.0
				if index == 0:
					Player.attack_se(self, 0x3e, position)
		4:
			speed = minf(speed + ICE_ACCEL * dt, ICE_SPEED_MAX)
			vel = _ice_dir() * speed
			position += vel * dt
			t += dt
			_puff_t += dt * 60.0   # BS-P1 (0x82541c60): an ice puff every 6 ticks in flight
			if _puff_t >= 6.0:
				_puff_t -= 6.0
				_ice_puff(position + Vector2(-10.0, 0.0))
			var n := vel.normalized()   # tile probe +0x34 = (25 n.x - 10, 25 n.y) (0x825412b4); the slot 0x82541b78 takes the bytes 2 and 3 only
			var tile := ShotTileHit.touch(is_solid, position + Vector2(25.0 * n.x - 10.0, 25.0 * n.y))
			if tile == 2 or tile == 3:
				_ice_hit()
			elif t > ICE_FLIGHT:
				state = 6
				t = 0.0
		5, 6:
			t += dt
			if state == 5:
				vel.y += ICE_GRAVITY * dt
			position += vel * dt
			var a := ICE_ALPHA - t * ICE_FADE_RATE
			if a <= 0.0:
				dead = true
				queue_free()
				return
			modulate.a = a / 255.0

# Flight direction (cos, -sin) of the blade angle taken as a 32-bit float, as the game's: the sign of the float-rounded zero of a horizontal blade decides its
# bounce (180 deg: -sin(float32 pi) = +8.7e-8 > 0; 0 deg: -0.0).
func _ice_dir() -> Vector2:
	var a: float = PackedFloat32Array([theta])[0]
	return Vector2(cos(a), -sin(a))

func _ice_hit() -> void:   # 0x82541ab0 / 0x82541b78: state 5, bounce back at 100 px/s
	if state != 4:
		return
	state = 5
	t = 0.0
	# CONFIRMED (YOKO.md 3c): vx = -100 if vx > 0 else +100, vy = -100 if vy > 0 else +100. MEASURED: up blades (-+100, +100), right blade (-100, +100), left blade (+100, -100)
	vel = Vector2(-ICE_BOUNCE if vel.x > 0.0 else ICE_BOUNCE, -ICE_BOUNCE if vel.y > 0.0 else ICE_BOUNCE)

func _ice_boxes() -> Array:
	var out := []
	if state != 4:
		return out
	var axis_v := Vector2(cos(theta), -sin(theta))
	for idx in ICE_BOXES.size():   # BS-B1 (0x82541648): centres 15 i - 10 px along the axis, unscaled; half = table half x scale
		var b: Array = ICE_BOXES[idx]
		var c := position + axis_v * (15.0 * float(idx) - 10.0)
		var h := float(b[0]) * scl
		out.append(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0))
	return out

# --- Holy Lightning ------------------------------------------------------------------------------------

func _bolt_dir() -> Vector2:
	return Vector2(cos(theta), -sin(theta))

func _bolt_alive_hit() -> bool:
	return (state == 2 or state == 3) and not fading

## AL-I-14 (0x82545728): a tile contact ends the bolt only when the room 50 px ahead is not its start room, or the point has an overlay byte
## (no room map, tests: every solid ends it). Past its 2 s life (fading, +0x38d) tile contacts are ignored.
func _bolt_wall_ends() -> bool:
	if not room_of.is_valid():
		return true
	if room0 >= 0 and room_of.call(position + vel.normalized() * BOLT_WALL_AHEAD) != room0:
		return true
	return overlay_at.is_valid() and overlay_at.call(position)

func _bolt_step(dt: float) -> void:
	if launch_room < 0 and stage_hit != null:
		launch_room = stage_hit.room_px(position)
	var found := false
	if seek:   # +0x38e: set by the last update, one search per set flag; the update that enters state 3 sets it once more, so that search has the last word
		seek = false
		found = _search()
	if state == 0:
		if follow.is_valid():
			position = (follow.call() as Vector2) + Vector2(BOLT_DX * dir, BOLT_DY)
		t += dt
		if t >= BOLT_WAIT:
			state = 1
			t = 0.0
	if state == 1:
		visible = true
		if room_of.is_valid():
			room0 = room_of.call(position)   # +0x38c
		if index == 0:
			Player.attack_se(self, 0x7f, position)
		_spawn_chain()   # HL-C1: once, on the launch frame
		state = 2
		t = 0.0
		return
	if state == 2 or state == 3:
		t += dt
		speed = minf(speed + BOLT_ACCEL * dt, BOLT_SPEED)
		scl = minf(scl + BOLT_GROW * dt, 1.0)
		if state == 2:
			seek = t > BOLT_SEEK_AT
			if found:
				state = 3   # no steering in this update
		elif state == 3:
			if _target_ok(target):
				var want := (_target_point(target) - position).normalized()
				var k := BOLT_STEER
				if t > 1.0:
					k = maxf(BOLT_STEER - (t - 1.0), 0.0)
				var cur := _bolt_dir()
				cur = (cur + (want - cur) * (k * dt * 60.0)).normalized()
				theta = atan2(-cur.y, cur.x)
		vel = _bolt_dir() * speed
		position += vel * dt
		var tip := position + vel.normalized() * 10.0   # tile probe +0x34 = unit(v) x 10 (0x82544cb4)
		var tile := ShotTileHit.touch(is_solid, tip)
		if tile != 0 and (stage_hit == null or ShotTilePrecheck.passes(stage_hit, tip, vel, launch_room)):
			ShotTileHit.once(self, tip)
			if not fading and tile != 1 and tile != 8 and _bolt_wall_ends():
				_bolt_end()
		if t > BOLT_LIFE and not fading:
			fading = true
	if fading and state < 4:
		alpha -= dt * BOLT_FADE_RATE
		if alpha <= 0.0:
			dead = true
			queue_free()
			return
	if state == 4:   # 0x82545728 / 0x825456f8: stops, the orb swells and fades
		t += dt
		vel = Vector2.ZERO
		scl += t * t * 8.0 * dt * 60.0          # per update: scale += t^2 x 8 (0x821c0328), alpha -= t^2 x 400 (0x821eb7e0)
		alpha -= t * t * BOLT_FADE_RATE * dt * 60.0
		if alpha <= 0.0:
			dead = true
			queue_free()
			return
	if state >= 2:
		_spark_update(dt)   # HL-S1: from the launch to the end
	var s: AnimatedSprite2D = spr[0]
	var step := _step_at(sf_ice, age * 60.0 - floorf(age * 60.0 / _anim_len(sf_ice)) * _anim_len(sf_ice))
	s.frame = maxi(step, 0)
	var o: Vector2 = sf_ice.get_meta("offsets")["a000"][s.frame]
	SpriteFlip.place(s, o * scl, false)
	s.scale = Vector2(scl, scl)
	s.modulate.a = clampf(alpha / 255.0, 0.0, 1.0)

func _anim_len(sf: SpriteFrames) -> float:
	var acc := 0.0
	for k in sf.get_frame_count("a000"):
		acc += sf.get_frame_duration("a000", k)
	return acc

# --- HL-C1 electric chain (once at the launch) -----------------------------------------------------------

func _spawn_chain() -> void:
	if get_parent() == null:
		return
	var r := theta
	var pts: Array = []
	for i in 6:
		var step := float(randi_range(-15, 14)) * 0.1 + 15.0
		var v := Vector2(cos(r), sin(r)) * (float(i) * step)   # exe screen axes, not the flight vector
		if i > 0:
			var j := float(randi_range(-50, 49)) * 0.1
			v += (Vector2(-sin(r), cos(r)) if i % 2 == 0 else Vector2(sin(r), -cos(r))) * j
		pts.append(position - v)
	for i in 5:
		var seg := YokoChainSeg.make(214 + randi_range(0, 2), pts[i], pts[i + 1])
		if seg != null:
			get_parent().add_child(seg)

# --- HL-S1 flicker sparks (driver 0x82544f30): 20 slots ---------------------------------------------------

const SPARK_SLOTS := 20
var _spark_on: Array = []
var _spark_phase: Array = []
var _spark_spr: Array = []

func _spark_update(dt: float) -> void:
	if _spark_spr.is_empty():
		var o := BelmontShot.opd("com00", "res://assets/fx/common/")
		if o.is_empty():
			return
		for k in SPARK_SLOTS:
			var sp := Sprite2D.new()
			sp.centered = false
			sp.visible = false
			sp.material = OpdLoader.make_material("res://assets/fx/common/com00")
			add_child(sp)
			_spark_spr.append(sp)
			_spark_on.append(false)
			_spark_phase.append(0)
	var base := -vel
	if vel.length_squared() > 100.0:
		base = -10.0 * vel.normalized()
	var o2 := BelmontShot.opd("com00", "res://assets/fx/common/")
	for k in SPARK_SLOTS:
		var sp: Sprite2D = _spark_spr[k]
		if not _spark_on[k] and randi_range(0, 1) == 0:
			_spark_on[k] = true
			_spark_phase[k] = 0
		if not _spark_on[k]:
			continue
		match int(_spark_phase[k]):
			0:
				var blue := randi_range(0, 2) == 0
				var fr := 214 + randi_range(0, 2)
				var f: Dictionary = o2.frames[fr]
				sp.texture = OpdLoader.held("res://assets/fx/common/com00/" + f.png)
				sp.offset = Vector2(f.ox, f.oy)
				sp.rotation = -float(randi_range(0, 5))
				var a2 := float(randi_range(0, 5))
				sp.position = base + Vector2(cos(a2), -sin(a2)) * (float(randi_range(0, 19)) * scl)
				var sc := float(randi_range(-20, 19)) * 0.01 + 0.3
				sp.scale = Vector2(sc, sc)
				var a := float(randi_range(-120, 119)) * 0.1 + 120.0
				if blue:
					a -= 20.0
				sp.modulate = Color(0xAA / 255.0, 0xAA / 255.0, 1.0) if blue else Color.WHITE
				sp.modulate.a = clampf(minf(a, alpha), 0.0, 255.0) / 255.0
				sp.z_index = -2 if blue else -1   # behind the orb, blue behind white
				sp.visible = true
				_spark_phase[k] = 1
			1:
				_spark_phase[k] = 2   # timer += dt passes 0.0001 s on the next frame
			_:
				sp.visible = false
				_spark_on[k] = false

func _bolt_end() -> void:   # after-hit 0x825456f8 and the wall rule 0x82545728: state 4
	if state == 2 or state == 3:
		state = 4
		t = 0.0

func _target_ok(e: Node2D) -> bool:   # 0x825455f0: the handle still resolves; no dying test, a dying enemy keeps its last aim point until it is gone
	return e != null and is_instance_valid(e) and not e.removed

func _target_point(e: Node2D) -> Vector2:   # 0x825455f0, a player's bolt (+0x38f): enemy +0xf37c / +0xf380
	return EnemyAimPoint.of(e)

## HL-T1 pre-step 0x82543ea8 -> 0x82544108: the ring search about the bolt with the launch room test. Regions: the enemies' hurt boxes (none once dying), then the
## breakable enemy shots, whose target is the enemy that fired them (+0xa4). True when something was found.
func _search() -> bool:
	var regions: Array = []
	for e in (targets_fn.call() if targets_fn.is_valid() else []):
		if e != null and is_instance_valid(e) and not e.removed and e.visible and e.hp > 0.0:
			for hb in e.hurt_boxes():
				if hb is Rect2:
					regions.append([hb, e])
	for b in (shots_fn.call() if shots_fn.is_valid() else []):
		if is_instance_valid(b) and b.has_meta(StageObjects.SHOT_OWNER) and b.has_method("take_player_hit") and b.has_method("hurt_rect") and not b.dead:
			regions.append([b.hurt_rect(), b.get_meta(StageObjects.SHOT_OWNER).get_ref()])
	var c := RingSearch.pick(position, regions, stage_hit, room0)
	target = null if c.is_empty() else c[1]
	return not c.is_empty()

func _bolt_boxes() -> Array:
	if not _bolt_alive_hit() or not visible:
		return []
	var b := BOLT_BOX * scl
	return [Rect2(position - b * 0.5, b)]

# --- shared ----------------------------------------------------------------------------------------------

func hit_rects() -> Array:
	if dead:
		return []
	match row:
		0:
			return _flame_boxes()
		1:
			return _ice_boxes()
	return _bolt_boxes()

## Blue Splash bounces on contact. Only a guard stops Holy Lightning, so it can damage successive targets.
func on_hit(_e: Node2D, guarded: bool = false) -> void:
	match row:
		1:
			_ice_hit()
		2:
			if guarded:
				_bolt_end()

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	age += dt
	match row:
		0:
			_flame_step(dt)
		1:
			_ice_step(dt)
		2:
			_bolt_step(dt)

## TR-3 (0x82541c60 / start 0x82541e70 / update 0x82542190): one ice puff at the blade; none when the assets are missing.
func _ice_puff(at: Vector2) -> void:
	if get_parent() == null:
		return
	var puff := IcePuff.make(at)
	if puff != null:
		get_parent().add_child(puff)

## A static p_com00 frame 5..10 (brock05..10), additive, palette row 0xf9: drifts left, droops, spins and fades. Row 249 of c_com00.col is black, so by the
## exe's data it draws nothing visible (blue-splash.md "Ice puff"; V question open).
class IcePuff extends Node2D:
	const ROW := 0xf9
	var speed := 0.0          # +0x74
	var rate := 0.0           # +0x80, alpha units / s
	var dir := Vector2.LEFT   # +0x6c / +0x70
	var spin := 0.0           # +0x88, rad per 60 Hz update
	var t := 0.0              # +0x84
	var spr: Sprite2D

	static func make(at: Vector2) -> IcePuff:
		var s := AlucardCastObject.com00_sprite(randi_range(5, 10), 1, ROW, true)
		if s == null:
			return null
		(s.material as ShaderMaterial).set_shader_parameter("shift_all", true)   # the row wraps modulo 256
		var n := IcePuff.new()
		n.spr = s
		n.add_child(s)
		n.speed = randf_range(40.0, 80.0)
		n.rate = randf_range(200.0, 500.0)
		var h := PI + randf_range(-0.8, 0.8)   # always leftward, whatever the blade's direction
		n.dir = Vector2(cos(h), sin(h))
		n.position = at + Vector2(0.1 * randi_range(-30, 29), 0.1 * randi_range(-30, 29))
		n.rotation = -randf_range(0.0, TAU)
		n.spin = 0.1 * randi_range(-3, 2)
		n.z_as_relative = false
		n.z_index = DrawOrder.layer_depth(5, 25131.072)
		return n

	func _physics_process(delta: float) -> void:
		var dt := minf(delta, Player.DT_MAX)
		if dt == 0.0:
			return
		t += dt
		dir.y += 0.098 * dt * 60.0   # per update in the exe, before the move
		position += dir * speed * dt
		rotation -= spin * dt * 60.0
		var a := 255.0 - rate * t
		if a <= 0.0:
			queue_free()
		else:
			modulate.a = a / 255.0

func _load_fx() -> bool:
	if get_parent() == null or not FileAccess.file_exists(FxSprite.DIR + "/object.json"):
		return false
	if FxSprite._sf == null:
		FxSprite._sf = OpdLoader.load_object(FxSprite.DIR, true)
		FxSprite._mat = OpdLoader.make_material(FxSprite.DIR)
	return true
