# Headless test: godot --headless --path godot --script res://tests/stage/stage_00_09_water_music_test.gd
# docs/stages/00_09.md fix 1 (tile water, exe 0x823c2340 / Merman probe 0x822e1368) and fix 3 (DLL boss music hook, wrapper Update 0x82252a68):
#  - StageHit.is_water: bit 0x08 cells, the slope side rule;
#  - 00_09 room 48 pool: a player at (4720, 3125) is in water, at (4720, 3090) not; the two Mermen at y 3135 swim, the three on the ledge walk;
#  - Beelzebub (DLL boss flag): a player entering his room switches BgmPlayer to the boss cue, the music stops 2.0 s into his death.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	await process_frame
	# ---- StageHit.is_water on a synthetic grid
	var h := StageHit.new()
	h.w = 4; h.h = 2
	h.data.resize(h.w * h.h * 2)
	h.data[1] = 0x08          # plain water cell (0, 0)
	h.data[3] = 0x00          # (1, 0) dry
	h.data[5] = 0x49          # (2, 0): floor slope 0x41 + water 0x08 ("\" slope: row = x & 15)
	h.data[7] = 0x03          # (3, 0) solid, no water bit
	th.check("water cell: every pixel is water", h.is_water(0, 0) and h.is_water(15, 15) and h.is_water(7, 3))
	th.check("dry cell is not water", not h.is_water(16, 0))
	th.check("solid cell without bit 0x08 is not water", not h.is_water(48, 0))
	th.check("outside the map (type 3) is not water", not h.is_water(-1, 0) and not h.is_water(0, 99))
	# slope cell 0x49 at x 32..47: row = (x & 15); floor slope (bit 2 clear): d = row - (y & 15), t & 1: water when d >= 0 (the empty side above the surface)
	th.check("slope cell: the empty side above the surface is water", h.is_water(32 + 8, 2) and h.is_water(32 + 8, 8))
	th.check("slope cell: below the surface is not water", not h.is_water(32 + 2, 12))
	# ---- 00_09 through the stage loader
	var host := Node2D.new()
	root.add_child(host)
	seed(7)
	var ld := StageLoader.new()
	ld.build(host, "00_09", [{"char": 1, "color": 0}], 0)
	await physics_frame
	var so: StageObjects = ld.objs
	var hit: StageHit = ld.hit
	var p: Player = ld.players[0]
	th.check("room 48 pool cells are tile water", hit.is_water(4720, 3110) and hit.is_water(4432, 3120))
	th.check("a player at (4720, 3125) is in water", p.in_water_at.call(Vector2(4720, 3125)))
	th.check("a player at (4720, 3090) is not", not p.in_water_at.call(Vector2(4720, 3090)))
	# The set.dat point is the exe position = the Merman's frame pivot (Init 0x822df398 tests the water there without moving it): pool pivots y 3135, ledge 3071.
	var pool: Array = []
	var walkers := 0
	for e in so.static_enemies:
		if e.get_meta("set_name", "") != "fm68":
			continue
		if absf(e._pt().y - 3135.0) < 4.0:
			pool.append(e)
		else:
			walkers += 1
	th.check("2 Mermen in the pool, 3 on the ledge", pool.size() == 2 and walkers == 3, "%d / %d" % [pool.size(), walkers])
	# The exe head probe (0x822e1368: pivot y - 18 = 3117) is inside the pool (3104..3135), so the first walk Think (0x822e15b8(0), head only) requests swim.
	for e in pool:
		th.check("pool Merman %s: head in the tile water at spawn" % e.position, e._head_water())
	await physics_frame
	var swimming := 0
	for e in pool:
		if e.state == EnemyMerman.A_SWIM:
			swimming += 1
	th.check("both pool Mermen swim after the first Think", swimming == 2, str(swimming))
	# ---- DLL boss music hook
	var beel: EnemyDllPsBeel = null
	for b in so.bosses:
		if b is EnemyDllPsBeel:
			beel = b
	th.check("Beelzebub is the boss, boss-flagged", beel != null and beel.boss and so.focus_enemy == beel)
	var bgm := BgmPlayer.create("00_09")
	root.add_child(bgm)
	bgm.play_stage()
	bgm.watch(so.all_enemies())
	th.check("stage cue first", bgm.slot == -1 and bgm.cue_name == "BGM_DLC01_03", bgm.cue_name)
	p.position = Vector2(2000, 2815)   # start room, far from him
	for i in 30:
		await physics_frame
	th.check("no boss cue while the target is in another room", bgm.slot == -1, bgm.cue_name)
	var pos0 := beel.position
	p.position = pos0
	p.fx = pos0.x
	p.fy = pos0.y
	for i in 10:
		await physics_frame
	th.check("a player in his room: boss cue BGM_DLC01_04", bgm.slot == 0 and bgm.cue_name == "BGM_DLC01_04", bgm.cue_name)
	beel._enter(EnemyDllPsBeel.S_DEATH)
	for i in 60:
		await physics_frame
	th.check("music still plays 1 s into the death", bgm.slot == 0, str(bgm.slot))
	for i in 80:
		await physics_frame
	th.check("the stop comes 2.0 s into the death (finished)", beel.finished and bgm.slot == -2, "%s %d" % [beel.finished, bgm.slot])
	th.finish()
