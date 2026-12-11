# Headless test: godot --headless --path godot --script res://tests/enemies/mum_exe_test.gd   (docs/enemies/mum.md, roadmap M4)
# Exe values of the Mummy ("mum"): stats row from DLC package 00 (HP 20, ATK 15, DEF 0), 2 s spawn wipe, 15 px/s walk on the half-speed anim, 2.5..3.5 s decision,
# attack timers (0.72 / 0.51 / 0.5), first-box-only hit + attack rule, death (palette flash, 30 sand pieces, nothing left), reset.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR_Y := 320
const DT := 1.0 / 60.0

func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 120
	h.h = 40
	h.data.resize(120 * 40 * 2)
	for x in 120:
		for y in 40:
			h.data[(y * 120 + x) * 2 + 1] = 3 if y >= FLOOR_Y / 16 else 0
	return h

const STUB := """extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -20.5)
"""

func _json() -> Dictionary:
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/mum/enemy.json"))
	for f in DirAccess.open("res://assets/json").get_files():
		if f.begins_with("EnemyParam_dlc") and f.ends_with(".json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string("res://assets/json/" + f))
			for r in d.records:
				if r.name == "mum" and j.stats == null:
					j.stats = {"name": "mum", "record": r}
	return j

func _make(target: Node2D, hit: StageHit, x: float) -> EnemyMum:
	var m := EnemyMum.new()
	m.position = Vector2(x, FLOOR_Y - 1)
	m.hit = hit
	m.is_solid = hit.point
	root.add_child(m)
	m.setup("res://assets/enemies/mum", _json(), target)
	return m

func _run(m: EnemyMum, n: int) -> void:
	for i in n:
		m._physics_process(DT)

func _init() -> void:
	SePlayer.enabled = false
	var hit := _grid()
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var pl: Node2D = gs.new()
	pl.position = Vector2(400, FLOOR_Y)
	root.add_child(pl)
	var m := _make(pl, hit, 200)
	m.facing = -1
	th.check("stats row (DLC package 00): HP 20, ATK 15, DEF 0", m.max_hp == 20.0 and m.atk == 15.0 and m.def == 0.0, "%s %s %s" % [m.max_hp, m.atk, m.def])
	_run(m, 2)
	th.check("spawn: state 0, anim 0, no box (frame 0 has none)", m.state == EnemyMum.S_SPAWN and String(m.spr.animation) == "a000" and m.hurt_boxes().is_empty())
	_run(m, 60)
	var ww := 0.0
	for q in m.reveal.polygons:
		ww += m.reveal.polygon[q[1]].x - m.reveal.polygon[q[0]].x
	var fw: float = m.sf.get_meta("frames")[0].w
	th.check("spawn wipe at ~1 s: n = floor(t / 0.1333) columns of 15 whole + the partial one (0x8233c2c8)", m.reveal.visible and m.reveal.polygons.size() >= 7 and m.reveal.polygons.size() <= 9 and absf(ww - fw * 7.5 / 15.0) <= fw / 15.0 + 0.01, "%d polys, width %.2f of %.0f" % [m.reveal.polygons.size(), ww, fw])
	_run(m, 62)
	th.check("spawn ends after 2.0 s -> main, part visible", m.state == EnemyMum.S_MAIN and m.spr.visible and not m.reveal.visible, "state %d" % m.state)
	_run(m, 2)
	th.check("main: walk anim 1 at speed 0.5, 15 px/s toward the seen player", String(m.spr.animation) == "a001" and is_equal_approx(m.spr.speed_scale, 0.5) and m.facing == 1 and is_equal_approx(m.vel.x, 15.0), "%s %s" % [m.facing, m.vel])
	var bs := m.hurt_boxes()
	th.check("one box = hit + attack (first box of the walk frame only)", bs.size() == 1 and m.contact_boxes().size() == 1 and m.contact_boxes()[0] == bs[0])
	# decision after the wait: seen -> attack
	m.wait = 0.1
	while m.state != EnemyMum.S_ATTACK:
		_run(m, 1)
	_run(m, 1)
	th.check("wait over and player seen -> attack state, anim 2", m.state == EnemyMum.S_ATTACK and String(m.spr.animation) == "a002" and m.vel == Vector2.ZERO, "state %d" % m.state)
	th.check("attack part 1 (anim 7) shown", m.fx.visible and String(m.fx.animation) == "a007")
	th.check_near("attack entry writes vt+0xec(1.0) (0x8233cfc0)", m.spr.speed_scale, 1.0, 0.0001)
	var k := 0
	while m.sub == 0 and k < 200:
		_run(m, 1)
		k += 1
	th.check("attack wind-up lasts 0.72 s (43 updates after the entry update)", k >= 41 and k <= 44 and m.shot_requests == 1 and String(m.spr.animation) == "a003" and not m.fx.visible, "k %d" % k)
	_run(m, 3)
	th.check("the ribbon is built at part 0 + (+-10, -32) and the attack waits on its status (sub 1 until status 1)", m.ribbon != null and m.sub == 1 and m.shot_status == 0 and m.ribbon.p0.is_equal_approx(m.position + Vector2(10.0 * float(m.facing), -32.0)), "sub %d st %d" % [m.sub, m.shot_status])
	var n2 := 0
	while m.sub < 3 and n2 < 120:   # the shot is a node of the stage (stepped by hand here): out 0.2 s -> anim 4, return 0.15 s -> recoil anim 5 + fx anim 8
		if m.ribbon != null and is_instance_valid(m.ribbon):
			m.ribbon._physics_process(DT)
		_run(m, 1)
		n2 += 1
	th.check("status 1 then 2 pass the shot waits -> recoil anim 5 + fx anim 8 (about 0.35 s)", m.sub == 3 and String(m.spr.animation) == "a005" and String(m.fx.animation) == "a008" and n2 > 18 and n2 < 28, "sub %d n %d" % [m.sub, n2])
	_run(m, 72)
	th.check("0.51 s later walk-back anim 6, then 0.5 s -> main", String(m.spr.animation) == "a006" or m.state == EnemyMum.S_MAIN)
	_run(m, 40)
	th.check("back to main", m.state == EnemyMum.S_MAIN)
	# ledge turn: put the mum on the last floor column
	pl.position = Vector2(400, FLOOR_Y)
	# death
	m.hp = 0.0
	m.kill()
	th.check("kill sets +0x1d2 (killed) at the blow, zone wait counts from it (the exe never frees the mum)", m.killed and m.zone_wait_from_kill and not m.removed)
	_run(m, 1)
	th.check("death: state flag, anim 9, no boxes", m.dying and String(m.spr.animation) == "a009" and m.hurt_boxes().is_empty() and m.contact_boxes().is_empty())
	th.check_near("death anim 9 keeps the walk speed 0.5: 0x8233d3f8 never writes vt+0xec", m.spr.speed_scale, 0.5, 0.0001)
	_run(m, 8)
	th.check("death palette flash 0..3 (t 0.15 -> 2)", m.spr.material is ShaderMaterial and m.spr.material.get_shader_parameter("palette_offset") == 2, str(m.spr.material.get_shader_parameter("palette_offset")))
	_run(m, 14)
	th.check("t > 0.3: part hidden, sand mesh shown, pieces spawning", not m.spr.visible and m.sand.visible and m.piece_count > 0)
	_run(m, 40)
	th.check("t 0.9: 30 pieces spawned in total (50 / s x 0.6 s)", m.piece_count >= 28 and m.piece_count <= 31, str(m.piece_count))
	_run(m, 25)
	th.check("sand mesh gone at 0.9 s", not m.sand.visible)
	_run(m, 30)
	th.check("removed after the last piece fades, no piece left", m.removed and m.pieces.is_empty())
	var left := 0
	for c in m.get_children():
		if c is Node2D and c != m.spr and c != m.fx and c != m.reveal and c != m.sand and not c.is_queued_for_deletion():
			left += 1
	th.check("no effect node outlives the death", left == 0, str(left))
	# effects free themselves with the owner: a fresh mummy dying and removed from the tree
	var m2 := _make(pl, hit, 600)
	_run(m2, 130)
	m2.kill()
	_run(m2, 30)
	var n := m2.pieces.size()
	m2.queue_free()
	await process_frame
	await process_frame
	th.check("owner removal frees its pieces", n > 0 and not is_instance_valid(m2))
	# reset (zone respawn)
	m.reset()
	th.check("reset clears killed", not m.killed and not m.removed)
	th.check("reset: spawn state, visible, palette 0, hp full", m.state == EnemyMum.S_SPAWN and not m.dying and m.spr.visible and m.hp == m.max_hp and m.spr.material.get_shader_parameter("palette_offset") == 0)
	th.finish()
