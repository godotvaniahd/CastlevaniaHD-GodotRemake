# Astarte's sand whirl (swing B 3): spawner 0x82500728 (vtable 0x821ed990, size 0x194) at her point + (facing x 60, -38) releases 5 pieces
# (0x82500cc0, size 0x190, anim 0 "suna tatumaki" frames 9..12, 3 ticks each) one per 0.1 s (state 0x82500bb0, timer > 0.1). A piece flies along the heading
# at 300 px/s (0x821f8d70) for 3.0 s (0x821be748) with no tile test, scale 0.5 -> 2.0 over its first 0.6 s (0x821c5144, 0x821df980), bobs
# sin(4 pi t) x 20 x growth px and rolls -+30 deg (0x821f9a20 sibling 0x829004f4); then 0.1 s fade (0x82501780) and gone. Hit box half size
# (10 x scale, 20 x scale) at the sprite point (0x825011e8), flags 0x20000 (strong), power = her ATK x 1.25 (0x821c866c). Rule 9: not breakable (flags have no bit 3).
# Sounds 0x12e / 0x12f at the piece's end (0x82500bb0). docs/enemies/asyu.md "Stage B2".
class_name AsyuWhirl extends CharlotteSpellObj

const SPR := "res://assets/enemies/boss_asyu"
const ANIM := 0
const SPEED := 300.0
const LIFE := 3.0
const GROW := 0.6
const HALF_W := 10.0
const HALF_H := 20.0
const WOBBLE := 20.0
const ROLL := 0.5235988
const FADE := 0.1
const ALPHA := 144.0 / 255.0   # part colour 0xffffff90 (Load 0x82500ea8); the fade is (1 - 10 t) x 144
const FLAGS := 0x40020001
const SE_END_A := 0x12e
const SE_END_B := 0x12f

var atk := 0.0
var flags := FLAGS
var heading := Vector2.RIGHT
var t := 0.0
var fade_t := -1.0
var is_solid := Callable()   # StageHit.point
const PROBE := 10.0          # tile probe +0x34 = heading x 10 x scale (0x82501060)
var scale_v := 0.5
var part: Dictionary = {}
var waiting := true     # held by the spawner until its 0.1 s clock pops it
var _off := Vector2.ZERO

static func make(at: Vector2, h: Vector2, owner_atk: float) -> AsyuWhirl:
	var w := AsyuWhirl.new()
	w.position = at
	w.heading = h
	w.atk = owner_atk * 1.25
	w.power = w.atk
	w.z_index = DrawOrder.FRONT   # 0x82500ea8: layer 5, depth 25000
	w.visible = false
	return w

func _ready() -> void:
	part = make_part(SPR, ANIM)
	if part.get("spr") != null:
		part.spr.modulate.a = ALPHA

func release() -> void:
	waiting = false
	visible = true

func hit_rects() -> Array:
	if dead or not harmful or waiting:
		return []
	var c := position + _off
	return [Rect2(c - Vector2(HALF_W, HALF_H) * scale_v, Vector2(HALF_W, HALF_H) * scale_v * 2.0)]

func step(dt: float) -> void:
	if waiting:
		return
	tick_part(part, dt)
	if fade_t >= 0.0:
		fade_t += dt
		if fade_t >= FADE:
			dead = true
			return
		position += heading * SPEED * 0.5 * dt   # 0x82501780 first update: velocity x 0.5 (0x821f88c0)
		part.spr.modulate.a = ALPHA * (1.0 - fade_t / FADE)
		return
	t += dt
	if t >= LIFE or ShotTileHit.touch(is_solid, position + heading * PROBE * scale_v) != 0:   # tile slot 0x825011b0: the same end state
		fade_t = 0.0
		SePlayer.enemy_play(self, SE_END_A, position)
		SePlayer.enemy_play(self, SE_END_B, position)
		return
	var k := minf(t / GROW, 1.0)
	scale_v = (1.0 - k) * 0.5 + k * 2.0   # 0x82501500: lerp 0.5 -> 2.0 over 0.6 s
	position += heading * SPEED * dt
	var a := t * TAU * 2.0
	_off = Vector2(0.0, sin(a) * WOBBLE * k)
	part.spr.position = _off
	part.spr.rotation = -sin(a + PI / 2.0) * ROLL * (1.0 if heading.x >= 0.0 else -1.0)
	part.spr.scale = Vector2(scale_v, scale_v)
