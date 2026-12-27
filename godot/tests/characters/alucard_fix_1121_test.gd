# Headless test: godot --headless --path godot --script res://tests/characters/alucard_fix_1121_test.gd
# Alucard Sonnet fix list 2026-11-20 items 2..13 (docs/characters/alucard.md), built 2026-11-21.
extends SceneTree
var th := TestHarness.new(self)

class FakeEnemy extends Node2D:
	var hp := 10.0
	var removed := false
	var box := Rect2()
	func hurt_boxes() -> Array:
		return [box]

class FakeShot extends Node2D:
	var harmful := true
	var dead := false
	var atk := 50.0
	var flags := 0x40000009
	var rect := Rect2()
	var reacted := 0
	func hit_rects() -> Array:
		return [rect]
	func on_guarded() -> void:   # SH-G2: the guard reaction is on_guarded only (no on_player_hit fallback)
		reacted += 1

func _shield() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	var h := StageHit.new()
	h.w = 60
	h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	p.hit = h
	p.use_script = true
	p.fx = 200.0
	p.fy = 480.0
	p.on_ground = true
	p.position = Vector2(200, 480)
	world.add_child(p)
	var kit := CharacterRegistry.kit(2)
	kit.build(p, null, SaveData.new())
	await physics_frame
	var atk := p.attack as AlucardAttack
	var sh: AlucardShield = p.guard_shield
	th.check_eq("SH-O1 kit wires the shield to the player", sh != null, true)
	var item: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			item = d
			break
	atk.set_hands(item, null)
	p.facing = 1
	sh.script_hold = 0
	for i in 3:
		await physics_frame
	var g := sh.guard_rect()
	var dmg := PlayerDamage.new()
	var st := StageObjects.new()
	dmg.setup(p, st)
	p.max_hp = 300.0
	p.hp = 300.0
	# a shot only over the guard box (shifted off the body)
	var body := p.body_rect()
	var shot := FakeShot.new()
	var gx := g.get_center()
	shot.rect = Rect2(gx - Vector2(1, 1), Vector2(2, 2))
	var only_guard := not body.intersects(shot.rect)
	st.bones = [shot]
	th.check_eq("SH-O1 test geometry: shot point is outside the body box", only_guard, true)
	th.check_eq("SH-O1 guard query consumes the shot and runs its reaction", [dmg._guard_query(), shot.reacted], [true, 1])
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("SH-O1 a shot only on the guard box deals nothing", p.hp, 300.0)
	# a shot over both guard and body still damages (two independent queries)
	shot.rect = g.intersection(body).grow(1.0) if g.intersects(body) else body
	th.check_eq("SH-O1 test geometry: box over body and guard", [shot.rect.intersects(body), shot.rect.intersects(g)], [true, true])
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("SH-O1 a box over guard and body still damages", p.hp < 300.0, true)
	world.queue_free()
	await physics_frame

func _init() -> void:
	SePlayer.enabled = false
	await _shield()
	var world := Node2D.new()
	root.add_child(world)
	# --- WA-AL09j ring order
	th.check_eq("rings 256", RingFinder.rings(256.0).size(), 16)
	var r450 := RingFinder.rings(450.0)
	th.check_eq("rings 450 = 28 x 16 + 450", [r450.size(), r450[27], r450[28]], [29, 448.0, 450.0])
	var a := FakeEnemy.new()
	a.box = Rect2(100, 0, 8, 8)      # 100 away -> ring 112
	var b := FakeEnemy.new()
	b.box = Rect2(40, 0, 8, 8)       # 40 away -> ring 48
	var c := FakeEnemy.new()
	c.box = Rect2(44, 0, 8, 8)       # also ring 48, later in the list
	for e in [a, b, c]:
		world.add_child(e)
	th.check_eq("WA-AL09j smallest ring wins", RingFinder.pick(Vector2.ZERO, 450.0, [a, b, c]), b)
	th.check_eq("WA-AL09j first in list inside one ring (not the closest)", RingFinder.pick(Vector2.ZERO, 450.0, [c, b, a]), c)
	th.check_eq("WA-AL09j out of range = none", RingFinder.pick(Vector2.ZERO, 50.0, [a]), null)
	var far := FakeEnemy.new()
	far.box = Rect2(449, 0, 8, 8)    # only the last ring (exactly 450) reaches it
	world.add_child(far)
	th.check_eq("WA-AL09j last ring is exactly the range", RingFinder.pick(Vector2.ZERO, 450.0, [far]), far)
	# --- HF-S1 / HF-W1 Hellfire
	var hf := AlucardHellfire.new()
	hf.y0 = 100.0
	hf.variant = 1
	hf.position = Vector2(0, 100)
	th.check_eq("HF-S1 odd variant inside the band: +1", hf._slope(), 1.0)
	hf.position.y = 120.0
	hf.slope = 0.4
	th.check_eq("HF-S1 odd variant outside the band keeps the last slope", hf._slope(), 0.4)
	hf.variant = 2
	hf.position.y = 100.0
	th.check_eq("HF-S1 even non-zero variant rises: -1", hf._slope(), -1.0)
	hf.position.y = 80.0
	hf.slope = -0.7
	th.check_eq("HF-S1 variant 2 outside the band keeps the last slope", hf._slope(), -0.7)
	hf.variant = 0
	hf.slope = 0.0
	th.check_eq("HF-S1 variant 0 straight", hf._slope(), 0.0)
	hf._emit(3, Vector2.ZERO, 0.0)
	th.check_eq("HF-W1 puffs carry a wobble phase / rate", hf.puffs.all(func(q): return q.wob_phase >= 0.0 and q.wob_phase <= TAU and absf(q.wob_rate) <= 5.0), true)
	var q0 = hf.puffs[0]
	var moved := false
	for i in 20:
		var before: Vector2 = q0.pos
		hf._tick_puffs(1.0 / 60.0)
		moved = moved or q0.pos != before
	th.check_eq("HF-W1 puff moves under drift + wobble", moved, true)
	hf.free()
	# Trail and burst (raw 2026-12-27): embers drift BACKWARD (0x824d9728 facing right), from 10 px x scale ahead of the point; the burst = 7 fire sprites rising (0x824d9390) and int(4 x scale) + 1 rising embers
	var hh := Node2D.new()
	world.add_child(hh)
	var h2 := AlucardHellfire.new()
	h2.setup_spell(1, 5.0, Vector2(300, 100))
	hh.add_child(h2)
	h2.set_physics_process(false)
	for i in 20:
		h2._physics_process(1.0 / 60.0)
	th.check("Hellfire trail drifts backward", not h2.puffs.is_empty() and h2.puffs.all(func(q): return q.vel.x < 0.0), str(h2.puffs.size()))
	h2._explode()
	var n_fire := {}
	var n_blob := {}
	var up := true
	for i in 30:
		for nd in hh.get_children():
			if nd is FxSprite:
				n_fire[nd.get_instance_id()] = true
				up = up and (nd as FxSprite).vel.y < 0.0 and nd.z_index == DrawOrder.EFFECT
			elif nd is FxBlob:
				n_blob[nd.get_instance_id()] = true
		await physics_frame
	th.check_eq("Hellfire burst: 7 rising fire sprites in layer 5, 5 embers at full scale, no hit spark", [n_fire.size(), n_blob.size(), up, hh.get_children().any(func(nd2): return nd2 is HitSpark)], [7, 5, true, false])
	hh.queue_free()
	# --- DI-G2 Dark Inferno glow = optcam lens
	var di := AlucardDarkInferno.new()
	di.setup_spell(1, 5.0, Vector2(100, 380))
	world.add_child(di)
	await physics_frame
	di._make_glow()
	var gm := di.glow.material as ShaderMaterial
	th.check_eq("DI-G2 glow material is the optcam one (amount 1, power 0.05, normal)", [gm != null and gm.shader == Optcam.SHADER, gm.get_shader_parameter("amount"), snappedf(float(gm.get_shader_parameter("power")), 0.0001)], [true, 1.0, 0.05])
	di.state = 3
	di.fade = 0.4
	di._process(0.0)
	th.check_eq("DI-G2 glow scale = 1.5 - time in the fade; no alpha fade", [snappedf(di.glow_holder.scale.x, 0.001), di.glow.modulate.a], [0.9, 1.0])
	di.queue_free()
	# State 3 brakes: speed - accel x dt (fnmsubs 0x824bee8c), accel falls by 5 per update; a blocked front only clears this update's velocity (0x824bfa70)
	var d3 := AlucardDarkInferno.new()
	d3.setup_spell(1, 5.0, Vector2(100, 380))
	world.add_child(d3)
	d3.set_physics_process(false)
	d3.state = 3
	d3.speed = 160.0
	d3.accel = 910.0
	var d3x := d3.position.x
	for i in 20:
		d3._physics_process(1.0 / 60.0)
	th.check("Dark Inferno stops within 0.2 s once it fades (11 updates, about 14 px)", d3.speed == 0.0 and d3.position.x - d3x > 10.0 and d3.position.x - d3x < 17.0, "%.1f px, speed %.0f" % [d3.position.x - d3x, d3.speed])
	d3.state = 2
	d3.speed = 100.0
	d3.accel = 110.0
	d3.t = 1.0
	d3.is_solid = func(_p: Vector2) -> bool: return true
	d3.overlay_at = func(_p: Vector2) -> bool: return true
	d3._physics_process(1.0 / 60.0)
	th.check("Dark Inferno at a wall: state 3, the speed stays and is braked from there", d3.state == 3 and d3.speed > 100.0 and d3.vel == Vector2.ZERO, "%d %.0f" % [d3.state, d3.speed])
	d3.queue_free()
	# --- BK-P1 / BK-T1 Blue Knuckles
	var feeth := [Vector2(300, 480)]
	var feet: Vector2 = feeth[0]
	var pt := func() -> Vector2: return feeth[0]
	var bk := AlucardBlueKnuckles.new()
	bk.setup(1, false, pt)
	world.add_child(bk)
	th.check_eq("BK-P1 standing start = feet + (0, -8)", bk.position, feet + Vector2(0, -8))
	var bc := AlucardBlueKnuckles.new()
	bc.setup(-1, true, pt)
	th.check_eq("BK-P1 crouching start = feet + (8 dir, 16)", bc.position, feet + Vector2(-8, 16))
	bc.free()
	for i in 6:
		bk.step(1.0 / 60.0)
	var off6 := bk.offset
	feet = Vector2(350, 480)
	feeth[0] = feet   # the owner moves: the object, the hit box and the trail follow
	bk.step(1.0 / 60.0)
	th.check_eq("BK-P1 object follows the owner point", bk.position, feet + Vector2(0, -8))
	th.check_eq("BK-P1 path offset integrated per update (v += a dt, p += v dt)", bk.offset.is_equal_approx(off6 + (bk.vel) * (1.0 / 60.0)), true)
	th.check_eq("BK-P1 hit square at position + path offset", bk.hit_rects()[0].get_center().is_equal_approx(bk.position + bk.offset), true)
	th.check_eq("BK-T1 discs are stored as path offsets", bk.discs.size() == 7 and bk.discs[0].has("off") and not bk.discs[0].has("pos"), true)
	th.check_eq("BK-T1 additive blend", (bk.material as CanvasItemMaterial).blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)
	bk.free()
	# --- SS-F1 Soul Steal flash ring shader
	var ssh: Shader = load("res://characters/alucard/attacks/alucard_soul_steal.gdshader")
	th.check_eq("SS-F1 shader loads with the amp uniform", ssh != null and ssh.code.contains("uniform float amp") and ssh.code.contains("R * (r - a) / (R - a)") and ssh.code.contains("COLOR = vec4(texture(screen_tex, suv).rgb, 1.0)"), true)
	var ss := AlucardSoulSteal.new()
	ss.phase = PI * 0.5
	th.check_eq("SS-F1 amplitude 81 at phase pi / 2 (A of the inner circle)", ss.amplitude(), 81.0)
	ss.free()
	# --- DM-S1 Dark Metamorphosis 1.01 base scale
	th.check_eq("DM-S1 steady copy 1.01, ring scale x 1.01", [AlucardDarkMeta.draw_scale(1.0), AlucardDarkMeta.draw_scale(2.0)], [1.01, 2.02])
	th.finish()
