# Debug render (not headless): godot --path godot --script res://tests/tools/soul_drop_render.gd -- <out_prefix>
# One soul drop of each kind (bullet 38, guardian, enchant 60) on a plain board, each with its own player box; pictures at the moments below.
extends SceneTree
const MOMENTS := {6: "appear", 14: "away", 22: "turn", 32: "fly", 42: "near", 58: "touch", 78: "pulled", 134: "ring"}
class Body extends Node2D:
	func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -40), Vector2(8, 39))
	func _draw() -> void: draw_rect(Rect2(-4, -40, 8, 39), Color(0.3, 0.5, 0.9))

func _init() -> void: _go.call_deferred()

func _guardian() -> int:
	for r in SomaSouls.table():
		if SomaSouls.drop_kind(int(r.id)) == 1: return int(r.id)
	return 38

func _go() -> void:
	SePlayer.enabled = false
	seed(5)
	var bg := ColorRect.new(); bg.color = Color(0.12, 0.12, 0.16); bg.size = Vector2(4000, 3000); bg.z_index = -4000; root.add_child(bg)
	var w := Node2D.new(); w.scale = Vector2(1.5, 1.5); root.add_child(w)
	var ids := [38, _guardian(), 60]
	for i in 3:
		var b := Body.new(); b.position = Vector2(200 + 280 * i, 330); w.add_child(b)
		SoulDrop.spawn(w, b.position + Vector2(-110, -120), ids[i], b, func(_s, _p): pass)
	var pre: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://souldrop"
	for k in 140:
		await physics_frame
		if MOMENTS.has(k):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s_%s.png" % [pre, MOMENTS[k]])
	quit()
