# Headless: godot --headless --path godot --script res://tests/enemies/dracula_pass5_dra3_test.gd
# DRA3 fix list pass 5 (docs/enemies/DRA3.md): ray fan power = ATK, Megiddo dome ring table / colour fronts / UV / dchd_dm, Thor bolt strips, charm hold (possession + sparkle emitter).
extends SceneTree
var th := TestHarness.new(self)
const STUB := """extends Node2D
var possessed_by = null
var forced_dir := 0
var dead := false
"""

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	# ---- ray fan power
	th.check("ray fan power 144 at ATK 64 (p = ATK)", absf(DraculaRayFan.union_power(64.0, 64.0) - 144.0) < 0.001)
	th.check("ray fan power Hard: 416 at ATK 128 (p = 128: 128 + 2.25 x 128 = 416)", absf(DraculaRayFan.union_power(128.0, 128.0) - 416.0) < 0.001)

	# ---- Megiddo dome tables
	var boss := Node2D.new()
	root.add_child(boss)
	var m := DraculaMegiddo.new()
	m.boss = boss
	m.floor_pt = Vector2(300, 600)
	root.add_child(m)
	th.check("ring table: record 0 = the pole (rad 0, h R), record 32 = the floor circle (rad R, h 0)", absf(m.ring_rad[0]) < 0.001 and absf(m.ring_h[0] - 192.0) < 0.001 and absf(m.ring_rad[32] - 192.0) < 0.001 and absf(m.ring_h[32]) < 0.01)
	th.check("33 ring records, 33 segment records (32 = a copy of 0)", m.ring_rad.size() == 33 and m.seg_cos.size() == 33 and m.seg_cos[32] == m.seg_cos[0] and m.seg_lim[32] == m.seg_lim[0])
	m.set_fronts(1.0, 1.0)
	th.check("fronts at s = h = 1: ring 19 c1 = 115, c2 = 0, c3 = 0", int(m.ring_c[19][1]) == 115 and m.ring_c[19][2] == 0.0 and m.ring_c[19][3] == 0.0, str(m.ring_c[19]))
	th.check("fronts: ring 32 c1 = 0, c3 = 255; c0 = 255 everywhere", m.ring_c[32][1] == 0.0 and m.ring_c[32][3] == 255.0 and m.ring_c[0][0] == 255.0 and m.ring_c[32][0] == 255.0)
	th.check("fronts: the pole band (ring 0) keeps c1 = c2 = 255, c3 = 0", m.ring_c[0][1] == 255.0 and m.ring_c[0][2] == 255.0 and m.ring_c[0][3] == 0.0)
	th.check("dome UV: u = (j mod 4) / 4 + clock, v = (k mod 8) / 8 + clock", m.dome_uv(5, 9, 0.1, 0.2).is_equal_approx(Vector2(0.35, 0.325)))
	th.check("dchd_dm: rgb = tex.rgb x (1 - G) x vertex rgb, a = vertex alpha", DraculaMegiddo.DM_SHADER.contains("tint = COLOR;") and DraculaMegiddo.DM_SHADER.contains("vec4(t * (1.0 - tint.g) * tint.rgb, tint.a)"))
	var lim_ok := true
	for j in 33:
		for c in 4:
			if m.seg_lim[j][c] < 0.0 or m.seg_lim[j][c] > 0.6 or m.seg_spd[j][c] == 0.0:
				lim_ok = false
	th.check("segment limits frand(0, 0.6)", lim_ok)
	for i in 120:
		m.update_fronts(1.0 / 60.0, 1.0, 1.0)
	var osc_ok := true
	for j in 33:
		for c in range(1, 4):
			if m.seg_osc[j][c] < 0.0 or m.seg_osc[j][c] > m.seg_lim[j][c] + 0.0001:
				osc_ok = false
	th.check("oscillators bounce between 0 and lim", osc_ok)
	for i in 30:
		m._physics_process(1.0 / 60.0)
		await physics_frame
	th.check("dome runs and draws (children: back particles + two dome passes + front particles)", m.get_child_count() == 4 and m.u > 0.0)

	# ---- Thor bolt strips
	var uv: Rect2 = DraculaThor.DraculaThorBolt.cell_uv(5)
	th.check("bolt UV cell k = 5 = (0.25..0.5, 1/3..2/3)", uv.is_equal_approx(Rect2(0.25, 1.0 / 3.0, 0.25, 1.0 / 3.0)), str(uv))
	th.check("bolt strip width 48 w / 96 w (edges +-24 w, pass C +-48 w)", absf(DraculaThor.DraculaThorBolt.strip_half(1.0, false) * 2.0 - 48.0) < 0.001 and absf(DraculaThor.DraculaThorBolt.strip_half(1.0, true) * 2.0 - 96.0) < 0.001 and absf(DraculaThor.DraculaThorBolt.strip_half(0.5, true) - 24.0) < 0.001)
	var b := DraculaThor.DraculaThorBolt.new()
	b.boss = boss
	b.position = Vector2(100, 400)
	b.base = b.position
	b.is_solid = func(p: Vector2) -> bool: return p.x >= 200.0
	root.add_child(b)
	await physics_frame
	await physics_frame
	th.check("bolt: wall at 100 px -> 3 segments + a 4 px partial; no wall -> 8 px partial", b.seg_n == 3 and absf(b.partial_len() - 4.0) < 5.0 and b.hit_wall)
	b.is_solid = Callable()
	b._aim()
	th.check("no wall hit: 156 segments + 8 px", b.seg_n == 156 and b.partial_len() == 8.0)

	# ---- charm hold
	var f := DraculaForm3.new()
	f.spawn_shot = func(n: Node) -> void: root.add_child(n)
	var sc := GDScript.new()
	sc.source_code = STUB
	sc.reload()
	var p: Node2D = Node2D.new()
	p.set_script(sc)
	root.add_child(p)
	p.position = Vector2(200, 300)
	f._on_grab(p)
	th.check("grab sets possessed_by (the pad is replaced by zeros) and starts the 15 s hold", p.possessed_by == f and f.charm_t == 15.0 and f.charm_sparkles != null)
	th.check("sparkles spawn faster at the start than at the end", DraculaCharm.Sparkles.interval(0.0, 15.0) < 0.031 and absf(DraculaCharm.Sparkles.interval(15.0, 15.0) - 0.8) < 0.001 and DraculaCharm.Sparkles.interval(1.0, 15.0) < DraculaCharm.Sparkles.interval(14.0, 15.0))
	for i in 90:
		await physics_frame
	th.check("the emitter follows the player and throws sparks", f.charm_sparkles.sparks > 10 and f.charm_sparkles.global_position.is_equal_approx(p.to_global(Vector2(0, -32))), str(f.charm_sparkles.sparks))
	f.charm_t = 0.01
	f._tick_charm(0.1)
	th.check("release clears possessed_by and frees the emitter", p.possessed_by == null and f.charm_sparkles == null)
	f._on_grab(p)
	var sp := f.charm_sparkles
	f._release_charm()
	await physics_frame
	th.check("DRA3 removed / dying frees the emitter and the possession", p.possessed_by == null and not is_instance_valid(sp))
	th.finish()
