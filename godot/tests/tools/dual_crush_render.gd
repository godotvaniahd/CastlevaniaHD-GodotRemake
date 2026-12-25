# Debug render (not headless): godot --path godot/godot --script res://tests/tools/dual_crush_render.gd -- <out prefix> [screen 0..2]
# Dual Crush union objects (roadmap M5/14, docs/COOP.md "Dual Crush"): Demonic Megiddo (DRA3 dome, ctor radius 96), Thor's Hammer (joiner: mirrored kind 1),
# Thunder Cross (4 bolts), Holy Cross (8 orbs gather 4 s, then a 6-beam blast) and Cocytus (a ground ice field); then Aura Blast (both sides: initiator and joiner) in a 00_00 room, tiles drawn grey, each owned by a stand-in player; snapshots through their lifetimes, region outlines in red; 5 s after the last one ends
# nothing may be left (prints the count), and freeing an owner frees its object.
extends SceneTree

class Owner extends Node2D:
	var hit: StageHit = null
	func _draw() -> void:
		draw_rect(Rect2(-4, -40, 8, 39), Color(0.2, 0.9, 0.3, 0.8), false, 1.0)   # the body box

class Tiles extends Node2D:
	var hit: StageHit = null
	var area := Rect2()
	func _draw() -> void:
		for y in range(int(area.position.y), int(area.end.y), 4):
			for x in range(int(area.position.x), int(area.end.x), 4):
				if hit.solid(x + 2, y + 2):
					draw_rect(Rect2(x, y, 4, 4), Color(0.15, 0.15, 0.18))

class Outline extends Node2D:
	var objs: Array = []
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		for o in objs:
			if not is_instance_valid(o):
				continue
			for r in o.regions():
				if r is Rect2:
					draw_rect(r, Color(1, 0.2, 0.2), false, 1.0)
				elif r is HitQuad:
					draw_polyline(r.pts + PackedVector2Array([r.pts[0]]), Color(1, 0.2, 0.2), 1.0)
				elif r is HitCircle:
					draw_arc(r.center, r.radius, 0.0, TAU, 48, Color(1, 0.2, 0.2), 1.0)

var f := 0
var pre := "user://dual_crush"
var stage := Node2D.new()
var outline := Outline.new()
var owners: Array = []
var objs: Array = []

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	if a.size() > 1: stage.position.x = -1280.0 * int(a[1])   # the eight moves stand 420 px apart: 0, 1 or 2 screens to the right
	var bg := ColorRect.new()
	bg.color = Color(0.35, 0.35, 0.4)
	bg.size = Vector2(4000, 2000)
	bg.position = Vector2(-1000, -1000)
	bg.z_index = -4000
	stage.add_child(bg)
	root.add_child(stage)
	var hit: StageHit = null   # no tile map behind the stand-ins: the Thor bolts run their full 5000 px ray
	for i in 8:
		var o := Owner.new()
		o.hit = hit
		o.position = Vector2(220 + 420 * i, 520)
		stage.add_child(o)
		owners.append(o)
	var kinds := [UnionTable.MEGIDDO, UnionTable.THOR, UnionTable.THUNDER_CROSS, UnionTable.HOLY_CROSS, UnionTable.COCYTUS, UnionTable.THOUSAND_BLADES, UnionTable.BLOODY_CROSS, UnionTable.PHLEGETHON]
	for i in 8:
		var u := UnionObject.make(kinds[i])
		u.setup(owners[i], null, kinds[i], 1 if kinds[i] == UnionTable.THOR else 0)
		stage.add_child(u)
		objs.append(u)
	outline.objs = objs
	outline.z_index = 4000
	stage.add_child(outline)

func _aura_room() -> void:
	for c in stage.get_children():
		if c != outline:
			c.visible = false
	var room := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var feet := Vector2(412, 2352)
	var back := Tiles.new()
	back.hit = room
	back.area = Rect2(feet - Vector2(300, 450), Vector2(900, 600))
	stage.add_child(back)
	var cam := Camera2D.new()
	cam.position = feet + Vector2(110, -90)
	stage.add_child(cam)
	cam.make_current()
	outline.objs = []
	for i in 2:   # initiator (+12 px) and joiner (-12 px, mirrored point)
		var o := Owner.new()
		o.hit = room
		o.position = feet + Vector2(220 * i, 0)
		stage.add_child(o)
		var u := UnionObject.make(UnionTable.AURA_BLAST)
		u.setup(o, null, UnionTable.AURA_BLAST, i)
		stage.add_child(u)
		outline.objs.append(u)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _left() -> int:
	return stage.get_children().filter(func(c): return c is UnionObject or c is DraculaMegiddo or c is DraculaThor or c is DraculaThorHammer or c is DraculaThor.DraculaThorBolt or c is UnionAuraBlast.Ray or c is UnionThunderCross.Bolt or c is BelmontKnife or c is DraculaThorSpark).size()

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		8: _snap("t0_13")
		15: _snap("t0_25")
		30: _snap("t0_5")
		45: _snap("t0_75")
		60: _snap("t1_0")
		90: _snap("t1_5")
		150: _snap("t2_5")
		200: _snap("t3_3")
		260: _snap("t4_3")
		330:
			_snap("t5_5")
			print("left after the lifetimes: ", _left(), " (Megiddo collapses to ~5 s, Thor 4 s, Holy Cross ~5.7 s: 4 s charge + 1.67 s blast)")
		640:
			print("left 5 s after: ", _left())
			var u := UnionObject.make(UnionTable.MEGIDDO)
			u.setup(owners[0], null, UnionTable.MEGIDDO, 0)
			stage.add_child(u)
		700:
			owners[0].queue_free()
		720:
			print("left after freeing the owner mid-move: ", _left())
			_aura_room()
		728: _snap("aura_t0_13")
		740: _snap("aura_t0_33")
		760: _snap("aura_t0_67")
		780: _snap("aura_t1_0")
		810: _snap("aura_t1_5")
		900:
			print("left after Aura Blast: ", _left())
			quit()
	return false
