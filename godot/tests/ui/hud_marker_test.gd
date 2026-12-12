# Headless test: godot --headless --path godot --script res://tests/ui/hud_marker_test.gd
# Co-op off-screen marker (HUD.md "Off-screen markers", exe 0x825adef8 / 0x825ada70 / 0x825adc08 / 0x825ae620): a comrade outside the screen
# gets a box on the screen edge with a black back quad, the window0 frame, an arrow turned toward the comrade and the comrade's own body sprite
# (current frame, palette material) inside the box. Checks hysteresis, the open / close timing, the clamp, the corner rounding, the arrow angle,
# that the sprite sits inside the window frame, the "Member Windows" option, and the freeze while the comrade is down.
extends SceneTree

class FakeP extends Node2D:
	var hp := 300.0
	var max_hp := 300.0
	var mp := 50.0
	var max_mp := 50.0
	var dead := false
	var down := false
	var variant := 0
	var bust_dir := ""
	var bust_frame := 0
	var spr := AnimatedSprite2D.new()
	var def: CharacterDef

	func setup(d: CharacterDef) -> void:
		def = d
		bust_dir = d.sprite_dir
		bust_frame = d.bust_frame
		spr.sprite_frames = OpdLoader.load_object(d.sprite_dir, d.use_pivot, d.sprite_origin)
		spr.material = OpdLoader.make_material(d.sprite_dir)
		spr.centered = false
		add_child(spr)
		spr.play("a000")
		spr.pause()
		var offs: Array = spr.sprite_frames.get_meta("offsets")["a000"]
		SpriteFlip.place(spr, offs[0], false)

	func _posture_box() -> Rect2:
		return def.body_box

var th := TestHarness.new(self)

func _sprite_rect(sp: Sprite2D) -> Rect2:   # opaque part of the marker sprite in UI px
	var img := sp.texture.get_image()
	if img.is_compressed():
		img.decompress()
	var u := img.get_used_rect()
	var r := Rect2(sp.transform * Vector2(u.position), Vector2.ZERO)
	for c in [Vector2(u.end.x, u.position.y), Vector2(u.position.x, u.end.y), Vector2(u.end)]:
		r = r.expand(sp.transform * c)
	return r

func _frames(n: int) -> void:
	for k in n:
		await physics_frame
		await process_frame

func _init() -> void:
	await process_frame
	SaveData.current().set_byte_at(SaveData.O_MEMBER_WINDOWS, 1)
	var local := FakeP.new()
	local.setup(load("res://characters/soma/soma.tres"))
	local.position = Vector2(640, 400)
	var ids := ["soma", "alucard", "maria"]
	var ps: Array = [local]
	for id in ids:
		var p := FakeP.new()
		p.setup(load("res://characters/%s/%s.tres" % [id, id]))
		p.position = Vector2(600, 400)   # on screen
		ps.append(p)
	for p in ps:
		root.add_child(p)
	var h := Hud.create(ps)
	root.add_child(h)
	await _frames(2)
	th.check("markers draw behind the HUD panels", h._marks.z_index < h._main.z_index)
	var w2ui: Transform2D = h._ui_from_world()
	var s := w2ui.x.length()
	th.check("scale s = UI px per world px (1920 / 1280 view, no camera)", absf(s - 1.5) < 0.01, "s %.3f" % s)
	var mk = h._mk[1]
	th.check("on screen: no marker", not mk.on and h._marker_open(mk) < 0.0 and not mk.spr.visible)

	# hysteresis: 40 s px outside the right edge is inside the 48 s show margin -> stays hidden
	var anchor_off := Vector2(0.0, -24.0)   # body rect centre x 0, bottom -1, - 23
	var p1: FakeP = ps[1]
	p1.position = w2ui.affine_inverse() * Vector2(Hud.W + 40.0 * s, 540.0) - anchor_off
	await _frames(2)
	th.check("hysteresis: 40 s outside (margin 48 s) -> hidden", not mk.on)
	p1.position = w2ui.affine_inverse() * Vector2(Hud.W + 300.0, 540.0) - anchor_off
	await _frames(2)
	th.check("far right: shown", mk.on)
	p1.position = w2ui.affine_inverse() * Vector2(Hud.W + 40.0 * s, 540.0) - anchor_off
	await _frames(2)
	th.check("hysteresis: 40 s outside (margin 32 s) -> still shown", mk.on)

	# straight right: on the right inset line at the anchor's height, arrow pointing right
	p1.position = w2ui.affine_inverse() * Vector2(Hud.W + 300.0, 500.0) - anchor_off
	await _frames(2)
	th.check("right edge: x = 1920 - 56 s", absf(mk.pos.x - (Hud.W - 56.0 * s)) < 0.01, str(mk.pos))
	th.check("right edge: y = anchor y", absf(mk.pos.y - 500.0) < 0.5, str(mk.pos))
	th.check("arrow angle 0 (points right)", absf(mk.angle) < 0.01, "%.3f" % mk.angle)
	# open over 0.1 s (vertical scale of the box)
	var t0: float = h._marker_open(mk)
	th.check("box opening (t < 1 in the first frames)", t0 >= 0.0 and t0 < 1.0, "t %.2f" % t0)
	await create_timer(0.2).timeout
	th.check("box fully open after 0.1 s", h._marker_open(mk) == 1.0)
	th.check("marker draw point = marker centre once open", h._marker_point(mk, 1.0) == Vector2(int(mk.pos.x), int(mk.pos.y)))

	# contents: the comrade's own current frame, palette material, inside the window0 frame
	th.check("sprite shown", mk.spr.visible)
	th.check("sprite = comrade's current frame", mk.spr.texture == p1.spr.sprite_frames.get_frame_texture(p1.spr.animation, p1.spr.frame))
	th.check("sprite uses the comrade's palette material", mk.spr.material == p1.spr.material)
	var win = h._ui_frames[Hud.MK_WIN_ANIM]
	var o: Vector2 = h._marker_point(mk, 1.0)
	var box := Rect2(o + Vector2(win.ox, win.oy) * s, Vector2(80, 64) * s)
	for i in range(1, ps.size()):
		var m = h._mk[i]
		var pi: FakeP = ps[i]
		pi.position = w2ui.affine_inverse() * Vector2(Hud.W + 300.0, 200.0 + 300.0 * i) - anchor_off
	await create_timer(0.2).timeout
	for i in range(1, ps.size()):
		var m = h._mk[i]
		var oi: Vector2 = h._marker_point(m, 1.0)
		var bi := Rect2(oi + Vector2(win.ox, win.oy) * s, Vector2(80, 64) * s)
		var sr := _sprite_rect(m.spr)
		th.check("%s: sprite inside the window frame" % ids[i - 1], m.spr.visible and bi.grow(1.0).encloses(sr), "box %s sprite %s" % [bi, sr])
		# the feet (player origin) land at marker - anchor offset = marker + 24 s
		var origin_ui: Vector2 = Transform2D(0.0, m.pos - m.anchor) * (w2ui * (ps[i] as Node2D).global_position)
		th.check("%s: feet drawn 24 s below the marker centre" % ids[i - 1], origin_ui.distance_to(m.pos + Vector2(0, 24.0 * s)) < 0.5, str(origin_ui - m.pos))

	# near the top-left corner: blended toward the edge, then pulled onto the 32 px circle around (56 s + 32, 52 s + 32)
	p1.position = w2ui.affine_inverse() * Vector2(-300.0, -60.0) - anchor_off
	await _frames(2)
	var cc := Vector2(56.0 * s + 32.0, 52.0 * s + 32.0)
	th.check("corner: marker on the 32 px rounding circle", absf(mk.pos.distance_to(cc) - 32.0) < 0.01 and mk.pos.x < cc.x and mk.pos.y < cc.y, str(mk.pos))
	var want := atan2(mk.anchor.y - mk.pos.y, mk.anchor.x - mk.pos.x)
	th.check("corner: arrow angle = atan2(anchor - marker), up-left", absf(mk.angle - want) < 1e-4 and mk.angle < -PI / 2.0, "%.3f" % mk.angle)
	# far up-left: the ray crosses the top line at x 290, the corner blend (16 / 9 line) moves it to about 240
	p1.position = w2ui.affine_inverse() * Vector2(-2000.0, -1500.0) - anchor_off
	await _frames(2)
	th.check("far up-left: on the top line at x ~240", absf(mk.pos.y - 52.0 * s) < 0.01 and absf(mk.pos.x - 240.2) < 1.0, str(mk.pos))
	# below, off-centre: on the bottom line
	p1.position = w2ui.affine_inverse() * Vector2(700.0, Hud.H + 400.0) - anchor_off
	await _frames(2)
	th.check("below: y = 1080 - 52 s, x = anchor x", absf(mk.pos.y - (Hud.H - 52.0 * s)) < 0.01 and absf(mk.pos.x - 700.0) < 0.5, str(mk.pos))

	# down: the clamp is skipped (state frozen), the sprite is not drawn
	var keep: Vector2 = mk.pos
	p1.down = true
	p1.position = w2ui.affine_inverse() * Vector2(Hud.W + 500.0, 300.0) - anchor_off
	await _frames(2)
	th.check("down: marker frozen, box still drawn, no sprite", mk.pos == keep and mk.on and not mk.spr.visible)
	p1.down = false

	# back on screen: sprite goes at once, box closes over 0.1 s
	p1.position = Vector2(600, 400)
	await _frames(2)
	var tc: float = h._marker_open(mk)
	th.check("back on screen: hidden, sprite gone at once, box closing", not mk.on and not mk.spr.visible and tc >= 0.0 and tc < 1.0, "t %.2f" % tc)
	await create_timer(0.2).timeout
	th.check("closed after 0.1 s (not drawn)", h._marker_open(mk) < 0.0)

	# Member Windows off: no marker
	SaveData.current().set_byte_at(SaveData.O_MEMBER_WINDOWS, 0)
	p1.position = w2ui.affine_inverse() * Vector2(Hud.W + 300.0, 500.0) - anchor_off
	await _frames(2)
	th.check("Member Windows off: no marker", not mk.on and h._marker_open(mk) < 0.0 and not mk.spr.visible)
	SaveData.current().set_byte_at(SaveData.O_MEMBER_WINDOWS, 1)
	th.finish()
