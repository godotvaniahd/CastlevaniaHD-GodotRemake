## Charlotte's Heal (learningset local 2, global 1863; docs/attacks/spell/heal.md): the exe's category-8 object `0x825061f0` (0x284 bytes, vtable 0x821edc60; load 0x82506480, update
## 0x82506998, box 0x825065d8, draw 0x82506cd0, colour helper 0x82506820, sparkle class 0x82507300 / update 0x825074e0 / draw 0x82507688). Read 2026-11-19 (CONFIRMED):
## - position = the cast point + (0, 30) for a player owner (load: the owner's +8 bit 1); an enemy owner keeps the point (and power -30, flags 0x80000004 / 0x40000004).
## - scale s (+0x244): state 0 s += 2 dt up to 1; state 1 holds 1.5 s (+0x23c); state 2 fade f (+0x238) -= 2 dt while s += 2 dt (it keeps growing), removed when f < 0: 2.5 s.
## - box (state 1 only): (x - 24 s, y - 192 s)..(x + 24 s, y), the heal-type region 0x40000004 (it touches players: the caster and partners) with the negative row damage, re-hit 92 f.
##   92 f (1.535 s) is longer than the 1.5 s hold, so a player in the zone is healed ONCE, at the start of the hold (0.5 s after the cast).
## - draw: two 14-vertex triangle strips (prim 6), additive (packet 0x82931b60, no Z), untextured: 7 columns x = (-24, -16, -8, 0, 8, 16, 24) s; strip 1 from the centre line
##   y - 96 up to y - 96 - 96 s, strip 2 mirrored down to y - 96 + 96 s; column colour = HSV(hue_i, 1, 1), hue_i = 60 i + 90 deg/s x t (wrapping at 360); alpha 200 f at the centre
##   line, 0 at the far ends.
## - sparkles: every 0.06 s one at (x + 0.8 rand(-24 s, 24 s), y - rand(0, 10)): p_com00 anim 0x1e or 0x1f (rand) looped at anim speed 0.3 (part vt+0xec), scale rand(0.2, 0.5)
##   (vt+0x50), additive, vy0 = -rand(40, 80) slowing by 0.2 |vy0| per s, life rand(2, 4) s, alpha 255 x clamp(life - age, 0, 1).
## HE-H1 / HE-P1 (CONFIRMED 2026-11-19, heal.md): the host heals every local player whose body is in the column by |row power| (no defence, no element) and shows the heal number
## (the damage popup; the colour is INFERRED green: the exe passes state 0xff for heals), once per cast each (re-hit 92 f > the 1.5 s hold): the caster through `healer`, the co-op
## partners through `partners` (the other players of the stage; a remote player heals on its own machine).
class_name CharlotteHeal extends Node2D

const GROW := 2.0          # 0x821d8f38
const HOLD := 1.5          # 0x821c67c8
const REHIT := 92.0 / 59.94
const W := 24.0            # 0x82900634
const H := 96.0            # 0x821dc81c / 0x821f9290
const BOX_H := 192.0       # 0x82103bec
const COLS := [-1.0, -0.6666, -0.3333, 0.0, 0.3333, 0.6666, 1.0]   # 0x821dff70..7c
const HUE_STEP := 60.0     # 0x821c3000
const HUE_RATE := 90.0     # 0x821dab1c deg/s
const ALPHA := 200.0       # 0x821d7aa4
const SPARK_EVERY := 0.06  # 0x821c4cc8
const PLAYER_DY := 30.0    # 0x821f8b50

var power := 0.0           # negative damage of the row (heals -power)
var dead := false
var harmful := false
var age := 0.0
var healer: Callable = Callable()   # (amount) -> void, set by CharlotteShot.make
var heal_point: Callable = Callable()   # () -> Vector2 of the healed body (the caster); invalid = always inside
const NET_SKIP := ["heal_target"]   # online replica (NetVisuals): not read by _draw
var heal_target: Node = null   # the healed caster (number follows it)
var player_owner := true
var partners: Callable = Callable()   # HE-P1: () -> Array of the co-op partner Players (not the caster)
var healed_ids := {}                  # partners healed this cast (instance ids)
var partner_heals := 0
var state := 0             # +0x278
var s := 0.0               # +0x244
var fade := 1.0            # +0x238
var hold := HOLD           # +0x23c
var hue: Array = []        # +0x24c
var next_heal := -1.0
var heals := 0
var on_zone: Callable = Callable()    # (zone node) -> void on every frame of the hold: the Witch's zone finds its own targets
var heal_total := 0.0
var _spark_t := 0.0
var _add_mat: CanvasItemMaterial

func setup_spell(dmg: float, at: Vector2, p_player_owner := true) -> void:
	power = dmg
	player_owner = p_player_owner
	position = at + (Vector2(0.0, PLAYER_DY) if player_owner else Vector2.ZERO)
	z_index = DrawOrder.EFFECT_ORTHO   # draw 0x82506cd0: layer 3, depth 25000 + (sparkles 65535: one step above)
	for i in 7:
		hue.append(float(i) * HUE_STEP)
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = _add_mat

## The heal region (state 1 only): (x - 24 s, y - 192 s)..(x + 24 s, y). It heals players, it damages nothing (no attack rects).
func zone() -> Rect2:
	return Rect2(position + Vector2(-W * s, -BOX_H * s), Vector2(2.0 * W * s, BOX_H * s))

func hit_rects() -> Array:
	return []

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	age += dt
	_spark_t += dt
	if _spark_t > SPARK_EVERY:
		_spark_t = 0.0
		_sparkle()
	match state:
		0:
			s += GROW * dt
			if s > 1.0:
				s = 1.0
				state = 1
		1:
			hold -= dt
			if hold < 0.0:
				state = 2
		2:
			fade -= GROW * dt
			s += GROW * dt
			if fade < 0.0:
				dead = true
				queue_free()
				return
	for i in 7:
		hue[i] = fmod(float(hue[i]) + dt * HUE_RATE, 360.0)
	if state == 1:
		_heal_hit()
	queue_redraw()

func _heal_hit() -> void:
	if on_zone.is_valid():
		on_zone.call(self)
	_heal_partners()
	if not healer.is_valid() or (next_heal >= 0.0 and age < next_heal):
		return
	if heal_point.is_valid() and not zone().has_point(heal_point.call()):
		return
	next_heal = age + REHIT
	var a := maxf(-power, 0.0)
	heals += 1
	heal_total += a
	healer.call(a)
	if heal_point.is_valid():
		_popup(heal_point.call(), a, heal_target)

## HE-H1: the heal number through the damage popup.
func _popup(at: Vector2, a: float, who: Node = null) -> void:
	if get_parent() == null or a < 1.0:
		return
	if who != null and who.has_method("body_rect"):
		PlayerStatusLook.healed(who, int(a))   # CH-P1-1: follows the player
	else:
		DamageNumber.spawn(get_parent(), at, int(a), DamageNumber.ROW_HEAL, 1.0)

## HE-P1: every co-op partner inside the zone is healed once per cast.
func _heal_partners() -> void:
	if not partners.is_valid():
		return
	var a := maxf(-power, 0.0)
	if a < 1.0:
		return
	for pl in partners.call():
		if not is_instance_valid(pl) or healed_ids.has(pl.get_instance_id()):
			continue
		var c: Vector2 = pl.body_rect().get_center() if pl.has_method("body_rect") else pl.global_position
		if not zone().has_point(c):
			continue
		healed_ids[pl.get_instance_id()] = true
		partner_heals += 1
		pl.hp = minf(pl.hp + a, pl.max_hp)
		_popup(c, a, pl)

static func hsv(h: float) -> Color:
	return Color.from_hsv(fposmod(h, 360.0) / 360.0, 1.0, 1.0)

func _draw() -> void:
	if s <= 0.0:
		return
	var cy := -H
	var a := clampf(ALPHA * fade, 0.0, 255.0) / 255.0
	for side in [-1.0, 1.0]:   # strip 1 up from the centre line, strip 2 mirrored down
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 7:
			var x: float = W * float(COLS[i]) * s
			var c := hsv(float(hue[i]))
			pts.append(Vector2(x, cy + side * H * s))   # far end (even vertex): alpha 0
			cols.append(Color(c.r, c.g, c.b, 0.0))
			pts.append(Vector2(x, cy))                  # centre line (odd vertex): alpha 200 f
			cols.append(Color(c.r, c.g, c.b, a))
		for k in pts.size() - 2:
			var e1 := pts[k + 1] - pts[k]
			var e2 := pts[k + 2] - pts[k]
			if absf(e1.cross(e2)) < 0.001:
				continue
			draw_polygon(PackedVector2Array([pts[k], pts[k + 1], pts[k + 2]]), PackedColorArray([cols[k], cols[k + 1], cols[k + 2]]))

func _sparkle() -> void:
	var sp := HealSparkle.new()
	sp.position = position + Vector2(0.8 * randf_range(-W * s, W * s), -randf_range(0.0, 10.0))
	sp.vy = -randf_range(40.0, 80.0)
	sp.ay = -0.2 * sp.vy
	sp.life = randf_range(2.0, 4.0)
	sp.anim = 0x1e   # + rand(0, 1), which is always 0 (0x825c08c8 never gives its upper bound)
	sp.scale = Vector2.ONE * randf_range(0.2, 0.5)
	sp.z_index = z_index + 1
	(get_parent() if get_parent() != null else self).add_child(sp)


## Heal sparkle (class 0x82507300, vtable 0x821edcf8): p_com00 anim 0x1e / 0x1f looped at anim speed 0.3, additive, rising and slowing, alpha = clamp(life - age, 0, 1).
## Frees itself at the end of its life (it outlives the zone, as in the exe).
class HealSparkle extends StepSprite:
	const DIR := "res://assets/fx/common/com00"
	static var _sf: SpriteFrames = null
	static var _mat: Material = null
	var vy := 0.0
	var ay := 0.0
	var life := 3.0
	var anim := 0x1e
	var age := 0.0

	func _ready() -> void:
		if not FileAccess.file_exists(DIR + "/object.json"):
			return
		if _sf == null:
			_sf = OpdLoader.load_object(DIR)
			_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
		sprite_frames = _sf
		material = _mat
		centered = false
		var n := "a%03d" % anim
		sprite_frames.set_animation_loop(n, true)
		speed_scale = 0.3
		frame_changed.connect(_place)
		play(n)
		_place()

	func _place() -> void:
		if sprite_frames != null:
			offset = sprite_frames.get_meta("offsets")[animation][frame]

	func _physics_process(dt: float) -> void:
		super(dt)
		dt = minf(dt, Player.DT_MAX)
		age += dt
		if age > life:
			queue_free()
			return
		vy += ay * dt
		position.y += vy * dt
		modulate.a = clampf(life - age, 0.0, 1.0)
