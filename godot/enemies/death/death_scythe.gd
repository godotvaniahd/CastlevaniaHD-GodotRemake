# Death's shared scythe (class 0x824efe18 / 0x824eff68, vtable 0x821ecf58, update 0x824f0360; the same object class as Charlotte's Deathscythe, here the enemy
# kinds 2 / 3 / 4 on the p_sgami00 set). Read 2026-11-09 (docs/enemies/death.md "Shots", docs/attacks/spell/deathscythe.md); CONFIRMED unless tagged.
# - kind 2 (states 4 / 12 stream, spawn 0x822c2c88) and 4 (state 9 sweep, 0x822c30c0): appear anim 0x1e (kama1_kirakira, one shot, SE 0x178 once), then wait 1.0 s (kind 4:
#   0.1 s) spinning in place, then fly straight at 96 px/s (0x821f9290) along the heading for 10 s (0x82103b00); the spin adds w rad per frame, w += 0.5 dt up to 0.4,
#   minus on the flipped side; after the flight the appear anim plays reversed (the vanish), then the object is removed.
# - kind 3 (homing toss 0x822c3198, off-room punishment 0x822c6498): the same appear / wait; the velocity is heading x s with s += 48 dt up to 96 (0x821c0324 / 0x821d0cc4);
#   for the first 2.0 s of the flight (0x821d8f38) the heading turns toward the target's live point: heading.rotated(heading.angle_to(dir) x dt)
#   (0x825c0d50 = signed angle, 0x8236e4f8 = rotated; CONFIRMED RE pass 3); the start heading is dir_to_target.rotated(pi - start angle) (0x824f0080, CONFIRMED RE pass 3).
#   Spin (RE pass 7): exe angle += w per update (flipped: -= w); Godot rotation = -exe angle.
# - flags 0x40000029, power ATK x 0.75 (0x82103380), re-hit 0.5 s (toss) / 0.25 s (off-room); no tile callback for kinds >= 2 (passes walls).
# - BREAKABLE (rule 9: yes): the hurt callback 0x824f08e8 -> 0x824f0a80 pops it on a player hit (flag 0x8 region): effect 0x8222d4d0, SE 0x177, removed.
class_name DeathScythe extends EnemyProjectile

const DIR := "res://assets/enemies/boss_sgami00"
const ANIM := 0x1e
const SPEED := 96.0
const FLY := 10.0
const WAIT := 1.0
const WAIT_K4 := 0.1
const SPIN_ACC := 0.5
const SPIN_MAX := 0.4
const HOME_T := 2.0
const RAMP := 48.0
const SE_APPEAR := 0x178
const SE_BREAK := 0x177
const BOX_FRAME_HALF := 8.0   # frame 16 box {-8, -8, 16, 16}

static var _sf: SpriteFrames = null
static var _mat: Material = null

var kind := 2
var heading := Vector2.RIGHT
var flipped := false
var rehit := 0.5
var player_rehit: float:   # +0x114
	get: return rehit
var flags := 0x40000029
var boss: Node = null
var target: Node2D = null       # kind 3 homing
var start_angle := 0.0
var state := 0                  # +0x164: 0 appear, 1 wait, 2 fly, 3 vanish, 4 gone
var t := 0.0                    # +0x17c
var w := 0.0                    # +0x178
var speed_scale := 0.0          # +0x180
var home_t := 0.0               # +0x190
var part: DeathPart = null
var se_done := false

func _init() -> void:
	harmful = false   # until its own code switches it on

static func frames() -> SpriteFrames:
	if _sf == null:
		_sf = OpdLoader.load_object(DIR)
		_sf.set_meta("asset_dir", DIR)
		_mat = OpdLoader.make_material(DIR)
	return _sf

static func make(p_kind: int, at: Vector2, p_heading: Vector2, p_flip: bool, p_atk: float, p_boss: Node) -> DeathScythe:
	var s := DeathScythe.new()
	s.kind = p_kind
	s.position = at
	s.heading = p_heading
	s.flipped = p_flip
	s.atk = p_atk
	s.boss = p_boss
	return s

func _ready() -> void:
	z_index = DrawOrder.FRONT + 6   # 0x824eff68: layer 5, depth 25065
	var fr := frames()
	part = DeathPart.make(fr, _mat, 1.0, 0)
	part.visible = true
	add_child(part)
	part.play_anim(ANIM, false, true)
	SePlayer.play(SE_APPEAR, position)
	se_done = true
	if kind == 3 and target != null and is_instance_valid(target):   # 0x824f0080: start away from the target, turned by pi - the start angle
		var d := (_tp() - position).normalized()
		heading = d.rotated(PI - start_angle)

func _tp() -> Vector2:
	return target.target_point() if target.has_method("target_point") else target.position

## Frame boxes of the current step, centred on the object (the sprite rotates, the box does not: INFERRED as for Charlotte's scythe).
func hurt_rect() -> Rect2:
	if dead or state == 0 or state >= 3:
		return Rect2(position, Vector2.ZERO)
	return Rect2(position - Vector2(BOX_FRAME_HALF, BOX_FRAME_HALF), Vector2(2.0 * BOX_FRAME_HALF, 2.0 * BOX_FRAME_HALF))

func hit_rects() -> Array:
	if dead or state == 0 or state >= 3:
		return []
	return [hurt_rect()]

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if dead or state >= 3:
		return 0.0
	_pop()
	return 0.0

func _pop() -> void:   # 0x824f0a80
	dead = true
	harmful = false
	state = 4
	SePlayer.enemy_play(self, SE_BREAK, position)
	if get_parent() != null:
		FxSprite.spark_back(get_parent(), 0, position - Vector2(8, 8))
	queue_free()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if state >= 1 and state <= 3:
		w = minf(w + SPIN_ACC * dt, SPIN_MAX)
		var r := w * dt * 60.0 * (-1.0 if flipped else 1.0)   # 0x824f0360: exe angle + w (flipped - w)
		part.rotation -= r   # Godot rotation = -exe angle (FACTS "Sprite angle handedness"): unflipped spins counter-clockwise
	match state:
		0:
			if not part.busy:
				state = 1
				harmful = true
		1:
			t += dt
			if t > (WAIT_K4 if kind == 4 else WAIT):
				t = 0.0
				state = 2
				if kind != 3:
					vel = heading * SPEED
		2:
			t += dt
			if kind == 3:
				home_t += dt
				if home_t < HOME_T and target != null and is_instance_valid(target):
					var d := (_tp() - position).normalized()
					var ang := heading.angle_to(d)
					heading = heading.rotated(ang * dt).normalized()
				speed_scale = minf(speed_scale + RAMP * dt, SPEED)
				vel = heading * speed_scale
			position += vel * dt
			if t > FLY:
				state = 3
				harmful = false
				part.play_anim(ANIM, false, true, true)
		3:
			position += vel * dt   # the speed stays: it drifts on while the anim runs backwards
			if not part.busy:
				state = 4
		_:
			dead = true
			queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824f09b0): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x824f09b0 -> 0x824f0a80): it bursts.
func on_player_hit() -> void:
	on_guarded()
