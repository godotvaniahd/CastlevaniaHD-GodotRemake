# Cast object of weapon row 0x39 (Blue Knuckles, Alucard only): an uppercut hit box that sweeps forward and up in 0.2 s and leaves a trail of blue discs.
# Chain (CHARACTERS.md "Alucard weapon rows"): dllAlucard 0x17 / 0x18 / 0x19 Enters -> 0x83012070 (cooldown obj+0x1f8[kind] = 0.5 s, push 0x8301cc38(0x39, category 1))
# -> host fire 0x8246f5c0 -> 0x824881c8 -> 0x8248a0e0 case 0x39 -> ctor 0x8257f258 (pool 0x1bc, vtable 0x821f2ea0). CONFIRMED from re/xe_decompiled.c + ppcd/vmx128 of the ctor:
# - base ctor 0x82534a18(.., category 10, id 0x39): power = weapon ATK (like the other weapon casts), re-hit = rec+0x28 byte 0 / 59.94 s, key = request kind.
# - dir +0x174 = +1 for facing flag 0 (right), else -1. Offset from the owner point 0x82448998 (body box centre x, feet y) starts at (0, 0) and moves with
#   v0 = (600 dir, -550) px/s, a = (-6000 dir, +2750) px/s^2 (a = 2 (0 - v0 T) / T^2 in x, -v0 / T in y, T = 0.2 s): out 30 px at 0.1 s, back to x 0 and 55 px up at 0.2 s.
#   Crouching (owner DLL vt+0x28c == 1): v0 = (300 dir, -600), ay = 3000 (CONFIRMED), ax = 2 (8 dir - 300 dir T) / T^2 = -2600 dir (CONFIRMED, routine run 2026-12-28).
# - update 0x8257fbd8: while age < 0.2 s (0x82103d38) the hit region 0x825800f8 is a square of half size 8 (0x821f8980) at the position, and one trail disc is added per update
#   (0x82580708 / 0x82580848); at 0.2 s the hit stops and only the trail fades. Trail 0x8257ffc8 / 0x82580330: each disc lives 0.3 s (0x821c1240), alpha x (1 - age / 0.3)
#   (0x821df7c8 = 3.333), at most 3 removed per update; disc 0x825805f8 = triangle fan, radius 16 (0x821bdd38), 31 rim points, centre colour RGBA 0x555599dd, rim 0x00009900
#   (packed like the other vertex colours: alpha in the low byte), texture "dchd_notex" (none). The object ends when the last disc is gone.
# - after-hit slot = base 0x82534be0 with empty vt+0x90 / vt+0x94: no hit response, it passes through. vt+0x60 0x8257fb78 plays the weapon sound (rec+0x2e) at the start:
#   SomaAttack.request already plays it at the swing start, so it is not repeated here.
# BK-P1 / BK-T1 (read 2026-11-20, CONFIRMED, built 2026-11-21): object position = owner point 0x82448998 (body centre x, FEET y) + a fixed start offset +0x178 every update; the start
# offset = start point - the body middle at the cast = (0, -8) standing / (8 dir, +16) crouching (0x821f8e40, 0x821c0328, 0x821f89f0; the exe adds it to the feet point as written);
# the path is a separate offset from 0: v += a dt, then p += v dt per update (semi-implicit), 0.2 s; the hit square sits at position + path offset. Discs store the path offset of their
# update and draw at the object's CURRENT position + that offset (the trail moves with Alucard); disc blend = additive 0x10106 (0x82580708).
# INFERRED: draw depth (weapon layer).
class_name AlucardBlueKnuckles extends Node2D
const ACTIVE := 0.2
const DISC_LIFE := 0.3
const DISC_R := 16.0
const HALF := 8.0
const V0 := Vector2(600.0, -550.0)
const ACC := Vector2(-6000.0, 2750.0)
const V0_CROUCH := Vector2(300.0, -600.0)
const ACC_CROUCH := Vector2(-2600.0, 3000.0)
const CENTRE_RGBA := 0x555599dd
const RIM_RGBA := 0x00009900

var dir := 1
var age := 0.0
var offset := Vector2.ZERO   # the path offset +0x180
var start_off := Vector2.ZERO   # +0x178
var vel := Vector2.ZERO      # +0x188
var v0 := Vector2.ZERO
var acc := Vector2.ZERO
var discs: Array = []        # [{off (path offset), age}]
var dead := false
var done: Dictionary = {}    # candles / bones once (SomaAttack._apply_boxes)
var owner_point: Callable    # () -> Vector2: 0x82448998 of the owner

static func rgba(v: int) -> Color:
	return Color8((v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff)

func setup(p_dir: int, crouching: bool, point: Callable) -> void:
	dir = -1 if p_dir < 0 else 1
	owner_point = point
	v0 = (V0_CROUCH if crouching else V0) * Vector2(dir, 1)
	acc = (ACC_CROUCH if crouching else ACC) * Vector2(dir, 1)
	vel = v0
	start_off = Vector2(8.0 * dir, 16.0) if crouching else Vector2(0.0, -8.0)   # BK-P1
	position = owner_point.call() + start_off
	var m := CanvasItemMaterial.new()   # BK-T1: additive disc packet
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	z_index = DrawOrder.WEAPON

func active() -> bool:
	return age < ACTIVE and not dead

func hit_rects() -> Array:
	if not active():
		return []
	return [Rect2(global_position + offset - Vector2(HALF, HALF), Vector2(HALF * 2.0, HALF * 2.0))]

func step(dt: float) -> void:
	if dead:
		return
	for d in discs:
		d.age += dt
	var n := 0
	while not discs.is_empty() and discs[0].age > DISC_LIFE and n < 3:
		discs.pop_front()
		n += 1
	position = owner_point.call() + start_off   # +0x178 added to the feet point every update
	if age < ACTIVE:
		age += dt
		if age < ACTIVE:
			vel += acc * dt   # BK-P1: semi-implicit per update
			offset += vel * dt
			discs.append({"off": offset, "age": 0.0})
	elif discs.is_empty():
		dead = true
		queue_free()
	queue_redraw()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func _draw() -> void:
	for d in discs:
		var k := 1.0 - clampf(d.age / DISC_LIFE, 0.0, 1.0)
		var c: Vector2 = d.off   # BK-T1: relative to the object's current position
		var pts := PackedVector2Array([c])
		var cols := PackedColorArray()
		var cc := rgba(CENTRE_RGBA); cc.a *= k
		var rc := rgba(RIM_RGBA); rc.a *= k
		cols.append(cc)
		for i in 31:
			var a := TAU * float(i) / 30.0
			pts.append(c + Vector2(cos(a), sin(a)) * DISC_R)
			cols.append(rc)
		for i in 30:
			draw_polygon(PackedVector2Array([pts[0], pts[i + 1], pts[i + 2]]), PackedColorArray([cols[0], cols[i + 1], cols[i + 2]]))
