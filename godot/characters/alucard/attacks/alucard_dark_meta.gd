# Dark Metamorphosis (dark magic 0, global id 1851): "Recover HP when you come in contact with blood" (darkmagicset o24 = 10 MP, damage 0).
# Path (CONFIRMED, default.xex title update): DLL cast push (category 4, anim 8) -> host factory 0x824886c0 id 0: alloc 0x1a8, ctor 0x8251d428 (vtable 0x821ee9f8,
# base 0x82534a18 category 2 id 0, no hit box, no sprite OPD). The object is an aura of the owner's own body frame, not a transformation:
# - Follow (vt+0x14 0x8251d778): each update timer += dt; > 120 s (0x821c3110) -> removed; the owner's DLL vt+0x428(0x20) true -> removed: for Alucard that is
#   dllAlucard 0x83011510 = "state is 0x25 or 0x26", i.e. Mist form (RB) ends the aura (CONFIRMED); drawn only while the owner's state +0x94c != 3; frame id +0x190
#   and flip +0x194 follow the owner.
# - Update (vt+0x?? 0x8251d998): state 0 pushes the first ring (scale 0.5, scale rate 1.5, alpha 1.0, alpha rate 1.5, 0x82580848) and sets the spawn timer 1/15 s
#   (0x82900af4); state 1: elapsed += dt, every 1/15 s one more ring up to 10; every ring grows scale += 1.5 dt and fades alpha -= 1.5 dt (0.667 s); a ring at alpha < 0
#   restarts while elapsed <= 3 s (0x821be748), else is done; all 10 done -> state 2: intensity = |sin(phase)|, phase += pi/2 per s (0x82900ac4), kept until removed;
#   state 3 fades the intensity at 0.5 per s (0x82103838) -> state 4 removed. MEASURED (Xenia log `alu_meta`, 3 casts): state 1 lasts 218 ticks (3.64 s), the
#   intensity follows |sin(pi/2 t)|, and state 3 starts on the tick the NEXT Dark Metamorphosis cast spawns its object (a recast fades the old aura out at 0.5/s from
#   its current intensity; the logged lives 318 / 364 ticks are cast-to-recast + fade, the 224-tick one is the log end), so the aura has no time limit besides 120 s.
# - Draw (0x8251dc10 / 0x823d2648): per live ring the owner's body frame with vertices scaled by the ring scale, vertex colour 0xFF000000 + alpha x 255
#   (RGBA, alpha in the low byte like the blood colours: RED; DAT_821df7cc = -255 makes the decompile's "-0x1000000 - a x -255" = 0xFF000000 + a x 255);
#   in state 2 one copy at scale 1 with 0x80000000 + intensity x 255 (dark red). The vertex colour replaces the frame colour: V's Xenia screenshot
#   (docs: CHARACTERS.md) shows a SOLID red (255, 20, 20) outline around the body, with the vertex colour gated by nonzero resolved alpha,
#   drawn here as a red silhouette (not the palette colours), behind the body.
# The heal ("blood contact", CONFIRMED 2026-10-25): blood droplets of slash / spear hits (BloodEffect, emitter 0x822287d8) that land in the body box while this
# object lives add 0.1 HP each, paid by message 0x112 when the blood ends (AlucardSpells.heal_blood).
# Host slot 2 with time 30 s (AL-P4-5, dark-metamorphosis.md step 5): WeaponArts.attach_slot / tick_aura_slot call host_remove() at 30 s, in Mist, while the body is hidden and on a recast
# (state < 3 -> state 3 at once, also from state 0 / 1); a dead / down / skeleton owner -> host_blocked(). State 3 draws no steady copy and no finished ring.
# INFERRED: additive blend (fits the screenshot's 255 / 20 / 20 over a dark wall), drawn behind the body.
class_name AlucardDarkMeta extends Node2D
const LIFE := 120.0
const RING_PERIOD := 1.0 / 15.0
const RING_COUNT := 10
const RING_RATE := 1.5
const RING_SCALE0 := 0.5
const RINGS_TIME := 3.0
const PULSE := 1.5708
const FADE_RATE := 0.5

class Ring:
	var scale := RING_SCALE0
	var alpha := 1.0
	var done := false

var player: Player = null
var t := 0.0
var elapsed := 0.0
var state := 0
var spawn_timer := RING_PERIOD
var rings: Array = []
var phase := 0.0
var intensity := 0.0
var dead := false
var cancel_press := false    # tests: end as if the owner entered Mist
var mat := ShaderMaterial.new()

func setup_aura(p: Player) -> void:
	player = p
	Player.attack_se(self, 0x17f, p.position)   # Start 0x8251d740: SE_PL_DARKMET
	mat.shader = preload("res://formats/palette_sprite_constcolor.gdshader")
	var pm := p.spr.material as ShaderMaterial
	if pm != null:
		mat.set_shader_parameter("palette", pm.get_shader_parameter("palette"))
		var po = pm.get_shader_parameter("palette_offset")
		mat.set_shader_parameter("palette_offset", int(po) if po != null else 0)
	material = mat
	z_index = -1   # behind the body

## The host's vt+0x5c reaction (`+0x16d`, update `0x8251d998`; slot 2 end, recast: MEASURED same tick as the new object): state < 3 -> state 3 at once. From state 2 the intensity
## falls from |sin(phase)| at 0.5 / s; from state 0 / 1 it is still 0 (ctor), so the node goes within the next frames. State 3 draws only the unfinished rings (frozen).
func fade_out() -> void:
	if state < 3:
		if state == 2:
			intensity = absf(sin(phase))
		state = 3

func _physics_process(delta: float) -> void:
	if dead or player == null:
		return
	var dt := minf(delta, Player.DT_MAX)
	t += dt
	var press: bool = cancel_press or (_mist_busy())   # vt+0x428(0x20): Mist states 0x25 / 0x26
	cancel_press = false
	if t > LIFE or press or player.dead:
		dead = true
		queue_free()
		return
	match state:
		0:
			rings.append(Ring.new())
			spawn_timer = RING_PERIOD
			state = 1
		1:
			elapsed += dt
			spawn_timer -= dt
			if spawn_timer < 0.0:
				spawn_timer = RING_PERIOD
				if rings.size() < RING_COUNT:
					rings.append(Ring.new())
			var done := 0
			for r in rings:
				if r.done:
					done += 1
					continue
				r.scale += RING_RATE * dt
				r.alpha -= RING_RATE * dt
				if r.alpha < 0.0:
					if elapsed > RINGS_TIME:
						r.done = true
					else:
						r.scale = RING_SCALE0
						r.alpha = 1.0
			if done == RING_COUNT:
				state = 2
		2:
			phase += PULSE * dt
			intensity = absf(sin(phase))
		3:
			intensity -= FADE_RATE * dt
			if intensity <= 0.0:
				dead = true
				queue_free()
				return
	queue_redraw()

func _draw() -> void:
	if player == null or not player.spr.visible or player.spr.sprite_frames == null:
		return
	var spr := player.spr
	if not spr.sprite_frames.has_animation(spr.animation):
		return
	var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	if tex == null:
		return
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var flip := spr.flip_h
	if state == 1 or state == 3:   # state 3 (host end / recast): no steady copy, finished rings skipped, unfinished rings keep their last frame (0x8251dc10)
		for r in rings:
			if r.done:
				continue
			_copy(tex, spr.position, w, h, flip, draw_scale(r.scale), Color(1.0, 0.0, 0.0, clampf(r.alpha, 0.0, 1.0)))   # 0xFF0000 + alpha
	elif state == 2:
		_copy(tex, spr.position, w, h, flip, draw_scale(1.0), Color(128.0 / 255.0, 0.0, 0.0, clampf(intensity, 0.0, 1.0)))

## DM-S1: every ring and the steady copy are drawn 1.01 x on top of their own scale (sprite scale +0x28 / +0x2c = 0x821dfc40).
const BASE_SCALE := 1.01
static func draw_scale(s: float) -> float:
	return s * BASE_SCALE

func _copy(tex: Texture2D, pos: Vector2, w: float, h: float, flip: bool, s: float, c: Color) -> void:
	# A negative rect width keeps rect.position as the left edge (the copy lands one width to the right: weapon-art row 17 render, facing left), so mirror with the transform instead.
	if flip:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-s, s))
		draw_texture_rect(tex, Rect2(Vector2(-(pos.x + w), pos.y), Vector2(w, h)), false, c)
	else:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
		draw_texture_rect(tex, Rect2(pos, Vector2(w, h)), false, c)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Mist (states 0x25 / 0x26) runs: the skill itself or the one the weapon arts wrap.
func _mist_busy() -> bool:
	var sk: CharacterSkill = player.skill
	if sk is WeaponArts:
		sk = (sk as WeaponArts).inner
	return sk is AlucardMist and sk.busy()

## Host slot-1 removal at the end of state 0x27 (vt+0x5c, `0x8251d998`: `+0x16d` and state < 3 -> state 3): the fade (AL-P2-1).
func host_remove() -> void:
	fade_out()

## Blocked state (hurt / death, vt+0x58): gone at once, no fade.
func host_blocked() -> void:
	dead = true
	queue_free()
