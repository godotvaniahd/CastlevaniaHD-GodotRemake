# Headless test: godot --headless --path godot --script res://tests/gimmicks/warp_mirror_test.gd   (docs/gimmicks/warpMirror.md RE pass 1 fix list 1-5)
extends SceneTree
var th := TestHarness.new(self)
var press := false


func _init() -> void:
	GameInput.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Player.new()
	p.def = load("res://characters/soma/soma.tres")   # walk speed / sprites: a bare Player does not walk
	p.hit = hit
	root.add_child(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	var m: GimmickWarpMirror = so.get_children().filter(func(c): return c is GimmickWarpMirror)[0]
	th.check("pair (2880, 2116) -> (2712, 2116), type 1, weights 0 / 1", m.mirrors == [Vector2(2880, 2116), Vector2(2712, 2116)] and m.type == 1 and m.weights == [0.0, 1.0])
	var bad := GimmickWarpMirror.add_to(so, {"x": 100, "y": 100, "params": [200, 100, 5]})
	th.check("type p2 >= 3 becomes 0", bad.type == 0)
	bad.queue_free()
	# The silhouette clips the reflected layers below the sheen and frame.
	var zs := []
	for c in m.get_children():
		if c is Sprite2D:
			zs.append(c.z_index)
	th.check("3 textures per mirror in layer 2: _02 mask < _01 < _00", m.masks.size() == 2 and m.masks[0].clip_children == CanvasItem.CLIP_CHILDREN_ONLY and m.masks[0].texture.resource_path.ends_with("wmirror00_02.png") and zs.size() == 6 and zs.count(DrawOrder.BG_OBJECT) == 2 and zs.count(DrawOrder.BG_OBJECT + 1) == 2 and zs.count(DrawOrder.BG_OBJECT + 2) == 2, str(zs))
	var add_ok := m.sheens.size() == 2 and m.frames_.size() == 2 and m.masks[0].material is ShaderMaterial
	for sh in m.sheens:
		add_ok = add_ok and sh.material is CanvasItemMaterial and (sh.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD and sh.texture.resource_path.ends_with("wmirror00_01.png") and not sh.region_enabled and sh.scale == Vector2.ONE
	for fr in m.frames_:
		add_ok = add_ok and fr.material == null and fr.texture.resource_path.ends_with("wmirror00_00.png") and fr.scale == Vector2.ONE
	th.check("fix 6: pass 1 binary mask, pass 2 additive sheen, pass 3 normal frame, textures 1:1 in pixels", add_ok)
	var bx := m.box(0)
	th.check("fix 7: rect x - 51 .. x + 51, y - 95 .. y - 8; sprites lifted 8 px", bx == Rect2(2880 - 51, 2116 - 95, 102, 87) and m.frames_[0].position.y == 2116.0 - 95.0, str(bx))
	m.use_pressed = func() -> bool: return press
	p.fx = 2860.0
	p.fy = 2112.0   # the floor surface: the mirror point (y 2116) is 4 px below it, inside the |dy| <= 5 window
	p.position = Vector2(p.fx, p.fy)
	await physics_frame
	await physics_frame
	th.check("RT prompt \"Enter mirror\" shown while standing in the mirror", m.prompt != null and m.prompt.visible and m.prompt.text == "Enter mirror")
	# reflection: the frame overlaps mirror 0: the player's frame at (player + (4, -4)) there and the same offset in the pair
	th.check("reflection picks mirror 0, no overlap with mirror 1", m.refl_mirror == 0, str(m.refl_mirror))
	th.check("reflection positions: (player + (4, -4)) and the paired offset", m.reflection_pos(0, p) == p.position + Vector2(4, -4) and m.reflection_pos(1, p) == Vector2(2712, 2116) + (p.position - Vector2(2880, 2116)) + Vector2(4, -4))
	th.check("type 1 weights stay 0 / 1: only the paired mirror shows it", not m.refl[0].visible and m.refl[1].visible and absf(m.refl[1].modulate.a - 1.0) < 0.001)
	var reflected: Sprite2D = m.refl[1]
	th.check("mask keeps the reflection in world space at player scale",
		not reflected.top_level and reflected.get_parent() == m.masks[1]
		and reflected.global_position.is_equal_approx(m.reflection_pos(1, p) + p.spr.position)
		and reflected.global_scale.is_equal_approx(p.spr.scale))
	m.type = 0
	m.update_reflection()
	th.check("type 0: own mirror 1, paired 0", m.weights == [1.0, 0.0] and m.refl[0].visible and not m.refl[1].visible)
	m.type = 2
	m.update_reflection()
	th.check("type 2: paired 1, own 0", m.weights == [0.0, 1.0] and not m.refl[0].visible and m.refl[1].visible)
	m.type = 1
	m.weights = [0.0, 1.0]
	# RT refused while possessed (0x82449450 refused: back to state 2)
	var other := Node.new()
	p.possessed_by = other
	await th.wait_until(func(): return m.prompt.can_confirm(), 60, "mirror prompt open")
	press = true
	await physics_frame
	await physics_frame
	press = false
	th.check("possessed player: control refused, stays in state 2", m.state == 2)
	p.possessed_by = null
	# warp: scripted input walk, camera glide, SE at the body point before the move
	var focus := []
	var rel := []
	var jump_seen := []   # at the move: [on_ground, body centre y]
	m.focus_hook = func(pt, mode, time):
		focus.append([pt, mode, time])
		jump_seen.append([p.on_ground, m._body_point(p).y])
	m.release_hook = func(): rel.append(1)
	SePlayer.played.clear()
	await th.wait_until(func(): return m.prompt.can_confirm(), 60, "mirror prompt open again")
	press = true
	await physics_frame
	await physics_frame
	press = false
	th.check("RT: the player is possessed with scripted input", m.state == 4 and p.possessed_by == m, "state=%d" % m.state)
	var x0 := p.fx
	for i in 10: await physics_frame
	th.check("the player's own walk moves him toward the mirror centre (forced right, ~90 px/s)", p.fx > x0 + 5.0 and p.forced_dir == 1, "fx=%.1f dir=%d" % [p.fx, p.forced_dir])
	while m.state == 4: await physics_frame
	th.check("state 5 after |dx| <= 2 (or 3 s)", m.state == 5 or m.state == 6, "fx=%.1f" % p.fx)
	var f5 := 0
	var left_floor := false
	while m.state == 5:
		await physics_frame
		f5 += 1
		left_floor = left_floor or not p.on_ground
	th.check("fix 13: state 5 = scripted jump: the player leaves the floor and the move fires mid-jump (before 1 s), body centre at the mirror centre height +- 5", left_floor and f5 < 58 and jump_seen.size() == 1 and not jump_seen[0][0] and absf(jump_seen[0][1] - 2064.5) <= 5.0, "f5=%d left=%s seen=%s" % [f5, left_floor, jump_seen])
	th.check("SE 0x209 at the body point before the move, player moved to the other mirror", m.warps == 1 and SePlayer.played.has("SE_GM_WARP_MIRROR") and m.last_se_pos.x > 2840.0 and m.last_se_pos.x < 2900.0 and absf(p.fx - 2712.0) < 3.0, "se=%s p=%s" % [m.last_se_pos, p.position])
	th.check("fix 12: after the move the feet are at (x2, y2 - 31), velocity 0, falling", p.fx == 2712.0 and is_equal_approx(p.fy, 2116.0 - 31.0) and p.vel == Vector2.ZERO and not p.on_ground, "feet=(%s, %s) vel=%s" % [p.fx, p.fy, p.vel])
	th.check("possession released at the move", p.possessed_by == null and p.forced_dir == 0 and p.forced_jump == 0)
	th.check("fix 14: camera glide 0.5 s to the other mirror's centre (x, y - 51.5) with mode -1", focus.size() == 1 and focus[0][0] == Vector2(2712, 2116.0 - 51.5) and focus[0][1] == -1 and focus[0][2] == 0.5, str(focus))
	th.check("type 1: weights 1 / 0 at the move", absf(m.weights[0] - 1.0) < 0.05, str(m.weights))
	for i in 30: await physics_frame
	th.check("type 1 cross-fade halfway (0.5 / 0.5)", absf(m.weights[0] - 0.5) < 0.08 and absf(m.weights[1] - 0.5) < 0.08, str(m.weights))
	for i in 40: await physics_frame
	th.check("1.0 s later: idle, weights 0 / 1, camera hand-off released", m.state == 2 and absf(m.weights[1] - 1.0) < 0.001 and rel.size() == 1, "state=%d rel=%d" % [m.state, rel.size()])
	# state 4 gives up after 3 s (a player that cannot walk), state 5 after 1 s
	p.set_physics_process(false)
	m.mirrors[0] = Vector2(2880, 2116)
	p.fx = 2860.0; p.fy = 2136.0; p.position = Vector2(p.fx, p.fy)
	m.state = 2
	m.player = p
	m.chosen = 0
	m.state = 4
	m.t = 0.0
	var f := 0
	while m.state == 4 and f < 400:
		await physics_frame
		f += 1
	th.check("scripted walk gives up after 3 s", f >= 170 and f <= 190 and m.state == 5, "frames=%d" % f)
	f = 0
	while m.state == 5 and f < 200:
		await physics_frame
		f += 1
	th.check("state 5 moves after 1 s when |dy| > 5", f >= 55 and f <= 65 and m.state == 6, "frames=%d" % f)
	# fix 8: pass 1 = the stage background picture through the _02 mask, region shifted by the sheen offset
	m.bg_tex = ImageTexture.create_from_image(Image.create(64, 64, false, Image.FORMAT_RGBA8))
	m.update_sheen()
	var bp0: Sprite2D = m.bgpics[0]
	th.check("mask keeps background coordinates and pixel scale",
		not bp0.top_level and bp0.global_position.is_equal_approx(m.box(0).position)
		and bp0.global_scale.is_equal_approx(Vector2.ONE))
	var x1 := 2880.0 - 51.0
	th.check("fix 8: sheen offset = clamp((x - view x) x 0.05, +-50)", is_equal_approx(m.sheen_offset(0, 2880.0 - 400.0), 20.0) and m.sheen_offset(0, 2880.0 + 5000.0) == -50.0 and m.sheen_offset(0, 0.0) == 50.0)
	th.check("fix 8: bg picture region = (rect x1 - off, rect y1, 102, 87) in the mask node", bp0.texture == m.bg_tex and bp0.region_rect.size == Vector2(102, 87) and is_equal_approx(bp0.region_rect.position.y, 2116.0 - 95.0) and absf(bp0.region_rect.position.x - (x1 - m.sheen_offset(0, bp0.region_rect.position.x * 0.0 + m._cam().get_screen_center_position().x if m._cam() != null else 2880.0))) < 0.01, str(bp0.region_rect))
	th.check("fix 8: _02 mask stretched over the 102 x 87 quad", is_equal_approx(m.masks[0].scale.x * 104.0, 102.0) and is_equal_approx(m.masks[0].scale.y * 88.0, 87.0) and bp0.get_parent() == m.masks[0])
	await _entrances_and_local(m, p)
	await _camera(m, p)
	th.finish()

# fix 10 (entrances by type) and fix 11 (local player only); the player stays where it is (physics off)
func _entrances_and_local(m: GimmickWarpMirror, p: Player) -> void:
	p.set_physics_process(false)
	m.use_pressed = func() -> bool: return false
	m.mirrors = [Vector2(2880, 2116), Vector2(2712, 2116)]
	var seen := []
	for ty in 3:
		for mi in 2:
			m.type = ty
			m.state = 2
			p.possessed_by = null
			p.fx = m.mirrors[mi].x; p.fy = m.mirrors[mi].y - 4.0
			p.position = Vector2(p.fx, p.fy)
			await physics_frame
			await physics_frame
			seen.append(m.chosen)
	th.check("fix 10: type 0 no entrance; type 1 mirror 0 only; type 2 both", seen == [-1, -1, 0, -1, 0, 1], str(seen))
	# fix 11: a second, non-local player inside the box gets no prompt and is never taken
	m.type = 2
	var q := Player.new()
	q.def = p.def
	q.hit = p.hit
	root.add_child(q)
	q.set_physics_process(false)
	m.players.append(q)
	p.fx = 100.0; p.fy = 100.0; p.position = Vector2(100, 100)
	q.fx = 2880.0; q.fy = 2112.0; q.position = Vector2(2880, 2112)
	m.state = 2
	var pressed := true
	m.use_pressed = func() -> bool: return pressed
	for i in 4: await physics_frame
	th.check("fix 11: a remote player inside the box: no entrance, no prompt, never possessed", m.chosen == -1 and not m.prompt.visible and q.possessed_by == null and m.state == 2 and q.position == Vector2(2880, 2112))
	pressed = false
	m.players.erase(q)
	q.queue_free()

# fix 14: the real camera: Full Screen skips the glide; otherwise mode -1 keeps the zoom and the end only resumes the follow
func _camera(m: GimmickWarpMirror, p: Player) -> void:
	m.focus_hook = Callable()
	m.release_hook = Callable()
	var cam := PlayerCamera.new()
	p.add_child(cam)
	cam.setup(Vector2(4096, 2560))
	cam.intro_state = 6
	cam.make_current()
	m.type = 1
	m.chosen = 0
	m.player = p
	m.cam_on = false
	cam.fit = true
	m.state = 5
	m.t = 1.0
	await physics_frame
	th.check("fix 14a: Full Screen: no glide, no hand-off", cam.focus_pt == null and not m.cam_on and m.state == 6)
	m.state = 2
	cam.fit = false
	cam.z = 2.0; cam.z_target = 2.0; cam.z_rate = 0.0
	m.chosen = 0
	m.state = 5
	m.t = 1.0
	await physics_frame
	th.check("fix 14b: Actual Size: focus at the other mirror's centre, zoom unchanged, no fit", cam.focus_pt == Vector2(2712, 2116.0 - 51.5) and cam.z == 2.0 and cam.z_target == 2.0 and not cam.fit and m.cam_on)
	var slot_before := cam.slot
	m.t = 1.0
	await physics_frame
	th.check("fix 14c: end of state 6: only the follow resumes (no mode switch, zoom unchanged)", cam.focus_pt == null and cam.z == 2.0 and cam.slot == slot_before and not m.cam_on and m.state == 2)
	# the jump forced input
	GameInput.forced_active = true
	GameInput.forced_jump = 1
	th.check("fix 13: forced Jump read by held / just while forced", GameInput.held(&"jump") and GameInput.just(&"jump"))
	GameInput.forced_jump = 2
	th.check("fix 13: held only after the first tick", GameInput.held(&"jump") and not GameInput.just(&"jump"))
	GameInput.forced_active = false
	GameInput.forced_jump = 0
