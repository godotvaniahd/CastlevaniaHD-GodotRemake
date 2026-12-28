# Soma's Gurkha Master soul: one boomerang knife (SO-B2-1, docs/attacks/soul/gurkha-master.md; spawned by SomaSoulAttack for local 0x11).
# Sprite p_troop frame 0x13 by its pivot (the frame faces left, flipped when facing right), depth band 25000, angle += -dir x 10 pi dt (exe angle: positive =
# counter-clockwise on screen, Godot rotation = -angle). State 0: out at (520 dir, 0) braking 1040 px/s^2 for 0.5 s; state 1: homes on Soma's body centre
# (speed min(|v| + 1040 dt, 520)), caught within |d| < speed dt; states 2 / 3 fade 1 - 5 t, removed at 0.2 s; life > 60 s -> state 3. The box is one 22 x 22 square at
# pos + (-15 cos a, -15 sin a) in every state, piercing. Blocked by a tile at pos + normalize(v) x 25 or an enemy guard region (flag 0x10): stop, spark, state 2.
# Rule 9: BREAKABLE NO (flags 0x80020022 bit 3 clear, no hurt box, no HP): pierces breakable enemy shots, no reaction.
class_name SomaSoulGurkha extends Node2D
const DIR := "res://assets/enemies/troop"
const FRAME := 0x13
const SPEED := 520.0
const BRAKE := 1040.0
const OUT_TIME := 0.5
const PROBE := 10.0
const BOX := 22.0
const BOX_ORBIT := 15.0
const SPIN := 10.0 * PI
const SE := 0xcb
const SE_EVERY := 0.2
const FADE := 0.2
const LIFE := 60.0
const SPAWN_OFFSET := Vector2(3.0, -14.0)
const FLAGS := 0x80020022
const KNOCK := 200.0

var dir := 1
var power := 0.0
var vel := Vector2.ZERO
var angle := 0.0                  # exe angle
var state := 0
var clock := 0.0
var life := 0.0
var se_t := 0.0
var dead := false
var alpha := 1.0
var owner_point := Callable()     # () -> Soma's body centre, null when gone (no owner: the velocity keeps its direction)
var stage_hit: StageHit = null
var is_solid := Callable()        # fallback probe for the host (CharacterSpells fills it)
var spr: Sprite2D = null

func setup_soul(_level: int, p_facing: int, dmg: float) -> void:
	dir = -1 if p_facing < 0 else 1
	power = dmg
	vel = Vector2(SPEED * dir, 0.0)
	set_meta("hit_flags", FLAGS)
	set_meta("knock_speed", KNOCK)

func place(cast_point: Vector2) -> void:
	position = cast_point + Vector2(SPAWN_OFFSET.x * dir, SPAWN_OFFSET.y)

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO
	spr = SomaSoulFx.frame_sprite(DIR, FRAME, dir > 0)
	if spr != null:
		add_child(spr)
		spr.rotation = -angle

func _blocked(p: Vector2) -> bool:
	if stage_hit != null:
		return stage_hit.solid(int(floor(p.x)), int(floor(p.y)))
	return is_solid.is_valid() and is_solid.call(p)

func _stop(at: Vector2) -> void:
	vel = Vector2.ZERO
	state = 2
	clock = 0.0
	AttackFx.stop_spark(self, get_parent(), at)

# Called by the host walk when the hit enemy region was a guard region (flag 0x10): the victim already took the hit.
func _on_solid() -> void:
	if state <= 1:
		_stop(position + vel.normalized() * PROBE)

func on_hit(_e) -> void:   # no reaction: pierces
	pass

func box_center() -> Vector2:
	return position + Vector2(-BOX_ORBIT * cos(angle), -BOX_ORBIT * sin(angle))

func hit_rects() -> Array:
	if dead:
		return []
	return [Rect2(box_center() - Vector2(BOX, BOX) * 0.5, Vector2(BOX, BOX))]

func step(dt: float) -> void:
	if dead:
		return
	position += vel * dt
	angle += -float(dir) * SPIN * dt
	life += dt
	match state:
		0, 1:
			se_t += dt
			if se_t >= SE_EVERY:
				se_t -= SE_EVERY
				Player.attack_se(self, SE, position)
			if vel != Vector2.ZERO and _blocked(position + vel.normalized() * PROBE):
				_stop(position + vel.normalized() * PROBE)
			elif state == 0:
				if clock >= OUT_TIME:   # tested before the brake: the turning update leaves the speed alone (code run 2026-12-28)
					state = 1
					clock = 0.0
				else:
					clock += dt
					if vel != Vector2.ZERO:
						vel += vel.normalized() * -BRAKE * dt
			else:
				var speed := minf(vel.length() + BRAKE * dt, SPEED)
				var c = owner_point.call() if owner_point.is_valid() else null
				if c == null:
					vel = vel.normalized() * speed
				else:
					var d: Vector2 = (c as Vector2) - position
					vel = d.normalized() * speed
					if d.length() < speed * dt:
						position = c
						vel = Vector2.ZERO
						state = 2
						clock = 0.0
			if life > LIFE and state <= 1:
				state = 3
				clock = 0.0
		_:
			clock += dt
			alpha = maxf(1.0 - 5.0 * clock, 0.0)
			if clock >= FADE:
				_finish()
				return
	if spr != null:
		spr.rotation = -angle
		spr.modulate.a = alpha

func _finish() -> void:
	dead = true
	queue_free()

func remove() -> void:
	_finish()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
