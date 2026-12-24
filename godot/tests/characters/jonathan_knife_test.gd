# Headless test: godot --headless --path godot --script res://tests/characters/jonathan_knife_test.gd
# Roadmap M2/07 J9: the Knife's real damage, behaviour and the subweapon use counter (docs/JONATHAN.md 4): shot damage by level, Brilliant Mail, INT, element,
# the counter -> level thresholds in the save, points per enemy hit (Master Ring, stage float), the knife ending on an enemy hit, the bounce and its fade, the 60 s cap.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func receive_hit(power: float, flags := 0) -> float:
		got.append([power, flags])
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/jonathan/jonathan.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	var save := SaveData.new()
	save.init_character(3, ItemCatalog.START_EQUIPMENT["Jonathan"])
	var atk := JonathanAttack.new()
	p.add_child(atk)
	atk.setup_jonathan(p, null, p.def, save)
	p.attack = atk
	var sw := BelmontSubweapons.new()
	p.add_child(sw)
	sw.setup_belmont(p, world, p.def, atk, save)
	p.soul = sw
	await physics_frame
	# --- counter -> level (thresholds 16, 64, 256, 1024, 4096, 16384, 32768, 99999)
	var want := [[0, 1], [15, 1], [16, 2], [63, 2], [64, 3], [255, 3], [256, 4], [1024, 5], [4096, 6], [16384, 7], [32768, 8], [99998, 8], [99999, 9]]
	var got := []
	for pair in want:
		save.set_subweapon_counter(3, 1551, pair[0])
		got.append([pair[0], sw.level_of(1551)])
	th.check_eq("counter -> level", got, want)
	save.set_subweapon_counter(3, 1551, 5000000)
	th.check_eq("counter capped at 99999", save.subweapon_counter(3, 1551), 99999)
	save.set_subweapon_counter(3, 1551, 0)
	th.check_eq("not owned: level 0", [save.subweapon_level(3, 1552), save.subweapon_counter(3, 1552)], [0, 0])
	th.check_eq("the counter is per character (Soma's is untouched)", save.subweapon_counter(1, 1551), 0)
	# --- damage by level: o0a + (o0c - o0a) x 0.125 x (level - 1), + (d/64 + 0.25) x INT 3 (Jonathan)
	th.check_near("Knife L1 power", sw.damage_of(1551, 1), 4.0 + (4.0 / 64.0 + 0.25) * 3.0, 0.0001)
	th.check_near("Knife L9 power (24)", sw.damage_of(1551, 9), 24.0 + (24.0 / 64.0 + 0.25) * 3.0, 0.0001)
	th.check_near("Knife L5 power (14)", sw.damage_of(1551, 5), 14.0 + (14.0 / 64.0 + 0.25) * 3.0, 0.0001)
	p.equip_stat = {0x21: 5}   # Brilliant Mail
	th.check_near("Brilliant Mail x1.05 before INT", sw.damage_of(1551, 9), 25.2 + (25.2 / 64.0 + 0.25) * 3.0, 0.0001)
	p.equip_stat = {}
	th.check_eq("Knife flags: element bit 2 -> 0x80, no 0x20000 (o08 > 0)", BelmontSubweapons.flags_of(1551), 0x80)
	# --- points per hit: max(1, int(F0 x int(1 + Master Rings)))
	th.check_eq("one point per hit on chapter 1", sw.hit_points(), 1)
	p.equip_stat = {0x0c: 1}
	th.check_eq("Master Ring: two points", sw.hit_points(), 2)
	p.equip_stat = {0x0c: 2}
	th.check_eq("two Master Rings: three points", sw.hit_points(), 3)
	p.equip_stat = {}
	# --- a thrown knife: real damage and flags to the target, ends on the hit, one hit adds one point
	var d := Dummy.new()
	d.position = Vector2(420, FLOOR)
	world.add_child(d)
	sw.enemies = [d]
	p.mp = 100.0; p.max_mp = 100.0
	p.facing = 1
	th.check_eq("throw accepted", sw.request(CharacterSpells.SLOT_B), true)
	var k: BelmontKnife = sw.shots[0]
	for i in 60:
		sw._physics_process(1.0 / 60.0)
		k._physics_process(1.0 / 60.0)
		if k.dead:
			break
	th.check_eq("hit once with the Knife power and flags (player region bits 0x80000002 + Stab)", d.got, [[sw.damage_of(1551, 1), 0x80000082]])
	th.check_eq("the knife ended on its hit", k.dead, true)
	th.check_eq("the hit added 1 point to the counter", save.subweapon_counter(3, 1551), 1)
	# --- Master Ring: the next hit adds 2
	sw.cancel(); sw.shots = []
	p.equip_stat = {0x0c: 1}
	d.got.clear()
	sw.rehit.clear()
	p.mp = 100.0
	sw.request(CharacterSpells.SLOT_B)
	k = sw.shots[0]
	for i in 60:
		sw._physics_process(1.0 / 60.0)
		k._physics_process(1.0 / 60.0)
		if k.dead:
			break
	th.check_eq("Master Ring: the counter gained 2 more", save.subweapon_counter(3, 1551), 3)
	p.equip_stat = {}
	# --- the whip ATK reads the counter level, not the nibble
	save.set_subweapon_counter(3, 1551, 16)
	var w := 3.0 + 57.0 * 2.0 / 108.0
	th.check_eq("counter 16 = level 2: ATK 3 + 57 x 2 / 108", is_equal_approx(atk.power(), w + (w / 64.0 + 0.25) * 5.0), true)
	# --- bounce: backwards, up, falls, fades over 0.6 s, then gone; no hit while bouncing
	var b := BelmontKnife.new()
	b.setup_knife(1, 10.0, Vector2(100, 200))
	world.add_child(b)
	await physics_frame
	b.bounce()
	th.check_eq("bouncing knife has no hit box", b.hit_rects(), [])
	var x0 := b.position.x
	var y0 := b.position.y
	for i in 6:
		b._physics_process(1.0 / 60.0)
	th.check_eq("bounce: back and up first", [b.position.x < x0, b.position.y < y0], [true, true])
	for i in 24:
		b._physics_process(1.0 / 60.0)
	th.check_eq("bounce: alive at 0.5 s, faded", [b.dead, b.modulate.a < 0.3], [false, true])
	for i in 8:
		b._physics_process(1.0 / 60.0)
	th.check_eq("bounce: gone after 0.6 s", b.dead, true)
	# --- 60 s cap instead of 2 s
	var c := BelmontKnife.new()
	c.setup_knife(-1, 10.0, Vector2(100, 200))
	world.add_child(c)
	await physics_frame
	for i in 180:
		c._physics_process(1.0 / 60.0)
	th.check_eq("still flying after 3 s", c.dead, false)
	c.life = 0.01
	c._physics_process(1.0 / 60.0)
	th.check_eq("removed when the 60 s cap runs out", c.dead, true)
	th.finish()

