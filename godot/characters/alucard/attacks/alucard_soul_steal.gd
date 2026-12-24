# Soul Steal (dark magic 4, global id 1855): the hit field Alucard's B cast pushes (roadmap M2/06, CHARACTERS.md "Alucard spells").
# Path (CONFIRMED, default.xex title update): DLL cast push (category 4, anim 8) -> host factory 0x824886c0 id 4: alloc 0x1bc, ctor 0x8253cc98 (vtable 0x821efc68,
# base 0x82534a18 category 2 id 4: damage 0x82533878 = o1c 9 / o1e 54 with the dark magic formula, re-hit rec+0x28 30 / 59.94 = 0.5 s); MP o24 30.
# - Position = cast point + (0, -60) (0x821f89a0). Life cap 20 s (0x8253d040, 0x820f8cdc).
# - States (update 0x8253d288, timer +0x170): 0 creates the flash (0x8253f128, screen-capture ripple "dchd_captured", radius 0x60 = 96, amplitude 0x51 = 81,
#   and a ribbon ring (0x82548090, colour 0x600000ff; not drawn, like the Summon Spirit ribbon) -> 1: waits until the flash has grown (its phase
#   += 2pi x dt up to pi/2: 0.25 s, MEASURED 17 ticks incl. the tick the object needs to see it; the old "0.2 x 2pi/s = 1.25 s" read +0x3c = 0.2 as the speed, but the
#   flash update 0x8253f2b8 uses dt x DAT_82901200 = 2pi; amplitude = sin(phase) x 81) -> 2: the hit region is live: a CIRCLE of radius 90 (region class 0x821e1934
#   type 2, radius 0x821f9330) around the position, flag +0xb0 | 0x10000000, until the object's total timer (+0x170, set to 0 at state 0, NOT reset at state 2)
#   reaches 2.0 s (0x821d8f38; MEASURED: state 4 at 2.04 s) -> 3: the flash shrinks (phase pi/2 -> pi, 0.25 s) -> 4: removed when the flash and the ribbon
#   are gone. MEASURED (Xenia log `alu_steal`, 138 ticks): total life 2.29 s (not 4.5 s): grow 0.25 + active 1.75 + shrink 0.25 + 1 tick.
# - Every target the region hits (0x8253d550 collects enemy / player handles, 0x8253d040 spawns per handle) gets a homing sparkle (AlucardSoulParticle,
#   class 0x821efd00) that flies to the caster and vanishes on touch. The sparkle carries NO heal: the only HP gain on a hit is the generic message 0x114
#   (0x8245f228, sent after every damaging hit by a player's attack) = player +0xb6c, the enchant-soul HP drain total (block[4] of 0x8245b008), 0 for Alucard.
#   So Soul Steal heals nothing by itself in the code ([web] "1 HP per hit" not found): V check.
# - Sound: none found in the object (vtable start slot 0x8253cf18 only sets a flag).
# SS-F1 (built 2026-11-21): the flash look is the exe ring (see the shader). INFERRED: draw order.
class_name AlucardSoulSteal extends Node2D
const RISE := 60.0
const RADIUS := 90.0                 # 0x821f9330
const ACTIVE_TIME := 2.0             # 0x821d8f38
const LIFE_MAX := 20.0               # 0x820f8cdc
const FLASH_SPEED := 1.0             # revolutions per second of the flash phase (DAT_82901200 = 2pi per dt, 0x8253f2b8; MEASURED 0.25 s to pi/2)
const FLASH_RADIUS := 96.0           # flash +0x40 = 0x60
const FLASH_AMP := 81.0              # flash +0x48 = 0x51

var power := 0.0
var dead := false
var state := 0
var t := 0.0
var life := 0.0
var phase := 0.0                     # flash phase (0..pi)
var owner_player: Node2D = null
var particles: Array = []
var flash := ColorRect.new()
var mat := ShaderMaterial.new()

func setup_spell(dmg: float, cast_point: Vector2, p: Node2D) -> void:
	position = cast_point + Vector2(0.0, -RISE)
	power = dmg
	owner_player = p

func _ready() -> void:
	z_index = DrawOrder.EFFECT
	mat.shader = load("res://characters/alucard/attacks/alucard_soul_steal.gdshader")
	flash.material = mat
	flash.size = Vector2(FLASH_RADIUS, FLASH_RADIUS) * 2.0
	flash.position = -Vector2(FLASH_RADIUS, FLASH_RADIUS)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	_flash_amp()
	var rip := AlucardRipple.new()   # AL-R2: `0x82548090(field position = cast + (0, -60), 96, 0x600000ff, reverse, loop, 32, 32)`, loops while the field lives (freed with it)
	rip.setup_ripple(Vector2.ZERO, 96.0, 0x600000ff, true, true, 32)
	add_child(rip)

func amplitude() -> float:
	return sin(phase) * FLASH_AMP

func _flash_amp() -> void:
	mat.set_shader_parameter("amp", amplitude() / FLASH_AMP)

func active() -> bool:   # the hit region is registered (state 2)
	return state == 2 and not dead

func _process(_dt: float) -> void:
	StageCapture.request(self)

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	life += dt
	if life > LIFE_MAX:
		_end()
		return
	match state:
		0:
			state = 1
		1:
			phase = minf(phase + FLASH_SPEED * TAU * dt, PI * 0.5)
			if phase >= PI * 0.5:
				state = 2
		2:
			if life >= ACTIVE_TIME:   # +0x170 keeps counting from state 0: 2.0 s in all, not 2.0 s of state 2
				state = 3
		3:
			phase = minf(phase + FLASH_SPEED * TAU * dt, PI)
			if phase >= PI:
				_end()
				return
	_flash_amp()

func _end() -> void:
	dead = true
	queue_free()

# The field is a circle: CharacterSpells asks overlaps() when the shot has it; hit_rects() is its bounding square.
func hit_rects() -> Array:
	if not active():
		return []
	return [Rect2(position - Vector2(RADIUS, RADIUS), Vector2(RADIUS, RADIUS) * 2.0)]

func overlaps(boxes: Array) -> bool:
	for b in boxes:
		var r: Rect2 = b
		var q := Vector2(clampf(position.x, r.position.x, r.end.x), clampf(position.y, r.position.y, r.end.y))
		if q.distance_squared_to(position) <= RADIUS * RADIUS:
			return true
	return false

## CC-AL-3 (0x8253d550 returns when record [1] has no owner bits): no reaction to a candle.
func on_candle(_c: Node2D) -> void:
	pass

func on_hit(e: Node2D) -> void:   # 0x8253d6d0: one sparkle per hit target, from the target to the caster
	if owner_player == null or get_parent() == null:
		return
	var s := AlucardSoulParticle.new()
	s.setup(AlucardSpirit._aim_point(e), owner_player)
	get_parent().add_child(s)
	particles.append(s)
