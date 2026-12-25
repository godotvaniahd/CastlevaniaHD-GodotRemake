# Debug render (not headless): godot --path godot --script res://tests/tools/candle_render.gd -- <out prefix>
# Candle (docs/gimmicks/candle.md): every record of the table standing (anims, still frames, mirror, glow), then all broken: pieces (b3 >= 0) or the fire puff (b3 < 0).
extends SceneTree
var f := 0
var so := StageObjects.new()
var cs: Array = []
var pre := "user://candle"

func _init() -> void:
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	SePlayer.enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: pre = args[0]
	var h := StageHit.new()
	h.w = 80
	h.h = 40
	h.data.resize(80 * 40 * 2)
	for y in 40:
		for x in 80:
			h.data[(y * 80 + x) * 2 + 1] = 3 if y >= 38 else 0
	so.hit = h
	root.add_child(so)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.1, 0.16)
	bg.size = Vector2(1280, 720)
	bg.z_index = -5
	so.add_child(bg)
	var i := 0
	for e in StageObjects.CANDLE_TABLE:
		var c := StageObjects.Candle.new()
		c.entry = e
		c.position = Vector2(60 + (i % 11) * 110, 120 + (i / 11) * 130)
		so.add_child(c)
		c.build()
		cs.append(c)
		i += 1

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 10:
		root.get_texture().get_image().save_png("%s_standing.png" % pre)
	if f == 12:
		for c in cs:
			c.take_hit(0.0, null, Vector2(0.0, -1.0))
	if f in [16, 40, 90]:
		root.get_texture().get_image().save_png("%s_break_%d.png" % [pre, f])
	return f > 100
