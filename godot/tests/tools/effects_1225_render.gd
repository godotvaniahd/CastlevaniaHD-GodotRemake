# Debug render (not headless): godot --path godot --script res://tests/tools/effects_1225_render.gd -- <out.png>
# Looks built 2026-12-25, one cell each: Charlotte's magic circle (left / right), katana wave slashes, Holy Water flame at three ages, wall-hit effects (physical, ice,
# lightning, fire), a fire hit.
extends SceneTree

class Doll extends Node2D:
	var facing := 1
	func body_rect() -> Rect2:
		return Rect2(position - Vector2(6, 20), Vector2(12, 40))
	func _draw() -> void:
		draw_rect(Rect2(-6, -20, 12, 40), Color(0.6, 0.6, 0.7))

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1200, 540)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.22, 0.3)
	bg.size = Vector2(1200, 540)
	bg.z_index = -4000
	view.add_child(bg)
	var st := Node2D.new()
	st.scale = Vector2(3, 3)
	view.add_child(st)
	for k in 2:
		var d := Doll.new()
		d.facing = 1 if k == 0 else -1
		d.position = Vector2(50 + 70 * k, 45)
		st.add_child(d)
		var c := CharlotteCastCircle.spawn(d)
		c.set_physics_process(false)
		c.advance(0.25)
	for i in 6:
		var s := MasamuneArt.Slash.make(i + 1, 1, Vector2(200 + (i % 3) * 8, 45), 0x94)
		st.add_child(s)
		s.set_physics_process(false)
	for k in 3:
		var f := BelmontFlame.new()
		f.position = Vector2(270 + 35 * k, 60)
		st.add_child(f)
		f.set_physics_process(false)
		for i in [2, 12, 24][k]:
			f.step(1.0 / 60.0)
	var fl := [0x80000080, 0x80000200, 0x80000400, 0x80000100]
	for k in 4:
		ShotTileHit.spawn(st, Vector2(40 + 60 * k, 130), fl[k])
	HitSpark.spawn(st, Vector2(300, 130), 0x100)
	for i in 7:
		await physics_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
