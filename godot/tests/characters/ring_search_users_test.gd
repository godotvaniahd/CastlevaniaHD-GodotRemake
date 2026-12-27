# Headless test: godot --headless --path godot --script res://tests/characters/ring_search_users_test.gd
# Target search 0x82533fa0 + 0x82534460 (FACTS "Search-circle target pick"): circles of 16 k px against the enemies' hurt boxes, and only in the point's room, its .hit2 list and room 0.
# Users here: Summon Spirit (0x82547dac, 0x140 = 320 px) and Energy Flow (0x825080e4, 0x100 = 256 px).
extends SceneTree
var th := TestHarness.new(self)

class Foe extends Node2D:
	var hp := 10.0
	var removed := false
	var box := Rect2(-10, -10, 20, 20)
	func hurt_boxes() -> Array:
		return [Rect2(position + box.position, box.size)]

class AimFoe extends Foe:
	func aim_point() -> Vector2:
		return position + Vector2(0, 60)

class Atk extends RefCounted:
	var foes: Array = []
	func _targets() -> Array:
		return foes

func _rooms() -> StageHit:   # 40 x 40 tiles: x < 20 room 1, else room 2; neither lists the other
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for y in h.h:
		for x in h.w:
			h.data[(y * h.w + x) * 2] = 1 if x < 20 else 2
	h.hit2 = {1: [], 2: []}
	return h

func _init() -> void:
	SePlayer.enabled = false
	var world := Node2D.new()
	root.add_child(world)
	await physics_frame
	var foe := Foe.new()
	world.add_child(foe)
	var list := func() -> Array: return [foe]
	var sp := AlucardSpirit.new()
	sp.targets = list
	sp.position = Vector2(100, 100)
	foe.position = Vector2(400, 400)   # 300 px off in x and y: inside a 320 px square, 410 px away from the nearest corner
	th.check("Summon Spirit: circles, not squares", sp.find_target() == null)
	foe.position = Vector2(100 + 325, 100)   # centre 325 px off, box edge 315
	th.check("Summon Spirit: the hurt box counts, not its centre", sp.find_target() == foe)
	sp.set("stage_hit", _rooms())
	foe.position = Vector2(340, 100)
	th.check("Summon Spirit: an enemy in a room that is not listed is not found", sp.find_target() == null)
	foe.position = Vector2(280, 100)
	th.check("Summon Spirit: the same room", sp.find_target() == foe)
	var ef := CharlotteEnergyFlow.make(1, 1.0, Vector2(280, 100), list)
	ef.set("stage_hit", _rooms())
	foe.position = Vector2(340, 100)
	ef._pick()
	th.check("Energy Flow: an enemy in a room that is not listed is not found", ef.target == null)
	foe.position = Vector2(200, 100)
	ef._pick()
	th.check("Energy Flow: the same room", ef.target == foe)
	# Daybreak's wizard spell (0x8255e2f8, 0x1c2 = 450 px) flies at the enemy aim point (+0xf37c); Ghost Chaser (0x824d21c8, 0xfa = 250 px) too
	var foe2 := AimFoe.new()
	world.add_child(foe2)
	var one := func() -> Array: return [foe2]
	var gc := CharlotteGhostChaser.new()
	gc.targets = one
	gc.pre_hit = _rooms()
	gc.position = Vector2(100, 100)
	foe2.position = Vector2(100, 320)   # nearest edge 210 px away, its aim point 280
	gc._upkeep()
	th.check("Ghost Chaser: the circle meets the hurt box within 250 px", gc.target == foe2)
	gc.target = null
	gc.position = Vector2(280, 100)
	foe2.position = Vector2(340, 100)
	gc._upkeep()
	th.check("Ghost Chaser: another room", gc.target == null)
	var host := Atk.new()
	host.foes = [foe2]
	var ds := DaybreakShot.new()
	ds.setup_shot(DaybreakShot.SPELL, 1, Vector2(100, 100), Callable())
	ds._atk = weakref(host)
	foe2.position = Vector2(200, 100)
	ds._find_target()
	th.check_eq("Daybreak spell: aims at the enemy aim point, not the hurt box", ds.target_pt, Vector2(200, 160))
	ds.free()
	gc.free()
	sp.free()
	ef.free()
	world.queue_free()
	th.finish()
