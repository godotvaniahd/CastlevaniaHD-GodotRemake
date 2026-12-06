# Debug render (not headless): godot --path godot --script res://tests/tools/ceiling_render.gd -- <out prefix>
# Ceiling classes (docs/gimmicks/ceilingGuillotine.md, ceilingEgypt.md, ceilingPocky.md): ceilingGuillotine, ceilingEgypt, ceilingPocky at the top, falling, on the floor and
# rising (drop set by hand, the hurt box drawn as a red outline). Writes <prefix>_top / _fall / _floor / _rise.png.
extends SceneTree
var f := 0
var gs: Array = []
var pre := "user://ceiling"
var frames := [["top", 0.0], ["fall", 0.5], ["floor", 1.0], ["rise", 0.5]]
const D := 200.0

class Box extends Node2D:
	var g: GimmickCeiling
	func _draw() -> void:
		draw_rect(g.box, Color(1, 0, 0, 0.9), false, 1.0)

func _init() -> void:
	SePlayer.enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: pre = args[0]
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.22, 0.3)
	bg.size = Vector2(1280, 720)
	bg.z_index = -4000
	root.add_child(bg)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	var cls := [GimmickCeilingGuillotine, GimmickCeilingEgypt, GimmickCeilingPocky]
	var ys := [60, 40, 60]
	for i in 3:
		var g: GimmickCeiling = cls[i].add_to(so, {"x": 250 + i * 400, "y": ys[i], "params": [1, 1065353216], "index": i})
		g.set_physics_process(false)
		g.ceiling_y = 0.0
		g.floor_y = g.top + D
		g.max_drop = D
		gs.append(g)
		var b := Box.new()
		b.g = g
		b.z_index = 100
		so.add_child(b)
	var floor_r := ColorRect.new()
	floor_r.color = Color(0.35, 0.28, 0.2)
	floor_r.size = Vector2(1280, 40)
	floor_r.position = Vector2(0, 330)
	floor_r.z_index = -3999
	root.add_child(floor_r)

func _physics_process(_d: float) -> bool:
	f += 1
	var k := f / 20 - 1
	if f % 20 == 1 and k >= 0 and k < frames.size():
		for g in gs:
			g.step(0.001)
			g.step(0.001)
			g.drop = D * frames[k][1]
			g.state = 6 if frames[k][0] == "rise" else 5
			g.anim_play = frames[k][0] != "floor"
			if "anim_t" in g:
				g.anim_t = 10.0 * k
			g._pose()
			g.position.y = g.ref_y()
			g.queue_redraw()
		for c in root.get_children():
			for cc in c.get_children():
				if cc is Box:
					cc.queue_redraw()
	if f % 20 == 10 and k >= 0 and k < frames.size():
		root.get_texture().get_image().save_png("%s_%s.png" % [pre, frames[k][0]])
	return f > 100
