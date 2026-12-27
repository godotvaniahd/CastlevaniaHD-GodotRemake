## One explosion burst of the RPG (firearm.md "Explosion"; ctor 0x8258a430, init 0x8258a700, start 0x8258a758, update 0x8258a8d8, box 0x8258aac8). The main burst (delay 0)
## builds 4 more at the same point + (rand(-16, 16), rand(-16, 16)), each with delay rand(0, 0.3) (built by WeaponRocket._explode). State 0 waits for the delay, then shows p_com01 anim 0 (random mirror)
## and one p_com00 puff {0.5, 1.0, 1.0, 0x808080dd, rise 64}; state 1 lasts 0.45 s (removed after); box (-15, -15)..(15, 15) while state 1 and t < 0.3 s.
## The bursts share the weapon hand's re-hit list (same key as the rocket: one target is hit once per 0.667 s).
class_name WeaponRocketBurst extends Node2D

const DIR := "res://assets/fx/common/com01"
const EXTRA := 4
const SPREAD := 16.0
const DELAY_MAX := 0.3
const LIFE := 0.45               # 0x821c2ce8
const BOX_UNTIL := 0.3
const HALF := 15.0

static var _sf: SpriteFrames = null
static var _mat: ShaderMaterial = null

var dir := 1
var delay := 0.0
var state := 0
var t := 0.0
var dead := false
var done: Dictionary = {}

func setup(p_dir: int, at: Vector2, p_delay: float) -> void:
	dir = -1 if p_dir < 0 else 1
	position = at
	delay = p_delay

func step(dt: float) -> void:
	if dead:
		return
	match state:
		0:
			if delay > 0.0:
				delay -= dt
			if delay <= 0.0:
				_show()
				state = 1
				t = 0.0
		1:
			t += dt
			if t >= LIFE:
				dead = true
				queue_free()

func _show() -> void:
	var w: Node = get_parent()
	if w == null or not FileAccess.file_exists(DIR + "/object.json"):
		return
	if _sf == null:
		_sf = OpdLoader.load_object(DIR)
		_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)   # start 0x8258a758: vt+0xb8(1)
	var fx := FxSprite.front(AttackFx.fx_sprite_from(w, _sf, _mat, 0, position))
	if fx != null:
		fx.flip_x = (dir < 0) != ((randi() & 8) == 0)   # flipped for dir < 0, and again when the random value lacks bit 3
		fx._place()
	FxSprite.front(FxSprite.smoke(w, position, 0.5, 1.0, 1.0, 64.0, 0xdd, WeaponRocket.PUFF_RGB))   # layer 5 (0x8258a8d8)

func hit_rects() -> Array:
	if dead or state != 1 or t >= BOX_UNTIL:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
