# clockHand (vtable 0x821e8070, create 0x823be140, Init 0x823be368, Load 0x823be3f0, region slot 0x823bf0b8, Update 0x823bf1d0, Draw 0x823bf230), docs/gimmicks/clockHand.md.
# Exe 0.0.2.4, CONFIRMED unless tagged. Two clock faces of 00_07; the hands are posed ONCE at stage load from the console's real time (minute m, hour h % 12): minute angle
# 2 pi m / 60, hour angle 2 pi (h / 12 + m / 600), clockwise from up. Minute in 10..20 or 40..50 -> the minute hand is a one-way platform strip (a rectangle +-2 px across the hand axis, pivot to 96 px out);
# hour in 2..3 or 8..9 -> the hour hand is one (56 px). Fixed for the visit. A platform hand is drawn dark (u 32..64 hour / 0..32 minute), a plain one rusty (u 96..128 / 64..96).
# Draw: two 32 x 128 quads (x -16..16, 32 px behind to 96 px ahead of the pivot), layer 2 depth 20000. No hurt, not breakable (rule 9), no sounds, no sync (per-console clock).
# Platform quad corners read 2026-11-16 (no 4 px push down). OPEN: the title's clock
# struct [0x8291d9c8]+0x70 (used instead of the system time when its flag is set) is not read: the local system time is used.
class_name GimmickClockHand extends StageMover
const DIR := "res://assets/gimmicks/clockhand00"
const MINUTE_LEN := 96.0
const HOUR_LEN := 56.0
const WIDTH := 2.0   # +-2 px across the hand axis (0x821f8d40 / 0x821f8940): the platform is a 4 px wide rectangle on the drawn hand axis
static var time_override := {}   # tests: {"hour": int, "minute": int}

var minute := 0                  # +0xf8
var hour := 0                    # +0xf4 (h % 12)
var a_min := 0.0
var a_hour := 0.0
var min_platform := false        # +0xe8 bit 2
var hour_platform := false       # +0xe8 bit 1
var harmful := false
var dead := false

static func now() -> Dictionary:
	if not time_override.is_empty():
		return time_override
	var t := Time.get_datetime_dict_from_system()   # local time (0x82656638 SYSTEMTIME)
	return {"hour": int(t.hour), "minute": int(t.minute)}

static func add_to(so: Node, o: Dictionary) -> GimmickClockHand:
	var c := GimmickClockHand.new()
	c.position = Vector2(int(o.x), int(o.y))
	var t := now()
	c.set_time(int(t.hour), int(t.minute))
	c.z_index = DrawOrder.layer_depth(2, 20000.0)
	c.solid = false
	c.build()
	so.add_child(c)
	if c.min_platform or c.hour_platform:
		if so.hit:
			so.hit.movers.append(c)
		so.movers.append(c)
	return c

func set_time(h: int, m: int) -> void:   # Load 0x823be3f0
	minute = m % 60
	hour = h % 12
	a_min = fposmod(TAU * float(minute) / 60.0, TAU)
	a_hour = fposmod(TAU * (float(hour) / 12.0 + float(minute) * 0.0016667), TAU)
	var min_r := minute >= 10 and minute <= 20
	var min_l := minute >= 40 and minute <= 50
	min_platform = min_r or min_l
	hour_platform = (hour >= 2 and hour <= 3 and not min_r) or (hour >= 8 and hour <= 9 and not min_l)   # 0x823bea88..0x823beaf4: never beside the minute platform on the same side

func build() -> void:
	if not ResourceLoader.exists(DIR + "/clockhand00.png"):
		return
	var tex: Texture2D = load(DIR + "/clockhand00.png")
	for k in 2:   # quad 0 = hour hand, quad 1 = minute hand
		var plat: bool = hour_platform if k == 0 else min_platform
		var u := (32.0 if plat else 96.0) if k == 0 else (0.0 if plat else 64.0)
		var s := Sprite2D.new()
		s.centered = false
		s.texture = tex
		s.region_enabled = true
		s.region_rect = Rect2(u, 0, 32, 128)
		s.position = Vector2(-16, -96)   # 96 px ahead of the pivot (top of the picture), 32 px behind
		var holder := Node2D.new()
		holder.rotation = a_hour if k == 0 else a_min
		holder.add_child(s)
		add_child(holder)

func quad(is_hour: bool) -> PackedVector2Array:   # the platform quad (world, y down; read 2026-11-16, "Platform quad corners"): local (x across, y along) P1 (-2, -L), P2 (-2, 0), P3 (2, 0), P4 (2, -L)
	var a := a_hour if is_hour else a_min
	var l := HOUR_LEN if is_hour else MINUTE_LEN
	var out := PackedVector2Array()
	for lp in [Vector2(-WIDTH, -l), Vector2(-WIDTH, 0.0), Vector2(WIDTH, 0.0), Vector2(WIDTH, -l)]:
		out.append(position + Vector2(lp.x * cos(a) - lp.y * sin(a), lp.x * sin(a) + lp.y * cos(a)))   # y-down rotation of the positive angle
	return out

func _top_y(q: PackedVector2Array, px: float) -> float:   # the highest point of the quad on the column px (NAN outside)
	var best := NAN
	for i in 4:
		var p: Vector2 = q[i]
		var r: Vector2 = q[(i + 1) % 4]
		if absf(r.x - p.x) < 1e-6:
			if absf(px - p.x) < 1e-6:
				best = minf(best, minf(p.y, r.y)) if not is_nan(best) else minf(p.y, r.y)
			continue
		if px < minf(p.x, r.x) or px > maxf(p.x, r.x):
			continue
		var y := p.y + (px - p.x) * (r.y - p.y) / (r.x - p.x)
		best = minf(best, y) if not is_nan(best) else y
	return best

func oneway_y(px: int) -> int:   # StageHit.oneway_floor asks for the top row of the quad on the column
	var best := -1
	for k in 2:
		var is_hour := k == 0
		if (is_hour and hour_platform) or (not is_hour and min_platform):
			var y := _top_y(quad(is_hour), float(px))
			if not is_nan(y):
				var row := int(floor(y))
				best = row if best == -1 else mini(best, row)
	return best

func rect() -> Rect2:   # AABB of the platform quads
	var r := Rect2(position, Vector2.ZERO)
	for k in 2:
		var is_hour := k == 0
		if (is_hour and hour_platform) or (not is_hour and min_platform):
			for pt in quad(is_hour):
				r = r.expand(pt)
	return r

func active() -> bool:
	return min_platform or hour_platform

func update(_dt: float, _players: Array) -> void:   # posed once at load: nothing moves
	pass
