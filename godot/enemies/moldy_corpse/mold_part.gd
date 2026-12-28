# Moldy Corpse effect parts (docs/enemies/matan0.md "Effect parts"): the sprites in the enemy's part list +0xf8, made by load 0x8232e780 from the
# enemy's own OPD frames (0x82242c88(this, frame): parts 0..3 frame 50 (green thread), part 4 frame 53 (big mushroom), part 5 frame 52 (small
# mushroom)). Each part keeps a 0x30-byte state record at enemy +0xf3a8 + i * 0x30 (ctor 0x8232e5c8: all zero, +0x24 / +0x28 = -1, byte +0x2c = 0).
#   Threads (i 0..3, 0x8232fa00, called by the Think every frame in states 3..9): one flight from body + (0, -15), swaying, rising then sinking,
#   fading after t > 200; never re-armed (t only grows). Cap pieces (i 4 / 5, 0x8232ff80(d, i), called in death state 8): flung up from
#   body + (2d / 3d, -25), at t > 20 (+ rand(5, 10) for piece 5) they burst into 3 smoke emitters, hide and play SE 0x64 SE_EN_MOLDCORPS_OUT.
# Units: px and frames (both routines step once per Think, no dt). Depth (part vt+0x78 -> sprite +0x60): threads 1.1, caps 0.8, both below every
# other layer-3 item (enemies 10000): DrawOrder.ENEMY_BACK. A part is the enemy's: it runs itself, skips frames where the Think does not run
# (inactive / petrified enemy) and frees itself when its flight ends or the enemy node is gone.
class_name MoldPart extends Sprite2D

const FRAME_THREAD := 50          # 0x82242c88(this, 0x32)
const FRAME_CAP := [53, 52]       # part 4: 0x35, part 5: 0x34
const THREAD_ANGLE := [50, 70, 110, 130]   # deg, stack table in 0x8232fa00 (li 0x32 / 0x46 / 0x6e / 0x82), minus 90
const T_STEP := 0.800000011920929 # thread counter +0x10 += 0.8 per call (0x821c497c, float32)
const RISE_FADE_T := 200.0        # t > 200 -> fade += 8 per call (0x821d7aa4, 0x821c0328)
const SE_OUT := 0x64              # SE_EN_MOLDCORPS_OUT (0x82250ad8(100, body x, body y))

var idx := 0                      # part index 0..5
var owner_ref: WeakRef = null     # the EnemyMoldyCorpse
var rng := RandomNumberGenerator.new()
# record (+0x00 pos is the node position)
var v := Vector2.ZERO             # +0x08 / +0x0c
var t := 0.0                      # +0x10
var ang := 0.0                    # +0x14 thread heading (rad)
var rise := 0.0                   # +0x18 thread rise speed (1.9 x +0x1c) / cap speed
var fade := 0.0                   # +0x20
var sway := -1                    # +0x28 sway sign (ctor -1)
var phase := 0                    # +0x2c cap phase 0 init, 1 flying, 2 done
var _stepped := -1                # physics frame of the last step (spawn + own _physics_process in the same frame)

static func _tex(dir: String, frame: int) -> Array:   # [texture, Vector2 ox/oy, width]
	var data = JsonCache.read(dir + "/object.json")
	var f = data.frames[frame]
	return [OpdLoader.held(dir + "/" + f.png), Vector2(f.ox, f.oy), float(f.w)]

static func _make(owner: Node2D, i: int, frame: int, flipped: bool) -> MoldPart:
	var p := MoldPart.new()
	p.idx = i
	p.owner_ref = weakref(owner)
	p.rng.seed = owner.rng.randi()
	var tx := _tex(owner.asset_dir, frame)
	p.texture = tx[0]
	p.material = owner.spr.material
	p.centered = false
	p.flip_h = flipped   # part vt+0x70(2): the cell mirrored about the part origin
	p.offset = Vector2(-(tx[1].x + tx[2]) if flipped else tx[1].x, tx[1].y)
	p.z_index = DrawOrder.ENEMY_BACK if i < 4 else DrawOrder.ENEMY_BACK - 1   # depth 1.1 above 0.8
	owner.get_parent().add_child(p)
	return p

# 0x8232fa00 first call (t <= 0): spawn thread i at the body and run its first step.
static func thread(owner: Node2D, i: int, flipped: bool) -> MoldPart:
	if owner == null or owner.get_parent() == null:
		return null
	var p := _make(owner, i, FRAME_THREAD, flipped)
	p.position = owner.position + Vector2(0.0, -15.0)          # body part 0 - (15, 15, 15, 15) (0x821f8a70)
	p.v = Vector2(0.0, p.rng.randf_range(-1.5, -1.3)).normalized()   # normalize((0, rand(-1.5, -1.3))) (0x82454930) = (0, -1)
	var k := p.rng.randf_range(0.5, 1.0)                        # +0x1c
	p.rise = k * 1.9                                             # +0x18 (0x821dfea0)
	p.ang = deg_to_rad(p.rng.randf_range(-10.0, 10.0) + THREAD_ANGLE[i] - 90.0)
	p._step()
	return p

# 0x8232ff80 phase 0 (death sub 0): cap piece i (4 / 5) with d = -dir (4) / dir (5).
static func cap(owner: Node2D, i: int, d: float, flipped: bool) -> MoldPart:
	if owner == null or owner.get_parent() == null:
		return null
	# piece 4 mirrored when d < 0, piece 5 when d > 0 (vt+0x70(2)); otherwise it keeps the flip Init gave it
	var fl := flipped or (i == 4 and d < 0.0) or (i == 5 and d > 0.0)
	var p := _make(owner, i, FRAME_CAP[i - 4], fl)
	p.position = owner.position + Vector2(d * (2.0 if i == 4 else 3.0), -25.0)   # 0x821d8f38 / 0x821be748, y - 25 (0x821f89c0)
	var r := p.rng.randf_range(0.2, 0.6)
	p.v = Vector2(r * d, -1.0 - r).normalized()
	p.rise = float(i - 4) * 0.1 + 3.0                            # +0x18 = (i - 4) x 0.1 + 3 (0x821037d8, 0x821be748)
	p.phase = 1
	p._stepped = Engine.get_physics_frames()   # phase 0 does not move it; phase 1 starts with the next Think
	return p

func _physics_process(_dt: float) -> void:
	var o = owner_ref.get_ref() if owner_ref != null else null
	if o == null or not is_instance_valid(o) or not o.is_inside_tree():
		queue_free()
		return
	if not o.active or o.petrified:   # the Think (which calls the part routines) is skipped
		return
	if _stepped == Engine.get_physics_frames():
		return
	_step()

func _step() -> void:
	_stepped = Engine.get_physics_frames()
	if idx < 4:
		_thread_step()
	else:
		_cap_step()

# 0x8232fa00 per call (listing 0x8232fc34..0x8232ff6c, VMX lanes from the overlay).
func _thread_step() -> void:
	if (sway < 0 and ang < -PI / 4.0) or (sway > 0 and ang > PI / 4.0):   # +-0.785398 (0x821df73c / 0x821d536c)
		sway = -sway
	ang += float(sway) * 0.04 * rng.randf_range(0.1, 1.0)                 # 0x821d5368, rand(0.1, 1)
	# sprite rotation vt+0x64 = -50 deg - ang (0x821dfea8); the exe angle is y-up (rotateNeedle: a growing angle turns counter-clockwise on
	# screen, V-OBSERVED), Godot's is y-down: rotation = 50 deg + ang
	rotation = deg_to_rad(50.0) + ang
	v.x = cos(ang - PI / 2.0)                                              # 0x82755460 = cos (even function)
	position.x += v.x * rng.randf_range(0.5, 1.5)
	position.y += v.y * rise + t * 0.012 - sin(ang) * 0.6                 # 0x821dfeac, 0.6 x cos(ang - pi/2) (0x821c5144)
	if t > RISE_FADE_T:
		fade += 8.0
	var a := int(255.0 - fade)
	if a < 0:   # colour alpha 0 and hidden (vt+0x8c, vt+0x20(0)); t keeps growing so it never comes back: done
		queue_free()
		return
	modulate = Color(1, 1, 1, float(a & 0xff) / 255.0)                     # colour 0xFFFFFF00 | alpha byte
	t += T_STEP

# 0x8232ff80 phase 1 (listing 0x82330004..0x82330308).
func _cap_step() -> void:
	if phase != 1:
		queue_free()
		return
	position.x += v.x
	position.y += v.y * rise + t * 0.05                                    # 0x821bfa40
	var lim := rng.randf_range(5.0, 10.0) * float(idx - 4) + 20.0          # rand(5, 10) x (i - 4) + 20 (0x821d8700, 0x82103b00, 0x820f8cdc)
	if t > lim:
		for k in 3:
			if t > float(k) * 5.0:
				var off := Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
				smoke(get_parent(), position + off)
		visible = false   # t > 20 (always true here): vt+0x20(0)
		if t > 15.0:      # 0x821c4528
			var o = owner_ref.get_ref() if owner_ref != null else null
			SePlayer.enemy_play(self, SE_OUT, o.position if o != null else position)
			phase = 2
			queue_free()
			return
	t += 1.0

# 0x82330600: burst emitter 0x82228780 at `at`, radius 15, 0.5 s, 20 objects of factory 0x823306e0. The emitter keeps its default layer 3 and
# depth 25000 (global 0x82920c08), and its position step 0x8222a730 sets each object's scale to the emitter's +0x2c = 1.0 (vt+0x28).
static func smoke(parent: Node, at: Vector2) -> FxBurst:
	return FxBurst.start(parent, at, 15.0, 0.5, 20, func(p: Vector2) -> void: smoke_puff(parent, p))

# 0x823306e0 -> p_com00 effect 0x8222dd18: anim 0x21 ani_smoke02 (looping, +0x68 = 1) for life rand(0.2, 1.08) s, colour 0xFFFFFF with alpha byte =
# low byte of rand(-176, -1) (int rand [lo, hi): 80..254) fading linearly to 0 over the life (mode 5: bit 1 alpha, bit 4 scale 1 -> 0.01 / 0.01 = 1),
# velocity (0, -rand(10, 50)) px/s, no acceleration.
static func smoke_puff(parent: Node, at: Vector2) -> FxSprite:
	if parent == null or not is_instance_valid(parent):
		return null
	var s := FxSprite.spawn(parent, 0x21, at, true)
	if s == null:
		return null
	var r := RandomNumberGenerator.new()
	r.randomize()
	s.life = r.randf_range(0.2, 1.08)
	s.alpha = float((r.randi_range(-176, -2)) & 0xff) / 255.0
	s.fade_out = true
	s.modulate.a = s.alpha
	s.vel = Vector2(0.0, -r.randf_range(10.0, 50.0))
	s.z_index = DrawOrder.EFFECT_ORTHO
	s.material = FxSprite._shifted_material(0xfe)   # +0x58 / sprite +0x54 (0x82330810): the smoke's row 105 two rows back = violet
	return s
