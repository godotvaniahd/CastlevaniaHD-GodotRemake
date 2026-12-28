# Sea Demon death debris (spawn 0x82351540, object 0x82351670: effect heap, 0x8c bytes, vtable 0x821e4ee0, update 0x82351848, draw
# 0x82351f30; docs/enemies/sedm.md "Death"). Sprite data/opd/skill/ram/p_ram03.opd frame 3 (an ice-shard burst), colour (ff, ff, ff, 0x80),
# layer 5 at the skeleton depth + 2, rotated by the wave angle (vt+0x24 -> draw object +0x38; exe angles are counter-clockwise).
# State 1: scale = t x 5 for 0.2 s (0x82103d38, 0x821d8700). State 2: palette shift (sprite +0x54) = int(t / a x 15 + 16) for a s (+0x74 =
# the spawn's second argument; 0x821c4528, 0x821bdd38), then 0. State 3 (life +0x78 = frand(1, 3), 0x82102fdc / 0x821be748): alpha byte
# = (1 - t / life) x 128 (0x821c0708); every cell of frame 3 falls with accel (0, frand(50, 100)) (0x821c4524 / 0x821c4464) and spins
# frand(-2, 2) rad/s (0x821c7a88 / 0x821d8f38) and stops (velocity, accel, spin 0) on the first solid tile after having been in the air.
# Frame 3 = 4 cells, baked one by one (tools/bake_opd_tree.mjs PART_PNGS, frames/003_p0..3.png); each cell has its own accel / spin / stop, rotating
# about its own centre. CONFIRMED 2026-11-08 (decompile of 0x82351848 state 0): one record per cell, drawn in cell order, spin frand(-2, 2) first,
# then accel frand(50, 100). The spawn point is exactly M: 0x82351540 calls the vec2 add 0x824d3cb8(P, 0x829210f8 = (0, -40)) twice with the same
# r4 / r5 (the callee never touches them), so there is no second vector.
class_name SeaDemonDebris extends Node2D

const DIR := "res://assets/fx/skill/ram/ram03"
const FRAME := 3
const RAMP := 0.2
const SHIFT0 := 16
const SHIFT_SPAN := 15.0
const ALPHA0 := 128.0

var state := 1
var t := 0.0
var a := 1.0                  # +0x74
var life := 2.0               # +0x78
var cells: Array = []         # {spr, c (centre offset), p (displacement), vel, accel, spin, rot, was_air, stopped}
var is_solid: Callable = Callable()
var mat: ShaderMaterial = null

static func make(at: Vector2, angle: float, p_a: float) -> SeaDemonDebris:
	var d := SeaDemonDebris.new()
	d.position = at
	d.rotation = -angle
	d.a = p_a
	d.life = randf_range(1.0, 3.0)
	d.z_index = DrawOrder.FRONT
	d.scale = Vector2.ZERO
	d.modulate.a = ALPHA0 / 255.0
	if FileAccess.file_exists(DIR + "/object.json"):
		var data = JsonCache.read(DIR + "/object.json")
		var f = data.frames[FRAME]
		var o := Vector2(float(f.ox) - float(f.get("px", 0)), float(f.oy) - float(f.get("py", 0)))
		var m := OpdLoader.make_material(DIR)
		if m != null:
			d.mat = m.duplicate()
			d.mat.set_shader_parameter("shift_all", true)
		var parts: Array = f.get("parts", [])
		for i in parts.size():
			var pr = parts[i]
			var s := Sprite2D.new()
			s.texture = OpdLoader.held("%s/frames/%03d_p%d.png" % [DIR, FRAME, i]) as Texture2D
			s.centered = true
			s.material = d.mat
			var c := o + Vector2(float(pr[0]) + float(pr[2]) * 0.5, float(pr[1]) + float(pr[3]) * 0.5)
			s.position = c
			d.add_child(s)
			d.cells.append({"spr": s, "c": c, "p": Vector2.ZERO, "vel": Vector2.ZERO, "spin": randf_range(-2.0, 2.0), "accel": Vector2(0.0, randf_range(50.0, 100.0)), "rot": 0.0, "was_air": false, "stopped": false})
	return d

func _set_shift(n: int) -> void:
	if mat != null:
		mat.set_shader_parameter("palette_offset", n)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	match state:
		1:
			if t < RAMP:
				t += dt
				scale = Vector2.ONE * minf(t * 5.0, 1.0)
				return
			scale = Vector2.ONE
			state = 2
			t = 0.0
		2:
			if t < a:
				t += dt
				_set_shift(int(t / a * SHIFT_SPAN + float(SHIFT0)))
				return
			_set_shift(0)
			state = 3
			t = 0.0
		3:
			if t >= life:
				queue_free()
				return
			t += dt
			var k := t / life
			modulate.a = (float(int((1.0 - k) * ALPHA0)) if k < 1.0 else 0.0) / 255.0
			for cell in cells:
				if not cell.stopped:
					cell.vel += cell.accel * dt
					cell.p += cell.vel * dt
					cell.rot -= cell.spin * dt
					cell.spr.position = cell.c + cell.p
					cell.spr.rotation = cell.rot
				var solid: bool = is_solid.is_valid() and is_solid.call(to_global(cell.c + cell.p))
				if not solid:
					cell.was_air = true
				elif cell.was_air:
					cell.stopped = true
					cell.vel = Vector2.ZERO
					cell.accel = Vector2.ZERO
					cell.spin = 0.0
