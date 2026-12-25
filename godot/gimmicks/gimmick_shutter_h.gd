# shutterH (vtable 0x821e7f00, create 0x823bc160, ctor 0x823bc1b8, Init 0x823bc3a0, region slot 0x823bc508, move step 0x823bc620, Update 0x823bc700, Draw 0x823bc838,
# message handler 0x823bcc80, shapes 0x823bce28, carry 0x823bccf0, finish-notify 0x823a5d10), docs/gimmicks/shutterH.md. Exe 0.0.2.4, CONFIRMED.
# set.dat: p0 = slide in px (open x = x + p0), p1 (f32) = travel time s (<= 0 -> 0.05). Child of a lever `switch` (00_02): 0x20a byte != direction -> request; idle -> request:
# 0x20b to the parent (the lever locks), direction flips, state 2: linear slide, riders get 0x205 (dx, 0); at the end 0x20c to the parent, again in state 3 (twice, as shutterV).
# Collision: solid slab (X + 21, Y) .. (X + 381, Y + 25) (room object kind 3); two end hurt boxes (X + 2, Y + 1) .. (X + 20, Y + 29) and (X + 382, Y + 1) .. (X + 400, Y + 29),
# neutral flags 0x30081, power 10 = 10 % max HP, re-hit 0.5 s. Not breakable (rule 9). Draw: shutter1 u 14..418 v 15..48 at x - 2 .. x + 402, y - 1 .. y + 32, layer 2 depth 20393.216.
# Without a parent (00_04, Survival) nothing sends 0x20a and it never moves. No sounds / effects.
class_name GimmickShutterH extends StageMover
signal started      # 0x20b to the parent lever
signal finished     # 0x20c to the parent lever
const TEX := "res://assets/gimmicks/shutter/shutter1.png"
const POWER := 10.0
const FLAGS := 0x30081
const REHIT := 0.5

var x_closed := 0.0      # +0xf8
var x_open := 0.0        # +0xfc
var dur := 0.05          # +0x100
var dir := false         # +0xf4
var requested := false   # +0x104
var state := 0           # +0xe4
var t := 0.0             # +0xe8
var cur_x := 0.0
var y0 := 0.0
var spr: Sprite2D = null
var ends: Array = []     # two EndBox hurt regions (bones)
var riders: Array = []

class EndBox extends RefCounted:   # a neutral hurt region registered every update (0x823c4c40)
	var owner_: GimmickShutterH
	var left := true
	var rehit_t := 0.0
	var atk := GimmickShutterH.POWER
	var flags := GimmickShutterH.FLAGS
	var player_rehit := 0.5   # 0x823bc5dc
	var harmful := true
	var dead := false
	var knock_strong := true
	var region_room := 0   # registered in room 0: every query sees it
	var position: Vector2:   # the box's centre: the point the player is knocked away from
		get: return box().get_center()
	func box() -> Rect2:
		var x := owner_.cur_x + (2.0 if left else 382.0)
		return Rect2(x, owner_.y0 + 1.0, 18.0, 28.0)
	func hit_rects() -> Array:
		return []
	func hits_rect(r: Rect2) -> bool:
		return rehit_t <= 0.0 and box().intersects(r)
	func on_player_hit() -> void:
		rehit_t = GimmickShutterH.REHIT

static func add_to(so: Node, o: Dictionary) -> GimmickShutterH:
	var s := GimmickShutterH.new()
	var p: Array = o.params
	s.x_closed = float(int(o.x))
	s.cur_x = s.x_closed
	s.y0 = float(int(o.y))
	s.x_open = s.x_closed + float(GimmickRock.s32(p[0]) if p.size() > 0 else 0)
	var d := GimmickPendulum._f32(p[1]) if p.size() > 1 else 0.0
	s.dur = d if d > 0.0 else 0.05
	s.position = Vector2(s.cur_x, s.y0)
	s.solid = true
	s.z_index = DrawOrder.layer_depth(2, 20393.216)
	for k in 2:
		var e := EndBox.new()
		e.owner_ = s
		e.left = k == 0
		s.ends.append(e)
		if "bones" in so:
			so.bones.append(e)
	s.build()
	so.add_child(s)
	if so.hit:
		so.hit.movers.append(s)
	so.movers.append(s)
	return s

func build() -> void:
	if not ResourceLoader.exists(TEX):
		return
	spr = Sprite2D.new()
	spr.centered = false
	spr.texture = load(TEX)
	spr.region_enabled = true
	spr.region_rect = Rect2(14, 15, 404, 33)
	spr.position = Vector2(-2, -1)
	add_child(spr)

func rect() -> Rect2:   # solid slab (X + 21, Y) .. (X + 381, Y + 25)
	return Rect2(cur_x + 21.0, y0, 360.0, 25.0)

func message(on = null) -> void:   # 0x20a(byte): byte != direction -> request (0x209 goes to the base handler)
	if on == null:
		return
	if bool(on) != dir:
		requested = true

func update(dt: float, players: Array) -> void:   # called by StageObjects each frame
	riders = players.filter(_riding)
	var before := cur_x
	step(dt)
	var dx := cur_x - before
	if absf(dx) > 1e-5:   # carry 0x823bccf0: 0x205 (dx, 0) to the riders
		for p in riders:
			StageMover.carry_x(p, dx)
			p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))

func step(dt: float) -> void:   # Update 0x823bc700 + move step 0x823bc620
	for e in ends:
		e.rehit_t = maxf(e.rehit_t - dt, 0.0)
	match state:
		0:
			state = 1
		1:
			if requested:
				started.emit()   # 0x20b
				requested = false
				dir = not dir
				t = 0.0
				state = 2
		2:
			t += dt
			var f := minf(t / dur, 1.0)
			if f >= 1.0:
				finished.emit()   # 0x20c
				t = 0.0
				state = 3
			cur_x = x_closed + (x_open - x_closed) * (f if dir else 1.0 - f)
		3:
			finished.emit()   # 0x20c again
			state = 1
	position.x = cur_x
