# Dual Crush Holy Cross (union index 0, ctor 0x82523f48, vtable 0x821eecc0; cross child 0x82526520, vtable 0x821eedc0 = PS3 ShotGrandCrossChild; docs/attacks/union/holy-cross.md). Read whole 2026-12-25; all pixels.
# A pillar of light 300 px high stands at a point 60 px below the owner's body centre. It hits nothing: the parent registers no region (its base region walks sprite parts, it has none). The hits come from
# golden crosses (the 3D model data/arc/sp00.arc), one every 0.5 s while the pillar's clock is under 3 s: each starts 90 px to the right, swings 87.5 px to either side of the pillar at 8 rad/s, turning with
# it, and climbs faster and faster (50 px/s + 200 px/s^2); after 230 px, or when the pillar is gone, it fades in 1/3 s. Box 60 x 130 px (-115 .. +15) while its strength is at least 0.2.
# 4 s after the pillar is full (or at the host's release +0x16d) SE 0xbe: the pillar spreads over the whole screen and fades in 1.67 s.
# Values: union row 0 (category 9); hit key +0x9f = 0x20 shared by the crosses = one re-hit list. Not breakable (rule 9: flags 0x80220802 carry no bit 3 / 8; no hurt box).
class_name UnionHolyCross extends UnionObject

const MODEL := "res://assets/gimmicks_arc/sp00/sp00.json"
const MODEL_TEX := "res://assets/gimmicks_arc/sp00/sp00_00.png"
const MODEL_SCALE := 0.5              # 0x82526ab8
const RISE := 60.0                    # 0x821f89a0: phase 0 moves the point 60 px down
const HOLD := 4.0                     # DAT_821c070c
const RELEASE_UNTIL := 3.0
const RELEASE_EVERY := 0.5            # DAT_82103838
const CROSSES := 8                    # 0x82524208: eight are made, six or seven get released
const FADE := 0.6                     # phase 3: alpha 1 - 0.6 t (inside), 1 - 1.2 t (outside)
const BLAST := 1.0 / FADE
const SEGS := [0.0, 75.0, 225.0, 300.0]   # heights of the pillar's pieces: it fades in over the lowest and out over the highest
const HALF_W := 32.0                  # at width 1
const START := Vector2(90.0, 0.0)     # 0x821f8... (-90, 0) subtracted
const SWING := 700.0
const TURN := 8.0
const CLIMB := 50.0
const CLIMB_ACC := 200.0
const CLIMB_MAX := 230.0              # 300 < height + 70
const HIT_SCALE := 0.2                # DAT_82103d38
const BOX := Rect2(-30.0, -115.0, 60.0, 130.0)   # 0x82526e30
const DEPTH := 50.0
const VIEW := 540.0                   # px from the camera to the picture plane at zoom 1 (docs/gimmicks/warpFrame.md)
const SE_CHARGE := 0x183
const SE_BLAST := 0xbe
const SE_CROSS := 0x1f                # every 50 frames of a cross
const SPARK_FRAME := 0xaa             # p_com00

class Cross extends Node2D:
	var union: UnionHolyCross = null
	var at := Vector2.ZERO            # from the pillar's foot
	var vel := Vector2.ZERO
	var climb := 0.0                  # +0x190
	var turn := 0.0                   # +0x1a8
	var t := 0.0
	var strength := 0.0               # +0x18c
	var full := false
	var going := false                # the fade has begun
	var fade := 0.0
	var dead := false
	func step(dt: float, parent_gone: bool) -> void:   # base 0x824823a0 (moves), then 0x82526760 state 2
		at += vel * dt
		if int(t * 60.0) % 50 == 0:
			SePlayer.play(UnionHolyCross.SE_CROSS, union.position + union.emit + at)
		t += dt
		turn = fposmod(turn + UnionHolyCross.TURN * dt, TAU)
		if not full:
			strength = minf(pow(3.0 * t, 2.0), 1.0)
			full = strength >= 1.0
		if UnionHolyCross.START.y - at.y > UnionHolyCross.CLIMB_MAX or parent_gone:
			fade += dt
			strength = 1.0 - pow(3.0 * fade, 2.0)
			if strength < 0.0:
				strength = 0.0
				dead = true
		climb -= UnionHolyCross.CLIMB_ACC * dt
		vel = Vector2(UnionHolyCross.SWING * sin(-UnionHolyCross.TURN * t), climb - UnionHolyCross.CLIMB)
		_place()
	func box() -> Rect2:
		return Rect2(union.position + union.emit + at + UnionHolyCross.BOX.position, UnionHolyCross.BOX.size)
	func _place() -> void:   # placed through the 3D view 50 px x cos(turn) behind the picture plane
		var far := cos(turn)
		position = union.emit + at
		var k := 1.0
		var cam: Camera2D = get_viewport().get_camera_2d() if is_inside_tree() else null
		if cam != null:
			k = UnionHolyCross.VIEW / (UnionHolyCross.VIEW + UnionHolyCross.DEPTH * far * cam.zoom.x)
			var c := cam.get_screen_center_position()
			global_position = c + (global_position - c) * k
		scale = Vector2.ONE * k
		show_behind_parent = far > 0.0
		modulate.a = clampf(strength - maxf(far, 0.0) * 0.4, 0.0, 1.0)
		queue_redraw()
	func _draw() -> void:
		var m := ModelMesh.turned(UnionHolyCross.MODEL, ModelMesh.UNIT * UnionHolyCross.MODEL_SCALE, turn)
		if m != null and union.cross_tex != null:
			draw_mesh(m, union.cross_tex)

var phase := 0                        # +0x290: 0 start, 1 the pillar rises, 2 full (crosses), 3 it spreads and fades, 4 over
var clock := 0.0                      # +0x298
var speed := 0.0                      # +0x2a8
var width := 0.0                      # +0x2a0
var height := 0.0                     # +0x2a4
var emit := Vector2.ZERO              # the pillar's foot
var release_t := 0.0                  # +0x29c
var released := 0
var release_requested := false        # +0x16d
var crosses: Array = []
var sparks: Array = []
var cross_tex: Texture2D = null
var _light: Texture2D = null

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()

func _ready() -> void:
	super._ready()
	z_index = DrawOrder.layer_depth(5, 0.0)
	_light = DraculaFx.tex("es10_01")
	if ResourceLoader.exists(MODEL_TEX):
		cross_tex = load(MODEL_TEX)

## The crosses only.
func regions() -> Array:
	var out: Array = []
	for c: Cross in crosses:
		if c.strength >= HIT_SCALE:
			out.append(c.box())
	return out

func _release_cross() -> void:
	released += 1
	if released > CROSSES:
		return
	var c := Cross.new()
	c.union = self
	c.at = START
	crosses.append(c)
	add_child(c)

func _life_step(dt: float) -> bool:
	match phase:
		0:
			emit = Vector2(0.0, RISE)
			speed = 4.0
			phase = 1
			SePlayer.play(SE_CHARGE, position + emit)
		1:
			speed = maxf(speed - 0.5 * dt, 0.0)
			height = minf(height + speed * dt, 1.0)
			width = minf(width + speed * dt, 0.2)
			if height >= 1.0:
				clock = 0.0
				release_t = RELEASE_EVERY
				speed = 3.0
				phase = 2
		2:
			speed = maxf(speed - 0.5 * dt, 0.0)
			width = minf(width + speed * dt, 1.0)
			release_t += dt
			if release_t > RELEASE_EVERY and clock < RELEASE_UNTIL:
				release_t -= RELEASE_EVERY
				_release_cross()
			clock += dt
			if int(clock * 60.0) % 5 == 0:
				_spark()
			if clock > HOLD or release_requested:
				SePlayer.play(SE_BLAST, position + emit)
				clock = 0.0
				phase = 3
		3:
			clock += dt
			width += (clock * clock * 0.3 + 0.05) * dt * 60.0
			if 1.0 - FADE * clock < 0.0:
				phase = 4
	_step_children(dt, false)
	queue_redraw()
	return phase == 4

func _step_children(dt: float, gone: bool) -> void:
	for c: Cross in crosses:
		c.step(dt, gone)
		if c.dead:
			c.queue_free()
	crosses = crosses.filter(func(c): return not c.dead)
	for s in sparks:   # 0x82526298
		s.v += s.acc * dt
		s.spr.position.y -= s.v * dt
		s.a += s.rate * dt * (1.5 if s.up else -1.0)
		if s.up and s.a >= 255.0:
			s.a = 255.0
			s.up = false
		s.spr.modulate.a = clampf(s.a / 255.0, 0.0, 1.0)
		if not s.up and s.a <= 0.0:
			s.spr.queue_free()
	sparks = sparks.filter(func(s): return s.up or s.a > 0.0)

func _spark() -> void:   # 0x82525d88 / 0x82525f88: p_com00 frame 0xaa, additive, palette row 5, rising
	if not FileAccess.file_exists(FxSprite.DIR + "/object.json"):
		return
	var mat := FxSprite.spark_material(5)
	var f: Dictionary = FxSprite._sf.get_meta("frames")[SPARK_FRAME]
	var s := Sprite2D.new()
	s.centered = false
	s.texture = OpdLoader.held(FxSprite.DIR + "/" + f.png)
	s.offset = Vector2(f.ox, f.oy)
	s.material = mat
	var k := randi_range(4, 7) * 0.1
	s.scale = Vector2(k, k * 1.3)
	s.position = emit + Vector2(randf_range(-60.0, 60.0), randf_range(-170.0, 0.0))
	s.modulate.a = 0.0
	add_child(s)
	sparks.append({"spr": s, "v": randf_range(40.0, 80.0), "acc": randf_range(300.0, 500.0), "rate": randf_range(300.0, 800.0), "a": 0.0, "up": true})

## The parent is removed (0x82524048): the crosses still flying fade out by themselves.
func finish() -> void:
	if dead:
		return
	dead = true
	phase = 4
	queue_redraw()

func step(dt: float) -> void:
	if not dead and _owner_gone():   # the owner node is freed: nothing stays
		dead = true
		queue_free()
		return
	if not dead:
		super.step(dt)
		return
	_step_children(dt, true)
	if crosses.is_empty():
		queue_free()
		return
	apply_hits(regions())

func request_release() -> void:
	release_requested = true

func _draw() -> void:   # 0x82525900 / 0x825259a8, normal alpha (blend word 0x82931b4c; es10_01 is white at alpha 100): three pieces, each a left and a right half; es10_01 with u = 1 at the middle, 0 at the edge
	if _light == null or phase == 0 or phase == 4 or width <= 0.0:
		return
	var inner := 1.0
	var outer := 1.0
	if phase == 3:
		inner = clampf(1.0 - FADE * clock, 0.0, 1.0)
		outer = clampf(1.0 - 2.0 * FADE * clock, 0.0, 1.0)
	var on := [0.0, 1.0, 1.0, 0.0]   # strength at the four heights
	for i in 3:
		var y0: float = emit.y - SEGS[i] * height
		var y1: float = emit.y - SEGS[i + 1] * height
		for side in [1.0, -1.0]:
			var x: float = emit.x + side * width * HALF_W
			draw_primitive(PackedVector2Array([Vector2(emit.x, y0), Vector2(emit.x, y1), Vector2(x, y1), Vector2(x, y0)]),
				PackedColorArray([Color(1, 1, 1, inner * on[i]), Color(1, 1, 1, inner * on[i + 1]), Color(1, 1, 1, outer * on[i + 1]), Color(1, 1, 1, outer * on[i])]),
				PackedVector2Array([Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1)]), _light)
