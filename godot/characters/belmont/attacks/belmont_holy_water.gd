## Holy Water (row 2, global id 1553; ctor 0x82529f28, JONATHAN.md 4 "The other eleven objects"). The bottle is thrown (80, +50) px/s and
## falls (588, cap 300) without hurting. On its first tile contact it hides, splashes (sound 0x12) and lights a flame; on a floor it then
## slides on unseen at 80 px/s, lighting a flame (BelmontFlame, its own shot with the Holy Water damage) every 0.07 s on the floor below,
## for 0.5 + 0.0625 b s; no floor below or a wall ends the fire. A solid object stops it. Life cap 10 s.
## GAPS: wall vs floor is read from the contact normal in the game (x < -0.9 -> wall, VMX); here a contact counts as a wall when the
## pixel above the probe point is solid too (INFERRED).
class_name BelmontHolyWater extends BelmontShot

const SPAWN := Vector2(10, -8)
const VX := 80.0
const VY := 50.0
const LIFE := 10.0
const FLAME_EVERY := 0.07
const FALL_CAP := 300.0

var state := 0               ## 0 flying, 1 burning, 2 done
var burn_t := 0.0            ## +0x174
var flame_t := 0.0           ## +0x178
var flames := 0

## Burning time for level byte `lb` (0x8252a288).
static func burn_time(lb: int) -> float:
	return 0.5 + 0.0625 * float(lb)

func _start() -> void:
	set_frame("uy01", 0)
	harmful = false          # init 0x8252a120 clears the hit flag
	vel = Vector2(VX * dir, VY)

func _update(dt: float) -> void:
	if age > LIFE:
		remove()
		return
	if _splash_pending:   # HW-T1: the splash, SE 0x12 and the first flame come from the pre-step after the contact (+0x17e)
		_splash_pending = false
		_splash(position)
	match state:
		0:
			fall(dt, FALL_CAP)
		1:
			vel.y = 10.0   # M-H1: exe vy = 10
			burn_t += dt
			flame_t += dt
			if flame_t > FLAME_EVERY:
				flame_t = 0.0
				if not _flame_on_floor():
					burn_t = 3.0
			if burn_t > burn_time(b):
				state = 2
		2:
			remove()

## Slot +0x6c (0x8252a668): the first contact hides the bottle, splashes and lights a flame; a wall stops it, a floor starts the fire.
func _on_tile(_t: int) -> void:
	if state >= 2:
		return
	if spr.visible:
		spr.visible = false
		_splash_pending = true
	var n := contact_normal()   # HW-N1: wall = a side normal on a tile that blocks sideways (0x8252a668)
	if absf(n.x) > 0.9 and n.y < 0.1 and ((_t & 0xc0) == 0 or (_t & 2) != 0):
		state = 2
		vel = Vector2.ZERO
	elif state == 0:
		state = 1
		vel.y = 10.0   # M-H1
		position.y = _floor_y(position.y)

## Slot +0x90 (0x8252a860): stops and hides.
func _on_solid() -> void:
	if spr.visible:
		spr.visible = false
		_splash(position)
	state = 2
	vel = Vector2.ZERO

## 0x8252a3e0(.., 1): a flame on the floor found within 6 x 4 px below; false when there is none.
func _flame_on_floor() -> bool:
	for i in range(1, 7):
		var p := position + Vector2(0, 4 * i - 4)
		if solid_at(p):
			position.y = _floor_y(p.y)
			_light(position)
			return true
	return false

func _floor_y(y: float) -> float:
	var yy := y
	while yy > y - 16.0 and solid_at(Vector2(position.x, yy - 1.0)):
		yy -= 1.0
	return yy

func _light(at: Vector2) -> void:
	var f := BelmontFlame.new()
	adopt(f)
	f.position = at
	flames += 1
	if has_host():
		add_shot.call(f)
	elif get_parent() != null:
		get_parent().add_child(f)

var _splash_pending := false

## Helper 0x8252a3e0(0): SE 0x12, 5..7 splash particles (HW-P1) and one flame at the bottle.
func _splash(at: Vector2) -> void:
	Player.attack_se(self, 0x12, at)   # SE_SW_HOLYWATER
	for i in randi_range(3, 5) + 2:
		BelmontHolyWaterSplash.spawn(get_parent(), at)
	_light(at)
