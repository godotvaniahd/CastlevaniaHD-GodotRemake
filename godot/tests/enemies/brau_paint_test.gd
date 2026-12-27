# Headless test: godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/brau_paint_test.gd   (docs/enemies/brau.md states 3 and 4..6)
# The painting over Brauner fades by whole alpha steps to 0, also after the stroke anim 0x19 (0x8226e130 sub 3), then sub 4; only the inks made from 0.5 s on
# are kept for the recall (0x8226e780: +0xf4ac = 1 / 2); the wall strokes fade by whole steps (0x82271420).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const DIR := "res://assets/enemies/brau00"

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	SePlayer.enabled = false
	var tg := Node2D.new()
	tg.position = Vector2(3400, 594)
	root.add_child(tg)
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	m.facing = -1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 595.0
	m.players = [tg]
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), tg, false)
	m._ensure_init()
	await physics_frame
	m.picker = 0
	m._go(EnemyBrauner.S_PAINT)
	var shown := 0
	var fade_seen := false
	var ghosts_early := false
	for i in 600:
		await physics_frame
		if m.state != EnemyBrauner.S_PAINT:
			break
		if m.pic.visible:
			shown += 1
			fade_seen = true
			ghosts_early = ghosts_early or m.ghosts_on
		elif fade_seen:
			break
	th.check("painting: alpha falls in whole steps (4 per update): gone after 64 updates", shown >= 62 and shown <= 66, "%d updates, visible %s alpha %.0f" % [shown, m.pic.visible, m.pic_alpha])
	th.check("painting: no afterimages while it fades", fade_seen and not ghosts_early)
	await physics_frame
	th.check("  then sub 4, afterimages on", m.sub == 4 and m.ghosts_on, "sub %d" % m.sub)
	# wall strokes
	var w: BraunerWall = m.wall
	w.cycle = 1
	w.alpha = 0.0
	var up := 0
	while w.cycle == 1 and up < 200:
		w.step(DT)
		up += 1
	w.cycle = 3
	w.alpha = 255.0
	var down := 0
	while w.cycle == 3 and down < 200:
		w.step(DT)
		down += 1
	th.check("wall strokes: up in 43 updates (6 each), down in 37 (7 each)", absi(up - 43) <= 1 and absi(down - 37) <= 1, "%d %d" % [up, down])
	# inks
	m._go(EnemyBrauner.S_CURSE)
	var early := []
	var late := []
	var made := []   # all drops, listed or not
	m.spawn_shot = func(n: Node) -> void:
		if n is BraunerInk: made.append(n)
		root.add_child(n)
	for i in 900:
		await physics_frame
		if m.sub == 2:
			for k in m._inks:
				if not (k in early) and not (k in late):
					(early if m.t < 0.5 else late).append(k)
		if m.sub > 2:
			break
	th.check("inks: none of the first half second is kept for the recall, the later ones are", early.is_empty() and late.size() >= 8 and late.size() <= 11, "%d early %d late" % [early.size(), late.size()])
	# 0x82269d18..0x82269e0c: the listed drop has no jump past the plain one: from 0.5 s on two drops start together, one of them unlisted
	th.check("  from 0.5 s on every listed drop has an unlisted twin at the same point and heading", made.size() - m.ink_count - late.size() in [0, 1] and late.all(func(k): return made.any(func(o): return o != k and not (o in late) and o.heading == k.heading)), "%d drops, %d ticks, %d listed" % [made.size(), m.ink_count, late.size()])
	th.check("  still one every 0.05 s", m.ink_count >= 18 and m.ink_count <= 21, str(m.ink_count))
	m.queue_free()
	await physics_frame
	th.finish()
