# Headless test: godot --headless --path godot --script res://tests/characters/alucard_fix_1127_test.gd
# Alucard Sonnet fix list "INFERRED sweep + art candle contact, 2026-11-27" (docs/characters/alucard.md), AL-I-2 onward (AL-I-1: candle_contact_arts_test).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

## 60 x 40 map, room 1 everywhere (room 2 from tile column `split` on when > 0), a plain grid wall at tile column `wall` (rows 0..39) when >= 0.
func _map(wall := -1, split := -1) -> StageHit:
	var h := StageHit.new()
	h.w = 60
	h.h = 40
	h.data.resize(h.w * h.h * 2)
	for ty in h.h:
		for tx in h.w:
			h.data[(ty * h.w + tx) * 2] = 2 if split > 0 and tx >= split else 1
			if tx == wall:
				h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	await process_frame
	var world := Node2D.new()
	root.add_child(world)
	_al_i_2(world)
	_al_i_3(world)
	_al_i_4()
	_al_i_5(world)
	await _al_i_6()
	_al_i_7(world)
	await _al_i_8(world)
	_al_i_9(world)
	_al_i_10()
	_al_i_16()
	_di_v1(world)
	th.finish()

func _hellfire(world: Node2D, h: StageHit) -> AlucardHellfire:
	var hf := AlucardHellfire.new()
	hf.setup_spell(1, 5.0, Vector2(400, 300))
	hf.overlay_at = h.overlay_point
	hf.is_solid = h.point
	hf.room_of = h.room_px
	world.add_child(hf)
	return hf

func _inferno(world: Node2D, h: StageHit) -> AlucardDarkInferno:
	var di := AlucardDarkInferno.new()
	di.setup_spell(1, 5.0, Vector2(375, 300))
	di.overlay_at = h.overlay_point
	di.is_solid = h.point
	di.room_of = h.room_px
	world.add_child(di)
	di._physics_process(DT)   # state 0: room id stored
	di.state = 2              # skip the start anim (state 1)
	return di

func _al_i_2(world: Node2D) -> void:
	var h := _map()
	th.check_eq("AL-I-2 overlay_px = 0 without an overlay", h.overlay_px(100, 100), 0)
	h.set_type(10, 10, 3)
	th.check_eq("AL-I-2 overlay_px reads the set cell", h.overlay_px(165, 170), 3)
	th.check_eq("AL-I-2 overlay_px = 0 on a plain cell", h.overlay_px(100, 100), 0)
	th.check_eq("AL-I-2 overlay_px = 0 outside the map", [h.overlay_px(-1, 5), h.overlay_px(5000, 5), h.overlay_px(5, -20)], [0, 0, 0])
	th.check_eq("AL-I-2 overlay_point", [h.overlay_point(Vector2(165, 170)), h.overlay_point(Vector2(100, 100))], [true, false])
	# a plain grid wall at x 480..496 inside one room: both fly on
	var hw := _map(30)
	var hf := _hellfire(world, hw)
	for i in 300:
		if hf.exploded or hf.dead or hf.position.x > 520.0:
			break
		hf._physics_process(DT)
	th.check_eq("AL-I-2 Hellfire flies through a plain grid wall", [hf.exploded, hf.position.x > 520.0], [false, true])
	var di := _inferno(world, hw)
	for i in 600:
		if di.state >= 3 or di.position.x > 520.0:
			break
		di._physics_process(DT)
	th.check_eq("AL-I-2 Dark Inferno flies through a plain grid wall", [di.state < 3, di.position.x > 520.0], [true, true])
	# an overlay cell at x 480..496 stops them
	var ho := _map()
	for ty in ho.h:
		ho.set_type(30, ty, 3)
	var hf2 := _hellfire(world, ho)
	for i in 300:
		if hf2.exploded or hf2.position.x > 520.0:
			break
		hf2._physics_process(DT)
	th.check_eq("AL-I-2 Hellfire bursts on an overlay cell", [hf2.exploded, hf2.position.x >= 480.0 and hf2.position.x < 500.0], [true, true])
	var di2 := _inferno(world, ho)
	for i in 600:
		if di2.state >= 3 or di2.position.x > 520.0:
			break
		di2._physics_process(DT)
	th.check_eq("AL-I-2 Dark Inferno stops on an overlay cell", [di2.state >= 3, di2.position.x >= 480.0 and di2.position.x < 500.0], [true, true])
	# CharacterSpells._add_shot fills overlay_at
	var sp := CharacterSpells.new()
	sp.stage = StageObjects.new()
	sp.world = world
	sp.stage.hit = ho
	var hf3 := AlucardHellfire.new()
	sp._add_shot(hf3)
	th.check_eq("AL-I-2 _add_shot sets overlay_at", hf3.overlay_at.is_valid() and hf3.overlay_at.call(Vector2(485, 300)), true)
	# Daybreak wizard spell: the overlay byte, not the grid
	var ds := DaybreakShot.new()
	ds.terrain = hw
	th.check_eq("AL-I-2 Daybreak spell tile test reads the overlay (grid wall = 0, overlay = 3)", [ds._overlay(Vector2(485, 300)), DaybreakShot.new()._overlay(Vector2.ZERO)], [0, 0])
	ds.terrain = ho
	th.check_eq("AL-I-2 Daybreak spell tile test on an overlay cell", ds._overlay(Vector2(485, 300)), 3)
	for n in [hf, di, hf2, di2, hf3, ds]:
		if is_instance_valid(n):
			n.queue_free()

func _moon(m_pos: Vector2, vel: Vector2, wall: bool, passed: bool, room0: int) -> Dictionary:
	return {"pos": m_pos, "vel": vel, "acc": Vector2.ZERO, "state": 3, "t": 0.0, "scale": 1.0, "ang": 0.0, "row": 0, "row_t": 0.0, "spark_t": 0.0, "part": null,
		"form": m_pos, "delay": 0.0, "wall": wall, "passed": passed, "room0": room0, "hit": true, "first": false}

func _al_i_3(_world: Node2D) -> void:
	var mr := MoonRodArt.new()
	mr.cast = Vector2(100, 300)
	var probe := Vector2(35, 0)
	mr.terrain = _map(30)
	var m := _moon(Vector2(460, 300), Vector2(500, 0), false, true, 1)
	th.check_eq("AL-I-3 a crescent at a plain grid wall inside one room flies on", mr._check_end(m, probe), false)
	m.wall = true
	th.check_eq("AL-I-3 ... also with the wall flag set", mr._check_end(m, probe), false)
	var ho := _map()
	ho.set_type(30, 18, 3)
	mr.terrain = ho
	m = _moon(Vector2(460, 300), Vector2(500, 0), true, false, 1)
	th.check_eq("AL-I-3 an overlay cell ends it at once, even with the wall flag set", mr._check_end(m, probe), true)
	# wall set + passed: leaving the launch room ends it
	mr.terrain = _map(-1, 20)
	m = _moon(Vector2(300, 300), Vector2(500, 0), true, true, 1)
	th.check_eq("AL-I-3 wall set + passed, still in the launch room (room 40 px ahead differs): flies on", mr._check_end(m, probe), false)
	m.pos = Vector2(330, 300)
	th.check_eq("AL-I-3 wall set + passed, here != launch room: ends", mr._check_end(m, probe), true)
	m = _moon(Vector2(300, 300), Vector2(500, 0), false, true, 1)
	th.check_eq("AL-I-3 wall clear + passed: the room 40 px ahead differs: ends", mr._check_end(m, probe), true)
	m = _moon(Vector2(300, 300), Vector2(500, 0), false, false, 1)
	th.check_eq("AL-I-3 not yet past the cast x: no room end", mr._check_end(m, probe), false)
	mr.free()

## Angle of the cast object of `row` for a press (posture, held x / y latched at the press, hand weapon type 1 = sword).
func _angle(row: int, crouching: bool, hx: float, hy: float, wtype := 1) -> float:
	var diag := AlucardAttack.diag_cast(crouching, hx, hy, wtype, row)
	if row == 0x1d:
		var l := AlucardIndrasLight.new()
		l.setup_light(1, Callable(), Vector2.ZERO, crouching, diag)
		var a := l.angle
		l.free()
		return a
	var st := AlucardStream.new()
	st.setup_stream(row, 1, Callable(), Vector2.ZERO, crouching, diag, Callable())
	var b := st.angle
	st.free()
	return b

func _al_i_4() -> void:
	for row in [0x19, 0x1d, 0x20]:
		var n := "AL-I-4 row 0x%x " % row
		th.check_eq(n + "standing + down-forward -> 0", _angle(row, false, 1.0, 1.0), 0.0)
		th.check_eq(n + "crouching + down-forward -> pi/4", _angle(row, true, 1.0, 1.0), PI / 4.0)
		th.check_eq(n + "crouching + down-back (held x -1) -> pi/4", _angle(row, true, -1.0, 1.0), PI / 4.0)
		th.check_eq(n + "crouching, down only -> 0", _angle(row, true, 0.0, 1.0), 0.0)
		th.check_eq(n + "crouching, forward only -> 0", _angle(row, true, 1.0, 0.0), 0.0)
		th.check_eq(n + "air (crouching false) + down-forward -> 0", _angle(row, false, 1.0, 1.0), 0.0)
	th.check_eq("AL-I-4 knuckles (type 10) -> no diagonal", AlucardAttack.diag_cast(true, 1.0, 1.0, 10, 0x19), false)
	th.check_eq("AL-I-4 rows 0xe / 0x73 / 0x4b -> no diagonal", [AlucardAttack.diag_cast(true, 1.0, 1.0, 1, 0xe), AlucardAttack.diag_cast(true, 1.0, 1.0, 1, 0x73), AlucardAttack.diag_cast(true, 1.0, 1.0, 1, 0x4b)], [false, false, false])

class Foe extends Node2D:
	var hp := 100.0
	var removed := false
	var box := Rect2()
	var got := 0
	func hurt_boxes() -> Array: return [box]
	func receive_hit(power: float, _flags := 0) -> float:
		got += 1
		return power

func _al_i_5(world: Node2D) -> void:
	var hs := HolySwordArt.new()
	hs.position = Vector2(200, 200)
	hs.k = 1.0
	var rs: Array = hs.hit_rects()
	th.check_eq("AL-I-5 Holy Sword region is one HitCircle of radius 48 k", [rs.size(), rs[0] is HitCircle, rs[0].radius if rs[0] is HitCircle else 0.0], [1, true, 48.0])
	var corner := Rect2(Vector2(200, 200) + Vector2(38, 38), Vector2(10, 10))   # inside the old bounding square, outside the circle
	var axis := Rect2(Vector2(200, 200) + Vector2(47, -5), Vector2(10, 10))     # on the axis at r - 1
	th.check_eq("AL-I-5 corner box of the old square is not hit", HitCheck.any(rs, corner), false)
	th.check_eq("AL-I-5 axis box at r - 1 is hit", HitCheck.any(rs, axis), true)
	var c50 := HitCircle.new(Vector2.ZERO, 50.0)
	th.check_eq("AL-I-5b nearest corner exactly r away is hit (<=), one unit further is not", [c50.intersects(Rect2(30, 40, 10, 10)), c50.intersects(Rect2(31, 40, 10, 10))], [true, false])
	th.check_eq("AL-I-5b box touching the bounding square edge on the axis is hit (inclusive)", c50.intersects(Rect2(50, -5, 10, 10)), true)
	th.check_eq("AL-I-5 overlap is symmetric (circle as the second shape)", [HitCheck.overlap(corner, rs[0]), HitCheck.overlap(axis, rs[0])], [false, true])
	# the shared target walk takes the circle as the first box
	var atk := CharacterAttack.new()
	atk.player = Node2D.new()
	world.add_child(atk.player)
	world.add_child(atk)
	var e1 := Foe.new(); e1.box = corner
	var e2 := Foe.new(); e2.box = axis
	world.add_child(e1); world.add_child(e2)
	atk.enemies = [e1, e2]
	th.check_eq("AL-I-5 ArtContact.touch: body contact through the circle", ArtContact.touch(atk, rs), ArtContact.BODY)
	atk.hit_targets(rs, {}, 10.0, 0, {}, 0.1)
	th.check_eq("AL-I-5 hit_targets hits the axis enemy only", [e1.got, e2.got], [0, 1])
	hs.free()

var _seq: Array = []

## Runs `n` frames and records the shield anim index changes.
func _run(sh: AlucardShield, n: int) -> void:
	for i in n:
		await physics_frame
		if _seq.is_empty() or _seq[-1] != sh.anim_index:
			_seq.append(sh.anim_index)

func _al_i_6() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = 480; p.on_ground = true
	p.position = Vector2(320, 480)
	world.add_child(p)
	CharacterRegistry.kit(2).build(p, null, SaveData.new())
	await physics_frame
	var atk := p.attack as AlucardAttack
	var sh: AlucardShield = p.guard_shield
	var item: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			item = d
			break
	atk.set_hands(item, null)
	p.facing = 1
	# raise standing: 5, then 7 when it ends
	_seq = []
	sh.script_hold = 0
	await _run(sh, 120)
	th.check_eq("AL-I-6 raise standing: 5 then 7", _seq, [5, 7])
	# walk: walk start 1, then the looping 4
	_seq = []
	p.script_in = Vector3(1, 0, 0)
	await _run(sh, 90)
	th.check_eq("AL-I-6 walk: 7 -> 1 -> 4 (loop)", [_seq.slice(0, 3), sh.anim_index], [[7, 1, 4], 4])
	th.check_eq("AL-I-6 the looping anim 4 keeps wrapping (not ended)", sh._ended(), false)
	# stop: walk stop (DLL 4 -> anim 9), then 7
	_seq = []
	p.script_in = Vector3.ZERO
	await _run(sh, 120)
	th.check_eq("AL-I-6 stop: ends on 7 (through 9 while the walk stop runs)", [_seq[-1], _seq.has(9)], [7, true])
	print("  stop sequence ", _seq)
	# turn while standing: 0, then 7
	_seq = []
	p.script_in = Vector3(-1, 0, 0)
	await _run(sh, 1)
	p.script_in = Vector3.ZERO
	await _run(sh, 120)
	th.check_eq("AL-I-6 turn while standing: 0 then 7", [_seq.has(0), _seq[-1]], [true, 7])
	print("  turn sequence ", _seq)
	# crouch raise: 6, then 7
	sh.script_hold = -1
	p.script_in = Vector3(0, 0, 1)
	await _run(sh, 30)
	_seq = []
	sh.script_hold = 0
	await _run(sh, 120)
	th.check_eq("AL-I-6 crouching raise: 6 then 7", _seq, [6, 7])
	# standing raise, then crouch: 5 -> 7 (the raise ends on a posture change)
	sh.script_hold = -1
	p.script_in = Vector3.ZERO
	await _run(sh, 30)
	_seq = []
	sh.script_hold = 0
	await _run(sh, 2)
	p.script_in = Vector3(0, 0, 1)
	await _run(sh, 4)
	th.check_eq("AL-I-6 standing raise then crouch: 5 -> 7", _seq, [5, 7])
	# jump: 7
	p.script_in = Vector3.ZERO
	await _run(sh, 40)
	_seq = []
	p.script_in = Vector3(0, 1, 0)
	await _run(sh, 10)
	th.check_eq("AL-I-6 jump: 7 in the air", [p.on_ground, sh.anim_index], [false, 7])
	p.script_in = Vector3.ZERO
	sh.script_hold = -1
	world.queue_free()
	await physics_frame

func _al_i_7(world: Node2D) -> void:
	var guard := Rect2(Vector2(100, 200), Vector2(20, 30))   # centre (110, 215), left of the ink
	var pl := Node2D.new()
	world.add_child(pl)
	for kf in [0.0, 300.0]:
		var ink := BraunerInk.new()
		world.add_child(ink)
		ink.position = Vector2(140, 215)
		ink.vel = Vector2(40, -60)
		HitCheck.mark_attack(ink, guard.get_center(), kf, Vector2.ZERO, pl)   # what PlayerDamage._guard_query passes before on_guarded()
		ink.on_guarded()
		if kf == 0.0:
			th.check_eq("AL-I-7 knock field 0: the ink stops (state 2, v 0)", [ink.state, ink.vel], [2, Vector2.ZERO])
		else:
			th.check_eq("AL-I-7 knock field 300, guard left of the ink: moves right at 300 px/s", [ink.state, ink.vel], [2, Vector2(300, 0)])
		ink.queue_free()

func _al_i_8(world: Node2D) -> void:
	var owner_node := Node2D.new()
	owner_node.position = Vector2(100, 380)
	world.add_child(owner_node)
	var pt := func() -> Vector2: return owner_node.position
	var w := AlucardKatanaWave.new()
	w.setup_wave(10, 1, pt, Vector2(100, 380))
	world.add_child(w)
	w.step(DT)   # the first copy comes after the first full 0.02 s (0x825847dc)
	w.step(DT)
	th.check_eq("AL-I-8 a copy is spawned as a Masamune slash", w.copies.size() > 0 and w.copies[0] is MasamuneArt.Slash, true)
	var s: MasamuneArt.Slash = w.copies[0]
	var at := s.position
	th.check_eq("AL-I-8 copy: palette row of the katana (row 10 -> 0x98), count 1 sums (1.11, 2.34, 4.32)", [int((s.spr.material as ShaderMaterial).get_shader_parameter("palette_offset")), snappedf(s.pitch, 0.001), snappedf(s.yaw, 0.001)], [0x98, 1.11, 2.34])
	for i in 6:   # 0.1 s; the owner walks
		owner_node.position.x += 3.0
		s.step(DT)
	th.check_eq("AL-I-8 copy alpha at 0.1 s = 0.5", snappedf(s.spr.modulate.a, 0.01), 0.5)
	th.check_eq("AL-I-8 copy stays where it spawned while the owner walks", s.position, at)
	for i in 6:
		s.step(DT)
	await process_frame
	th.check_eq("AL-I-8 copy freed 0.2 s after its spawn", is_instance_valid(s), false)
	w.finish()
	owner_node.queue_free()

func _al_i_9(world: Node2D) -> void:
	var hf := AlucardHellfire.new()
	hf.setup_spell(1, 5.0, Vector2(300, 300))
	world.add_child(hf)
	hf._physics_process(DT)   # state 0 -> started
	hf._physics_process(DT)   # the first moving update (scale 0 applied)
	var want: Array = []
	if hf.spr.sprite_frames != null:
		for b in HitCheck.frame_boxes(hf.spr.sprite_frames, hf.spr.animation, hf.spr.frame):
			want.append(SpriteFlip.box(b, hf.position, false))
	if want.is_empty():
		want = [Rect2(hf.position - Vector2(10, 6), Vector2(20, 12))]
	th.check_eq("AL-I-9 Hellfire: at the first update the box = the frame box, unscaled (scale %s)" % hf.applied, hf.hit_rects(), want)
	hf.free()
	# HF-R1: facing left = the sprite turned 180 degrees (flip_h + flip_v about the origin), the box stays unmirrored
	var hl := AlucardHellfire.new()
	hl.setup_spell(-1, 5.0, Vector2(300, 300))
	world.add_child(hl)
	hl._physics_process(DT)
	hl._physics_process(DT)
	var hr := AlucardHellfire.new()
	hr.setup_spell(1, 5.0, Vector2(300, 300))
	world.add_child(hr)
	hr._physics_process(DT)
	hr._physics_process(DT)
	if hl.spr.sprite_frames != null:
		th.check_eq("HF-R1 left flame: sprite turned 180 (flip_h and flip_v)", [hl.spr.flip_h, hl.spr.flip_v, hr.spr.flip_h, hr.spr.flip_v], [true, true, false, false])
		var tex := hl.spr.sprite_frames.get_frame_texture(hl.spr.animation, hl.spr.frame)
		var o: Vector2 = hl.spr.sprite_frames.get_meta("offsets")[hl.spr.animation][hl.spr.frame]
		th.check_eq("HF-R1 left flame: sprite rect = the right one turned about the origin", hl.spr.position, Vector2(-(o.x + tex.get_width()), -(o.y + tex.get_height())))
		var bl: Array = hl.hit_rects()
		var br: Array = hr.hit_rects()
		th.check_eq("HF-R1 left flame box = the unmirrored box (same offset from the position as facing right)", bl[0].position - hl.position, br[0].position - hr.position)
	hl.free()
	hr.free()

func _al_i_10() -> void:
	seed(1127)
	var left := 0
	for i in 2000:
		var sp := AlucardSpirit.new()
		sp.setup_spell(0, 1, 5.0, Vector2(500, 500))
		if sp.wander.x < 500.0:
			left += 1
		sp.free()
	var share := float(left) / 2000.0
	th.check_eq("AL-I-10 Summon Spirit wander side: left share 0.55 +- 0.03 (%.3f)" % share, absf(share - 0.55) <= 0.03, true)

func _di_v1(world: Node2D) -> void:
	var di := _inferno(world, _map())
	for i in 20:
		di._physics_process(DT)
	var want := sin(20.0 * di.t) * 10.0
	th.check_eq("DI-V1 Dark Inferno vel.y = sin(20 t) x 10 in state 2", absf(di.vel.y - want) < 0.001 and absf(di.vel.y) > 0.1, true)
	di.state = 3
	var t_frozen: float = di.t
	di._physics_process(DT)
	th.check_eq("DI-V1 t frozen in state 3, vel.y keeps sin(20 t) x 10", [di.t, absf(di.vel.y - sin(20.0 * t_frozen) * 10.0) < 0.001], [t_frozen, true])
	di.queue_free()

func _al_i_16() -> void:
	var di := AlucardDarkInferno.new()
	di.setup_spell(1, 5.0, Vector2(375, 300))
	for i in 10:
		di._physics_process(DT)   # not in the tree: no _ready, no sprite
	th.check_eq("AL-I-16 Dark Inferno without a sprite reaches state 2", [di.spr.sprite_frames == null, di.state], [true, 2])
	di.spr.free()
	di.free()
