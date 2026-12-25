# Harpy knife: object 0x19c, vtable 0x821ec378 (docs/enemies/harpy.md "Knife"): init 0x824d78e0, update 0x824d7a60, room probe vt+0x6c
# 0x824d7f68, hit 0x824d8138. Sprite: the harpy OPD (load 0x824d7858 asks `skill/harpy/p_harpy.opd`, which the game files do not have;
# Godot draws harpy frame 17, the 16 x 24 feather knife with a 10 x 10 box: load index 0x11, the registry resolves the missing file to the enemy OPD, CONFIRMED). Owned by the enemy: hurts players through
# stage.bones (harmful, dead, atk, flags, hit_rects()).
# State 0: sprite angle = heading angle. State 1: v = heading x 600 (+0x188, VMX listing 0x824d7e2c), the sprite spins 0.5 rad per frame;
# after 10 s it fades (alpha -= int(480 dt) per frame) and goes at 0. A tile contact (vt+0x6c) with another room 40 px ahead -> state 3: hit off,
# v = (+-120 along its x, -160), gravity 588 / s^2 up to vy 300, spin 31.4 rad / s, alpha 255 - (425 t - 255), gone after 0.6 s.
class_name EnemyHarpyKnife extends Node2D

const DIR := "res://assets/enemies/harpy"
const FRAME := 17
const SPEED := 600.0            # 0x821c6d4c
const SPIN := 0.5               # 0x82103838 / 0x821d89e8 per 60 Hz frame
const LIFE := 10.0              # 0x82103b00
const FADE := 480.0             # 0x821035e8
const AHEAD := 40.0             # 0x821f8910
const PROBE := 10.0             # tile probe +0x34 = unit(v) x 10 (0x824d7a60)
const BOUNCE := Vector2(120, -160)   # 0x821c3110, 0x821c3114
const BOUNCE_G := 588.0114      # 0x821df910
const BOUNCE_VY := 300.0        # 0x821d9470
const BOUNCE_SPIN := 31.41593   # 0x821df978
const BOUNCE_T := 0.6           # 0x821c5144
const BOX := Vector2(10, 10)

var atk := 0.0
var flags := 0x40000001
var harmful := true
var dead := false
var heading := Vector2.RIGHT
var vel := Vector2.ZERO
var state := 0
var t := 0.0
var fade := 0.0
var room_at: Callable = Callable()
var is_solid := Callable()      # StageHit.point
var room := -1
var spr := Sprite2D.new()

static func make(at: Vector2, dir: Vector2, p_atk: float) -> EnemyHarpyKnife:
	var k := EnemyHarpyKnife.new()
	k.position = at
	k.heading = dir.normalized()
	k.atk = p_atk
	k.z_index = DrawOrder.EFFECT_ORTHO   # depth 25000 (0x824d78e0): in front of the players
	return k

func _ready() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")) if FileAccess.file_exists(DIR + "/object.json") else null
	if data != null and FRAME < data.frames.size():
		var f = data.frames[FRAME]
		spr.texture = load(DIR + "/" + f.png)
		spr.material = OpdLoader.make_material(DIR)
		spr.centered = false
		spr.offset = Vector2(f.ox, f.oy) - Vector2(8, 8)   # drawn about its box centre (3 + 5, 3 + 5)
	add_child(spr)
	room = room_at.call(position) if room_at.is_valid() else 0
	rotation = -heading.angle()   # angle = acos(x), negative for a heading upwards (0x824d7a60 state 0), counter-clockwise

func hit_rects() -> Array:
	if dead or not harmful or state == 3:
		return []
	return [Rect2(position - BOX * 0.5, BOX)]

# A hit on the player (hit handler vt+0x30 0x824d8138 -> damaged slot vt+0x84 0x824d83d0): in state 1 it goes to state 3, the harmless bounce, with the
# x velocity sign from the hit (CONFIRMED 0x824d83d0: with no push vector the exe negates its own velocity, so the knife carries forward and pops up;
# the push-nonzero branch, v.x = 120 x -sign(push.x), is not plumbed here; PS3-harpy-2).
func on_player_hit() -> void:
	if state == 1 and not dead:
		_bounce(-1.0 if heading.x < 0.0 else 1.0)

func _bounce(side: float) -> void:
	state = 3
	t = 0.0
	harmful = false
	vel = Vector2(BOUNCE.x * side, BOUNCE.y)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if state == 0:
		state = 1
	if state == 1:
		vel = heading * SPEED
		rotation -= SPIN * signf(heading.x if heading.x != 0.0 else 1.0)   # angle += 0.5 to the right, counter-clockwise
		t += dt
		if t > LIFE:
			harmful = false
			fade += int(dt * FADE)
			modulate.a = maxf(255.0 - fade, 0.0) / 255.0
			if fade >= 255.0:
				dead = true
		position += vel * dt
		if ShotTileHit.touch(is_solid, position + heading * PROBE) != 0 and room_at.is_valid() and room_at.call(position + vel.normalized() * AHEAD) != room:   # the slot runs on a tile contact only
			_bounce(-1.0 if heading.x < 0.0 else 1.0)
	elif state == 3:
		if vel.y < BOUNCE_VY:
			vel.y += BOUNCE_G * dt
		rotation -= (1.0 if vel.x < 0.0 else -1.0) * BOUNCE_SPIN * dt
		t += dt
		modulate.a = clampf(255.0 - t * 425.0, 0.0, 255.0) / 255.0   # colour word -0x100 - int(425 t - 255): alpha 255 - 425 t
		position += vel * dt
		if t > BOUNCE_T:
			dead = true
	if dead:
		queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824d83d0): the shot touched Alucard's guard region.
## AL-P3-2 (shield.md "Route order"): the velocity the guard route leaves: knock x unit(vel) while knock > 0 and vel != 0, else reversed.
static func guard_velocity(vel: Vector2, knock: float) -> Vector2:
	if knock > 0.0 and vel != Vector2.ZERO:
		return vel.normalized() * knock
	return -vel

func on_guarded(knock := 0.0) -> void:   # vt+0x84 0x824d83d0 on the new velocity: bounce vx = 120 x sign(vx) (vx >= 0 -> +120), vy = -160
	if state == 1 and not dead:
		var nv := guard_velocity(heading * SPEED, knock)
		_bounce(1.0 if nv.x >= 0.0 else -1.0)

func on_guarded_second() -> void:   # the shot's own route: reversed, knock ignored
	on_guarded(0.0)
