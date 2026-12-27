# Headless test: godot --headless --path godot --script res://tests/stage/stage_walk_test.gd [-- <stage id> ...]
# Stage checklist step 12 (docs/stages/00_00.md fix 9): a headless walk through a stage built by StageLoader: the census counts of steps 5 / 6, every static enemy and
# zone member free of solid after 2 s of updates, the player put on the floor at the start point / every footSwitch / the boss chest never ends up in solid,
# the boss done by a test hook -> the chest appears and lands -> opened -> result 1. Runs 00_00, 00_01 and 00_02 by default; add a stage = add a row.
extends SceneTree
var th := TestHarness.new(self)

# objects / enemies = the set.dat counts; mode_objects = objects that exist only in co-op (mode 1); static = nodes of the static enemy list (enemies + extra skulls);
# zone = pooled zone members; chest = the boss chest point; extra_named = named nodes beyond the set.dat rows (fu_sg: each Skeleton Gunman spawns 2 more members, 00_07: 3 x 2); mimics = type 6 chests (Mimic) of the stage: each one spawns a `mimi00` enemy node (00_03: 5, stages/00_03.md step 7).
const STAGES := {
	"00_00": {"objects": 132, "mode_objects": 0, "enemies": 93, "static": 100, "zone": 16, "chest": Vector2(3312, 1744)},
	"00_01": {"objects": 118, "mode_objects": 6, "enemies": 77, "static": 94, "zone": 8, "chest": Vector2(2288, 1116)},
	"00_02": {"objects": 100, "mode_objects": 0, "enemies": 88, "static": 99, "zone": 4, "chest": Vector2(1920, 1152)},
	"00_05": {"objects": 114, "mode_objects": 0, "enemies": 88, "static": 88, "zone": 3, "chest": Vector2(3568, 512)},
	"00_03": {"objects": 123, "mode_objects": 0, "enemies": 83, "mimics": 5, "static": 88, "zone": 2, "chest": Vector2(832, 2144)},
	"00_04": {"objects": 187, "mode_objects": 0, "enemies": 78, "mimics": 4, "static": 90, "zone": 20, "chest": Vector2(2816, 504)},
	"00_07": {"objects": 130, "mode_objects": 0, "enemies": 60, "mimics": 3, "extra_named": 6, "static": 69, "zone": 12, "chest": Vector2(2108, 444)},
	"00_08": {"objects": 63, "mode_objects": 0, "enemies": 46, "mimics": 4, "static": 50, "zone": 16, "chest": Vector2(320, 320)},
	"00_09": {"objects": 139, "mode_objects": 0, "enemies": 61, "mimics": 3, "static": 66, "zone": 6, "chest": Vector2(3328, 864)},
	"00_10": {"objects": 142, "mode_objects": 0, "enemies": 121, "mimics": 2, "static": 123, "zone": 48, "chest": Vector2(368, 440)},
	"00_11": {"objects": 112, "mode_objects": 0, "enemies": 82, "mimics": 3, "static": 85, "zone": 0, "chest": Vector2(3952, 624)},
}

# Floating classes: their set.dat point is the body centre, no first-frame drop (evil / Malachi: Init 0x822dcee8 sets the airborne flag, docs/enemies/evil.md), so the body can overlap a floor row by design.
const FLOATING := ["evil"]
# Classes without tile collision: sedm (Sea Demon, no floor / wall probe in the class, docs/enemies/sedm.md) and a param-2 eye (wander steering keeps the spawn room id only, `0x822ce5b0`, eye.md) can drift into solid cells by design.
# A param-1 sniper (amala.md step 13: no probes, the base collision never runs) appears at once, rises 104 px (0x822ee94c) and drifts through tiles;
# the one of 00_00 at (2032, 1864) hangs 56 px under a ceiling. The param-0 ones wait at their point and are checked.
# Aliorumnas (maze.md step 13: no probe call or store in 0x82331500..0x82335978): circles the spawn, v = ramp x r (cos, sin) (0x82333e24..0x82334020), about
# 23 px down in 2 s; the one of 00_07 at (472, 500) is placed 28 px above a floor cell, so its box centre is in it in about half of all runs.
const NO_TILES := ["sedm", "DLL_FCaltair", "DLL_FuHannya", "spec00"]
# spec00 (Specter): floats with no floor / wall probe on its body (docs/enemies/spec00.md Spawn: "No floor drop: no floor probe"; only its lantern child tests terrain), the drawn point = logic point + bob (sin x 20 px, random phase from frand) and it drifts at 20..100 px/s, so a box centre inside a solid cell is by design and depends on the random draw (00_03 flaked 1 in 7 runs: spec00@(416, 200)).
# Anchored DLL classes (no gravity, no probes, no spawn drop: the set.dat point is where they hang / perch, DLL_FCbat.md / DLL_FCcrow.md step 2): the body box may overlap the ceiling or the floor
# (a hanging bat's top is inside the ceiling tile, a perched crow's box reaches 5 px below its perch point); the check is only "not buried": the box top-centre or bottom-centre is free.
const ANCHORED := ["DLL_FCbat", "DLL_FCcrow"]
# DLL_FCaltair (eagle) and its FCnomi riders (param bit 0) have no terrain at all (DLL_FCaltair.md: "no gravity, no probes"; the eagle flies along its row from the set.dat point, 00_10 puts two on the stage edge walls
# x 6294 / 1636): they start inside the wall by data. DLL_FuHannya (00_11) likewise has no probes and no gravity (DLL never raises +0x229): the patrol only tests the ROOM id 64 px ahead and its dive column,
# so the data puts 4 heads inside wall rooms (DLL_FuHannya.md step 2, Behaviour). The rider hangs 26 px below its eagle (DLL_FCnomi.md state 4).
# DLL walkers without a box (the FCredskl bone pile) rest at floor + 1 (snap list, DLL_FCredskl.md "Open": "the object rests at floor + 1"), so the row above the origin is probed 2 px up.

func _init() -> void:
	await th.setup()
	await process_frame   # the root is inside the tree only after the first frame (session.setup hooks the chests then)
	var ids: Array = OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = STAGES.keys()
	for id in ids:
		await _walk(String(id))
	th.finish()

func _floor_of(hit: StageHit, p: Vector2) -> Vector2:   # first floor row at or below p (free cell above, solid below), else p
	var x := int(p.x)
	for y in range(int(p.y), int(p.y) + 600):
		if not hit.solid(x, y - 1) and hit.solid(x, y):
			return Vector2(x, y)
	return p

func _walk(id: String) -> void:
	var cfg: Dictionary = STAGES[id]
	var host := Node2D.new()
	root.add_child(host)
	seed(7)
	var ld := StageLoader.new()
	ld.build(host, id, [{"char": 1, "color": 0}], 0)
	await physics_frame
	var so: StageObjects = ld.objs
	var hit: StageHit = ld.hit
	var p: Player = ld.players[0]
	var data: Dictionary = so.data
	# ---- census
	th.check("%s: set.dat counts" % id, data.objects.size() == cfg.objects and data.enemies.size() == cfg.enemies, "%d / %d" % [data.objects.size(), data.enemies.size()])
	th.check("%s: every class built, nothing skipped" % id, so.skipped.is_empty(), str(so.skipped))
	var named := so.static_enemies.filter(func(e): return e.has_meta("set_name")).size()
	th.check("%s: every set.dat enemy is a node (+ the honeb skulls, + Menace's bombs once he runs)" % id, named == cfg.enemies + int(cfg.get("mimics", 0)) + int(cfg.get("extra_named", 0)) and so.static_enemies.size() >= cfg.static - 8 and so.static_enemies.size() <= cfg.static + 16, "%d named, %d nodes (census %d)" % [named, so.static_enemies.size(), cfg.static])
	var members := 0
	for z in so.zones:
		members += z.members.size()
	th.check("%s: zone members" % id, members == cfg.zone, str(members))
	var solo_mode_objects := 0
	for o in data.objects:
		if int(o.mode) == 1:
			solo_mode_objects += 1
	th.check("%s: co-op-only objects (mode 1) counted" % id, solo_mode_objects == cfg.mode_objects, str(solo_mode_objects))
	# ---- start point
	var sp: Vector2 = ld.spawn
	th.check("%s: the start is on a floor" % id, not hit.solid(int(sp.x), int(sp.y) - 1), str(sp))
	th.check("%s: the start facing follows the flag" % id, p.facing == so.start_facing(0))
	# ---- 2 s of updates, then every static enemy / zone member is out of solid
	for i in 120:
		await physics_frame
	var bad: Array = []
	var movers: Array = hit.movers   # the grid alone: an enemy may stand in a mover collider (door, platform) without being in the ground
	var overlay := hit.overlay   # and without the overlay (00_02: the cell blocks stand around enemies)
	hit.movers = []
	hit.overlay = PackedByteArray()
	var checked: Array = so.static_enemies.duplicate()   # zone members: byte 10 = 0 zones keep the raw random point (ghosts fly), so only the dropped (byte 10) ones count
	for z in so.zones:
		if int(z.z.b10) != 0:
			checked.append_array(z.members)
	for e in checked:
		if not is_instance_valid(e) or e.removed or so.bosses.has(e) or e is EnemyLastBomb or FLOATING.has(e.get_meta("set_name", "")) or NO_TILES.has(e.get_meta("set_name", "")) or (e.get("rider") == true) or (e is EnemyEye and e.param == 2):   # Menace's bombs are his children (local offsets)
			continue
		var reach := 40.0 if e is EnemyAliorumnas else (135.0 if e is EnemySniper and e.param == 1 else 0.0)
		if reach > 0.0:   # no terrain step in the original: they pass through tiles, but only this far from the spawn in 2 s
			if e.position.distance_to(e.spawn_pos) > reach:
				bad.append("%s@%s strayed from %s" % [e.get_meta("set_name", ""), e.position, e.spawn_pos])
			continue
		if e is EnemyWhiteDragon:   # root fixed on the wall, no terrain step; the head swings wander 40 + (25, 75) about neck node 12 (0x8236ba48, 0x8236ad18)
			var c: Vector2 = e.head_world() - (e.position + e.base[EnemyWhiteDragon.ANCHOR])
			if absf(c.x) > 66.0 or absf(c.y) > 116.0:
				bad.append("wdrag head %s from its centre" % c)
			continue
		var bs: Array = e.boxes() if e.has_method("boxes") else []
		var inside := false
		if e is EnemyImp:   # the box rides on the bob of the drawn part (0x8232d950, sin over 1 s); the object point is the one that must be free
			bs = []
		if bs.is_empty():   # no body box: the origin (the row above it is free: feet / body centre)
			inside = hit.solid(int(e.position.x), int(e.position.y) - (2 if e is EnemyDllBase or e is EnemyFinalGuard else 1))   # the Final Guard's feet anchor is origin - 1: the base landing rests it 0..2 px into the floor row, origin = floor + 1 (enemy_bt6f_final_test "y 321")
		elif ANCHORED.has(e.get_meta("set_name", "")):
			var r: Rect2 = bs[0]
			inside = hit.solid(int(r.get_center().x), int(r.position.y)) and hit.solid(int(r.get_center().x), int(r.end.y) - 1)
		else:   # the first body box: its centre is not in solid (ceiling bats hang from a ceiling cell, pillars stand on a floor)
			var c: Vector2 = (bs[0] as Rect2).get_center()
			inside = hit.solid(int(c.x), int(c.y))
		if inside:
			bad.append("%s@%s" % [e.get_meta("set_name", e.get_class()), e.position])
	hit.movers = movers
	hit.overlay = overlay
	th.check("%s: no enemy body box centre inside solid after 2 s" % id, bad.is_empty(), str(bad.slice(0, 24)) + " n=%d" % bad.size())
	# ---- the player along the route: start, every footSwitch, the boss chest point
	var route: Array = [sp]
	for o in data.objects:
		if o.name == "footSwitch":
			route.append(Vector2(float(o.x), float(o.y)))
	route.append(cfg.chest)
	var stuck: Array = []
	for r in route:
		var f := _floor_of(hit, r)
		p.position = f
		p.fx = f.x
		p.fy = f.y
		p.vel = Vector2.ZERO
		p.hp = p.max_hp   # the route crosses trap rooms (00_04: the decoy footSwitches drop ceilingEgypt blocks, 10 % of max HP each): the walk checks placement, not survival
		for i in 30:
			await physics_frame
		if hit.solid(int(p.position.x), int(p.position.y) - 20) or absf(p.position.y - f.y) > 40.0:
			stuck.append("%s -> %s" % [f, p.position])
	th.check("%s: the player on %d route floors is never stuck in solid" % [id, route.size()], stuck.is_empty(), str(stuck))
	# ---- boss done (test hook) -> chest appears -> lands -> opened -> result 1
	var c: GimmickChest = so.boss_chest
	th.check("%s: a real boss chest and a boss" % id, c != null and c.type == GimmickChest.BOSS and not so.bosses.is_empty())
	if c != null and not so.bosses.is_empty():
		th.check("%s: the chest is dormant while the boss lives" % id, c.dormant)
		for b in so.bosses:   # test hook: the boss is done (his own death anim is each boss test)
			if "finished" in b:
				b.finished = true
			else:
				b.removed = true
		so._physics_process(1.0 / 60.0)
		th.check("%s: the boss done wakes the chest" % id, c.state == GimmickChest.S_FADE and c.visible, str(c.state))
		for i in 700:
			c.step(1.0 / 60.0)
		th.check("%s: the chest lands" % id, c.state == GimmickChest.S_CLOSED and not c.dormant, str(c.position))
		p.position = c.position + Vector2(8, 0)
		th.check("%s: opens" % id, c.try_open(p))
		th.check("%s: stage clear = result 1" % id, ld.session.result == 1, str(ld.session.result))
	host.queue_free()
	await physics_frame
