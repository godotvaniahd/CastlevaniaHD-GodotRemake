# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/characters/spell_target_reads_test.gd
# CharacterSpells reads every enemy's hurt shapes once per frame for all shots, and again after a strike (2026-12-28: 75 flames x 116 enemies took 15 ms a frame). The hits stay the same: a shot
# hits what it touches, also an enemy that a strike of the same frame has just moved into its way.
extends SceneTree
var th := TestHarness.new(self)

class Foe extends Node2D:
	var hp := 100.0
	var removed := false
	var reads := 0
	var moves: Foe = null   # a hit on this one moves that one here
	func hurt_boxes() -> Array:
		reads += 1
		return [Rect2(position - Vector2(8, 8), Vector2(16, 16))]
	func receive_hit(power: float, _a = 0, _b = 0, _c = 0, _d = 0) -> float:
		hp -= power
		if moves != null: moves.position = position
		return power

class Shot extends Node2D:
	var dead := false
	var power := 5.0
	func hit_rects() -> Array:
		return [Rect2(position - Vector2(4, 4), Vector2(8, 8))]

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var foes := []
	for i in 30:
		var f := Foe.new()
		f.position = Vector2(1000 + 100 * i, 0)
		root.add_child(f)
		foes.append(f)
	var host := CharacterSpells.new()
	root.add_child(host)
	host.set_physics_process(false)
	host.enemies = foes
	var field := Node2D.new()
	root.add_child(field)
	host.world = field
	for i in 20:
		var s := Shot.new()
		s.position = Vector2(-500, 10 * i)
		host._add_shot(s, i)
	host._physics_process(1.0 / 60.0)
	th.check_eq("20 shots, 30 enemies far away: each enemy read once", foes.map(func(f: Foe) -> int: return f.reads).max(), 1)
	th.check("nobody hit", foes.all(func(f: Foe) -> bool: return f.hp == 100.0))
	(host.shots[3] as Node2D).position = foes[4].position
	foes[4].moves = foes[9]
	host._physics_process(1.0 / 60.0)
	th.check_eq("the touched one is hit once", foes[4].hp, 95.0)
	th.check_eq("the one its strike moved into the shot is hit in the same frame", foes[9].hp, 95.0)
	th.check("no other", range(30).all(func(i: int) -> bool: return i in [4, 9] or foes[i].hp == 100.0))
	# TargetPass, the same for the loops over weapon objects: one read per pass, a new one after a strike, none outside of a pass
	var tp := TargetPass.new()
	for f: Foe in foes: f.reads = 0
	th.check("closed: the caller asks for itself", not tp.ready(func() -> Array: return foes))
	tp.begin()
	for i in 10: tp.ready(func() -> Array: return foes)
	th.check_eq("ten objects of a pass: one read", foes[0].reads, 1)
	th.check("bounds hold the hurt box", tp.bounds[0].encloses(foes[0].hurt_boxes()[0]))
	HitCheck.strike(foes[1], 1.0, 0, [])
	foes[0].reads = 0
	tp.ready(func() -> Array: return foes)
	th.check_eq("read again after a strike", foes[0].reads, 1)
	foes[2].hp = 0.0
	th.check("a dead one is far away from everything", not TargetPass.bounds_of(TargetPass.shapes_of(foes[2])).intersects(Rect2(-1e6, -1e6, 2e6, 2e6), true))
	tp.end()
	th.finish()
