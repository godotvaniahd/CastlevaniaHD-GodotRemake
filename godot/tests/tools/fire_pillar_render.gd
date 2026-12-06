# Debug render (not headless): godot --path godot --script res://tests/tools/fire_pillar_render.gd -- <out prefix>
# firePillar (docs/gimmicks/firePillar.md): the four directions ON (top row, pedestal = frame 0 rotated, damage zone outlined), the same pillars 0.5 s
# after switching OFF (the flame drains outward from the base), and a left pair.
extends SceneTree
var f := 0
var pre := "user://fire_pillar"
var gs: Array = []

class Zone extends Node2D:
	var g: GimmickFirePillar
	func _draw() -> void:
		for r in g.hit_rects():
			draw_rect(r, Color(1, 1, 0), false, 1.0)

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
	so.process_mode = Node.PROCESS_MODE_DISABLED
	var h := StageHit.new()
	h.w = 80
	h.h = 45
	h.data.resize(80 * 45 * 2)
	so.hit = h
	for row in 2:
		for t in 4:
			# mode 3 (follows the switch): the second row is switched off at tick 12
			var g := GimmickFirePillar.add_to(so, {"x": 120 + t * 140, "y": 120 + row * 170, "params": [t, 96, 3 if row == 1 else 0, 1, 0 if row == 1 else 1084227584, 1084227584]})
			g.set_physics_process(false)
			gs.append(g)
			var z := Zone.new()
			z.g = g
			z.z_index = 100
			so.add_child(z)

func _physics_process(_d: float) -> bool:
	f += 1
	for g in gs:
		g.step(1.0 / 60.0)
	if f == 12:
		for g in gs:
			if g.mode == 3:
				g.message(true)
	if f == 11 or f == 60:
		for z in gs:
			z.get_parent().get_children().filter(func(c): return c is Zone).map(func(c): c.queue_redraw())
	if f == 11 or f == 40:
		root.get_texture().get_image().save_png("%s_%d.png" % [pre, f])
	return f > 42
