# Astarte's charm heart (particle 0x824fba78, vtable 0x821ed7d0, size 0x1a4; sprite anim 2 "heart big", frames 16 / 17, box 0 of frame 16 (-6, -6, 12, 12)).
# docs/enemies/asyu.md Stage C6 (CONFIRMED). The charm wave (0x824fb160) creates every heart at the wave point W = P + (2 f, -45), hidden; the wave's
# release timer (0.7 / n s per heart, from the kiss) starts each one:
#   grow 0x824fc160: SE 0x136, scale = 5 t (vt+0x50), v = dir x 800, v += dir x (-4000) dt; at 0.2 s pos = W + 80 dir, v = 0, scale 1;
#   pause 0x824fc6c0: 0.1 s at rest;
#   fly 0x824fc738: dir = normalize(target - pos), SE 0x137 (per heart); v += dir x 1000 dt, |v| capped at 600; catch / hit query with box 0 at
#   pos + v dt (0x823c5098, flags 0x40000002). It does NOT end on a catch or a hit (vt+0x80 / 0x84 empty).
#   end (vt+0x6c 0x824fbff0, fly state only): (W.x - x) x vx < 0 (past the spawn x, moving outward) or the owner is gone -> 0x824fcfe8: 5 p_asyu
#   anim 4 / 5 sparkles (start time frand(0, 0.13), velocity (v + frand(-0.3 |v|, 0.3 |v|) per axis) x 0.5, acceleration = -velocity, life 0.5 s
#   alpha fade, layer 5, depth 25000 + i x 0.001), SE 0x16, removed.
# Target: fan A (behind her) P + (20 f, 20), fan B P + (-52 f, 20). Layer 5, depth 25000. A caught-type player takes 0 damage, a Charlotte-type
# (immune) player the wave power (0.5 x ATK). Rule 9: not breakable (flags 0x40000022 carry no bit 3).
# Godot: a heart still waiting for its release when the owner is removed frees itself (the waiting wave dies with her; INFERRED).
class_name AsyuHeart extends CharlotteSpellObj

const SPR := "res://assets/enemies/boss_asyu"
const ANIM := 2
const GROW := 0.2                 # 0x82103d38
const BURST_V := 800.0            # 0x821d64c4
const BURST_A := -4000.0          # 0x821e0054
const PAUSE := 0.1
const ACCEL := 1000.0             # 0x821f8ff0
const CAP := 600.0                # 0x821c6d4c
const HALF := 6.0
const SE_START := 0x136
const SE_FLY := 0x137
const SE_END := 0x16
const FLAGS := 0x40000022
const END_SPARKS := 5
const SPARK_LIFE := 0.5

enum {WAIT, GROW_S, PAUSE_S, FLY, END}

var atk := 0.0                    # wave power (0.5 x ATK)
var flags := FLAGS
var heading := Vector2.RIGHT      # burst direction (fan angle)
var start := Vector2.ZERO         # wave point W
var target_pt := Vector2.ZERO     # wave +0x178
var owner_boss: Node = null
var state := WAIT
var t := 0.0
var vel := Vector2.ZERO
var fly_dir := Vector2.RIGHT
var part: Dictionary = {}
var is_solid := Callable()        # unused: the heart has no tile end (kept for the spawner's interface)

static func make(at: Vector2, h: Vector2, target: Vector2, wave_power: float, boss: Node) -> AsyuHeart:
	var s := AsyuHeart.new()
	s.position = at
	s.start = at
	s.heading = h
	s.target_pt = target
	s.atk = wave_power
	s.power = wave_power
	s.owner_boss = boss
	s.z_index = DrawOrder.layer_depth(5, 25000.0)
	return s

func _ready() -> void:
	part = make_part(SPR, ANIM)
	part.spr.visible = false
	flip_part(part, heading.x < 0.0)   # vt+0x70(0 / 2) by the direction sign (0x824fbdb0)

func release() -> void:
	if state == WAIT:
		state = GROW_S
		t = 0.0
		fly_dir = heading
		vel = fly_dir * BURST_V
		scale = Vector2.ZERO
		part.spr.visible = true
		SePlayer.enemy_play(self, SE_START, position)

func _owner_gone() -> bool:
	return owner_boss == null or not is_instance_valid(owner_boss) or owner_boss.get("removed") == true

func hit_rects() -> Array:
	if dead or not harmful or state != FLY:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

# Exact test the damage code asks for: only a charm-immune player is hurt (the others are caught instead, 0 damage).
func hits_rect(rect: Rect2) -> bool:
	if dead or not harmful or state != FLY or _owner_gone():
		return false
	if not HitCheck.overlap(Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0), rect):
		return false
	for p in owner_boss.get("players"):
		if is_instance_valid(p) and p.has_method("body_rect") and p.body_rect() == rect:
			return owner_boss.immune(p) or SkeletonForm.is_skeleton(p)   # 0x824fbd10
	return false

func on_player_hit() -> void:
	pass   # vt+0x80 / 0x84 empty: a hit does not end the heart

func step(dt: float) -> void:
	if state != END and _owner_gone():   # Update 0x824fbec0: owner gone in any state forces the end burst
		_end()
		return
	if state != WAIT:
		tick_part(part, dt)
	match state:
		WAIT:
			pass
		GROW_S:
			t += dt
			if t >= GROW:
				position = start + heading * (BURST_V * GROW + 0.5 * BURST_A * GROW * GROW)   # = start + 80 dir
				vel = Vector2.ZERO
				scale = Vector2.ONE
				state = PAUSE_S
				t = 0.0
			else:
				scale = Vector2.ONE * (5.0 * t)
				position += vel * dt
				vel += fly_dir * BURST_A * dt
		PAUSE_S:
			t += dt
			if t >= PAUSE:
				state = FLY
				t = 0.0
				var d := target_pt - position
				fly_dir = d.normalized() if d.length() > 0.0001 else Vector2.ZERO
				SePlayer.enemy_play(self, SE_FLY, position)
		FLY:
			if _owner_gone() or (start.x - position.x) * vel.x < 0.0:
				_end()
				return
			vel += fly_dir * ACCEL * dt
			if vel.length() > CAP:
				vel = vel.normalized() * CAP
			var nxt := position + vel * dt
			if not _owner_gone():   # catch query at pos + v dt (0x823c5098)
				var box := Rect2(nxt - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)
				for p in owner_boss.get("players"):
					if is_instance_valid(p) and p.has_method("body_rect") and HitCheck.overlap(box, p.body_rect()) and owner_boss.catchable(p):
						owner_boss.catch_player(p)
			position = nxt

# 0x824fcfe8: five kirakira sparkles thrown off with half the heart's velocity, the acceleration = -velocity halves it again over their 0.5 s life
func _end() -> void:
	state = END
	harmful = false
	var par := get_parent()
	var sf_owner: SpriteFrames = AsyuFx.frames()
	var mat: Material = AsyuFx.material()
	var sp := vel.length()
	for i in END_SPARKS:
		var v := Vector2(vel.x + randf_range(-0.3 * sp, 0.3 * sp), vel.y + randf_range(-0.3 * sp, 0.3 * sp)) * 0.5
		var s := FxSprite.spawn_from(par, sf_owner, mat, 4 if randi() % 2 == 0 else 5, position, true, randf_range(0.0, 0.13))
		if s == null:
			continue
		s.vel = v
		s.accel = -v
		s.life = SPARK_LIFE
		s.fade_out = true
		s.z_index = DrawOrder.layer_depth(5, 25000.0 + i * 0.001)
	SePlayer.enemy_play(self, SE_END, position)
	dead = true
