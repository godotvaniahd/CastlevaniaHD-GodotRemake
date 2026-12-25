# elevator (set.dat class 44, ctor 0x823b1598, vtable 0x821e7a90), docs/gimmicks/elevator.md. Child of a `switch` (gimmick_lever.gd).
# Shaft from table 0x821d51b8 by p0 (set.dat x/y unused): type 0 x 2616, y 224..1744, start at the top; type 1 x 3256, y 1200..1728,
# start at the bottom; 480 px/s, during the first 2 s scaled by (1 - cos(t*pi/4)) (move 0x823b1de0); riders carried (0x823b3010).
# Car floor (x-40, y, 80 x 32) + roof (x-40, y-128, 80 x 32): two solid kind-3 boxes (colliders 0x823b1918; the exe registers them in
# room 0, Godot movers are global). Doors + state timeline below (CONFIRMED, 0x823b1918 / 0x823b2098). Sounds 0x1a0 / 0xee / 0x109 / 0x175 / 0x174,
# ornament offset +0x100, lever lock 0x20b / 0x20c (signals started / finished), rail sparks (0x823b30c0), rope scroll, controller rumble.
# The ornament anim id of states 2 / 3 is anim 1 "ele end" (CONFIRMED 2026-11-16).
class_name GimmickElevator extends StageMover
const ROWS := [[false, 2616, 224, 1744, 480.0, true], [true, 3256, 1200, 1728, 480.0, false]]   # [start flag, x, top, bottom, speed, arm byte +0x14] (table 0x821d51b8)
# Rail spark segment lists (rows +0x1c / +0x20): [y0, y1) pairs per type, side 0 = left rail, 1 = right (0x823b30c0)
const SPARK_SEGS := [[[[224, 1024], [1600, 1760]], [[224, 288], [1600, 1648]]], [[[1200, 1328], [1536, 1632], [1728, 1776]], [[1200, 1328], [1536, 1632], [1728, 1776]]]]
const Rumble := preload("res://input/rumble.gd")
# Rumble table 0x821d5218: per event, [motor, shape, amplitude, duration]. 0 = a 0.2 s tick, 1 = a tick with sparks, 2 = arrival.
const RUMBLE := [[[Rumble.RIGHT, Rumble.CONSTANT, 0.2, 0.2]],
	[[Rumble.LEFT, Rumble.TRIANGLE, 0.2, 0.2], [Rumble.RIGHT, Rumble.CONSTANT, 0.2, 0.2]],
	[[Rumble.LEFT, Rumble.TRIANGLE, 1.0, 0.5], [Rumble.RIGHT, Rumble.HALF_SINE, 0.5, 0.5]]]
const SE_DOOR := 0x1a0
const SE_SHUT := 0xee
const SE_MOVE := 0x109
const SE_STOP := 0x175
const SE_BELL := 0x174
const ORN_REST := 48.0          # +0x100 at rest (doors open)
const ANIM_END := [[5, 4.0 / 60.0], [4, 30.0 / 60.0]]   # default of anim 1 "ele end" of p_hd_elev0.opd (frame, seconds); build() reads the real steps. Anim id +0x104 = 1 CONFIRMED 2026-11-16 (0x823b2258 writes 1 at the end of state 2, 0x823b2300 writes 0 when state 3 ends); state 3 waits for the anim end (+0x109)
const ORN_ANIM := 1
var anim_end: Array = ANIM_END.duplicate()
var orn_anim := 0                # +0x104: the ornament anim id played by the draw (1 from the end of state 2 until the anim ends, else 0 = the still frame)
signal started                  # 0x20b to the sender (lever lock)
signal finished                 # 0x20c to the sender (unlock)
const DIR := "res://assets/gimmicks/elev0"
const CAR_H := 96.0
const BOX_H := 32.0             # 0x821bf808: car floor / roof thickness
var x := 0.0
var top := 0.0
var bottom := 0.0
var speed := 480.0
var going_up := false           # +0xf8: 1 = next move up
var riding := false
var rope_flag := false          # table row byte +0x14 (arm drawn at the shaft top)
var typ := 0
var orn := ORN_REST             # +0x100 ornament offset (px above the car)
var rope_v := 0.0               # +0x14c rope v offset (wrapped 0..1)
var anim_t := 0.0
var tick_t := 0.0               # +0xf0 0.2 s tick
var loop_h = null               # the last motor SE +0x168
var sparks := 0                 # strips emitted (tests)
var spark_sides: Array = []     # rails that emitted at the last tick (tests)
var rng := RandomNumberGenerator.new()
var t := 0.0
var roof := Roof.new()
var state := 1                  # +0xe8
var want_bottom := false        # +0xfc
var doors: Array = []           # Door, up to 4 (+0x114 + end*0x18 + i*0xc: enable byte, closed frac, collider)
const DOOR_FLAGS := [[1, 1, 0, 1], [0, 1, 1, 0]]   # table row +0x15: [top-left, top-right, bottom-left, bottom-right]

# Door box (colliders 0x823b1918): x = shaft x -/+ 48, 16 wide (x-8..x+8); y = end y - 96 .. end y - 96 + frac * 96 (solid type 3,
# enabled while the height is > 0). frac 1 = closed. Init (0x823b1740): doors at the car's end 0 (open), the far end 1 (closed).
class Door:
	var x := 0.0
	var y0 := 0.0
	var end := 0
	var frac := 1.0
	var spr: Sprite2D
	func rect() -> Rect2: return Rect2(x - 8, y0, 16, int(y0 + frac * CAR_H) - y0)
	func solid_kind() -> bool: return true
	func active() -> bool: return int(y0 + frac * CAR_H) > int(y0)

class Roof:
	var car: GimmickElevator
	func rect() -> Rect2: return Rect2(car.position.x - 40, car.position.y - 128, 80, BOX_H)
	func solid_kind() -> bool: return true
	func active() -> bool: return car.active()

static func add_to(so: Node, o: Dictionary) -> GimmickElevator:
	var e := GimmickElevator.new()
	var p: Array = o.params
	var typ := int(p[0]) if p.size() > 0 else 0
	if typ >= 2 or typ < 0:
		typ = 0                     # Init 0x823b1740: p0 < 2 keeps it, any other value becomes 0
	e.typ = typ
	var r: Array = ROWS[typ]
	e.x = r[1]; e.top = r[2]; e.bottom = r[3]; e.speed = r[4]
	e.rope_flag = r[5]              # arm byte +0x14 (type 0 only)
	e.going_up = r[0]               # start flag 1 = starts at the bottom, next move goes up
	e.position = Vector2(e.x, e.bottom if r[0] else e.top)
	e.w = 80.0; e.h = BOX_H; e.solid = true
	e.roof.car = e
	e.want_bottom = r[0]
	var fl: Array = DOOR_FLAGS[typ]
	for end in 2:
		for i in 2:
			if fl[end * 2 + i]:
				var d := Door.new()
				d.end = end
				d.x = e.x + (-48.0 if i == 0 else 48.0)
				d.y0 = (e.top if end == 0 else e.bottom) - CAR_H
				d.frac = 0.0 if end == (1 if r[0] else 0) else 1.0
				e.doors.append(d)
	so.add_child(e)
	if so.hit:
		so.hit.movers.append(e)
		so.hit.movers.append(e.roof)
		for d in e.doors:
			so.hit.movers.append(d)
	so.movers.append(e)
	e.build()
	return e

# Draw 0x823b2808 (obj order of the 8 elev0 objects, frames of object.json), all in layer 3 with the depths of the runtime table [0x82923b48] (Load step
# 0x823b2f50, DrawOrder.layer_depth): rails (frame 2) 5000, cage front (frame 3) 20000, ornament 20196.608 (frame 4 / anim "ele end", at (x, y - orn)), arm (frame 1,
# at (x, top - 0x70), only when row byte +0x14 != 0 = type 0) 20131.072, doors (frame 0, 16x96, x -/+ 0x30, end y - 0x60) 20065.536 except the bottom-right door 0;
# rope (hd_elev0_rope.png, 4 px wide, wrap) from top - 0xa0 to car y - 136, v scrolls +0x14c += |step| / speed. Same-z sprites draw in child order = depth order.
# Rope depth [0x82923b34] = 5065.536 (read 2026-11-16, layer 3): in front of the rails 5000, behind enemies 10000 and players 15000+.
var rope: Sprite2D
var arm: Sprite2D
var orn_spr: Sprite2D
var ends: Array = []
var _d = null
var _rope_h := 1.0

func _sprite(f: Dictionary, mat: ShaderMaterial, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.texture = load(DIR + "/" + f.png)
	s.material = mat
	s.position = Vector2(f.ox, f.oy)
	s.z_index = z
	s.z_as_relative = false   # absolute layer-3 z (StageObjects gives a z 0 gimmick GIMMICK = -30)
	return s

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	_d = d
	if d.anims.size() > ORN_ANIM and d.anims[ORN_ANIM].steps.size() > 0:   # anim 1 "ele end": step lengths in ticks / tick rate
		anim_end = []
		for st in d.anims[ORN_ANIM].steps:
			anim_end.append([int(st.frame), float(st.dur) / float(d.tickRate)])
	var mat := OpdLoader.make_material(DIR)
	var z_rails := DrawOrder.layer_depth(3, 5000.0)
	var z_hi := DrawOrder.layer_depth(3, 20000.0)       # cage 20000, doors 20065.536, arm 20131.072, ornament 20196.608: one z, child order = depth order
	add_child(_sprite(d.frames[2], mat, z_rails))
	if FileAccess.file_exists(DIR + "/hd_elev0_rope.png"):
		rope = Sprite2D.new()
		rope.centered = false
		var img: Image = (load(DIR + "/hd_elev0_rope.png") as Texture2D).get_image()   # the bake has alpha 0 everywhere (DXT colour only): opaque
		img.convert(Image.FORMAT_RGBA8)
		for yy in img.get_height():
			for xx in img.get_width():
				var c := img.get_pixel(xx, yy); c.a = 1.0; img.set_pixel(xx, yy, c)
		rope.texture = ImageTexture.create_from_image(img)
		_rope_h = float(img.get_height())
		rope.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		rope.region_enabled = true
		rope.z_index = DrawOrder.layer_depth(3, 5065.536)   # child order keeps it above the rails (same z band)
		rope.z_as_relative = false
		add_child(rope)
	add_child(_sprite(d.frames[3], mat, z_hi))
	for dr in doors:
		var s := _sprite(d.frames[0], mat, DrawOrder.layer_depth(3, 0.0) if (dr.end == 1 and dr.x > x) else z_hi)   # instance 7 (bottom-right) depth 0
		dr.spr = s
		add_child(s)
	if rope_flag:
		arm = _sprite(d.frames[1], mat, z_hi)
		add_child(arm)
	orn_spr = _sprite(d.frames[4], mat, z_hi)
	add_child(orn_spr)
	_sync()

func _orn_frame() -> int:
	if state != 3:
		return 4
	var a := anim_t
	for st in anim_end:
		if a < st[1]:
			return st[0]
		a -= st[1]
	return 4

func _sync() -> void:
	if arm:
		arm.position = Vector2(-64, top - 0x70 - 78 - position.y)
	if rope:
		var y0 := top - 0xa0 - position.y
		var y1 := -136.0   # car y - 136 (0x821c209c)
		rope.region_rect = Rect2(0, rope_v * _rope_h, 4, maxf(y1 - y0, 0.0))
		rope.position = Vector2(-2, y0)
	if orn_spr and _d:
		var f = _d.frames[_orn_frame()]
		orn_spr.texture = load(DIR + "/" + f.png)
		orn_spr.position = Vector2(f.ox, f.oy - orn)
	for dr in doors:
		if dr.spr:
			var h := int(dr.y0 + dr.frac * CAR_H) - int(dr.y0)
			dr.spr.visible = h > 0
			dr.spr.region_enabled = true
			dr.spr.region_rect = Rect2(0, CAR_H - h, 16, h)   # lower h px of the door picture, top edge fixed (0x823b2808, fix 11)
			dr.spr.position = Vector2(dr.x - 8 - position.x, dr.y0 - position.y)

var sender_set := false         # +0x148 != 0: a 0x20a arrived (0x20b / 0x20c go to the lever)

func message(on = null) -> void:   # 0x20a from the switch (0x823b2f20): +0xfc = byte != 0 (requested end, 1 = bottom)
	want_bottom = (not at_bottom()) if on == null else bool(on)
	sender_set = true

func at_bottom() -> bool: return going_up   # +0xf8 = end the car is at (1 = bottom); the next move leaves it

## In the moving cage (+0x144, 0x823b1918 -> 0x82372980): the body centre inside (x - 40, y - 96)..(x + 40, y), edges inclusive, on the floor or in the air.
func in_cage(p) -> bool:
	if not p.has_method("body_rect"):
		return false
	var c: Vector2 = p.body_rect().get_center()
	return c.x >= x - 40.0 and c.x <= x + 40.0 and c.y >= position.y - CAR_H and c.y <= position.y

func update(dt: float, players: Array) -> void:   # 0x823b1de0 -> 0x823b3010: 0x205 (0, dy) to him, so a jump in the cage is the same as on the ground
	var before := position.y
	var air := players.filter(func(p): return "fx" in p and not p.dead and not p.on_ground and state == 4 and in_cage(p))
	super.update(dt, players)
	var dy := position.y - before
	if dy == 0.0:
		return
	for p in air:
		p.fy += dy
		p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))

func _end_y() -> float:   # the end the car sits at (state 1, 2) / has left
	return bottom if at_bottom() else top

func _tri(f: float) -> float: return f if f <= 0.5 else 1.0 - f

# Update 0x823b2098 (state +0xe8, timer +0xec): 1 idle until +0xfc != +0xf8 -> 0x20b, SE 0x1a0, 2; 2 doors at the car's end close
# (frac = t / 0.5, ornament (1 - frac) x 48) -> SE 0xee, 3; 3 waits for the ornament anim, orn 0 -> 4 move (0.2 s ticks: motor SE 0x109 again, rail sparks; rope scroll);
# 4 arrival -> stop the motor SE, SE 0x175, 5; 5 0.75 s settle (4 px bump) -> SE 0x1a0 + 0x174, 6; 6 doors at the new end open (frac = 1 - t / 0.5), ornament rises
# to 48 over 0.25 s + the bump -> 7; 7 flip +0xf8, 0x20c to the sender, 1.
func step(dt: float) -> void:
	var sgn := -1.0 if going_up else 1.0   # +0xf8 not flipped until state 7: the ride direction (a downward ride = bump negative)
	match state:
		1:
			if want_bottom != at_bottom():
				state = 2; t = 0.0; riding = true
				if sender_set:
					started.emit()   # 0x20b to the sender
				SePlayer.play(SE_DOOR, Vector2(x, _end_y()))
		2:
			t += dt
			var fr := minf(t / 0.5, 1.0)
			_set_doors(1 if at_bottom() else 0, fr)
			orn = (1.0 - fr) * ORN_REST
			if t / 0.5 >= 1.0:
				state = 3; t = 0.0; anim_t = 0.0
				orn_anim = ORN_ANIM   # +0x104 = 1 (0x823b2258)
				SePlayer.play(SE_SHUT, Vector2(x, _end_y()))
		3:
			anim_t += dt   # +0x109: the ornament anim (id 1, "ele end") ended
			orn = 0.0
			var total := 0.0
			for st in anim_end:
				total += st[1]
			if anim_t >= total:
				orn_anim = 0   # +0x104 = 0 when state 3 ends (0x823b2300)
				state = 4; t = 0.0; tick_t = 0.0
		4:
			var k := 1.0
			if t < 2.0:
				k = 1.0 - cos(t * PI / 4.0)
			t += dt
			var dy := speed * dt * k * sgn
			var end_y := top if going_up else bottom
			position.y = maxf(position.y + dy, end_y) if going_up else minf(position.y + dy, end_y)
			rope_v = fposmod(rope_v + absf(dy) / speed * sgn, 1.0)
			var event := _tick(dy, dt)
			if position.y == end_y:   # arrived (+0x160)
				state = 5; t = 0.0
				SePlayer.stop(loop_h)
				loop_h = null
				SePlayer.play(SE_STOP, Vector2(x, position.y))
				event = 2
			elif event >= 0:   # every 0.2 s tick starts the motor cue again (0x823b2540: no loop point, instance limit 1, so it replaces the one before)
				loop_h = SePlayer.play_loop(SE_MOVE, Vector2(x, int(position.y)))
			_rumble(event)
		5:
			t += dt
			var f := 4.0 * t
			orn = 0.0
			if f < 1.0:
				orn = 8.0 * _tri(f) * -sgn   # exe y-up bump: negative after a downward ride (drawn lower)
			if t >= 0.75:
				state = 6; t = 0.0
				SePlayer.play(SE_DOOR, Vector2(x, position.y))
				SePlayer.play(SE_BELL, Vector2(x, position.y))
		6:
			t += dt
			var f := minf(t / 0.5, 1.0)
			_set_doors(0 if at_bottom() else 1, 1.0 - f)   # destination end (+0xf8 not flipped yet)
			var r := t / 0.25
			if r <= 1.0:
				orn = ORN_REST * r
			else:
				var b := 4.0 * (t - 0.25)
				orn = ORN_REST + (8.0 * _tri(b) * -sgn if b < 1.0 else 0.0)
			if f >= 1.0:
				orn = ORN_REST
				state = 7
		7:
			going_up = not going_up
			riding = false
			state = 1; t = 0.0
			if sender_set:
				finished.emit()   # 0x20c to the sender
				sender_set = false
	_sync()

# The 0.2 s tick of state 4 (+0xf0): sparks above 200 px/s. Returns this frame's rumble event (-1 none, 0 tick, 1 tick with sparks).
func _tick(dy: float, dt: float) -> int:
	tick_t += dt
	if tick_t < 0.2:
		return -1
	tick_t -= 0.2
	if absf(dy) <= 200.0 * dt:
		return 0
	_sparks()
	return 0 if spark_sides.is_empty() else 1

# Rail sparks (0x823b30c0): at each 0.2 s tick of state 4 above 200 px/s, a burst per rail whose segment list holds the leading edge
# (car y going down, car y - 96 going up): 2 strips (BuerSpark-style emission: 2 strips, one burst) of RibbonSpark at (rail x, edge y + 10 / - 10).
func rails_for(edge_y: float) -> Array:
	var out := []
	for side in 2:
		for seg in SPARK_SEGS[typ][side]:
			if edge_y >= seg[0] and edge_y < seg[1]:
				out.append(side)
				break
	return out

func _sparks() -> void:
	var edge: float = position.y - (CAR_H if going_up else 0.0)
	spark_sides = rails_for(edge)
	var par := get_parent()
	if par == null:
		return
	for side in spark_sides:
		var sign_x := -1.0 if side == 0 else 1.0
		var at := Vector2(x + sign_x * 40.0, edge + (-10.0 if going_up else 10.0))
		var dir := Vector2(-sign_x, 2.0 if going_up else -3.0).normalized()   # fix 12 (batch 5 read): +1 left rail / -1 right, -3 down / +2 up: inward, against the motion
		for i in 2:
			var sp: RibbonSpark = RibbonSpark.spawn_strip(par, at, dir, 0.3490659, 500.0, 50.0, 0.1, 0.05, rng,
				null, DrawOrder.layer_depth(5, 65535.0))
			sp.acceleration = RibbonSpark.ACCEL if going_up else Vector2.ZERO
			sparks += 1

# End of Update: only while the local player's body centre is inside (x - 40, y - 96)..(x + 40, y) of the moving car (+0x144, 0x82372980).
func _rumble(event: int) -> void:
	if event < 0:
		return
	var p: Player = Rumble.local_player_of(self) as Player
	if p == null:
		return
	if not in_cage(p):
		return
	for r in RUMBLE[event]:
		Rumble.push(r[2], r[3], r[0], r[1])

func _set_doors(end: int, f: float) -> void:
	for d in doors:
		if d.end == end:
			d.frac = f

func _exit_tree() -> void:
	SePlayer.stop(loop_h)
	loop_h = null
