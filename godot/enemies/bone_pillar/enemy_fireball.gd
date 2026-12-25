# Bone Pillar fireball: shot class "honeb" (vtable 0x821ec4e0, update 0x824da3b0), docs/enemies/honeb.md "Fireball".
# Same interface as EnemyBone for player_damage.gd (harmful, dead, atk, flags, hit_rects()).
# Speed 300 px/s straight along the facing, lives up to 10 s (0x82103b00), step cap 8 px (CONFIRMED constants, 300 = px/s INFERRED).
# Sprite = p_honeb anim 5 (frames 17..20, 64x16, INFERRED from the frame shapes). Damage = owner ATK (CONFIRMED: base shot ctor 0x82481d60, +0x110 = owner +0xa8; shots get their power
# from the owner: setup vt+0x08 0x824da258 stores +0x110 = 0x82533878(owner) = owner ATK, CONFIRMED; it also picks anim 5, CONFIRMED).
# Update 0x824da3b0 (traced 2026-10-18): state 0 plays cue SE_EN_HONEBASHIRA_KAENDAN at the shot (0x825993b0, string 0x821ec4c0)
# and sets vx = 300*facing; state 1 spawns a fire effect (0x824d9eb0 -> burst emitter 0x82228780 of 2 flame blobs, FxBlob.fire_trail) every 0.1 s at
# position - (20*facing, 0) and after 10 s goes to state 2: x scale +0x17c (vt+0x54) 1 -> 0 at 8/s, then dead. CONFIRMED flow.
# Draw 0x824da8e8 (read 2026-11-07): the sprite twice at the shot point, depth base + 65.536 with x scale +0x17c and base + 131.07 with 0.8 of it, both opaque
# (0x821c497c). Wall: the base shot integrator 0x824823a0 probes the tile at the shot point after each move; a solid tile (thin one-way rows
# with bit 0x10 / 0x20 excluded) calls 0x82482ac0 -> vt+0x6c = 0x824da878 (state 2: stop, fade). Godot: the stage solid test at the point.
# Depth base 0x8292b0d0 = 10000 (static init 0x82839d88 <- 0x8292b0bc = 5000 + 5000): both draws are on layer 3 between the enemy parts (10000 + index x
# 0.001) and the players (15000+): DrawOrder.ENEMY_FIRE (was in front of the players).
# Glow (state 0, listing 0x824da6f8..0x824da848, 2026-11-08): a 0x4c-byte draw object, vtable 0x821eb500 (shared with Alucard's Dark Inferno), holding the
# shot's own sprite (+0x3c); state 0 first sets that sprite's optcam amount +0x4c and power +0x50 to 1.0. Fields: depth +4 = 10000 - 2 x 65.536, layer +0x30
# = 5 (vt+0x38), scale +0x2c / +0x40 = 1.5 (vt+0x28), anim +0x44 = 5, flip +0x46 = shot +0x168, blend +0x48 = 1 (additive). Its draw 0x822348e8 (vt+0x10)
# draws the borrowed sprite for one call with shader index +0x5c = 5 (dchd_opd_optcam: 0x823d2648 swaps the UVs for the quad's screen corners, 0x823d1938
# binds the "Captured" screen texture) and restores it. The shot's draw moves it to the shot point (vt+0x18) every frame; the dtor 0x824da1f8 and vt+0xc
# 0x824da360 release it, so it lives as long as the shot and never fades (optcam has no colour input). Godot: `glow` (Optcam, additive, amount 1, power 1).
# Hit / wall slot 0x824da878 (player hit via the after-hit slots, wall via 0x82482ac0): state 2 + a fire trail 0x824d9eb0 at the shot point + 0x824da0a8 = a
# burst emitter (radius 10, 0.25 s, 1 object, layer 5) of one p_com00 flame (factory 0x824d9fc8: type 0, vel (0, -0.5), accel (0, frand(-400, -100)),
# layer 5). Godot spawns both once per event; whether the integrator 0x824823a0 re-calls the slot every update while the stopped shot sits in the wall
# tile (it probes the tile each update) is not traced past 0x82482ac0.
class_name EnemyFireball extends Node2D
const SPEED := 300.0
const LIFETIME := 10.0
const TRAIL_EVERY := 0.1         # 0x821037d8
const FADE := 8.0                # 0x821c0328
const BOX := Rect2(-6, -5, 34, 10)   # frames 17..20 box (art faces right... mirrored by facing)
var facing := 1
var atk := 0.0
## The fireball carries fire damage and gains the target bit for an enemy owner.
var flags: int = 0x40000109
var age := 0.0
var trail_t := 0.0
var fade := 1.0                  # +0x17c: x scale
var trails := 0
var broken := false              # a player hit: vt+0x7c / 0x80 / 0x84 = 0x824da878 -> state 2 (stops, fades), +0xc0 = 0
var _cued := false
var harmful := true
var dead := false
var spr: AnimatedSprite2D = null
var spr2: AnimatedSprite2D = null   # the second draw (0.8 as wide, in front)
var glow: AnimatedSprite2D = null   # glow object 0x821eb500
var glow_mat: ShaderMaterial = null
const GLOW_SCALE := 1.5            # vt+0x28(0x821c67c8)
const GLOW_AMOUNT := 1.0           # sprite +0x4c / +0x50 = 0x82102fdc (state 0)
const GLOW_POWER := 1.0
var is_solid: Callable = Callable()
var wall_hit := false

func setup(dir: String, sf: SpriteFrames, mat: Material) -> void:
	var d := build_draws(self, sf, mat, facing)
	spr = d[0]
	spr2 = d[1]
	glow = d[2]
	glow_mat = d[3]

# The class's draws, shared with Charlotte's Fireball (the same exe class "honeb", vtable 0x821ec4e0): anim 5 twice (draw 0x824da8e8: depth 10065.536 with
# x scale +0x17c, 10131.07 with 0.8 of it, both opaque) and the glow object 0x821eb500. Sets owner.z_index. Returns [spr, spr2, glow, glow_mat].
static func build_draws(owner: Node2D, sf: SpriteFrames, mat: Material, face: int) -> Array:
	var add: Material = mat   # state 0 (0x824da3b0) vt+0xb8(1): the ball itself is additive too
	if mat is ShaderMaterial:
		add = mat.duplicate()
		(add as ShaderMaterial).shader = OpdLoader.SHADERS[OpdLoader.BLEND_ADD]
	var a := StepSprite.new()
	a.sprite_frames = sf
	a.material = add
	a.centered = false
	owner.add_child(a)
	a.play("a005")
	var o: Vector2 = sf.get_meta("offsets")["a005"][0]
	a.flip_h = face < 0
	a.position = Vector2(SpriteFlip.mirror_x(o.x, 64, face < 0), o.y)   # 64 px art width
	var b := StepSprite.new()
	b.sprite_frames = sf
	b.material = add
	b.centered = false
	b.flip_h = a.flip_h
	b.position = a.position
	b.z_index = 1
	owner.add_child(b)
	b.play("a005")
	owner.z_index = DrawOrder.ENEMY_FIRE
	var g := StepSprite.new()
	g.sprite_frames = sf
	g.centered = false
	g.flip_h = a.flip_h                # +0x46 = shot +0x168, the same flip as the shot's own draw
	g.scale = Vector2(GLOW_SCALE, GLOW_SCALE)   # the sprite matrix scales about the draw point (the shot point)
	g.position = a.position * GLOW_SCALE
	var gm := Optcam.material(mat, GLOW_AMOUNT, GLOW_POWER, OpdLoader.BLEND_ADD)
	g.material = gm
	g.z_as_relative = false
	g.z_index = DrawOrder.FRONT - 1    # layer 5, depth 9868.9: behind the other layer-5 enemy parts (10000 + index x 0.001)
	owner.add_child(g)
	g.play("a005")
	a.set_meta("x0", a.position.x)
	b.set_meta("x0", b.position.x)
	squeeze(a, b, 1.0)
	return [a, b, g, gm]

## +0x17c goes to the parts' X SCALE (vt+0x54 `0x8225c168`), 0.8 of it for the second draw; both opaque, scaled about the shot point. The glow keeps its size.
static func squeeze(a: Node2D, b: Node2D, f: float) -> void:
	for s in [[a, f], [b, f * 0.8]]:
		if s[0] != null:
			s[0].scale.x = s[1]
			s[0].position.x = float(s[0].get_meta("x0")) * s[1]

## A co-op client's copy of the host's fireball (StageObjects.spawn_net_shot: `new()` + variables, no `setup`) builds the same draws from the honeb object.
## Its process is off (the host drives it), so the glow quad is refreshed when the glow draws.
func _ready() -> void:
	if spr != null:
		return
	var dir: String = CharlotteFireball.DIR
	if not FileAccess.file_exists(dir + "/object.json"):
		return
	setup(dir, OpdLoader.load_object(dir), OpdLoader.make_material(dir))
	glow.draw.connect(_process.bind(0.0))

func _process(_dt: float) -> void:
	Optcam.update_quad(glow, glow_mat)

func _break_effects() -> void:
	break_effects(get_parent(), position)

# 0x824da878 effects: fire trail 0x824d9eb0 at the shot point and one layer-5 flame from the burst emitter 0x824da0a8.
static func break_effects(par: Node, position: Vector2) -> void:
	if par == null:
		return
	FxBlob.fire_trail(par, position)
	FxBurst.start(par, position, 10.0, 0.25, 1, func(p: Vector2) -> void:   # factory 0x824d9fc8
		var f := FxSprite.spark(par, 0, p)
		if f != null:
			f.vel = Vector2(0.0, -0.5)
			f.accel = Vector2(0.0, randf_range(-400.0, -100.0))
			f.z_index = DrawOrder.FRONT)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if not _cued:
		_cued = true
		SePlayer.enemy_play_cue(self, "SE_EN_HONEBASHIRA_KAENDAN", position)
	age += dt
	if not broken:
		position.x += clampf(SPEED * dt, 0.0, 8.0) * facing
		if ShotTileHit.touch(is_solid, position) != 0:   # 0x824823a0 tile probe -> 0x82482ac0 -> vt+0x6c 0x824da878
			ShotTileHit.once(self, position)
			broken = true
			harmful = false
			wall_hit = true
			_break_effects()
	if age < LIFETIME and not broken:
		trail_t += dt
		if trail_t > TRAIL_EVERY:
			trail_t = 0.0
			trails += 1
			if get_parent():
				FxBlob.fire_trail(get_parent(), position - Vector2(20 * facing, 0))   # 0x824d9eb0: 2 flame blobs (combat/fx_blob.gd)
	else:
		fade -= FADE * dt
		squeeze(spr, spr2, maxf(fade, 0.0))   # state 2: the ball narrows to nothing, 8 / s
		if fade <= 0.0:
			dead = true
			visible = false
			queue_free()

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	return [Rect2(position + Vector2(SpriteFlip.mirror_x(BOX.position.x, BOX.size.x, facing < 0), BOX.position.y), BOX.size)]

# Breakable (rule 9, SHOT_FLAGS.md): the load slot 0x824da258 ORs 8 into +0xb0 for an enemy owner, and the shot's after-hit slot is the base 0x82484918, which for a
# player's attack calls vt+0x7c / 0x80 / 0x84 = 0x824da878: state 2 (narrows to nothing), velocity 0, +0xc0 = 0 (no more hit region). So a hit stops it and it narrows away harmless.
func hurt_rect() -> Rect2:
	var r := hit_rects()
	return r[0] if not r.is_empty() else Rect2(Vector2(-1e9, -1e9), Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if not broken and not dead:
		broken = true
		harmful = false
		_break_effects()
	return 0.0

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED vt+0x7c 0x824da878): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x824da8e0 -> 0x824da878): it stops and fades (FI-P1).
func on_player_hit() -> void:
	on_guarded()
