# Debug render (not headless): godot --path godot/godot --script res://tests/tools/dual_crush_render.gd -- <out prefix>
# Dual Crush union objects (roadmap M5/14, docs/COOP.md "Dual Crush"): Demonic Megiddo (DRA3 dome, ctor radius 96), Thor's Hammer (joiner: mirrored kind 1),
# and the Holy Cross PLACEHOLDER box (no tile map: bolts at full length), each owned by a stand-in player; snapshots through their lifetimes, region outlines in red; 5 s after the last one ends
# nothing may be left (prints the count), and freeing an owner frees its object.
extends SceneTree

class Owner extends Node2D:
	var hit: StageHit = null
	func _draw() -> void:
		draw_rect(Rect2(-4, -40, 8, 39), Color(0.2, 0.9, 0.3, 0.8), false, 1.0)   # the body box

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
	var bg := ColorRect.new()
	bg.color = Color(0.35, 0.35, 0.4)
	bg.size = Vector2(4000, 2000)
	bg.position = Vector2(-1000, -1000)
	bg.z_index = -4000
	stage.add_child(bg)
	root.add_child(stage)
	var hit: StageHit = null   # no tile map behind the stand-ins: the Thor bolts run their full 5000 px ray
	for i in 3:
		var o := Owner.new()
		o.hit = hit
		o.position = Vector2(220 + 420 * i, 520)
		stage.add_child(o)
		owners.append(o)
	var kinds := [UnionTable.MEGIDDO, UnionTable.THOR, UnionTable.HOLY_CROSS]
	for i in 3:
		var u := UnionObject.make(kinds[i])
		u.setup(owners[i], null, kinds[i], 1 if kinds[i] == UnionTable.THOR else 0)
		stage.add_child(u)
		objs.append(u)
	outline.objs = objs
	outline.z_index = 4000
	stage.add_child(outline)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _left() -> int:
	return stage.get_children().filter(func(c): return c is UnionObject or c is DraculaMegiddo or c is DraculaThor or c is DraculaThorHammer or c is DraculaThor.DraculaThorBolt).size()

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		15: _snap("t0_25")
		60: _snap("t1_0")
		90: _snap("t1_5")
		150: _snap("t2_5")
		200: _snap("t3_3")
		260: _snap("t4_3")
		330:
			_snap("t5_5")
			print("left after the lifetimes: ", _left(), " (Megiddo collapses to ~5 s, Thor 4 s, Holy Cross 4 s)")
		640:
			print("left 5 s after: ", _left())
			var u := UnionObject.make(UnionTable.MEGIDDO)
			u.setup(owners[0], null, UnionTable.MEGIDDO, 0)
			stage.add_child(u)
		700:
			owners[0].queue_free()
		720:
			print("left after freeing the owner mid-move: ", _left())
			quit()
	return false
