# Dracula form 3 claw web (S3): main object 0x824c6690 (vtable 0x821eba40, ctor base 0x82481d60(.., 0xc) = enemy flags 0x40000002) and its flying copy (vtable 0x821ebad0, Load 0x824c7690,
# update 0x824c76b0); docs/enemies/DRA3.md "RE pass 4" item W (CONFIRMED from the listings).
# Main web: ONE triangle T0 T1 T2 (the three claw tips + (0, 8); P is not drawn), three vertex colours cycling red -> green -> blue (alpha 0x80, 5 per update per byte, start phases 1 / 2 / 0,
# frame based: stepped here at 60 updates / s), additive, layer 5. It hurts as a triangle region (power ATK x 1.25). Clock > 10 s ends it (DRA3 S3 ends it at 5 s); armed 1 s after the latch,
# then every 0.5 s (a fire flag) it throws a flying copy at the next player body point (index + 1 mod count; none: one of the three preset vectors (0, -1) / (1, 1) / (-1, 1), INFERRED lanes),
# SE_BS_ASH_GREEN_DERU at P. Copy: 180 px/s along the aim, s (+0x198) -= 0.025 dt, angle += pi/8 dt, every tip offset := R(a) x (s x offset) each update (compounding), removed after 5 s or
# when |T0 - P| < 4 px; same triangle region / draw. Rule 9: NOT breakable (no bit 8 writer, no HP): hurts, is never hit by player attacks.
class_name DraculaWeb extends Node2D

const TICK := 1.0 / 60.0
const FIRE_EVERY := 0.5
const ARM_AT := 1.0
const LIFE_MAX := 10.0
const COPY_SPEED := 180.0
const COPY_SPIN := PI / 8.0
const COPY_SHRINK := 0.025
const COPY_LIFE := 5.0
const SE_FIRE := "SE_BS_ASH_GREEN_DERU"
const PRESET := [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)]

var boss: Node = null
var atk := 0.0
var flags := 0x40000002
var harmful := true
var dead := false
var offs: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]   # T_i - P
var cols: Array = [[255, 0, 0], [0, 255, 0], [0, 0, 255]]       # +0x18c / +0x190 / +0x194 (R, G, B bytes)
var phases: Array = [1, 2, 0]                                    # +0x1d0 / +0x1d4 / +0x1d8
var age := 0.0
var armed := false
var fire_t := FIRE_EVERY
var fire_flag := false
var idx := 0
var ending := false
var targets: Callable = Callable()      # -> Array of body points (Vector2) of the players in the room
var spawn_shot: Callable = Callable()
var life := LIFE_MAX
var _acc := 0.0
var copies := 0

static func gone(b) -> bool:
	return b == null or not is_instance_valid(b) or b.get("removed") == true

## `p` = P, `tips` = the three claw tips (the + (0, 8) is added here).
func place(p: Vector2, tips: Array) -> void:
	position = p
	for i in 3:
		offs[i] = tips[i] + Vector2(0.0, 8.0) - p

func tip(i: int) -> Vector2:
	return position + offs[i]

func end() -> void:   # state 3: removable
	dead = true
	harmful = false
	queue_free()

func _ready() -> void:
	z_index = DrawOrder.FRONT
	material = DraculaFx.add_material()

func triangle() -> PackedVector2Array:
	return PackedVector2Array([tip(0), tip(1), tip(2)])

func hit_rects() -> Array:
	if dead:
		return []
	var t := triangle()
	var bb := Rect2(t[0], Vector2.ZERO).expand(t[1]).expand(t[2])
	return [bb]

func hits_rect(r: Rect2) -> bool:
	return not dead and DraculaGeo.poly_hits_rect(triangle(), r)

func _color_step() -> void:   # state 2 per update (0x824c6f88)
	for i in 3:
		var c: Array = cols[i]
		match int(phases[i]):
			0:
				if c[2] > 0:
					c[2] = maxi(c[2] - 5, 0)
				c[0] = mini(c[0] + 5, 255)
				if c[0] == 255:
					phases[i] = 1
			1:
				c[0] = maxi(c[0] - 5, 0)
				c[1] = mini(c[1] + 5, 255)
				if c[1] == 255:
					phases[i] = 2
			2:
				c[1] = maxi(c[1] - 5, 0)
				c[2] = mini(c[2] + 5, 255)
				if c[2] == 255:
					phases[i] = 0

func _update_tick() -> void:
	_color_step()

func _targets() -> Array:
	return targets.call() if targets.is_valid() else []

func _fire() -> void:   # slot +0x64: point list = the targets' body points; the fire flag throws a copy
	var pts := _targets()
	var dir := Vector2.ZERO
	if pts.is_empty():
		dir = (PRESET[randi() % 3] as Vector2).normalized()
	else:
		idx = (idx + 1) % pts.size()
		var d: Vector2 = (pts[idx] as Vector2) - position
		dir = d.normalized() if d.length() > 0.001 else Vector2.DOWN
	var c := DraculaWebCopy.new()
	c.boss = boss
	c.atk = atk
	c.flags = flags
	c.position = position
	c.offs = offs.duplicate()
	c.cols = [cols[0].duplicate(), cols[1].duplicate(), cols[2].duplicate()]
	c.phases = phases.duplicate()
	c.dir = dir
	if spawn_shot.is_valid():
		spawn_shot.call(c)
	elif get_parent() != null:
		get_parent().add_child(c)
	copies += 1
	SePlayer.enemy_play_cue(self, SE_FIRE, position)

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	if gone(boss):
		end()
		return
	age += dt
	if age > life:
		end()
		return
	if age >= ARM_AT:
		armed = true
	_acc += dt
	while _acc >= TICK:
		_acc -= TICK
		_update_tick()
	if armed and not ending:
		fire_t -= dt
		if fire_t < 0.0:
			fire_t = FIRE_EVERY
			_fire()
	queue_redraw()

func _col(i: int) -> Color:
	var c: Array = cols[i]
	return Color8(c[0], c[1], c[2], 0x80)

func _draw() -> void:
	var t := triangle()
	if t.size() < 3:
		return
	var loc := PackedVector2Array([t[0] - position, t[1] - position, t[2] - position])
	draw_polygon(loc, PackedColorArray([_col(0), _col(1), _col(2)]))
