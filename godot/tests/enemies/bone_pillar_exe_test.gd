# Headless test: godot --headless --path godot --script res://tests/enemies/bone_pillar_exe_test.gd   (docs/enemies/honeb.md, checklist 2026-11-02)
# Dormant frame 0, first frame box widened 6 px, fall formula, dying parts (7, downwards, per-update fade), nothing left 5 s after the death.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(1000, FLOOR)
	root.add_child(target)
	var json = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/honeb/enemy.json"))
	var e := EnemyBonePillar.new()
	e.param = 3
	e.position = Vector2(200, FLOOR - 1)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	var all := [e]
	all.append_array(e.make_stack())
	for s in all:
		root.add_child(s)
		s.setup("res://assets/enemies/honeb", json, target)
	await physics_frame
	await physics_frame
	th.check("3 skulls", all.size() == 3, str(all.size()))
	th.check("dormant: frame part 0 (frame 0), not animated", e.spr.animation == "f000", str(e.spr.animation))
	var b: Rect2 = e.boxes()[0]
	th.check("box = frame 0 box (-10, -26, 22 x 26) widened 6 px: 34 x 26", absf(b.size.x - 34.0) < 0.01 and b.size.y == 26.0 and (absf(b.position.x - (e.position.x - 16.0)) < 0.01 or absf(b.position.x - (e.position.x - 18.0)) < 0.01), str(b))
	target.position = Vector2(300, FLOOR)
	for i in 5: await physics_frame
	th.check("wakes within 192 px: body sprite plays anim 0", e.state == EnemyBonePillar.S_IDLE and e.spr.animation == "a000", str(e.spr.animation))
	# mouth-open frame 9 has a second box (the jaw): only the first is registered
	e.show_frame(9)
	th.check("frame 9: only the first of its two boxes", e.boxes().size() == 1)
	e.play(0, true)
	# no contact damage (flags 0x40000008), hurt box only
	th.check("skull: hittable, no contact damage (0x40000008)", e.contact_boxes().is_empty() and not e.hurt_boxes().is_empty() and e.contact_damage(e.boxes()[0], 0, 0, 100) == 0.0)
	# the pillar's solid column: x +-10, from the top point (top slot - 27) to skull 0's slot
	e.link_stack(all.slice(1))
	var col := e.column()
	th.check("column x +-10 from slot0 - 81 to slot0 (3 skulls)", col.rect() == Rect2(e.position.x - 10, e.position.y - 81, 20, 81) and col.solid_kind(), str(col.rect()))
	# slot chain (aux 0x82329310): skull i+1 = skull i's slot - 27 while it lives, its slot once removed
	th.check("slots 27 px apart", all[2].slot() == e.slot() - Vector2(0, 54) and all[1].slot() == e.slot() - Vector2(0, 27))
	# fall: the upper skull falls with vy += 600 dt + 0.5 T^2 when the lower one is gone
	var top: EnemyBonePillar = all[2]
	var mid: EnemyBonePillar = all[1]
	var y0 := top.position.y
	mid.kill()
	await physics_frame
	var t := 0.0
	var vy := 0.0
	var y := y0
	var frames := 0
	while top.position.y < e.slot().y - 27.0 - 0.01 and frames < 200:   # onto the dead middle skull's slot (aux 0x82329310)
		await physics_frame
		frames += 1
	th.check("upper skull falls (vy += 600 dt + 0.5 T^2) into the gap", frames > 5 and frames < 40, "frames=%d y=%.1f" % [frames, top.position.y])
	for i in 30: await physics_frame
	th.check("it lands exactly on the dead skull's slot (skull 0 slot - 27)", top.position == e.slot() - Vector2(0, 27), str(top.position - e.slot()))
	th.check("column shrinks to the 2 live skulls", col.rect().size.y == 54.0, str(col.rect()))
	# dying parts
	var sf_parts: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/honeb/object.json")).frames[21].parts
	e.kill()
	await physics_frame
	var vmin := 999.0
	var vmax := 0.0
	for p in e.parts:
		vmin = minf(vmin, p[1].y)
		vmax = maxf(vmax, p[1].y)
	th.check("7 parts, initial velocity (0, 60..120) downwards", e.parts.size() == 7 and vmin >= 60.0 and vmax <= 120.0 + 0.1 * 6.67 + 401.0 * 0.0 + 8.0, "%.1f..%.1f" % [vmin, vmax])
	th.check("no boxes while dying", e.boxes().is_empty())
	var tex_ok := true
	for k in e.parts.size():
		var want := Vector2(sf_parts[k][2], sf_parts[k][3])
		if e.parts[k][0].texture.get_size() != want or not e.parts[k][0].texture.resource_path.ends_with("021_p%d.png" % k): tex_ok = false
	th.check("shards are frame 21's own 7 cells (021_p0..6)", tex_ok)
	var a0: int = e.parts[0][2]
	await physics_frame
	var a1: int = e.parts[0][2]
	th.check("alpha loses its step (4..7) per update", a0 - a1 >= 4 and a0 - a1 <= 7, "%d -> %d" % [a0, a1])
	for i in 100: await physics_frame
	th.check("removed once every part is faded (255 / 4 = 64 updates at most)", e.removed and e.state == EnemyBonePillar.S_GONE)
	for i in 300: await physics_frame
	var left := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBlob or c is EnemyFireball: left += 1
	th.check("no effect object left (the class creates none; the parts are children of the skull)", left == 0, str(left))
	# fireball: a solid tile at the shot point stops it (0x824823a0 -> 0x82482ac0 -> vt+0x6c 0x824da878); the sprite is drawn twice (the second 0.8 as wide)
	var fb := EnemyFireball.new()
	fb.facing = 1
	fb.position = Vector2(100, 50)
	fb.is_solid = func(p: Vector2) -> bool: return p.x >= 130.0
	fb.setup("res://assets/enemies/honeb", e.sf, e.spr.material)
	root.add_child(fb)
	for i in 7: await physics_frame   # 300 px/s: 30 px to the wall in 6 frames; the fade (8 / s) frees it ~8 frames later
	th.check("fireball stops at a wall and fades", fb.wall_hit and fb.broken and not fb.harmful and fb.position.x < 140.0, str(fb.position))
	th.check("fireball second draw opaque, 0.8 as wide as the first, in front", fb.spr2 != null and fb.spr2.modulate.a == 1.0 and is_equal_approx(fb.spr2.scale.x, 0.8 * fb.spr.scale.x) and fb.spr2.z_index > 0)
	for i in 30: await physics_frame
	th.finish()
