## Luminatio (glyphset DLC row 2, 2068; docs/attacks/glyph/luminatio.md "Routines table", DLL dllshotGlyphLuminatio). One cast makes TWO lights (index 0 / 1) at the cast point
## + (32 f, -8): each grows 0.2 s (disc 0 -> 32 px), then the two spiral out from the shared centre on opposite sides (start angle -pi / 0) to a 48 px radius, circle once more,
## fly off outward (500 px/s^2 while the turn slows) and burst after the angle passes 5 pi / 2. They hit only while anim 1 shows (states 2..4, frame box 14 x 14), ignore tiles,
## guards, enemies and breakable shots (every hit slot is a stub) and have no life timer. LU-1 / LU-2 / LU-3. LU-4: the disc (16-segment fan, centre 0x888800FF, rim 0x88880000) is additive.
class_name ShanoaLuminatio extends ShanoaDlcShot

const START := Vector2(32.0, -8.0)    # 0x84e81d10 / 0x84e81d48
const GROW := 0.2                     # 0x84e81d14
const DISC := 32.0                    # disc radius (grow x 32, burst x 32)
const ORBIT_R := 48.0                 # 0x84e81d08
const SPIN := 3.0 * PI / 2.0          # 0x84eb1514
const FLY_ACCEL := 500.0              # 0x84e81d0c
const TURN_SLOW := PI                 # 0x84eb115c
const END_ANGLE := 5.0 * PI / 2.0     # 0x84eb1518
const BURST_FADE := 0.3               # 0x84e81d18 (3.333 per s)
const SEGMENTS := 16
const CENTRE_COLOR := Color(0x88 / 255.0, 0x88 / 255.0, 0.0, 1.0)   # 0x888800FF
const RIM_COLOR := Color(0x88 / 255.0, 0x88 / 255.0, 0.0, 0.0)      # 0x88880000
const BOX := Rect2(-7.0, -7.0, 14.0, 14.0)

const NET_SKIP := ["sf", "mat", "part", "disc"]   # online replica (NetVisuals): not read by the disc's _draw

var part: AnimatedSprite2D
var centre := Vector2.ZERO
var a0 := 0.0
var a := 0.0                          # orbit angle +0x344
var radius := 0.0                     # orbit radius R +0x33c
var rspeed := 0.0                     # radial speed +0x340
var disc_r := 0.0                     # +0x350
var disc: Node2D
var _se_started := false

func start_offset() -> Vector2:
	return START

func _ready() -> void:
	if has_meta(NetVisuals.REPLICA):   # the disc comes with the owner's state, the sprite as a mirror sprite
		return
	a0 = -PI if index == 0 else 0.0
	centre = position
	disc = _Disc.new()
	disc.z_index = -1
	var m := CanvasItemMaterial.new()   # LU-4 (pass 3): mesh record blend 1 -> packet 0x82931b60 = additive (src a + dst); alpha test kept, no Z
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	disc.material = m
	add_child(disc)
	part = new_part(0, false, dir < 0)   # anim 0 (grow); flip 2 when f <= 0 (i.e. facing left)

class _Disc extends Node2D:
	var r := 0.0
	func _draw() -> void:
		if r <= 0.0:
			return
		for i in ShanoaLuminatio.SEGMENTS:   # a fan of 16 segments around the centre
			var a1 := TAU * float(i) / float(ShanoaLuminatio.SEGMENTS)
			var a2 := TAU * float(i + 1) / float(ShanoaLuminatio.SEGMENTS)
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(cos(a1), sin(a1)) * r, Vector2(cos(a2), sin(a2)) * r]),
				PackedColorArray([ShanoaLuminatio.CENTRE_COLOR, ShanoaLuminatio.RIM_COLOR, ShanoaLuminatio.RIM_COLOR]))

func hit_rects() -> Array:
	if dead or not hit_on or state < 2 or state > 4:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	match state:
		0:
			Player.attack_se(self, 7, position)
			centre = position
			state = 1
			t = 0.0
		1:
			t += dt
			disc_r = clampf(5.0 * t, 0.0, 1.0) * DISC
			if not part.is_playing():
				disc_r = DISC
				set_anim(part, 1, true)
				state = 2
				Player.attack_se(self, 0xac, position)
		2:
			a += SPIN * dt
			radius = clampf(a / PI, 0.0, 1.0) * ORBIT_R
			if a >= PI:
				radius = ORBIT_R
				state = 3
				Player.attack_se(self, 0xac, position)
		3:
			a += SPIN * dt
			if a > TAU:
				state = 4
				t = 0.0
		4:
			t += dt
			rspeed += FLY_ACCEL * dt
			radius += rspeed * dt
			a += (SPIN - TURN_SLOW * t) * dt
			if a > END_ANGLE:
				set_anim(part, 3, false)
				state = 5
				t = 0.0
		5:
			t += dt
			rspeed += FLY_ACCEL * dt
			radius += rspeed * dt
			a += (SPIN - TURN_SLOW * t) * dt
			disc_r = (1.0 - clampf(t / BURST_FADE, 0.0, 1.0)) * DISC
			if not part.is_playing():
				disc_r = 0.0
				state = 6
		6:
			_end()
			return
	var prev := position
	position = centre + Vector2(float(dir) * radius * cos(a + a0), radius * sin(a + a0))
	vel = (position - prev) / maxf(dt, 0.0001)
	(disc as _Disc).r = disc_r
	disc.queue_redraw()
