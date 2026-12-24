# Headless test: godot --headless --path godot --script res://tests/characters/weapon_arts_soma_test.gd
# Weapon arts of Soma (docs/attacks/art/, WA-G1..G3, WA-00..05, WA-18): command + hand pick + gate + MP, state 0x25 per row, spawned objects, boxes, power / flags, cleanup.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const D := BelmontCommands.DOWN
const R := BelmontCommands.RIGHT
const X := BelmontCommands.X
const Y := BelmontCommands.Y
const WEAPON_BASE := 51   # global id of weaponset row 0
var p: Player
var arts: WeaponArts
var atk: SomaAttack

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

func _init() -> void:
	create_timer(120.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(2))
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = load("res://characters/soma/soma.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	root.add_child(p)
	atk = SomaAttack.new()
	p.add_child(atk)
	atk.setup_default(p, null)
	p.attack = atk
	arts = WeaponArts.new()
	p.add_child(arts)
	arts.setup_weapon_arts(p, SaveData.new(), null)
	await _frames(3)
	th.check("skill is the weapon arts part", p.skill == arts)
	# --- records and rules
	th.check("art power rule: int(hand power x o1c x 0.01)", WeaponArts.art_power_of(0, 100.0) == 200.0 and WeaponArts.art_power_of(1, 99.0) == 59.0)
	th.check("flags row 0: o0c 65 (bits 0, 6) + 0x20000", WeaponArts.art_flags_of(0) == (0x20 | 0x800 | 0x20000), str(WeaponArts.art_flags_of(0)))
	th.check("re-hit row 0: 30 f / 59.94", absf(WeaponArts.art_rehit_of(0) - 30.0 / 59.94) < 0.001)
	th.check("gate Soma: rows < 6 and 0x12 only", WeaponArts.gate(false, 5) and WeaponArts.gate(false, 0x12) and not WeaponArts.gate(false, 6) and not WeaponArts.gate(false, 0x13))
	th.check("gate Alucard: 6..0x18", WeaponArts.gate(true, 6) and WeaponArts.gate(true, 0x18) and not WeaponArts.gate(true, 5) and not WeaponArts.gate(true, 0x19))
	# --- the starting Axe (o2a 5 -> row 4) in hand X; Y empty
	await _ready_idle()
	th.check("Axe: art row 4 from the X hand", arts.resolve(0) == 4 and arts.resolve(1) == -1)
	# --- no MP: nothing starts
	p.mp = 5.0
	await _command(X)
	th.check("not enough MP (15 needed): nothing starts", arts.running < 0)
	# --- row 0 Claimh Solais in the Y hand: the Y button picks it
	await _ready_idle()
	atk.set_hands(null, ItemDef.of(WEAPON_BASE + 78))
	th.check("Claimh Solais in Y: row 0 from the Y hand", arts.resolve(1) == 0)
	SePlayer.played.clear()
	await _command(Y)
	th.check("SO-P8-5: row 0 (no weapon object) plays no weapon cue", SePlayer.played.is_empty(), str(SePlayer.played))
	th.check("Y + command starts row 0, state 0x25, MP 20 paid", arts.running >= 0 and arts.art_row == 0 and arts.art_hand == 1 and absf(p.mp - 80.0) < 0.1, "mp %s" % p.mp)
	th.check("Soma anim 0x85 (OPD %d)" % p.def.opd_of(0x85), p.spr.animation == "a%03d" % p.def.opd_of(0x85), p.spr.animation)
	await _frames(1)
	var casts := WeaponCasts.live(atk)
	th.check("one Claimh Solais object pushed at the Enter", casts.size() == 1 and casts[0] is ClaimhSolaisArt)
	var c: ClaimhSolaisArt = casts[0]
	th.check("object position = body middle + (0, -8)", absf(c.position.y - (p.target_point().y - 8.0)) < 1.0, str(c.position))
	var snap: Dictionary = c.get_meta("snap")
	th.check("snap: art re-hit list, power = o1c 200 % of the hand, flags", snap.kind == 2 and snap.power == WeaponArts.art_power_of(0, atk.hand_power(1)) and snap.flags == WeaponArts.art_flags_of(0))
	th.check("two boxes while sweeping", c.hit_rects().size() == 2)
	th.check("rooted: velocity 0", p.vel == Vector2.ZERO)
	var b0: Array = c.hit_rects()
	await _frames(20)
	var b1: Array = c.hit_rects()
	th.check("boxes turn with the blade", b0[0] != b1[0])
	# WA-00b / c / d: the exe box formula at A = +-pi/2, 0 for both facings; the blade is the static OPD frame 0
	for f in [1, -1]:
		var q := ClaimhSolaisArt.new()
		q.setup_art(f, Callable(), Vector2(100, 200))   # position = (100, 192)
		th.check("WA-00c start A = +f pi/2 (f %d)" % f, absf(q.ang - f * PI / 2.0) < 0.001)
		var rs: Array = q.hit_rects()
		th.check("WA-00c f %d, A = +f pi/2: boxes (x + 18, y - 66 f) / (x + 16, y - 23 f): up for f 1, down for f -1" % f,
			rs[0].get_center().distance_to(Vector2(100 + 18, 192 - 66 * f)) < 0.01 and rs[1].get_center().distance_to(Vector2(100 + 16, 192 - 23 * f)) < 0.01, str(rs))
		q.ang = 0.0
		rs = q.hit_rects()
		th.check("WA-00c f %d, A = 0: (x - b, y + a f) = (x + 66, y + 18 f)" % f, rs[0].get_center().distance_to(Vector2(100 + 66, 192 + 18 * f)) < 0.01, str(rs))
		q.ang = -f * PI / 2.0
		rs = q.hit_rects()
		var ea: float = -f * PI / 2.0
		th.check("WA-00c f %d, A = -f pi/2: the exe formula (blade down / up behind)" % f, rs[0].get_center().distance_to(Vector2(100 + 18.0 * f * sin(ea) + 66.0 * cos(ea), 192 + 18.0 * f * cos(ea) - 66.0 * sin(ea))) < 0.01, str(rs))
		q.free()
	th.check("WA-00b: the blade is a static frame, not an anim (no anim steps)", c.part.steps.is_empty() and c.part.pivot != null)
	th.check("WA-00b: sprite angle rule: Godot rotation = -A (or the pending-V start orientation constant)", absf(c.part.pivot.rotation - (-c.ang if not ClaimhSolaisArt.START_POINTS_UP else c.dir * PI / 2.0 - c.ang)) < 0.001)
	await _frames(20)
	th.check("after 0.5 s the sweep is over: no boxes, fading", c.hit_rects().is_empty() and c.phase == 1)
	await _frames(25)
	th.check("object freed after the 0.3 s fade", not is_instance_valid(c) or c.dead)
	await _frames(20)
	th.check("art ended at the anim end -> idle", arts.running < 0)
	# --- Heaven's Sword rule (Alucard-only row 0x13 gate), Soma refuses
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 120), null)
	th.check("Heaven's Sword: Soma gate refuses row 0x13", arts.resolve(0) == -1)
	# --- row 1 Gungner
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 124), null)
	await _command(X)
	th.check("Gungner: row 1, 25 MP", arts.running >= 0 and arts.art_row == 1 and absf(p.mp - 75.0) < 0.1)
	await _frames(2)
	var g: GungnerArt = WeaponCasts.live(atk)[0]
	th.check("Gungner thrust: frame boxes", g.age < 0.29)
	await _frames(20)
	th.check("beam after 0.29 s: one box 20 tall", g.beam_on and g.hit_rects().size() == 1 and absf(g.hit_rects()[0].size.y - 20.0) < 0.01, str(g.hit_rects()))
	th.check("beam length min-of-two, no wall: long", g.length > 1000.0)
	var q200 := GungnerArt.beam_quads(200.0)
	th.check("SO-P8-4 beam_quads(200): fade + 2 tiles + remainder 12", q200.size() == 4 and q200[0] == {"x0": 48.0, "x1": 68.0, "u0": 149.0, "u1": 169.0, "a0": 0, "a1": 0xbb}
		and q200[1].x0 == 68.0 and q200[1].x1 == 162.0 and q200[1].u0 == 75.0 and q200[1].u1 == 169.0
		and q200[2].x0 == 162.0 and q200[2].x1 == 256.0 and q200[3].x0 == 256.0 and q200[3].x1 == 268.0 and q200[3].u0 == 75.0 and q200[3].u1 == 87.0, str(q200))
	var q50 := GungnerArt.beam_quads(50.0)
	th.check("SO-P8-4 beam_quads(50): fade + remainder 68..118 (u 75..125)", q50.size() == 2 and q50[1].x0 == 68.0 and q50[1].x1 == 118.0 and q50[1].u0 == 75.0 and q50[1].u1 == 125.0, str(q50))
	th.check("SO-P8-4 beam_quads(0): fade only", GungnerArt.beam_quads(0.0).size() == 1)
	var gf: Dictionary = g._current_frame()
	th.check("SO-P8-4 beam phase frame reaches frame-x 169 (p_wp68 frames 8..10 are 425+ px)", not gf.is_empty() and float(gf.ox) + float(gf.w) >= 169.0, str(gf))
	await _frames(60)
	th.check("Gungner object freed at 0.6 s", not is_instance_valid(g) or g.dead)
	await _frames(30)
	# SO-P5-3: the host end (floor lost / hurt at 0.4 s) frees the Gungner beam on the next frame
	for cut in ["floor", "hurt"]:
		await _ready_idle()
		atk.set_hands(ItemDef.of(WEAPON_BASE + 124), null)
		await _command(X)
		await _frames(24)
		var g2: GungnerArt = WeaponCasts.live(atk)[0]
		th.check("SO-P5-3 %s: beam running at 0.4 s" % cut, g2.beam_on and not g2.dead)
		if cut == "floor":
			p.on_ground = false
		else:
			p.hurt_t = 0.3
		await _frames(3)
		th.check("SO-P5-3 %s: Gungner beam gone" % cut, not is_instance_valid(g2) or g2.dead)
		p.on_ground = true
		p.hurt_t = 0.0
		await _frames(60)
	# --- row 2 Death Scythe
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 0), null)
	await _command(X)
	th.check("Death Scythe: row 2, 20 MP, mode 1 weapon shown", arts.running >= 0 and arts.art_row == 2 and atk.art_mode == 1)
	await _frames(2)
	var s: DeathScytheArt = WeaponCasts.live(atk)[0]
	var ha: Array = s.hit_rects()
	th.check("Death Scythe open blades: two boxes, A 38 tall", ha.size() == 2 and absf(ha[0].size.y - 38.0) < 0.5, str(ha))
	await _frames(15)
	var hb: Array = s.hit_rects()
	th.check("blades closing: boxes shrink toward 32 px", hb.size() == 2 and hb[0].size.y < ha[0].size.y and hb[0].size.y >= 31.9, str(hb))
	await _frames(30)
	th.check("Death Scythe freed", not is_instance_valid(s) or s.dead)
	await _frames(40)
	# --- row 3 lunge (Final Sword)
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 79), null)
	var x0 := p.position.x
	arts.dust = null
	await _command(X)
	th.check("Final Sword: row 3, 15 MP, invulnerable, mode 2", arts.running >= 0 and arts.art_row == 3 and arts.invulnerable() and atk.art_mode == 2)
	th.check("WA-03b: greatsword (type 5) plays anim 0x85", ItemDef.of(WEAPON_BASE + 79).weapon_type() == 5 and p.spr.animation == "a%03d" % p.def.opd_of(0x85), p.spr.animation)
	await _frames(2)
	th.check("lunge: the dust (kind 1) starts with the lunge, on the state's 2nd update, not at its stop (0x830a3830: outside the vx test)", arts.dust != null and arts.dust.kind == 1 and arts.vx != 0.0, "vx %.0f" % arts.vx)
	await _frames(23)
	th.check("lunge about 17 px forward and braked", absf((p.position.x - x0) - 16.7) < 4.0 and arts.vx == 0.0, str(p.position.x - x0))
	th.check("invulnerability over after 0.2 s", not arts.invulnerable())
	await _frames(60)
	th.check("row 3 ended", arts.running < 0)
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 125), null)
	await _command(X)
	th.check("WA-03b: lance (Longinus) plays anim 0x8b", arts.running >= 0 and arts.art_row == 3 and ItemDef.of(WEAPON_BASE + 125).weapon_type() != 5 and p.spr.animation == "a%03d" % p.def.opd_of(0x8b), p.spr.animation)
	await _frames(90)
	# --- row 4 axe spin hop
	await _ready_idle()
	atk.set_hands(null, null)
	SePlayer.played.clear()
	await _command(X)
	th.check("SO-P8-5: row 4 plays no weapon cue at t = 0", SePlayer.played.is_empty(), str(SePlayer.played))
	th.check("Axe: row 4, 15 MP, invulnerable", arts.running >= 0 and arts.art_row == 4 and arts.invulnerable() and absf(p.mp - 85.0) < 0.1)
	await _frames(10)
	th.check("WA-04b: the hop is a draw offset: body stays on the floor, sprite drawn up", p.position.y == FLOOR and p.draw_offset.y < -30.0 and p.spr.position.y < -30.0 - 1.0 and p.on_ground, str(p.draw_offset))
	th.check("body hidden from 0.15 s", p.spr.modulate.a < 0.1)
	var peak := 0.0
	for _i in 20:
		await _frames(1)
		peak = minf(peak, p.draw_offset.y)
	th.check("spin from 0.3 s: weapon object mode 2, its anim not looped (no loop field; obj+8 is the restart flag)", atk.art_mode == 2 and not atk.art_loop)
	th.check("SO-P8-5: row 4 plays the weapon cue once at 0.3 s", SePlayer.played.size() == 1, str(SePlayer.played))
	th.check("WA-04b: offset peaked near -70 at 0.3 s", peak < -66.0, str(peak))
	await _frames(10)
	th.check("M6/02: after 0.6 s the axe object stays (mode 2, drawn) and the body plays 0x91 from the air swing's tick", arts.running >= 0 and atk.art_mode == 2 and atk.spr.visible and p.spr.animation == "a%03d" % p.def.opd_of(0x91) and p.spr.frame >= 4, "%s f%d" % [p.spr.animation, p.spr.frame])
	await _frames(190)
	th.check("body alpha restored, art over", p.spr.modulate.a == 1.0 and arts.running < 0)
	th.check("WA-04b: draw offset back to 0 and still on the floor", p.draw_offset == Vector2.ZERO and p.position.y == FLOOR)
	# --- row 5 Katana iai
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 12), null)
	SePlayer.played.clear()
	await _command(X)
	var kcue: String = SePlayer.cue(int(ItemDef.of(WEAPON_BASE + 12).row.get("o2e", 0)))
	th.check("SO-P8-5: Katana art start plays the weapon o2e cue once", kcue != "" and SePlayer.played.count(kcue) == 1, "%s %s" % [kcue, SePlayer.played])
	th.check("Katana: row 5, 15 MP", arts.running >= 0 and arts.art_row == 5)
	await _frames(2)
	var iai: IaiFlashArt = WeaponCasts.live(atk)[0]
	th.check("iai flash: growing 6 px line", iai.hit_rects().size() == 1)
	var fv := iai.fan_vertices(112.0, 3.0)
	th.check("iai fan: 32 vertices, centre f w/2, last = (f w/2, h)", fv.size() == 32 and absf(fv[0].x - 56.0 * iai.dir) < 0.01 and fv[31].is_equal_approx(Vector2(56.0 * iai.dir, 3.0)))
	th.check("iai fan: colours 0xddddffff / 0x00009955", IaiFlashArt.CORE == Color8(221, 221, 255, 255) and IaiFlashArt.RIM == Color8(0, 0, 153, 85))
	th.check("iai fan: additive, layer 3", (iai.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD and iai.z_index == DrawOrder.EFFECT_ORTHO)
	await _frames(6)
	th.check("iai width 112 x k at 0.1 s", absf(iai.width - 112.0 * 6.667 * 0.1) < 25.0 and iai.width > 40.0, str(iai.width))
	await _frames(10)
	th.check("iai object removed", not is_instance_valid(iai) or iai.dead)
	await _frames(60)
	# --- row 0x12 Masamune
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 10), null)
	await _command(X)
	th.check("Masamune: row 0x12, 15 MP", arts.running >= 0 and arts.art_row == 0x12)
	await _frames(2)
	var m: MasamuneArt = WeaponCasts.live(atk)[0]
	await _frames(6)
	th.check("Masamune box 60 x 60 after 0.05 s", m.hit_rects().size() == 1 and m.hit_rects()[0].size == Vector2(60, 60))
	await _frames(40)
	th.check("Masamune object removed after 0.5 s", not is_instance_valid(m) or m.dead)
	await _frames(80)
	# --- hurt ends the art; objects live on
	await _ready_idle()
	atk.set_hands(ItemDef.of(WEAPON_BASE + 78), null)
	await _command(X)
	await _frames(3)
	var live_c: Node = WeaponCasts.live(atk)[0]
	p.hurt_t = 0.3
	await _frames(2)
	th.check("hurt ends the art at once", arts.running < 0)
	th.check("the object lives on", is_instance_valid(live_c) and not live_c.dead)
	p.hurt_t = 0.0
	await _frames(100)
	th.check("and frees itself at the end of its life", not is_instance_valid(live_c) or live_c.dead)
	th.finish()
