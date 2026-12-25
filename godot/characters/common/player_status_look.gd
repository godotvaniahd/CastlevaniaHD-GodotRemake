class_name PlayerStatusLook extends Node2D
## Player ailment status look: effect object 0x8222c8f8 (ctor, update 0x8222cbe8, draw 0x8222cfa0; docs/PLAYER_AILMENTS.md 6, CONFIRMED 2026-11-15).
## An additive re-draw of the owner's own body frame (same position, frame and mirror every frame) tinted by four rotating corner colours:
## colour 0x821de410 + 3 x type = type 1 (poison) ff00ff, type 2 (curse) ffff00. Life 1.5 s: fade-in 0.2 L, hold, fade-out 0.2 L, then the object ends.
## PlayerAilments creates the next one whenever the previous is gone and an ailment look is on. It is a child of the player (freed with it) and frees itself
## when the ailment look goes away (status 4) or the player dies.
## The same object is the glow of a heal (0x824530c0, handle +0x9e4): type 0 (HP) 00ff00, type 3 (MP) 0000ff, one life; a further heal while it runs starts the fade-in again
## from the present strength and takes the new colour (+0x48, +0x74).
const LIFE := 1.5                         # +0x78 (DAT_821c67c8)
const COLOURS := {0: Color(0, 1, 0), 1: Color(1, 0, 1), 2: Color(1, 1, 0), 3: Color(0, 0, 1)}
const HEAL_HP := 0
const HEAL_MP := 3
const ALPHA_HI := 192.0 / 255.0           # corner alpha 192 f
const ALPHA_LO := 16.0 / 255.0            # 16 f
const RATE0 := 0.1                        # +0x7c start; each corner step is 0.25 x +0x7c
const RATE_GROW := 0.3                    # +0x7c grows by 0.3 / s once t >= 0.5 L

var player                                # owner (Player)
var type := 1                             # +0x74: 0 heal, 1 poison, 2 curse, 3 MP
var heal := false                         # the glow of a heal: does not depend on an ailment
var t := 0.0
var f := 0.0                              # fade factor 0..1
var corner := 0                           # start corner k (0..3)
var step_t := 0.0                         # +0x44
var rate := RATE0                         # +0x7c
var _mat: ShaderMaterial = null

static func spawn(p, look_type: int) -> PlayerStatusLook:
	var l := PlayerStatusLook.new()
	l.player = p
	l.type = look_type
	p.add_child(l)
	return l

## The number over the player and the glow of a heal (0x8244e268 / 0x8244e3c8 with flag 1): every positive HP heal, and the MP of a used item.
static func healed(p: Node, amount: int, mp := false) -> void:
	if amount < 1 or not p.has_method("body_rect") or p.get_parent() == null:
		return
	DamageNumber.spawn_player(p, amount, DamageNumber.ROW_MP if mp else DamageNumber.ROW_HEAL)
	if not p is Player or p.dead or p.stone or p.spr == null or SkeletonForm.is_skeleton(p) or int(p.equip_stat.get(0x23, 0)) > 0:   # gate 0x82453440
		return
	for c in p.get_children():
		if c is PlayerStatusLook and c.heal and not c.is_queued_for_deletion():
			c.t = 0.0
			c.type = HEAL_MP if mp else HEAL_HP
			return
	spawn(p, HEAL_MP if mp else HEAL_HP).heal = true

func _ready() -> void:
	var src: ShaderMaterial = player.spr.material as ShaderMaterial
	if src != null:   # the indexed bake's palette through the additive shader (sprite +0x8c = 1)
		_mat = ShaderMaterial.new()
		_mat.shader = OpdLoader.SHADERS[OpdLoader.BLEND_ADD]
		_mat.set_shader_parameter("palette", src.get_shader_parameter("palette"))
		_mat.set_shader_parameter("palette_offset", src.get_shader_parameter("palette_offset"))
		material = _mat
	else:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m

func _process(dt: float) -> void:
	advance(dt)
	queue_redraw()

## One update (0x8222cbe8). Returns false once the object has ended (it frees itself).
func advance(dt: float) -> bool:
	var pa = player.ailments if player != null and is_instance_valid(player) else null
	if pa == null or (pa.status == 4 and not heal) or player.dead or player.stone:   # owner or ailment gone
		queue_free()
		return false
	t += dt
	if t >= LIFE:
		queue_free()
		return false
	if t < 0.2 * LIFE:
		f = maxf(f, t / (0.2 * LIFE))
	elif t < 0.8 * LIFE:
		f = 1.0
	else:
		f = (LIFE - t) / (0.2 * LIFE)
	if t >= 0.5 * LIFE:
		rate += RATE_GROW * dt
	step_t += dt
	var span := 0.25 * rate
	if step_t >= span:
		step_t -= span
		corner = (corner + 1) % 4
	return true

## Corner alphas by corner index 0..3 (TL, TR, BR, BL): the cycle {192 f, 16 f, 0, 0} rotates, u blends one step to the next (0x8223c638, the lerp reading is INFERRED).
func corner_alphas() -> Array:
	var u := clampf(step_t / (0.25 * rate), 0.0, 1.0)
	var a := [0.0, 0.0, 0.0, 0.0]
	a[corner % 4] = lerpf(ALPHA_HI * f, ALPHA_LO * f, u)
	a[(corner + 1) % 4] = lerpf(ALPHA_LO * f, 0.0, u)
	a[(corner + 2) % 4] = 0.0
	a[(corner + 3) % 4] = lerpf(0.0, ALPHA_HI * f, u)
	return a

func _draw() -> void:
	var spr: AnimatedSprite2D = player.spr
	if spr == null or not spr.visible or spr.sprite_frames == null:
		return
	var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	if tex == null:
		return
	var sz := tex.get_size()
	var o := spr.position
	var pts := PackedVector2Array([o, o + Vector2(sz.x, 0), o + sz, o + Vector2(0, sz.y)])
	var uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	if spr.flip_h:
		uv = PackedVector2Array([Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)])
	var base: Color = COLOURS.get(type, Color(1, 1, 1))
	var al := corner_alphas()
	var cols := PackedColorArray()
	for i in 4:
		cols.append(Color(base.r, base.g, base.b, al[i]))
	draw_polygon(pts, cols, uv, tex)
