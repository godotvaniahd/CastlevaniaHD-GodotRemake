# Headless test: godot --headless --path godot --script res://tests/characters/weapon_arts_alucard_fix_test.gd
# Alucard weapon art leftovers 2026-11-19 (docs/attacks/art/weapon-art-alucard.md): WA-AL11b / 23b FistFlurryArt (first record after one period, spawns during the linger,
# Kaiser shared part, Rapier static frames 0x14 + min(3, age / 0.025) at cast + (0, 19)), WA-AL13b GreatSwordWave palette rows, WA-AL15b ShotelArt static frame 0x39,
# WA-AL20b HolySwordArt parts (anims 0x11 / 0x20 / 0x20, rotations 0 / 0 / f pi/4, additive).
extends SceneTree
var th := TestHarness.new(self)

func _png(opd: String, base: String, n: int) -> String:
	return String(BelmontShot.opd(opd, base).frames[n].png)

func _init() -> void:
	SePlayer.enabled = false
	var world := Node2D.new()
	root.add_child(world)
	var pt := func() -> Vector2: return Vector2(100, 380)
	# --- WA-AL11b Kaiser Knuckle
	var k := FistFlurryArt.new()
	k.setup_art(1, pt, Vector2(100, 380), false)
	world.add_child(k)
	await physics_frame
	for i in 5:
		k.step(1.0 / 60.0)   # 0.083 s < 0.1 s
	th.check_eq("WA-AL11b (a) no record before one full period", k.recs.size(), 0)
	for i in 3:
		k.step(1.0 / 60.0)
	th.check_eq("WA-AL11b (a) first record after 0.1 s", k.recs.size(), 1)
	th.check_eq("WA-AL11b (c) one shared part, one copy per record", [k.shared != null, k.recs[0].spr != null, k.recs[0].part == null], [true, true, true])
	th.check_eq("WA-AL11b (c) box = box 0 of the shared frame", k.hit_rects().size(), 1)
	k.stop()   # WA-G4: the host removal (vt+0x5c) releases all fists at once, no linger
	th.check_eq("WA-G4 the flurry is gone at the host removal", [k.dead, k.recs.size()], [true, 0])
	# --- WA-AL11c spawn period = min(re-hit, cap)
	var rh11 := WeaponArts.art_rehit_of(11)
	th.check_eq("WA-AL11c Kaiser re-hit o26 = 4 f", absf(rh11 - 4.0 * TargetRehit.FRAME_S) < 1e-6, true)
	var k2 := FistFlurryArt.new()
	k2.setup_art(1, pt, Vector2(100, 380), false, rh11)
	th.check_eq("WA-AL11c Kaiser period = 0.0667 s", absf(k2.period - minf(rh11, 0.1)) < 1e-6 and k2.period < 0.07, true)
	k2.free()
	var r2 := FistFlurryArt.new()
	r2.setup_art(1, pt, Vector2(100, 380), true, WeaponArts.art_rehit_of(23))
	th.check_eq("WA-AL11c Rapier period = min(re-hit, 0.05)", absf(r2.period - minf(WeaponArts.art_rehit_of(23), 0.05)) < 1e-6, true)
	r2.free()
	# --- WA-AL23b Rapier
	var r := FistFlurryArt.new()
	r.setup_art(1, pt, Vector2(100, 380), true)
	th.check_eq("WA-AL23b spawn = cast + (0, 19)", r.position, Vector2(100, 399))
	world.add_child(r)
	await physics_frame
	for i in 2:
		r.step(1.0 / 60.0)
	th.check_eq("WA-AL11b (a) Rapier: none before one period (0.033 s)", r.recs.size(), 0)
	r.step(1.0 / 60.0)
	var found := r.recs.size() > 0
	th.check_eq("WA-AL23b a record exists after the period", found, true)
	var rec: Dictionary = r.recs[0]
	th.check_eq("WA-AL23b static frame 0x14 at age 0", (rec.part as WeaponArtPart).sprite.texture.resource_path.ends_with(_png("arsw10", WeaponArtPart.AR, 0x14 + mini(3, int(float(rec.age) / 0.025)))), true)
	for i in 5:   # age ~0.083
		r.step(1.0 / 60.0)
	rec = r.recs[0]
	var want := 0x14 + mini(3, int(float(rec.age) / 0.025))
	th.check_eq("WA-AL23b frame 0x14 + min(3, age / 0.025)", (rec.part as WeaponArtPart).sprite.texture.resource_path.ends_with(_png("arsw10", WeaponArtPart.AR, want)), true)
	r.finish()
	# --- WA-AL13b great sword wave palette rows
	th.check_eq("WA-AL13b rows", [0x55, 0x56, 0x58, 0x59, 0x54, 0x57, 0x5a].map(func(i): return GreatSwordWave.palette_of(i)), [0x99, 0x97, 0x98, 0x95, 0x9b, 0x9b, 0x9b])
	for item in [0x55, 0x59, 0x54]:
		var w := GreatSwordWave.new()
		w.setup_wave(-1, Vector2(50, 50), item)
		world.add_child(w)
		await physics_frame
		var m := w.s.material as ShaderMaterial
		th.check_eq("WA-AL13b wave item %x" % item, [int(m.get_shader_parameter("palette_offset")), m.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD], w.s.flip_h], [GreatSwordWave.palette_of(item), true, true])
		w.queue_free()
	# --- WA-AL15b Shotel
	var s := ShotelArt.new()
	s.setup_art(1, pt, Vector2(100, 380))
	world.add_child(s)
	await physics_frame
	var tex0 := s.part.sprite.texture
	for i in 12:
		s.step(1.0 / 60.0)
	th.check_eq("WA-AL15b static frame 0x39, no anim steps", [s.part.steps.is_empty(), s.part.sprite.texture == tex0, tex0.resource_path.ends_with(_png("arsw0c", WeaponArtPart.AR, 0x39))], [true, true, true])
	var b0: Array = s.hit_rects()
	for i in 6:
		s.step(1.0 / 60.0)
	var b1: Array = s.hit_rects()
	th.check_eq("WA-AL15b the blade turns about its frame pivot (15, 7): picture at (-15, -15), box centred", [s.part.sprite.position + s.part.sprite.offset, b1[0].position - s.position], [Vector2(-15, -15), Vector2(-15, -15)])
	th.check_eq("WA-AL15b box not rotated by the spin (size constant, 32 x 32)", [b0.size(), b0[0].size, b1[0].size], [1, Vector2(32, 32), Vector2(32, 32)])
	s.finish()
	# --- WA-AL20b Holy Sword
	for f in [1, -1]:
		var h := HolySwordArt.new()
		h.setup_art(f, pt, Vector2(100, 380))
		world.add_child(h)
		await physics_frame
		var o := BelmontShot.opd("com00", WeaponArtPart.COM)
		var n11: int = o.anims[0x11].steps.size()
		var n20: int = o.anims[0x20].steps.size()
		th.check_eq("WA-AL20b anims 0x11 / 0x20 / 0x20 (f %d)" % f, h.parts.map(func(p): return p.steps.size()), [n11, n20, n20])
		th.check_eq("WA-AL20b exe angle 0 / 0 / f pi/4, counter-clockwise (f %d)" % f, h.parts.map(func(p): return snappedf(p.pivot.rotation, 0.0001)), [0.0, 0.0, snappedf(-float(f) * PI / 4.0, 0.0001)])
		th.check_eq("WA-AL20b additive, part 0 in front (f %d)" % f, [h.parts.all(func(p): return (p.sprite.material as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]), h.parts[0].pivot.z_index > h.parts[1].pivot.z_index, h.parts[1].pivot.z_index > h.parts[2].pivot.z_index], [true, true, true])
		h.finish()
	th.finish()
