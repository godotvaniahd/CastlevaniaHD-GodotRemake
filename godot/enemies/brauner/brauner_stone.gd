# Brauner's petrify child (class 0x824a90f8, vtable 0x821eaba8, 0x200 bytes; docs/enemies/brau.md "Stage F"; read 2026-11-14 from re/xe_decompiled.c + ppcd listings, CONFIRMED unless tagged).
# Made by the petrify shot's vt+0x64 0x824a85e0: one per puff of the shot (flag +0x1b8) while fewer than 6 exist, at the shot point; velocity (+0x1a8 / +0x1ac) and
# vertical accel (+0x1b4) = pair i of the 7 the aux 0x82269cc0 rolls when it builds the shot (roll_pairs); DEF (+0x1bc) = Brauner +0xb0, resist (+0x1e6, 0x16 bytes)
# = Brauner +0xc4, power +0x110 = the shot's +0x110 = 0 (never set for the stone: the 1-damage floor of 0x82227b70), HP 20 (Init 0x824a9430: +0x4c <= 0 -> 20).
# Sprite p_sekika (anims 0 -> 1 -> 2, 3 = break), flipped by the side flag; an afterimage trail 0x82250a78 started with 0x82233d28(0.3, 1.0, 0.1), anim synced.
# Update 0x824a9568 (+0x194): 0 SE 0x13f, scale 0, -> 1; 1 scale += 10 dt (cap 1), vy x 0.85 per frame until |vy| <= 8 (then vy 0, life 7 s) -> 2; 2 SE 0x140 every
# 60 ticks, vx constant, vy += accel per frame clamped to +-120 (+-150 on Hard), accel flips sign at the cap (a bob), fades 600 / s (boxes off) once the room at
# (x, start y) differs from the start room or the 7 s life ran out; 3 knocked (hit: v = unit(knock dir) x 58, 0x824aa6a8), v x 0.95 per frame until |v| <= 5 -> 2;
# 4 broken (vt+0x88 0x824aa758: trail stop, boxes off): anim 3, v x 0.85 per frame, alpha -= 200 / s, every frand(-0.05, 0.05) + 0.2 s the Une-style debris +
# p_com00 puff pair (0x824aac00 / 0x824aae38); 5 removed.
# Box (vt+0x78 0x824aa7d0): while alpha >= 127.5 and +0xc0 is set, a square of half size scale x 10 around the point, flags +0xb0 = 0x40000002 (base ctor 0x82481d60,
# enemy owner) | 0x8008 (ctor) = 0x4000800a: an enemy attack that petrifies (0x8000) and that player attacks can hit (bit 3). Rule 9: BREAKABLE (hit callback 0x824aa358:
# attacker bits 0..2 vs our bit 3; damage 0x82227b70(power, DEF, flags, resist); HP <= 0 -> state 4).
class_name BraunerStone extends EnemyProjectile

const DIR := "res://assets/enemies/sekika"
const FLAGS := 0x4000800a
const HP_MAX := 20.0          # 0x820f8cdc
const KNOCK := 300.0          # 0x821f8d70
const LIFE := 7.0             # 0x821d87bc
const CAP := 120.0            # 0x821c3110
const CAP_HARD := 150.0       # 0x821c4468
const SE_SPAWN := 0x13f
const SE_HUM := 0x140

var vel_t := Vector2.ZERO     # +0x1a8 / +0x1ac
var accel := 0.0              # +0x1b4
var start := Vector2.ZERO     # +0x1a0 / +0x1a4
var side := false             # +0x19c (Brauner's flip flag)
var def := 0.0                # +0x1bc
var resist: Array = []        # +0x1e6
# atk: +0x110 (0 for Brauner's stone)
var flags := FLAGS
var hp := HP_MAX              # +0x4c
var hard := false
var room_at: Callable = Callable()
# dead: removed (state 5)
var broken := false           # +0x1e4
var state := 0                # +0x194
# vel: +0x44
var scale_v := 0.0            # +0x1d0
var t := 0.0                  # +0x1c4
var t2 := 0.0                 # +0x1c8 (life in state 2, puff clock in state 4)
var alpha := 255.0            # +0x1e0
var boxes_on := true          # +0xc0
var hit_from := Vector2.INF   # HitCheck.mark_attack (unused: the knock uses the region vector, else the hit direction)
var hit_knock := 0.0
var hit_vec := Vector2.ZERO   # attacking region +0x20
var part: BraunerShot.Part = null
var trail: AfterimageTrail = null
var _r0 := 0

static var _sf: SpriteFrames = null
static var _mat: Material = null
static var _data: Dictionary = {}

# Aux 0x82269cc0 (listing of the stone build): for i = 0..6, s = +1 when Brauner's body is flipped, else -1; rand(a, b) = a + r % (b - a):
# vx = rand(-200, 200) x 0.1 + 60 s; one coin rand(0, 2): 0 -> vy = rand(-2000, 2000) x 0.1 - 250, accel = rand(-20, 20) x 0.1 + 4; 1 -> vy = ... + 250, accel = ... - 4;
# Hard (save +0xfc4): vx, vy x 1.5 (0x821f8b20). Pair 1 -> child +0x1a8 / +0x1ac, pair 2 = (0, accel) -> +0x1b0 / +0x1b4.
static func roll_pairs(facing: int, p_hard: bool) -> Array:
	var out: Array = []
	for i in 7:
		var vx := randi_range(-200, 199) * 0.1 + 60.0 * float(facing)
		var vy: float
		var ay: float
		if randi_range(0, 1) == 0:
			vy = randi_range(-2000, 1999) * 0.1 - 250.0
			ay = randi_range(-20, 19) * 0.1 + 4.0
		else:
			vy = randi_range(-2000, 1999) * 0.1 + 250.0
			ay = randi_range(-20, 19) * 0.1 - 4.0
		if p_hard:
			vx *= 1.5
			vy *= 1.5
		out.append([Vector2(vx, vy), ay])
	return out

func _ready() -> void:
	if _sf == null:
		_sf = OpdLoader.load_object(DIR)
		_mat = OpdLoader.make_material(DIR)
		_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	z_index = DrawOrder.FRONT + 1   # 0x824a9430: layer 5
	start = position
	part = BraunerShot.Part.new()
	part.setup(DIR, _data)
	add_child(part)
	part.set_anim(0, false)
	_r0 = _room_of(start)

func _room_of(p: Vector2) -> int:
	if room_at.is_valid():
		return int(room_at.call(p))
	return 1 if (is_solid.is_valid() and is_solid.call(p)) else 0   # tests / render: the floor stands for a room edge

func _box() -> Rect2:
	var hs := scale_v * 10.0   # 0x82103b00
	return Rect2(position - Vector2(hs, hs), Vector2(hs, hs) * 2.0)

func hit_rects() -> Array:
	if dead or not boxes_on or alpha < 127.5:   # 0x821ec750
		return []
	return [_box()]

func hurt_rect() -> Rect2:
	if dead or not boxes_on or alpha < 127.5:
		return Rect2(-1e9, -1e9, 0.0, 0.0)
	return _box()

# Hit callback 0x824aa358 (the re-hit list +0x164 is the caller's): knock = the attacking region's vector when non-zero, else the hit direction; v = unit x 300, state 3;
# damage 0x82227b70(power, DEF, flags, resist) off HP with the damage number and the hit spark; HP <= 0 the first time -> broken (vt+0x88).
var hit_at := Vector2.INF   # contact point of the coming hit (HitCheck.mark_object_contact)
func take_player_hit(power: float, p_flags: int, from: Vector2, _kick := false) -> float:
	if dead or not boxes_on:
		return 0.0
	var d := hit_vec if hit_vec != Vector2.ZERO else position - (hit_from if hit_from != Vector2.INF else from)
	vel = (d.normalized() if d != Vector2.ZERO else Vector2.RIGHT) * KNOCK
	state = 3
	hit_vec = Vector2.ZERO
	var dmg := float(int(CvDamage.player_hits_enemy(power, p_flags, def, HP_MAX, resist)))
	hp -= dmg
	var at := hit_at if hit_at.is_finite() else position
	hit_at = Vector2.INF
	if get_parent() != null:
		if dmg > 0.0:
			DamageNumber.spawn_hit(get_parent(), at, int(dmg))
		HitSpark.on_object(self, at, p_flags)
	if hp <= 0.0 and not broken:
		broken = true
		_break()
	return dmg

func _break() -> void:   # vt+0x88 0x824aa758
	if trail != null:
		trail.stop()
	boxes_on = false
	state = 4
	t = 0.0
	t2 = 0.0

func _colour(a: float) -> void:
	part.modulate = Color(1, 1, 1, clampf(a, 0.0, 255.0) / 255.0)

func _physics_process(dt: float) -> void:
	var f := dt * 60.0
	part.tick()
	match state:
		0:
			SePlayer.enemy_play(self, SE_SPAWN, position)
			part.scale = Vector2.ZERO
			part.set_flip(side)
			part.visible = true
			vel = vel_t
			trail = AfterimageTrail.new()
			trail.setup(_sf, 0, _mat)
			trail.start(0.3, 1.0, 0.1)
			trail.z_index = -1
			add_child(trail)
			state = 1
		1:
			scale_v = minf(scale_v + 10.0 * dt, 1.0)
			part.scale = Vector2(scale_v, scale_v)
			vel_t.y *= pow(0.85, f)
			vel = vel_t
			if absf(vel_t.y) <= 8.0:
				scale_v = 1.0
				t = 0.0
				t2 = LIFE
				vel_t.y = 0.0
				part.scale = Vector2.ONE
				state = 2
		2:
			if int(t * 60.0) % 60 == 0:
				SePlayer.enemy_play(self, SE_HUM, position)
			if part.anim == 0 and part.done:
				part.set_anim(1, false)
				trail.set_anim(1)
			elif part.anim == 1 and part.done:
				part.set_anim(2, true)
				trail.set_anim(2)
			t += dt
			var cap := CAP_HARD if hard else CAP
			vel_t.y = clampf(vel_t.y + accel * f, -cap, cap)
			if (vel_t.y >= cap and accel > 0.0) or (vel_t.y <= -cap and accel < 0.0):
				accel = -accel   # 0x821f8a50 = -1
			vel = vel_t
			if _room_of(Vector2(position.x, start.y)) != _r0 or t2 < t:
				trail.stop()
				boxes_on = false
				alpha -= 600.0 * dt
				_colour(alpha)
				if alpha <= 0.0:
					state = 5
			else:
				_colour(255.0)   # the colour is reset, +0x1e0 is not
		3:
			vel *= pow(0.95, f)   # 0x821f8ac0
			if vel.length() <= 5.0:
				state = 2
				vel_t.y = 0.0
		4:
			if part.anim != 3:
				part.set_anim(3, true)   # FUN_8225cec0(.., 3, 1, 0, 1): loop byte 1
			vel *= pow(0.85, f)
			t2 += dt
			var iv := randf_range(-0.05, 0.05) + 0.2
			if t2 > iv:
				_death_puff()
				t2 -= iv
			alpha -= 200.0 * dt
			_colour(alpha)
			if alpha <= 0.0:
				state = 5
		5:
			_end()
			return
	position += vel * dt
	if trail != null:
		trail.record(global_position, side, 0.0)

func _end() -> void:
	dead = true
	harmful = false
	queue_free()

# 0x824aac00: burst emitter 0x82228780 at (x, y + 10), radius 15, 0.05 s, 8 flame blobs (factory 0x824aaac0: drift (frand(-0.2, 0.2), frand(-1, -0.5)) px per tick,
# damping frand(0.85, 0.95) per axis, colour 0xFFCC7F99, fade after 1.2 s); 0x824aae38: at (x, y), radius 15, 0.05 s, 5 p_com00 anim 0 effects (0x824aad60: velocity
# (0, -0.5), acceleration (0, frand(-400, -100))). The same pair as the Une / Sniper death puffs.
func _death_puff() -> void:
	var par := get_parent()
	if par == null:
		return
	FxBurst.start(par, position + Vector2(0.0, 10.0), 15.0, 0.05, 8, func(p: Vector2) -> void:
		var blob := FxBlob.spawn(par, p, Vector2(randf_range(-0.2, 0.2), randf_range(-1.0, -0.5)), Vector2(randf_range(0.85, 0.95), randf_range(0.85, 0.95)), FxBlob.COLOR, 1.2)
		if blob != null:
			blob.z_index = DrawOrder.EFFECT)   # emitter layer 5 (0x824aac00)
	FxBurst.start(par, position, 15.0, 0.05, 5, func(p: Vector2) -> void:
		var fx := FxSprite.front(FxSprite.spark(par, 0, p))   # emitter layer 5 (0x824aae38)
		if fx != null:
			fx.vel = Vector2(0.0, -0.5)
			fx.accel = Vector2(0.0, randf_range(-400.0, -100.0)))
