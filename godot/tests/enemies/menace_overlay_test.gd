# Headless test: godot --headless --path godot --script res://tests/enemies/menace_overlay_test.gd
# Menace draw overlays (docs/enemies/last.md "Draw overlays (step 4)", fix list M1..M6): the three weak-point glow parts (frozen first frame, palette pulse, flinch
# to the loop point, burn fade then the skeleton's own frame), the head frame parts with the tilt (3.33 s after waking, closing when the face has burned out).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 400.0
const DIR := "res://assets/enemies/last"
const DT := 1.0 / 60.0

func _make(target: Node2D) -> EnemyMenace:
	var e := EnemyMenace.new()
	e.position = Vector2(2400.0, FLOOR)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	e.facing = -1
	e.rng.seed = 11
	e.set_physics_process(false)
	e.jp.set_physics_process(false)
	return e

func _run(e: EnemyMenace, n: int) -> void:
	for i in n:
		e._physics_process(DT)
		e.jp._physics_process(DT)

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(1800, FLOOR)
	root.add_child(target)
	var e := _make(target)
	_run(e, 3)
	# M1: the parts exist, are shown and replace the skeleton sprites of joints 8 / 22 (the knee face is drawn over the leg: joint 15 stays)
	th.check("three glow parts shown on the first frames (frames 12 / 1 / 44)", e.overlay[0].visible and e.overlay[1].visible and e.overlay[2].visible and e.overlay[0].frame() == 12 and e.overlay[1].frame() == 1 and e.overlay[2].frame() == 44, str([e.overlay[0].frame(), e.overlay[1].frame(), e.overlay[2].frame()]))
	th.check("skeleton joints 8 / 22 / 24 / 21 / 25 / 27 hidden, joint 15 not", e.jp.skel_hidden.has(8) and e.jp.skel_hidden.has(22) and e.jp.skel_hidden.has(24) and e.jp.skel_hidden.has(21) and e.jp.skel_hidden.has(25) and e.jp.skel_hidden.has(27) and not e.jp.skel_hidden.has(15), str(e.jp.skel_hidden.keys()))
	th.check("hidden joint sprites are not drawn", not e.jp.sprites[8].visible and not e.jp.sprites[22].visible and not e.jp.sprites[24].visible)
	th.check("overlay sits on its joint (the knee part: position / rotation = the leg's own sprite), scale 2", e.overlay[2].position.distance_to(e.jp.sprites[15].position) < 0.01 and absf(e.overlay[2].rotation - e.jp.sprites[15].rotation) < 1e-4 and e.overlay[2].scale == Vector2(2, 2) and e.overlay[0].position.distance_to(e.jp.to_local(Vector2(Vector2i(e.jp.to_global(e.jp.joint_pos(8)))))) < 0.01)   # drawn at whole world pixels (JntPlayer._draw_point)
	th.check("depth: chest / face on the joint's slot, knee one step above, head parts joint 10 + 4 / 3 / 2 / 1", e.overlay[0].z_index == e.jp.sprites[8].z_index and e.overlay[1].z_index == e.jp.sprites[22].z_index and e.overlay[2].z_index == e.jp.sprites[15].z_index + 1 and e.head_parts[0].z_index == e.jp.sprites[10].z_index + 4 and e.head_parts[3].z_index == e.jp.sprites[10].z_index + 1)
	th.check("head parts: frames 0 / 3 / 4 / 5 shown", e.head_parts.size() == 4 and e.head_parts[0].visible and e.head_parts[0].texture == e.jp.frames[0].tex and e.head_parts[3].texture == e.jp.frames[5].tex)

	# M2: palette pulse 0 -> 3 -> 0 at 6 / s; rows chest int(v), face 0 / int(v + 13), knee 0 / int(v + 14)
	var mx := 0.0
	var rows_ok := true
	var seen_face: Dictionary = {}
	var seen_knee: Dictionary = {}
	var seen_chest: Dictionary = {}
	var back := false
	for i in 150:
		_run(e, 1)
		mx = maxf(mx, e.pulse[0])
		if mx >= 3.0 and e.pulse[0] < 2.0:
			back = true
		var iv := int(e.pulse[0])
		seen_chest[e.overlay[0].row] = true
		seen_face[e.overlay[1].row] = true
		seen_knee[e.overlay[2].row] = true
		var want_face := 0 if iv == 0 else int(e.pulse[1] + 13)
		rows_ok = rows_ok and e.overlay[0].row == iv and e.overlay[1].row == (0 if int(e.pulse[1]) == 0 else int(e.pulse[1] + 13)) and e.overlay[2].row == (0 if int(e.pulse[2]) == 0 else int(e.pulse[2] + 14)) and want_face >= 0
	th.check("pulse is a triangle 0 -> 3 -> 0 (1 s period)", mx >= 3.0 and mx < 3.2 and back, str(mx))
	th.check("chest rows 0..3, face rows 0 / 14..16, knee rows 0 / 15..17", rows_ok and seen_chest.size() >= 4 and seen_face.has(14) and seen_face.has(16) and seen_knee.has(15) and seen_knee.has(17) and not seen_face.has(13) and not seen_knee.has(14), "%s %s %s" % [seen_chest.keys(), seen_face.keys(), seen_knee.keys()])
	th.check("whole part: anim speed 0, frozen on its first frame", e.overlay[0].speed == 0.0 and e.overlay[0].frame() == 12 and e.overlay[1].frame() == 1)
	# Palette rows (renderer 0x823d7170 / 0x823d1938: palette u offset = byte +0x55 x 16 / 4096, i.e. every pixel's entry + 16 x row = shift_all):
	# the cells of frames 12 / 1 / 44 use c_last palettes 19 / 2 / 8; at the top of the pulse they land on the authored ramps 22 / 18 / 25.
	var cell_pal := [19, 2, 8]
	var top_row := [3, 16, 17]
	var pal_img: Image = (e.overlay[0].material as ShaderMaterial).get_shader_parameter("palette").get_image()
	for i in 3:
		var ov: MenaceOverlay = e.overlay[i]
		ov.set_row(top_row[i])
		var img: Image = e.jp.frames[ov.frame()].tex.get_image()
		var ent := -1
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and ent < 0:
					ent = int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256
		var sh: int = ((((ent >> 4) + int(top_row[i])) & 255) << 4) | (ent & 15)
		var m := ov.material as ShaderMaterial
		var differs := false   # the target row is an authored ramp, not a copy of the cell palette
		for v in range(1, 16):
			differs = differs or pal_img.get_pixel(((sh >> 4) << 4) + v, 0) != pal_img.get_pixel(((ent >> 4) << 4) + v, 0)
		th.check("part %d: cells on palette %d, row %d shifts to palette %d (shift_all), a different ramp" % [i, cell_pal[i], top_row[i], cell_pal[i] + top_row[i]],
			(ent >> 4) == cell_pal[i] and (sh >> 4) == cell_pal[i] + top_row[i] and m.get_shader_parameter("shift_all") == true and m.get_shader_parameter("palette_offset") == top_row[i] and differs,
			"%d -> %d" % [ent, sh])
		ov.set_row(0)

	# M6: the head tilt is frozen asleep, then opens to pi / 8 after 200 ticks of a whole face
	th.check("asleep: tilt 0 and the counter does not run", e.state == EnemyMenace.S_ASLEEP and e.tilt == 0.0 and e.tilt_cnt == 0.0)
	e._enter(EnemyMenace.S_READY)
	e.forced_pick = 0
	var open_at := -1
	for i in 260:
		_run(e, 1)
		if open_at < 0 and e.tilt_open:
			open_at = i
	th.check("T set once the counter passes 200 ticks (3.33 s)", open_at >= 199 and open_at <= 203, str(open_at))
	th.check("tilt reaches pi / 8 and stays", e.tilt >= PI / 8.0 and e.tilt < PI / 8.0 + 0.02, str(e.tilt))
	th.check("tilt turns the head parts against each other", absf(e.head_parts[0].rotation - (float(e.jp.wa[24]) * TAU / 65536.0 + e.tilt)) < 1e-4 and absf(e.head_parts[1].rotation - (float(e.jp.wa[21]) * TAU / 65536.0 - e.tilt)) < 1e-4, str(e.head_parts[0].rotation))

	# M3: a hit on a whole weak part flinches it: speed 1 to the loop point (hurt frame at tick 13), then frozen again
	e.awake = true
	e.forced_pick = 0
	e.hit_part = 0
	e.receive_hit(10.0, 0)
	th.check("weak hit sets the flinch flag", e.flinch[0] and e.flinch_t[0] == 0.0)
	_run(e, 1)
	th.check("flinch: speed 1", e.overlay[0].speed == 1.0)
	_run(e, 20)
	th.check("hurt frame 32 after 13 ticks", e.overlay[0].frame() == 32, str(e.overlay[0].frame()))
	var n := 0
	while e.flinch[0] and n < 300:
		_run(e, 1)
		n += 1
	th.check("flinch ends at the loop point after >= 0.5 s (tick 68)", n >= 40 and n <= 52 and e.overlay[0].speed == 0.0 and e.overlay[0].frame() == 12, str(n))

	# M4 / M6: the face breaks and burns out (alpha = burn timer), then the skeleton's own frame shows at joint 22, T clears, the head closes
	e.weak_hp[1] = 0.0
	_run(e, 2)
	th.check("broken face burns: overlay alpha follows the burn timer", e.weak_broken[1] and e.overlay[1].modulate.a < 1.0 and e.overlay[1].visible and e.jp.skel_hidden.has(22), str(e.overlay[1].modulate.a))
	var burn_ticks := 0
	var tilt_max := 0.0
	while not e.overlay_gone[1] and burn_ticks < 400:
		_run(e, 1)
		burn_ticks += 1
		tilt_max = maxf(tilt_max, e.tilt)
	th.check("M7: the face-burn raise is capped at pi / 8 (+ one step at most)", tilt_max <= PI / 8.0 + PI / 4.0 / 60.0 + 1e-4, str(tilt_max))
	th.check("face overlay hidden for good after the burn (1.67 s = 100 ticks)", e.overlay_gone[1] and not e.overlay[1].visible and burn_ticks >= 95 and burn_ticks <= 104, str(burn_ticks))
	th.check("joint 22 is given back to the skeleton, joint 8 stays covered", not e.jp.skel_hidden.has(22) and e.jp.skel_hidden.has(8))
	th.check("T cleared by the burn end", not e.tilt_open)
	var closed := false
	for i in 400:
		_run(e, 1)
		if e.tilt == 0.0:
			closed = true
			break
	th.check("the head closes (tilt back to 0) and stays closed with a burnt face", closed)
	_run(e, 400)
	th.check("no re-opening: the counter only runs with a whole face", not e.tilt_open and e.tilt == 0.0)

	# the overlay block stops when the dissolve takes over
	e._overlays_release()
	th.check("release: overlays hidden, skeleton sprites handed back", e.overlays_off and not e.overlay[0].visible and not e.head_parts[0].visible and e.jp.skel_hidden.is_empty())

	e.queue_free()
	target.queue_free()
	await physics_frame
	th.finish()
