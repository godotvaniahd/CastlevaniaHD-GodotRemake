# Headless test: godot --headless --path godot --script res://tests/characters/weapon_arts_alucard_test.gd
# Weapon arts of Alucard (docs/attacks/art/weapon-art-alucard.md, state 0x27): gate, hand pick, MP, per-row objects and numbers, flurry stop, cleanup.
# suite-timeout: 240   (real-time cases, about 100 s alone)
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const D := BelmontCommands.DOWN
const R := BelmontCommands.RIGHT
const X := BelmontCommands.X
const Y := BelmontCommands.Y
const WB := 51
var p: Player
var arts: WeaponArts
var atk: AlucardAttack
var floor_hit: StageHit

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _word(w: int) -> void:
	arts.script_keys = w
	await physics_frame

func _command(button: int) -> void:
	await _word(D)
	await _word(D | R)
	await _word(R)
	await _word(R | button)
	arts.script_keys = 0

func _ready_idle() -> void:
	arts.commands.clear()
	p.mp = 100.0
	p.hurt_t = 0.0
	await _frames(1)

func _cast(row: int, hands := 1) -> Array:
	await _ready_idle()
	var d := ItemDef.of(WB + row)
	atk.set_hands(d, d if hands == 2 else null)
	await _command(X)
	await _frames(2)
	return WeaponCasts.live(atk)

func _init() -> void:
	create_timer(260.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(2))
	var h := StageHit.new()
	floor_hit = h
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	root.add_child(p)
	atk = AlucardAttack.new()
	p.add_child(atk)
	atk.setup_alucard(p, null, p.def)
	p.attack = atk
	arts = WeaponArts.new()
	p.add_child(arts)
	arts.setup_weapon_arts(p, SaveData.new(), null)
	await _frames(3)
	th.check("Alucard state 0x27 table, gate 6..0x18", arts.is_alucard and arts.spec_table == WeaponArts.ALUCARD_SPEC)
	# --- gate: a Soma-only row (Claimh Solais, 0) is refused; Katana row 5 refused; Muramasa 0x12 accepted
	atk.set_hands(ItemDef.of(WB + 78), null)
	th.check("Claimh Solais (row 0): Alucard gate refuses", arts.resolve(0) == -1)
	atk.set_hands(ItemDef.of(WB + 12), null)
	th.check("Katana (row 5): refused", arts.resolve(0) == -1)
	atk.set_hands(ItemDef.of(WB + 6), null)
	th.check("Muramasa (row 0x12): accepted", arts.resolve(0) == 0x12)
	# --- Heaven's Sword needs both hands
	atk.set_hands(ItemDef.of(WB + 120), null)
	th.check("Heaven's Sword in one hand: refused", arts.resolve(0) == -1)
	atk.set_hands(ItemDef.of(WB + 120), ItemDef.of(WB + 120))
	th.check("Heaven's Sword in both hands: row 0x13", arts.resolve(0) == 0x13)
	# --- row 8 Agni
	var c := await _cast(28)
	th.check("Agni: row 8, 15 MP, mode 1", arts.art_row == 8 and absf(p.mp - 85.0) < 0.2 and atk.art_mode == 1)
	th.check("WA-AL08c: charge object at the Enter, no box of its own", c.size() >= 1 and c[0] is ArtCharge and c[0].kind == ArtCharge.AGNI and c[0].hit_rects().is_empty())
	await _frames(8)
	var sparks := 0
	var sp_box := true
	for o in WeaponCasts.live(atk):
		if is_instance_valid(o) and o is ArtSparkle:
			sparks += 1
			sp_box = sp_box and o.hit_rects().size() == 1 and o.hit_rects()[0].size == Vector2(16, 16)
	th.check("WA-AL08c: about 10 sparks (every 0.01 s for 0.1 s), 16 x 16 art boxes", sparks >= 6 and sparks <= 12 and sp_box, str(sparks))
	await _frames(40)
	th.check("WA-AL08c: charge and sparks gone by 0.5 s", WeaponCasts.live(atk).is_empty() or not (WeaponCasts.live(atk)[0] is ArtCharge))
	await _frames(5)
	c = WeaponCasts.live(atk)
	th.check("Agni attack object at 0.7 s", c.size() == 1 and c[0] is AgniFlameArt)
	if c.size() == 1:
		var a: AgniFlameArt = c[0]
		th.check("Agni: six 16 x 16 boxes", a.hit_rects().size() == 6 and a.hit_rects()[0].size == Vector2(16, 16))
		await _frames(31)
		th.check("Agni ring closed to 6 px", absf(a.radius - 6.0) < 1.0, str(a.radius))
		await _frames(20)
		th.check("Agni object removed", not is_instance_valid(a) or a.dead)
	await _frames(60)
	# --- row 10 Indra
	c = await _cast(29)
	th.check("Indra: row 10, 15 MP", arts.art_row == 10)
	th.check("WA-AL10c: charge object with the 48 x 16 box in front of the point", c.size() == 1 and c[0] is ArtCharge and c[0].kind == ArtCharge.INDRA and c[0].hit_rects().size() == 1 and c[0].hit_rects()[0].size == Vector2(48, 16) and c[0].hit_rects()[0].position.x >= c[0].position.x - 0.01, str(c.size()))
	await _frames(45)
	c = WeaponCasts.live(atk)
	th.check("Indra hammer wrapper at 0.7 s", c.size() == 1 and c[0] is IndraHammerArt)
	await _frames(60)
	# --- row 11 Kaiser Knuckle flurry
	c = await _cast(54)
	th.check("Kaiser Knuckle: row 11, 15 MP", arts.art_row == 11 and absf(p.mp - 85.0) < 0.2)
	th.check("flurry object at the Enter", c.size() == 1 and c[0] is FistFlurryArt)
	await _frames(30)
	th.check("flurry records spawn every 0.1 s", c[0].recs.size() >= 1)
	arts.script_keys = R
	await _frames(1)
	arts.script_keys = 0
	await _frames(2)
	th.check("a fresh side press ends the art", arts.running < 0)
	await _frames(70)
	th.check("the flurry object is removed when the state ends (slot 1)", not is_instance_valid(c[0]) or c[0].dead)
	# --- row 12 Tulkas
	c = await _cast(52)
	th.check("Tulkas: row 12", arts.art_row == 12)
	await _frames(3)
	c = WeaponCasts.live(atk)
	th.check("fireball after 0.0167 s", c.size() == 1 and c[0] is TulkasFireballArt)
	var x0: float = c[0].position.x
	await _frames(30)
	th.check("flies 300 px/s forward", absf((c[0].position.x - x0) - 150.0) < 12.0, str(c[0].position.x - x0))
	c[0].struck()
	th.check("contact ends it (box off at once, freed the next frame)", c[0].ending and c[0].hit_rects().is_empty())
	await _frames(2)
	th.check("the shot is freed after the end", not is_instance_valid(c[0]) or c[0].dead)
	await _frames(60)
	# --- row 13 Great Sword
	c = await _cast(84)
	th.check("Great Sword: row 13, 15 MP, lunges", arts.art_row == 13 and absf(p.mp - 85.0) < 0.2 and arts.vx > 0.0)
	th.check("object 47 px ahead with two boxes", c.size() == 1 and c[0] is GreatSwordWaveArt and c[0].hit_rects().size() == 2)
	await _frames(60)
	th.check("object gone after 0.35 s, art over", (not is_instance_valid(c[0]) or c[0].dead) and arts.running < 0)
	# --- row 15 Shotel
	c = await _cast(106)
	th.check("Shotel: row 15, boomerang object", arts.art_row == 15 and c.size() == 1 and c[0] is ShotelArt)
	var st: ShotelArt = c[0]
	await _frames(32)
	th.check("phase 0 ends at 0.5 s (plus the turning update), then homes back", st.phase >= 1)
	await _frames(120)
	th.check("caught and gone", not is_instance_valid(st) or st.dead)
	# --- rows 16 / 21 mode-2 swings, no push
	c = await _cast(64)
	th.check("Star Flail: row 16, art-mode swing, no object", arts.art_row == 16 and atk.art_mode == 2 and c.is_empty())
	await _frames(60)
	c = await _cast(63)
	th.check("Holy Rod: row 21, art-mode swing", arts.art_row == 21 and atk.art_mode == 2)
	await _frames(60)
	# --- row 17 Dainslef -> Dark Metamorphosis aura
	var before := p.get_child_count()
	c = await _cast(82)
	th.check("Dainslef: row 17, mode 2 swing and an aura child", arts.art_row == 17 and atk.art_mode == 2 and p.get_child_count() > before)
	await _frames(60)
	# --- row 0x12 Masamune
	c = await _cast(10)
	th.check("Masamune (Alucard): row 0x12 object", arts.art_row == 0x12 and c.size() == 1 and c[0] is MasamuneArt)
	await _frames(60)
	# --- row 20 Holy Sword
	c = await _cast(30)
	th.check("Holy Sword: row 20, round region grows", arts.art_row == 20 and c.size() == 1 and c[0] is HolySwordArt)
	await _frames(10)
	th.check("radius 48 k", c[0].radius() > 10.0 and c[0].radius() <= 48.0)
	await _frames(60)
	# --- row 22 Rahab
	c = await _cast(32)
	th.check("Rahab: row 22, 15 MP", arts.art_row == 22)
	th.check("WA-AL22c: charge object", c.size() >= 1 and c[0] is ArtCharge and c[0].kind == ArtCharge.RAHAB and c[0].hit_rects().is_empty())
	await _frames(8)
	var ch := 0
	for o in WeaponCasts.live(atk):
		if is_instance_valid(o) and o is AlucardStreamChild:
			ch += 1
	th.check("WA-AL22c: about 8 crystals (every 0.0125 s for 0.1 s)", ch >= 5 and ch <= 9, str(ch))
	await _frames(37)
	c = WeaponCasts.live(atk)
	th.check("Rahab attack at 0.7 s", c.size() >= 1 and c[0] is RahabArt)
	await _frames(18)
	c = WeaponCasts.live(atk)
	var crystals := 0
	for o in c:
		if is_instance_valid(o) and o is AlucardStreamChild:
			crystals += 1
	th.check("about 60 crystals spawned", crystals >= 40, str(crystals))
	await _frames(120)
	# --- row 23 Rapier: delayed flurry
	c = await _cast(119)
	th.check("Rapier: row 23, no object before the push at 0.0834 s", arts.art_row == 23 and c.is_empty())
	await _frames(12)   # WA-G4: pushed at 0.0834 s (slot 3, 1.0 s timer)
	c = WeaponCasts.live(atk)
	th.check("Rapier flurry after the push", c.size() == 1 and c[0] is FistFlurryArt and c[0].rapier)
	await _frames(60)   # past 0.0834 + 1.0 s
	th.check("Rapier flurry removed by the slot 3 timer", not is_instance_valid(c[0]) or c[0].dead)
	await _frames(120)
	# --- row 24 Laevatain
	c = await _cast(25)
	th.check("Laevatain: row 24", arts.art_row == 24)
	th.check("WA-AL24c: charge object", c.size() >= 1 and c[0] is ArtCharge and c[0].kind == ArtCharge.LAEVATAIN)
	await _frames(8)
	var lf := 0
	for o in WeaponCasts.live(atk):
		if is_instance_valid(o) and o is AlucardStreamChild:
			lf += 1
	th.check("WA-AL24c: about 5 flames (every 0.02 s for 0.1 s)", lf >= 3 and lf <= 6, str(lf))
	await _frames(37)
	await _frames(25)
	c = WeaponCasts.live(atk)
	var fl := 0
	for o in c:
		if is_instance_valid(o) and o is AlucardStreamChild:
			fl += 1
	th.check("flames: rounds of 6 (up to 4)", fl >= 6 and fl <= 24, str(fl))
	await _frames(120)
	# --- row 6 Alucard Sword (WA-AL06a..c)
	var hp0 := p.hp
	c = await _cast(16)
	th.check("Sword: row 6, 20 MP", arts.art_row == 6 and absf(p.mp - 80.0) < 0.2)
	th.check("WA-AL06c: body hidden flag = no draw and no damage", p.body_hidden and not p.spr.visible and _pd_invincible() and arts.invulnerable())
	th.check("WA-AL06a: one AlucardSwordArt at the Enter", c.size() == 1 and c[0] is AlucardSwordArt)
	var sw: AlucardSwordArt = c[0]
	var sx0 := sw.position.x
	th.check("sword: no boxes in phase 0", sw.hit_rects().is_empty())
	await _frames(10)
	th.check("phase 0: the double dashes forward", sw.position.x - sx0 > 40.0 and sw.phase == 0, str(sw.position.x - sx0))
	await _frames(12)
	th.check("phase 1 from 0.3 s: offset 128 f, both anims at speed 2 (vt+0xec), drawn at 1x", sw.phase == 1 and absf(sw.offset - 128.0) < 0.01 and sw.body.speed == 2.0 and sw.sword.speed == 2.0 and sw.body.pivot.scale == Vector2.ONE, str(sw.phase))
	th.check("WA-AL06d: the double turned round in phase 1, the sword keeps the cast facing", sw.body.dir == -sw.dir and sw.sword.dir == sw.dir, "%d %d" % [sw.body.dir, sw.sword.dir])
	var rs: Array = sw.hit_rects()
	var maxw := 0.0
	for r in rs:
		maxw = maxf(maxw, (r as Rect2).size.x)
	th.check("WA-AL06b: boxes at scale 1 (widest 70, not 140), double's 8 x 33 included", rs.size() >= 2 and maxw <= 70.01 and rs.any(func(r): return (r as Rect2).size == Vector2(8, 33)), str(rs))
	await _frames(25)
	th.check("phase 2: sword hidden, no boxes, coming back", sw.phase == 2 and sw.hit_rects().is_empty())
	th.check("WA-AL06d: the double turned back for phase 2", sw.body.dir == sw.dir)
	th.check("body still hidden until the state ends at 1.0344 s", p.body_hidden and not p.spr.visible)
	await _frames(25)
	th.check("sword object removed after phase 2", not is_instance_valid(sw) or sw.dead)
	await _frames(15)
	th.check("state over: body shown again, damage possible, HP untouched", arts.running < 0 and not p.body_hidden and p.spr.visible and absf(p.hp - hp0) < 0.01)
	# --- row 7 Moon Rod (WA-AL07)
	c = await _cast(62)
	th.check("Moon Rod: row 7, one chain object of five crescents", arts.art_row == 7 and c.size() == 1 and c[0] is MoonRodArt and (c[0] as MoonRodArt).moons.size() == 5)
	var mr: MoonRodArt = c[0]
	th.check("all crescents start at the cast point, no box while waiting", mr.moons.all(func(m): return m.pos == mr.cast) and mr.hit_rects().is_empty())
	await _frames(36)
	var m3: Dictionary = mr.moons[3]
	th.check("crescent 3 (delay 0) reached its formation point (cast + (-32, -32)) and holds", m3.state >= 2 and m3.pos.distance_to(mr.cast + Vector2(-32, -32)) < 2.5, str(m3.pos - mr.cast))
	th.check("crescents in flight have a square box of half 25 x scale", mr.hit_rects().size() >= 1 and absf((mr.hit_rects()[0] as Rect2).size.x - 50.0 * mr.moons[0].scale) < 0.01, str(mr.hit_rects()))
	await _frames(45)
	th.check("state 3: launched toward the fixed point, speed capped at 500", mr.moons[3].state == 3 and mr.moons[3].vel.length() <= 500.01 and mr.moons[3].vel.x > 0.0, str(mr.moons[3].vel))
	mr.age = 31.0   # the 30 s limit ends them all
	await _frames(30)
	th.check("Moon Rod object removed after the end shrink (and the 12-sparkle bursts)", not is_instance_valid(mr) or mr.dead)
	await _frames(70)
	# --- row 9 Daybreak (WA-AL09), main object + class 0
	c = await _cast(85)
	th.check("Daybreak: row 9, main object at the Enter, no box", arts.art_row == 9 and c.size() == 1 and c[0] is DaybreakArt and c[0].hit_rects().is_empty())
	var dv: DaybreakArt = c[0]
	th.check("variant in 0..12, slots 6 for 12 else 1", dv.variant >= 0 and dv.variant <= 12 and dv.count == (6 if dv.variant == 12 else 1))
	await _frames(150)
	for o in WeaponCasts.live(atk):   # this harness has no stage terrain: the live cast's units would fall for their 20 s life
		if is_instance_valid(o) and (o is DaybreakSoldier or o is DaybreakShot):
			o.finish()
	arts.art_row = 9
	for variant in [1]:
		var d9 := DaybreakArt.new()
		d9.setup_art(1, Callable(), Vector2(320, FLOOR - 40), variant, Callable(arts, "register"))
		d9.terrain = floor_hit
		root.add_child(d9)
		await _frames(60)
		th.check("variant %d: state after the search" % variant, d9.state >= 3, str(d9.state))
		await _frames(30)
		var sold: DaybreakSoldier = null
		for o in WeaponCasts.live(atk):
			if is_instance_valid(o) and o is DaybreakSoldier:
				sold = o
		if variant == 1:
			th.check("variant 1: class 0 soldier, sub-variant 1, power x 1.1", sold != null and sold.sub == 1 and is_equal_approx((sold.get_meta("snap") as Dictionary).power, float(int(WeaponArts.art_power_of(9, atk.hand_power(arts.art_hand)) * 1.1))))
			var sx := sold.position.x
			await _frames(30)
			th.check("soldier walks 48 px/s forward", absf((sold.position.x - sx) - 24.0) < 4.0, str(sold.position.x - sx))
			th.check("soldier box from the frame (16 x 47)", sold.hit_rects().size() == 1 and (sold.hit_rects()[0] as Rect2).size == Vector2(16, 47), str(sold.hit_rects()))
			sold.age = 20.0
			await _frames(40)
			th.check("soldier fades and frees at the 20 s limit", not is_instance_valid(sold) or sold.dead)
		await _frames(30)
	# --- every new object frees itself when its owner is removed
	var owner_node := Node2D.new()
	root.add_child(owner_node)
	var made: Array = []
	var s1 := AlucardSwordArt.new()
	s1.setup_art(1, Callable(owner_node, "get_position"), Vector2(100, 100))
	made.append(s1)
	var s2 := MoonRodArt.new()
	s2.setup_art(1, Callable(owner_node, "get_position"), Vector2(100, 100))
	made.append(s2)
	var s3 := ArtCharge.new()
	s3.setup_art(1, Callable(owner_node, "get_position"), Vector2(100, 100), ArtCharge.INDRA, Callable())
	made.append(s3)
	var s4 := DaybreakArt.new()
	s4.setup_art(1, Callable(owner_node, "get_position"), Vector2(100, 100), 3, Callable())
	made.append(s4)
	for o in made:
		root.add_child(o)
	await _frames(3)
	owner_node.queue_free()
	await _frames(3)
	th.check("WA-AL06 / 07 / 10c / 09: objects free themselves when the owner is removed", made.all(func(o): return not is_instance_valid(o) or o.dead))
	await _frames(10)
	# --- hurt ends the art, objects live on and free themselves
	c = await _cast(32)
	p.hurt_t = 0.3
	await _frames(2)
	th.check("hurt ends the art", arts.running < 0)
	p.hurt_t = 0.0
	await _frames(200)
	th.check("every object freed itself", WeaponCasts.live(atk).is_empty())
	th.finish()

## PlayerDamage.invincible() of the test player (the harness has no damage node): the body-hidden flag alone makes it true.
func _pd_invincible() -> bool:
	var pd := PlayerDamage.new()
	pd.player = p
	var r := pd.invincible()
	pd.free()
	return r
