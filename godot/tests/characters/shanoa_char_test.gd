# Headless test: godot --headless --path godot --script res://tests/characters/shanoa_char_test.gd
# Shanoa character checklist (docs/characters/shanoa.md "Routines table" .. "Body ..."): base record (player_default.def +0x2b4), DLL rect vt+0x290 from
# the feet (vt+0x25c writes 1.0), shared movement through her anim table 0x83242230 (double jump 0x20 = OPD 10, back-dash 0x2a = OPD 14, slide 0x18 =
# OPD 15 throughout with SE 5 by vt+0x248 = 1), dive kick allowed (vt+0x258 = 1), look-up state 0x21 PROVOC voice at the shared 1.5 s, death anim
# 0x46 = OPD 54, voices from the DLL cue table (VX_SHA_), and the Magnes latch tried from the slide and back-dash Updates (0x832520b8 / 0x83252020).
# Swings / glyphs / Magnes flight: shanoa_test. Prints PASS/FAIL per check.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player

func _init() -> void:
	GameInput.setup()
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 80; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3   # solid floor row
	var kit := CharacterRegistry.kit(6)
	var def: CharacterDef = kit.player_def()
	p = Player.new()
	p.def = def
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	kit.build(p, null, SaveData.new())
	await physics_frame
	await physics_frame
	var mag := p.skill as ShanoaMagnes
	# --- step 2: player_default.def record at 0x2b4
	th.check_near("record: char id 6, HP 300, MP 100", def.char_id * 1000000 + def.hp * 1000 + def.mp, 6300100.0, 0)
	th.check_near("record: STR 5 INT 6 CON 5 MND 6 LCK 3", def.str_stat * 10000 + def.int_stat * 1000 + def.con * 100 + def.mnd * 10 + def.lck, 56563.0, 0)
	th.check_near("slot bits 0x4fff", def.slot_bits, 0x4fff, 0)
	var gear: Dictionary = ItemCatalog.START_EQUIPMENT["Shanoa"]
	th.check_near("start gear Confodere 66 x2 / Casual Clothes 747 / Ignis 2061 / RB Magnes 2065", 1.0 if gear == {0: 66, 1: 66, 3: 747, 8: 2061, 12: 2065} else 0.0, 1.0, 0)
	th.check_near("HUD face g_face05", p.face_id, 5, 0)
	# --- steps 3 / 8: DLL rect -4,-43,4,-1 / low -4,-16,4,-1 from the feet (vt+0x25c writes 1.0 = record +0x10)
	th.check_near("body box -4,-43,4,-1", 1.0 if def.body_box == Rect2(-4, -43, 8, 42) else 0.0, 1.0, 0)
	th.check_near("low box -4,-16,4,-1", 1.0 if def.low_box == Rect2(-4, -16, 8, 15) else 0.0, 1.0, 0)
	th.check_near("sprite origin at the feet", def.sprite_origin.y, 0.0, 0)
	var idle := String(p.spr.animation)
	var io: Vector2 = p.spr.sprite_frames.get_meta("offsets")[idle][0]
	var it := p.spr.sprite_frames.get_frame_texture(idle, 0)
	th.check_near("idle frame bottom row at the box bottom (feet - 1)", io.y + it.get_height() - 1, -1.0, 1)
	# --- step 4: dive kick allowed (vt+0x258 = li r3, 1)
	th.check_near("dive kick allowed (vt+0x258 = 1)", 1.0 if def.dive_kick else 0.0, 1.0, 0)
	# --- steps 3 / 4 / 8: shared movement through her table
	p.script_in = Vector3(0, 1, 0); await physics_frame
	for i in 10: await physics_frame
	p.script_in = Vector3.ZERO; await physics_frame
	p.script_in = Vector3(0, 1, 0); await physics_frame
	th.check_near("double jump anim 0x20 -> OPD 10", 1.0 if p.air_jump_used and p.spr.animation == "a%03d" % def.opd_of(0x20) and def.opd_of(0x20) == 10 else 0.0, 1.0, 0)
	th.check_near("double jump vy -203 (held)", p.vel.y, -203.0 + 580.0 / 60.0, 0.5)
	var f := 0
	while not p.on_ground and f < 300:
		await physics_frame; f += 1
	p.script_in = Vector3.ZERO
	for i in 60: await physics_frame
	# slide: Enter 0x8325c950 sets anim 0x18 (OPD 15; no 0x17 in her table, the Update 0x8325caa8 never switches), pushes SE 5 since vt+0x248 = 1
	SePlayer.played.clear()
	p.script_in = Vector3(0, 0, 1); await physics_frame
	p.script_in = Vector3(0, 1, 1); await physics_frame
	th.check_near("slide entry 270 px/s", p.slide_vx, 270.0 * p.facing, 0.01)
	th.check_near("slide SE 5 SE_PL_SLIDE2 (vt+0x248 = 1)", 1.0 if "SE_PL_SLIDE2" in SePlayer.played and not "SE_PL_SLIDE1" in SePlayer.played else 0.0, 1.0, 0)
	var all15 := true
	for i in 30:
		all15 = all15 and (p.slide_t < 0.0 or p.spr.animation == "a015")
		await physics_frame
	th.check_near("slide plays OPD 15 throughout (anim 0x18)", 1.0 if all15 and def.opd_of(0x18) == 15 and def.opd_of(0x17) < 0 else 0.0, 1.0, 0)
	p.script_in = Vector3.ZERO
	for i in 60: await physics_frame
	p.script_dash = true; await physics_frame
	th.check_near("back-dash anim 0x2a -> OPD 14", 1.0 if p.spr.animation == "a014" else 0.0, 1.0, 0)
	p.script_dash = false
	for i in 40: await physics_frame
	# --- state 0x21: Up held in idle -> anim 6 (OPD 17); her Enter 0x83253298 keeps the shared +0x14 = 1.5 ([0x83242110]); PROVOC once
	SePlayer.played.clear()
	p.script_up = true
	var at := -1
	var n_provoc := 0
	for i in 200:
		await physics_frame
		if "VX_SHA_PROVOC" in SePlayer.played:
			if at < 0: at = i + 1
			n_provoc += SePlayer.played.count("VX_SHA_PROVOC")
			SePlayer.played.clear()
	var absorbing := p.absorbs_glyphs()
	p.script_up = false
	await physics_frame
	await physics_frame # 830a42e8 consumes the queued exit on the next update.
	th.check_near("glyph absorb flag only in state 0x21 (vt+0x254)", 1.0 if absorbing and not p.absorbs_glyphs() else 0.0, 1.0, 0)
	th.check_near("look up: anim 6 -> OPD 17", def.opd_of(6), 17, 0)
	th.check_near("look up: PROVOC once at 1.5 s (frame ~90)", at, 90, 2)
	th.check_near("look up: PROVOC only once per hold", n_provoc, 1, 0)
	for i in 10: await physics_frame
	# --- Magnes latch from the slide (Update 0x832520b8) and the back-dash (0x83252020)
	var hook := GimmickMagnetHook.new()
	hook.points = [Vector2(p.position.x + 40.0 * p.facing, FLOOR - 40)]
	hook.add_to_group("magnet_hooks")
	world.add_child(hook)
	p.script_in = Vector3(0, 0, 1); await physics_frame
	p.script_in = Vector3(0, 1, 1); await physics_frame
	var in_slide := p.slide_t >= 0.0
	mag.script_rb = true
	await physics_frame
	th.check_near("Magnes latches from the slide (state 0xa Update)", 1.0 if in_slide and mag.phase == ShanoaMagnes.Phase.PULL and p.slide_t < 0.0 else 0.0, 1.0, 0)
	mag.script_rb = false
	p.script_in = Vector3.ZERO
	var k := 0
	while (mag.phase != ShanoaMagnes.Phase.NONE or not p.on_ground) and k < 400:
		await physics_frame; k += 1
	for i in 120: await physics_frame
	# hook 80 px behind at body-centre height: out of reach at idle, the back-dash carries her within 64 px
	var cy := p.body_rect().get_center().y
	hook.points = [Vector2(p.position.x - 80.0 * p.facing, cy)]
	p.script_dash = true
	var in_dash := false
	for i in 20:
		await physics_frame
		if p.dash_t >= 0.0 and p.body_rect().get_center().distance_to(hook.points[0]) < 60.0:
			in_dash = true
			break
	th.check_near("hook out of reach before the dash (no latch at idle)", 1.0 if in_dash and mag.phase == ShanoaMagnes.Phase.NONE else 0.0, 1.0, 0)
	mag.script_rb = true
	await physics_frame
	p.script_dash = false
	th.check_near("Magnes latches from the back-dash (state 6 Update)", 1.0 if in_dash and mag.phase == ShanoaMagnes.Phase.PULL and p.dash_t < 0.0 else 0.0, 1.0, 0)
	_hurt_latch(mag, hook)
	mag.script_rb = false
	hook.queue_free()
	k = 0
	while (mag.phase != ShanoaMagnes.Phase.NONE or not p.on_ground) and k < 400:
		await physics_frame; k += 1
	# --- steps 6 / 9: death anim and voices
	th.check_near("death anim 0x46 -> OPD 54", def.opd_of(0x46), 54, 0)
	th.check_near("petrify anims 0x41 / 0x40 -> OPD 90 / 89", def.opd_of(0x41) * 100 + def.opd_of(0x40), 9089, 0)
	th.check_near("hurt / death voices from the DLL cue table", 1.0 if SePlayer.voice_cue(7, p) == "VX_SHA_DAM1" and SePlayer.death_cue(p).begins_with("VX_SHA_OUT") else 0.0, 1.0, 0)
	th.check_near("attack voices 5 / 6 empty in her table (no cue), 1..4 play", 1.0 if SePlayer.stream(SePlayer.voice_cue(5, p)) == null and SePlayer.stream(SePlayer.voice_cue(1, p)) != null else 0.0, 1.0, 0)
	p.die(1)
	await physics_frame
	th.check_near("die(): death anim a054 plays", 1.0 if p.dead and p.spr.animation == "a054" else 0.0, 1.0, 0)
	th.finish()

## Drive Player directly so each assertion observes just one action update.
func _hurt_latch(mag: ShanoaMagnes, hook: GimmickMagnetHook) -> void:
	var tick: float = 1.0 / 60.0
	var damage := PlayerDamage.new()
	damage.setup(p, null)
	damage.post_inv = 0.2
	damage.rehit_list[1] = 0.3
	damage.hit_type = 1
	var previous: PlayerDamage = p.damage
	p.damage = damage
	p.hurt_t = 0.2
	p._physics_process(tick)
	th.check_eq("A fresh hit interrupts the current pull", [mag.phase, p.hurt_t], [ShanoaMagnes.Phase.NONE, 0.2])
	hook.points = [p.position + Vector2(100, 0)]
	p._physics_process(tick)
	th.check_eq("Out of range leaves the hurt reaction intact", [mag.phase, p.hurt_t, damage.hit_type], [ShanoaMagnes.Phase.NONE, 0.2, 1])
	for reaction: String in ["stand", "sit", "air", "vacuum", "landing", "release"]:
		p.position = Vector2(320, FLOOR)
		p.fx = p.position.x
		p.fy = p.position.y
		p.on_ground = true
		p.vel = Vector2.ZERO
		p.land = 0
		mag.phase = ShanoaMagnes.Phase.NONE
		p.hurt_low = reaction == "sit"
		p.hurt_t = 0.2 if reaction in ["stand", "sit"] else 0.0
		p.vacuum = reaction in ["vacuum", "release"]
		p.vacuum_hold = reaction == "vacuum"
		damage.hit_type = {"stand": 1, "sit": 3, "air": 5, "vacuum": 13}.get(reaction, 0)
		if reaction in ["air", "landing"]:
			p.knockback(5)
			if reaction == "landing":
				p.vel.y = 128.0
		hook.points = [mag.centre() + Vector2(16, 0)]
		p._physics_process(tick)
		if reaction in ["landing", "release"]:
			th.check_eq("Magnes respects queued " + reaction, [mag.phase, p.knock, p.vacuum], [ShanoaMagnes.Phase.NONE, false, false])
			continue
		th.check_eq("Magnes clears " + reaction + " on entry", [mag.phase, p.hurt_t, p.hurt_low, p.knock, p.knock_vx, p.vacuum, p.vacuum_hold, p.vel], [ShanoaMagnes.Phase.PULL, 0.0, false, false, 0.0, false, false, Vector2.ZERO])
		th.check_eq("Magnes clears the damage kind on entry from " + reaction, damage.hit_type, 0)
		p._physics_process(tick)
		th.check_eq("Magnes stays latched after " + reaction, [mag.phase, damage.post_inv, damage.rehit_list], [ShanoaMagnes.Phase.PULL, 0.2, {1: 0.3}])
	p.damage = previous
	damage.free()

