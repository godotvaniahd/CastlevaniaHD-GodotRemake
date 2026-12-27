# Headless test: godot --headless --path godot --script res://tests/characters/soul_layer_test.gd
# Render layer / depth of Soma's soul objects and Yoko's spells (docs/attacks/INDEX.md "Draw layers of the player attacks", raw code and the soul docs, 2026-12-27).
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://characters/soma/attacks/souls/"
# file -> [layer, depth]
const WANT := {
	"soma_soul_black_knight": [5, 25000.0], "soma_soul_eagle": [5, 25000.0], "soma_soul_fish_head": [5, 25000.0], "soma_soul_fish_man": [5, 25000.0], "soma_soul_gaibon": [5, 25000.0],
	"soma_soul_katana": [5, 25000.0], "soma_soul_killer_fish": [5, 25000.0], "soma_soul_mask": [5, 25000.0], "soma_soul_mummy_man": [5, 25000.0], "soma_soul_peepillary": [5, 25000.0],
	"soma_soul_phantom_bat": [5, 25000.0], "soma_soul_queen_medusa": [5, 25000.0], "soma_soul_reaper_scythe": [5, 25000.0], "soma_soul_ryukotsuki": [5, 25000.0], "soma_soul_skeleton": [5, 25000.0],
	"soma_soul_slogra": [5, 5000.0], "soma_soul_ukoback": [5, 25000.0], "soma_soul_warg": [5, 25000.0],
	"soma_soul_count": [3, 10000.0], "soma_soul_flower": [3, 10000.0], "soma_soul_gyropyre": [3, 10000.0], "soma_soul_hellmont": [3, 10000.0], "soma_soul_hunchback": [3, 10000.0],
	"soma_soul_leopard": [3, 10000.0], "soma_soul_zombie": [3, 10000.0],
	"soma_soul_bat": [5, 25000.0], "soma_soul_ghost": [5, 25000.0], "soma_soul_sniper": [5, 25000.0], "soma_soul_beel_fly": [5, 25000.0],
	"soma_soul_fleaman": [3, 25000.0], "soma_soul_puppet": [3, 25065.5], "soma_soul_spittle": [3, 25065.5], "soma_soul_une": [3, 14934.5], "soma_soul_disc": [3, 24934.5],
}

func _init() -> void:
	SePlayer.enabled = false
	var world := Node2D.new()
	root.add_child(world)
	await physics_frame
	for n in WANT:
		var o = load(DIR + n + ".gd").new()
		if o is SomaDllShot:
			o._init_soul()
		elif o is SomaSoulFamiliar:
			o._setup(0, 1, 1, 1.0, Vector2(100, 100))
		(o as Node).set_physics_process(false)
		world.add_child(o)
		o.set_physics_process(false)
		var w := DrawOrder.layer_depth(WANT[n][0], WANT[n][1])
		th.check_eq("%s: layer %d, depth %d" % [n, WANT[n][0], int(WANT[n][1])], DrawOrder.effective_z(o), w)
		o.free()
	for row in 3:
		var y := YokoShot.new()
		y.setup_spirit(row, 1, 1.0, Vector2(100, 100), 4)
		if row > 0:
			th.check_eq("Yoko %s: layer 5" % ["", "Blue Splash (0x82540880)", "Holy Lightning (0x82543e9c)"][row], y.z_index, DrawOrder.FRONT)
		y.free()
	var rock := BelmontRicochet.new()
	rock.setup(4, 1, 1, 1.0, Vector2(100, 100))
	world.add_child(rock)
	await process_frame
	th.check_eq("Ricochet Rock: its trail at depth 0.9 is behind every character (0x82539528)", rock.trail.z_index, DrawOrder.ENEMY_BACK)
	# The downloaded subweapons and glyphs: every shot DLL writes layer 5 into its part records (+0x18), Fuma's through vt+0x278(0, 5)
	for c in [BelmontRetroAxe, BelmontRetroBoomerang, BelmontRetroDagger, BelmontRetroFireBomb, BelmontJavelin, FumaDrum, FumaHexplosive, FumaPulse, FumaStar, SimonFireball]:
		var s: BelmontShot = c.new()
		s.setup(0, 1, 1, 1.0, Vector2(100, 100))
		world.add_child(s)
		s.set_physics_process(false)
		th.check_eq("%s: layer 5" % c.get_global_name(), s.z_index, DrawOrder.FRONT)
		s.queue_free()
	for c in [ShanoaGlobus, ShanoaAcerbatus, ShanoaLuminatio]:
		var s: ShanoaDlcShot = c.new()
		s.setup_dlc(int(ShanoaDlcShot.DIRS.keys()[0]), 1, 1.0, Vector2(100, 100), 0, 1)
		world.add_child(s)
		s.set_physics_process(false)
		th.check_eq("%s: layer 5" % c.get_global_name(), s.z_index, DrawOrder.FRONT)
		s.queue_free()
	var dv := MariaDoves.new()
	dv.setup(0, 1, 1, 1.0, Vector2(100, 100))
	world.add_child(dv)
	th.check_eq("Maria's doves: layer 3, depth 15000 (0x82588d70): behind crates and shots", dv.z_index, DrawOrder.WEAPON)
	dv.free()
	var nh := Node2D.new()
	world.add_child(nh)
	var nm := CharlotteNightmare.new()
	nh.add_child(nm)
	nm.set_physics_process(false)
	nm._wisp()
	th.check_eq("Nightmare's wisps: their own part keeps depth 10000 on layer 3 (0x824c9110, 0x8223f810): behind the players", nh.get_child(nh.get_child_count() - 1).z_index, DrawOrder.ENEMY)
	nh.free()
	var ss := AlucardSoulSteal.new()
	world.add_child(ss)
	th.check_eq("Soul Steal's flash: its own mesh on layer 3, depth 9934 (0x8253faac): behind every character", ss.z_index, DrawOrder.layer_depth(3, 9934.5))
	ss.free()
	var mote := AlucardSoulParticle.new()
	world.add_child(mote)
	th.check("Soul Steal's stars: layer 6 (0x8253e738 packet +0x1c8), over the layer-5 effects; halo layer 5", mote.star.z_index > DrawOrder.EFFECT and mote.halo.z_index == DrawOrder.FRONT, "%d %d" % [mote.star.z_index, mote.halo.z_index])
	mote.free()
	for e in [["res://characters/alucard/attacks/alucard_dark_inferno.gd", DrawOrder.FRONT, "Dark Inferno: layer 5 (0x824bed38)"], ["res://characters/alucard/attacks/alucard_spirit.gd", DrawOrder.EFFECT_ORTHO, "Summon Spirit: layer 3, depth 30000 (0x82547a70)"]]:
		var s: Node2D = load(e[0]).new()
		world.add_child(s)
		th.check_eq(e[2], s.z_index, e[1])
		s.free()
	world.queue_free()
	th.finish()
