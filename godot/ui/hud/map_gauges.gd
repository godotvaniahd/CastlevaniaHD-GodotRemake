# Small HP / MP bars over every player while the camera stands in Full Screen (exe update 0x825b0d38, draw 0x825b1540, picture 0x825b12e8, bar 0x825b1af0;
# docs/HUD.md "Full Screen"). Solo too. World px on layer 5 (FRONT), so the gauges shrink with the map; the local player's gauge is drawn last. P = the body rect's
# centre x and top (0x824488d8): the frame at P + (-96, -90), the pointer at P + (-9, -35 + 3 sin 4t). The clock t advances once per present player per update.
class_name MapGauges extends Node2D
const DIR := "res://assets/ui/menu/"
const FRAME_AT := Vector2(-96, -90)      # 0x821f9270 / 0x821f96e0
const ARROW_AT := Vector2(-9, -35)       # 0x821f97d0 / 0x821f97c0
const HP_AT := Vector2(10, 10)           # 0x821f89d0
const MP_AT := Vector2(10, 26)           # 0x821f9050
const BAR := Vector2(173.5, 12.0)
const PIC_SCALE := 2.0
const BOB := 3.0                         # 0x821be748
const BOB_RATE := 4.0                    # 0x821c070c
const HOLD := 0.2                        # 0x82103d38
const LAG_RATE := 2.0                    # 0x821d8f38: x max per second
const HP_TOP := Color8(0xff, 0x00, 0x00)
const HP_BOT := Color8(0x82, 0x00, 0x1f)
const HP_LAG := Color8(0xff, 0xff, 0xff)
const MP_TOP := Color8(0x00, 0xf7, 0x04)
const MP_BOT := Color8(0x00, 0x5f, 0x4d)
const MP_LAG := Color8(0xf8, 0xff, 0x49)
var players: Array = []                  # the local player first
var lag: Array = []                      # per player [hp lag, mp lag, hp hold, mp hold]
var clock := 0.0
var _frame: Texture2D
var _arrow: Texture2D

static func create(p: Array) -> MapGauges:
	var m := MapGauges.new()
	m.players = p
	for q in p:
		m.lag.append([q.max_hp, q.max_mp, 0.0, 0.0])
	m.z_index = DrawOrder.EFFECT + 1
	m._frame = load(DIR + "membergauge01.png")
	m._arrow = load(DIR + "membergauge02.png")
	return m

## The map view stands: fit flag set, no zoom running (camera +0x10 and not +0x11). The gauges of the HUD hide in the same moment.
static func shown_in(vp: Viewport) -> bool:
	var c := vp.get_camera_2d() if vp != null else null
	return c is PlayerCamera and c.fit and c.z_rate == 0.0

static func _chase(cur: float, l: float, hold: float, mx: float, dt: float) -> Array:   # [lag value, hold]
	if l <= cur:
		return [cur, HOLD]
	if hold <= 0.0:
		var r := mx * dt * LAG_RATE
		return [l + clampf(cur - l, -r, r), hold]
	return [l, maxf(hold - dt, 0.0)]

func step(dt: float) -> void:
	for i in players.size():
		var p = players[i]
		if not is_instance_valid(p):
			continue
		var g: Array = lag[i]
		var h := _chase(p.hp, g[0], g[2], p.max_hp, dt)
		var m := _chase(p.mp, g[1], g[3], p.max_mp, dt)
		lag[i] = [h[0], m[0], h[1], m[1]]
		clock += dt

func _process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
	visible = shown_in(get_viewport())
	if visible:
		queue_redraw()

static func anchor(p) -> Vector2:
	var r: Rect2 = p.body_rect()
	return Vector2(r.get_center().x, r.position.y) + p.draw_offset

func _bar(at: Vector2, cur: float, l: float, mx: float, top: Color, bot: Color, lagc: Color) -> void:
	var k := 1.0 / mx if mx > 0.0 else 0.0
	draw_rect(Rect2(at, Vector2(BAR.x * clampf(l * k, 0.0, 1.0), BAR.y)), lagc)
	var w := BAR.x * clampf(cur * k, 0.0, 1.0)
	if w > 0.0:
		draw_polygon(PackedVector2Array([at, at + Vector2(w, 0), at + Vector2(w, BAR.y), at + Vector2(0, BAR.y)]), PackedColorArray([top, top, bot, bot]))

func _draw() -> void:
	for i in range(players.size() - 1, -1, -1):   # the local player (index 0) last = in front
		var p = players[i]
		if not is_instance_valid(p):
			continue
		var at := anchor(p)
		var f := at + FRAME_AT
		draw_texture_rect(_frame, Rect2(f, _frame.get_size() * PIC_SCALE), false)
		_bar(f + HP_AT, p.hp, lag[i][0], p.max_hp, HP_TOP, HP_BOT, HP_LAG)
		_bar(f + MP_AT, p.mp, lag[i][1], p.max_mp, MP_TOP, MP_BOT, MP_LAG)
		draw_texture_rect(_arrow, Rect2(at + ARROW_AT + Vector2(0.0, BOB * sin(BOB_RATE * clock)), _arrow.get_size() * PIC_SCALE), false)
