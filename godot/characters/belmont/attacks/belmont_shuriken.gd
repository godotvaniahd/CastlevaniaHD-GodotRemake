## Shuriken (row 7, global id 1558; ctor 0x8253c3d0, init 0x8253c640, JONATHAN.md 4 "The other eleven objects"). Thrown from the cast
## point: the first star spawns 2 / 3 / 4 more (b < 4 / 4..7 / 8); star i flies 500 px/s at (i + 2) x 0.0942 rad below forward, sound 0xb4
## each. A tile stops it: it sticks (sound 0x32) and keeps hurting while it fades over 0.8 s, then it is gone. An enemy or a solid object
## stops it the same way but without further hits. Life cap 60 s.
class_name BelmontShuriken extends BelmontShot

func _init() -> void:
	wall_fx = true
	tile_precheck = true   # ctor 0x8253c3d0 sets shell +0x15e = 1 (SO-P6-2)

const SPEED := 500.0
const STEP := 0.0942478      ## 0x829011e4 (3pi/100)
const BASE := 2.0 * STEP     ## 0x8292db04
const FADE := 0.8            ## 318.75 alpha / s
const LIFE := 60.0

var index := 0
var stuck := false
var stuck_t := 0.0

## Stars of one throw (the first + 2 / 3 / 4).
static func count_for(level: int) -> int:
	var lb := clampi(level, 1, 9) - 1
	return 3 if lb < 4 else (4 if lb < 8 else 5)

static func angle_of(i: int) -> float:
	return float(i) * STEP + BASE

func _start() -> void:
	set_frame("uy02", 7 if b == 8 else 6)
	var a := angle_of(index)
	vel = Vector2(cos(a) * dir, sin(a)) * SPEED
	Player.attack_se(self, 0xb4, position)   # SE_PL_ATK_KNIFE
	if index == 0:
		for i in range(1, count_for(level)):
			var s := BelmontShuriken.new()
			adopt(s)
			s.index = i
			s.position = position
			extras.append(s)
			if has_host():
				add_shot.call(s)
			elif get_parent() != null:
				get_parent().add_child.call_deferred(s)

func _update(dt: float) -> void:
	if age > LIFE:
		own_end = true
		remove()
		return
	if stuck:
		stuck_t += dt
		fade(stuck_t, 318.75)
		if stuck_t > FADE:
			own_end = true
			remove()

## Slot +0x6c (0x8253cac8): sticks, still harmful.
func _on_tile(_t: int) -> void:
	if not stuck:
		stuck = true
		vel = Vector2.ZERO
		Player.attack_se(self, 0x32, position)

## +0x90 = +0x94 (0x8253cb48): sticks without further hits.
func _on_solid() -> void:
	_on_tile(0xff)
	harmful = false

func _on_enemy(_e: Node2D) -> void:
	_on_solid()

var extras: Array = []      ## S-R1: the child stars of the first star (+0x190 list)
var own_end := false

## S-R1: the first star removed from outside (thrower / room unload, not its own end) takes its extras with it.
func _exit_tree() -> void:
	if index == 0 and not own_end:
		for s in extras:
			if is_instance_valid(s) and not s.dead:
				s.remove()
