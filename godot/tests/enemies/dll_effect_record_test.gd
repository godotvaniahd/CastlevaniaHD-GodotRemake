# Effect records of the DLC DLLs (host wrappers 0x822592e8 enemy / 0x82494de0 shot / 0x824956d0 OPD anim): {type, kind, .., [14] blend, [15] palette row}. Expected values from each
# DLL's default initialiser + the fields its routine writes: the p_com00 anim is ctor table [type][kind], blend 1 = additive.
# Also the Gaibon fire's part scale and hit box (Init 0x84d91b78: scale 0.2 and vt+0x178(1) only in the enraged branch; box walk 0x824844b8) and layer 5 of the shots.
extends SceneTree
const DT := 1.0 / 60.0
const ADD := "res://formats/palette_sprite_add.gdshader"
const FUMA := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
var th := TestHarness.new(self)
var w: Node2D

func _fx() -> Array:
	return w.get_children().filter(func(c): return (c is FxSprite or c is DllPuff) and not c.is_queued_for_deletion())

func _clear() -> void:
	for c in w.get_children():
		w.remove_child(c)
		c.free()

func _look(fx: Array) -> Array:   # [anim, additive]
	return fx.map(func(c): return [String(c.animation), c.material is ShaderMaterial and c.material.shader.resource_path == ADD])

func _add(o: Node2D) -> Node2D:
	w.add_child(o)
	o.set_physics_process(false)
	return o

func _init() -> void:
	SePlayer.enabled = false
	w = Node2D.new()
	root.add_child(w)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# --- shots: one burst each
	var b: Node2D = _add(DllShotPsBerrigan.make({"pos": Vector2.ZERO, "face_left": false, "power": 5.0, "flags": 0x4000010a}, rng))
	b._burst()
	th.check_eq("Slogra spear 0x84b91d08: type 1 kind 1", _look(_fx()), [["a007", true]])
	_clear()
	var f: Node2D = _add(DllShotPsFishh.make(Vector2.ZERO, false, 5.0, rng))
	f._burst()
	var fx := _fx()
	th.check_eq("Fish Head shot 0x83b11cf8: type 1 kind 0 + 3 x type 5 (smoke, normal)", _look(fx), [["a006", true], ["a033", false], ["a033", false], ["a033", false]])
	th.check_eq("smoke: scale 0.5 -> 0.7 in 1 s, rise 10, colour e0e0ff80", [fx[1].scale.x, snappedf(fx[1].grow, 0.001), fx[1].life, fx[1].vel, fx[1].modulate.to_html()], [0.5, 0.2, 1.0, Vector2(0, -10), "e0e0ff80"])
	_clear()
	var h: Node2D = _add(DllShotRegionHuman.new())
	h._puff(Vector2.ZERO)
	th.check_eq("Legion corpse 0x83891..: type 0 kind 0", _look(_fx()), [["a000", true]])
	_clear()
	# --- enemies: the death bursts
	for e in [[EnemyDllPSanfauglir, "a004", 3], [EnemyDllPSberrigan, "a005", 3], [EnemyDllPSgaibon, "a005", 3], [EnemyDllRegion, "a007", 1]]:
		var o: Node2D = e[0].new()
		w.add_child(o)
		o.set_physics_process(false)
		if o is EnemyDllRegion:
			o.puff(Vector2.ZERO)
		else:
			o._burst()
		var want := []
		for i in e[2]:
			want.append([e[1], true])
		th.check_eq("%s burst" % e[0].get_global_name(), _look(_fx()), want)
		_clear()
	var fh := EnemyDllPSfishh.new()
	w.add_child(fh)
	fh.set_physics_process(false)
	fh._puff()
	th.check_eq("Fish Head death puff: type 0 kind 5", _look(_fx()), [["a005", true]])
	_clear()
	var seen := {}
	for k in 20:
		var u := EnemyDllPSukobach.new()
		w.add_child(u)
		u.set_physics_process(false)
		u.rng.seed = k
		u._burst()
		for l in _look(_fx()):
			seen[l] = true
		if k == 0:
			th.check("Ukobach: 10 puffs, full alpha, not flipped", _fx().size() == 10 and _fx().all(func(c): return c.modulate.a == 1.0 and not c.flip_h and not c.flip_v))
		_clear()
	var kinds := seen.keys().map(func(l): return l[0])
	kinds.sort()
	th.check_eq("Ukobach: type 0, kind rand(0, 6), additive", [kinds, seen.keys().all(func(l): return l[1])], [["a000", "a001", "a002", "a003", "a004", "a005"], true])
	# --- the Kyokotsu's katana: record vt+0x4ac {sprite list 1 = DLL_fumacom, anim 5}
	var ks := FileAccess.get_file_as_string("res://enemies/dll_common/dll_shot_fuma_katana.gd")
	th.check("katana burst from DLL_fumacom", DllShotFumaKatana.BURST_DIR == FUMA and ks.contains("DllPuff.spawn(par, BURST_DIR, \"a005\""))
	# --- the Gaibon's fire
	for left in [false, true]:
		var n: DllShotPsGaibon = _gaibon(left, false, rng)
		th.check_eq("normal fireball: part scale 1 (left %s)" % left, n.piv.scale, Vector2.ONE)
		th.check_eq("normal fireball: plain box 16 x 8, not turned (left %s)" % left, n.hit_rects(), [Rect2(n.position + (Vector2(-6, -5) if left else Vector2(-10, -5)), Vector2(16, 8))])
		n.spr.frame = 2
		th.check_eq("its third picture has no box", [n.hit_rects(), n.hurt_rect()], [[], Rect2()])
		_clear()
	var g := _gaibon(true, true, rng)
	th.check_eq("enraged fire: box 12 x 12 scaled with the part 0.2, not turned", _snap(g.hit_rects()), [Rect2(-1.2, -1.2, 2.4, 2.4)])
	g.scl = 1.5
	th.check_eq("enraged fire: box at scale 1.5", _snap(g.hit_rects()), [Rect2(-9, -9, 18, 18)])
	th.check_eq("layer 5", g.z_index, DrawOrder.FRONT)
	_clear()
	th.finish()

func _snap(rs: Array) -> Array:
	return rs.map(func(r): return Rect2(r.position.snappedf(0.001), r.size.snappedf(0.001)))

func _gaibon(left: bool, enraged: bool, rng: RandomNumberGenerator) -> DllShotPsGaibon:
	var s: DllShotPsGaibon = DllShotPsGaibon.make(Vector2.ZERO, left, enraged, 5.0, rng, 0x40000102 if enraged else 0x4000010a)
	_add(s)
	s._build()
	return s
