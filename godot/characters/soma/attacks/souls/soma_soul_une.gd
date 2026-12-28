# Soma's Une soul: a seed thrown down-forward that sprouts into a biting plant. Class 0x82551e40 (pool 0x184, vtable 0x821f0cc8),
# dispatcher 0x82488ae8 case 0xd; sprite p_ub05 anims A_UNE0 (sprout, 20 ticks) / A_UNE1 (loop); docs/SOULS.md. CONFIRMED (code, 2026-10-23):
#  ctor: pos = cast + (10s, -8); life +0x178 = 3.0 + 0.25 * type (type = level - 1: 3.0 s at L1 .. 5.0 s at L9).
#  load 0x82552090: harmless; v = (s * 100 * (1.4 if type == 4 else 1), +100) (the 1.4 only at type 4 = level 5, as in the code).
#  state 0: vy += 588 dt while vy < 250; first floor contact (vt+0x6c 0x82552458): v = 0, SE 0x99, A_UNE0 plays.
#  state 1: A_UNE0 done -> harmful, A_UNE1 loops; state 2: t += dt, t >= life -> hidden, SE 0x38, puff effect, removed.
#  Damage: base 0x82534a18(cat 0, id 0xd, type) = soul damage. Gaps: box = A_UNE1 frame box 18x15 with the canvas origin taken at (64, 64)
#  (sprite bottom on the contact point, INFERRED anchor); the exact contact flags of 0x82552458 are reduced to "solid below".
class_name SomaSoulUne extends Node2D
const SPR_DIR := "res://assets/fx/skill/ub/ub05"
const ORIGIN := Vector2(63, 63)   # frame pivot of the Une frames 21..28 (gap pass 2, SO-G9f)
const BOX := Rect2(-8, -12, 18, 15)   # A_UNE1 frames 25..28 box (55, 51, 18, 15) - pivot (63, 63)

var s := 1.0
var vel := Vector2.ZERO
var power := 0.0
var type := 0
var life := 3.0
var state := 0
var t := 0.0
var anim_t := 0.0
var harmful := false
var dead := false
var is_solid: Callable = Callable()
var stage_hit: StageHit = null   # tile types for the landing rule of slot 0x82552458
var spr: Sprite2D = null
var _data = null

func setup_soul(p_level: int, p_facing: int, dmg: float) -> void:
	type = p_level - 1
	s = -1.0 if p_facing < 0 else 1.0
	power = dmg
	life = 3.0 + 0.25 * type
	vel = Vector2(s * 100.0 * (1.4 if type == 4 else 1.0), 100.0)

func place(origin: Vector2) -> void:
	position = origin + Vector2(10.0 * s, -8.0)

func _ready() -> void:
	_data = JsonCache.read(SPR_DIR + "/object.json")
	spr = Sprite2D.new()
	spr.material = OpdLoader.make_material(SPR_DIR)
	spr.flip_h = s < 0
	add_child(spr)
	_show(0, 0.0)
	z_index = DrawOrder.layer_depth(3, 14934.5)   # depth 15000 - 65.536 (0x82552138): behind the players, in front of the enemies

func _show(anim: int, at: float) -> void:
	if _data == null or spr == null:
		return
	var steps: Array = _data.anims[anim].steps
	var acc := 0.0
	var f := int(steps[-1].frame)
	var total := 0.0
	for st in steps:
		total += float(st.dur)
	if anim == 1:
		at = fposmod(at, total - 1.0) if total > 1.0 else 0.0
	for st in steps:
		acc += float(st.dur)
		if at < acc:
			f = int(st.frame)
			break
	var fr = _data.frames[f]
	spr.texture = OpdLoader.held(SPR_DIR + "/" + fr.png)
	spr.position = Vector2(float(fr.ox) + float(fr.w) * 0.5, float(fr.oy) + float(fr.h) * 0.5) - ORIGIN

static func sprout_ticks() -> float:
	return 20.0   # A_UNE0: 2 + 6 + 6 + 6

func step(dt: float) -> void:
	if dead:
		return
	match state:
		0:
			position += vel * dt   # base 0x824823a0 moves first, the update adds the gravity after it
			if vel.y < 250.0:
				vel.y += 588.0 * dt
			if _lands():
				ShotTileHit.once(self, position)
				vel = Vector2.ZERO
				state = 1
				anim_t = 0.0
				Player.attack_se(self, 0x99, position)
		1:
			anim_t += dt * OpdLoader.TICK_RATE
			_show(0, anim_t)
			if anim_t >= sprout_ticks() - 1.0:
				harmful = true
				state = 2
				anim_t = 0.0
		2:
			anim_t += dt * OpdLoader.TICK_RATE
			_show(1, anim_t)
			t += dt
			if t >= life:
				_end()

# Landing (vt+0x6c 0x82552458, state 0 once): a tile with bit 0 (solid) or 0x20, or with slope bits 0xc0 and bit 1 clear; never on slope bits with bit 1 set.
func _lands() -> bool:
	if stage_hit == null:
		return is_solid.is_valid() and bool(is_solid.call(position))
	var px := floori(position.x)
	var py := floori(position.y)
	var ty := stage_hit.shot_type(px, py)   # jump-through floors count (type 1)
	if ty == 0:
		return false
	return ty & 1 != 0 or ty & 0x20 != 0 or (ty & 0xc0 != 0 and ty & 2 == 0)

# Guard contact (slot vt+0x90 0x825525a0, reached through _on_solid by the shared hit walk): once the plant is up a guard / shield region ends it early (state 3, hit off).
func _on_solid() -> void:
	if state == 2 and not dead:
		_end()

# End (state 3, 0x82552240): hit off, SE 0x38, one p_com00 object anim 0 at (x, y - 6), removed.
func _end() -> void:
	harmful = false
	Player.attack_se(self, 0x38, position)
	var par := get_parent()
	if par != null:
		AttackFx.spark(par, 0, position + Vector2(0, -6))
	dead = true
	queue_free()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	return [Rect2(position + BOX.position * Vector2(1, 1), BOX.size)]

func remove() -> void:
	pass
