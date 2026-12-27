# Minotaur rock (class 0x824ee250, vtable 0x821ecca0, base shot 0x82481d60 "mg"), docs/enemies/minoHD.md "Rocks". The dig (state 5)
# spawns one per frame from sprite tick 100, six in all, through vt+0x6c 0x82337340: at part 0 + (30 facing, 35), velocity
# (facing frand(5, 100), frand(0, 100) - 300), power = Minotaur ATK. Same interface as EnemyBone for player_damage.gd (harmful, dead, atk,
# flags, hit_rects()) plus the breakable target pair hurt_rect() / take_player_hit() (rule 9: the ctor ORs 8 into +0xb0).
# CONFIRMED (read 2026-10-31): load 0x824ee398 = skill OPD p_mg06 frame rand(0, 4) + 3; update vt+0x64 0x824ee470: angle +0x190 starts at
# frand(0, 360) deg, spin rate +0x194 = 0.05 (-0.05 when vx > 0), angle += frand(0.1, 1.5) x rate x 0.5 per frame; vy += 5 per frame; harmful
# (+0x1b0 / +0xc0) only until the first bounce; after it: harmless, up to 3 smoke puffs one per frame at the rock (vt+0x90 0x824eed50 =
# p_com00 smoke 0x8222dd18: life frand(0.2, 0.8), scale frand(0.1, 0.4) -> frand(1.0, 1.5), rise frand(16, 24)), colour (v, v, v, v),
# v = 255 - 8 per frame; gone at age > 10 s or once the fade passes 254. Floor (vt+0x94 sets +0x1b1, the Minotaur always calls it):
# falling with a floor 10 px below -> contact vt+0x6c 0x824eea70: bounce count n += 1, spin rate / n, vx x 0.4 and vy x -0.1
# (n > 2: x 0.33 / n and x -0.03 / n). Hit (vt+0x30 0x824d8138, either side) -> vt+0x84 0x824eeea8: n += 1, velocity x -0.5, harmless.
# INFERRED: the surface reflect 0x82483d08 before the damping (vy taken as the fall speed),
# room-edge contacts (40 px ahead) not built, per-frame steps run once per physics frame.
class_name EnemyMinoShot extends EnemyProjectile
const SPR := "res://assets/fx/skill/mg/mg06"
const HALF := 5.0             # box +-5 (0x824ee890, 0x821f8a10)
const G_FRAME := 5.0          # vy += 5 per frame (0x821f8a10 lanes)
const BASE_G := 9.8           # base gravity 0x824822b8 while +0x106: T += dt, vy += 9.8 T per frame
const LIFE := 10.0            # 0x82103b00
const FADE_STEP := 8          # alpha -= 8 per frame after the first bounce
# vel: +0x44
# atk: +0x110
var flags := 0x4000000a       # +0xb0 | 8: a target for the player's attacks
## HitCheck supplies the attacking region and its owner's knock together.
## A missing owner skips the push, while a valid zero knock reverses velocity.
var hit_knock: float = -1.0
var hit_vec: Vector2 = Vector2.ZERO
var hit_from: Vector2 = Vector2.ZERO
var age := 0.0                # +0x188
var started := false          # +0x17c: the first update only sets the rock up
var g_on := false             # +0x106: the shot base's own gravity, on after a knock
var g_t := 0.0                # +0x108
var angle := 0.0              # +0x190
var spin := 0.05              # +0x194
var bounces := 0              # +0x180
var fade := 0                 # +0x1a8
var puffs := 0                # +0x198: smoke puffs made after the first bounce (max 3)
var frame := 3
var stage_hit: StageHit = null   # PC-O3: the stage (set by EnemyMinotaur._rock); null = no base-tick tile contact
var launch_room := -1            # PC-O3: shell +0x15f, the room under the spawn point on the first update
var rng := RandomNumberGenerator.new()
var _spr: Sprite2D = null

func launch(at: Vector2, v: Vector2, power: float) -> void:
	position = at
	vel = v
	atk = power
	rng.randomize()
	frame = rng.randi_range(0, 3) + 3   # rand(0, 4) top excluded
	angle = rng.randf_range(0.0, 360.0) * 0.017453292
	spin = -0.05 if vel.x > 0.0 else 0.05

func _ready() -> void:
	z_index = DrawOrder.WEAPON
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR + "/object.json")) if FileAccess.file_exists(SPR + "/object.json") else null
	if data != null:
		var f = data.frames[frame]
		_spr = Sprite2D.new()
		_spr.texture = load(SPR + "/" + f.png)
		_spr.material = OpdLoader.make_material(SPR)
		_spr.centered = false
		_spr.offset = Vector2(f.ox, f.oy)
		add_child(_spr)

## One game frame in the original's order: own update (with the floor probe), base gravity, move, tile contact.
func step() -> void:
	if dead:
		return
	if launch_room < 0 and stage_hit != null:
		launch_room = stage_hit.room_px(position)
	if started:
		_update()
		if dead:
			return
	started = true
	if g_on:
		g_t += 1.0 / 60.0
		vel.y += BASE_G * g_t
	position += vel / 60.0
	if _base_tile_contact():   # PC-O3: base tick 0x824823a0 -> contact check 0x82482ac0 (+0x15e = 1) -> vt+0x6c
		_floor_bounce()

func _update() -> void:   # vt+0x64 0x824ee470
	age += 1.0 / 60.0
	harmful = bounces == 0
	vel.y += G_FRAME
	angle += rng.randf_range(0.1, 1.5) * spin * 0.5
	if bounces != 0:
		if puffs < 3:   # vt+0x90 0x824eed50 at the rock, one per frame
			puffs += 1
			FxSprite.smoke(get_parent(), position, rng.randf_range(0.2, 0.8), rng.randf_range(0.1, 0.4), rng.randf_range(1.0, 1.5), rng.randf_range(16.0, 24.0))
		fade += FADE_STEP
		var v := clampf((255.0 - fade) / 255.0, 0.0, 1.0)   # colour (v, v, v, v): darkens as it fades
		modulate = Color(v, v, v, v)
	rotation = -angle   # part angles are counter-clockwise: moving right it rolls clockwise
	if vel.y > 0.0 and _floor_below():
		_floor_bounce()
	if age > LIFE or fade > 254:
		_end()

## The rock's own floor probe (+0x1b1), 10 px below it, before the move.
func _floor_below() -> bool:
	if stage_hit != null:
		return stage_hit.floor_ofs(int(position.x), int(position.y + 10.0), false, true) != 0
	return is_solid.is_valid() and is_solid.call(position + Vector2(0, 10))

## PC-O3 (minoHD.md "Rock tile pre-check"): the rock point inside a non-zero cell the base filter passes (slope bits, or neither 0x10 nor 0x20; types 1 and 8 ignored)
## and the forward room trace passes -> vt+0x6c. The own floor probe (+0x1b1) stays unchecked.
func _base_tile_contact() -> bool:
	if stage_hit == null:
		return false
	var tt := stage_hit.shot_type(int(floor(position.x)), int(floor(position.y)))
	if tt == 0 or tt == 1 or tt == 8:
		return false
	return ShotTilePrecheck.passes(stage_hit, position, vel, launch_room)

func _floor_bounce() -> void:   # vt+0x6c 0x824eea70
	bounces += 1
	spin /= float(bounces)
	position.y += push_out(stage_hit, position, vel.y)
	var fx := 0.4
	var fy := -0.1
	if bounces > 2:
		fx = 0.33 / bounces
		fy = -0.03 / bounces
	vel = Vector2(vel.x * fx, vel.y * fy)
	if vel.y < 0.0:
		g_t = 0.0
	if absf(vel.x) <= 1e-5 or absf(vel.y) <= 1e-5:
		_end()

func _knock() -> void:   # vt+0x84 0x824eeea8
	bounces += 1
	vel *= -0.5
	g_on = true
	harmful = false

## Body contact uses the rock's direction and the struck player's knock.
func on_player_hit(knock: float = 0.0) -> void:
	if not dead:
		vel = guard_velocity(vel, knock)
		_knock()

func hurt_rect() -> Rect2:
	return Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick: bool = false) -> float:
	if not dead:
		if hit_knock >= 0.0:
			vel = hit_vec.normalized() * hit_knock if hit_knock > 0.0 and hit_vec != Vector2.ZERO else -vel
		hit_knock = -1.0
		_knock()
	return 0.0

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	return [hurt_rect()]

func _end() -> void:
	harmful = false
	dead = true
	visible = false
	queue_free()

func _physics_process(_dt: float) -> void:
	step()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824eeea8): the shot touched Alucard's guard region.
## AL-P3-2 (shield.md "Route order"): the velocity the guard route leaves: knock x unit(vel) while knock > 0 and vel != 0, else reversed.
static func guard_velocity(vel: Vector2, knock: float) -> Vector2:
	if knock > 0.0 and vel != Vector2.ZERO:
		return vel.normalized() * knock
	return -vel

func on_guarded(knock := 0.0) -> void:   # vt+0x84 0x824eeea8 on the new velocity (x -0.5)
	if not dead:
		vel = guard_velocity(vel, knock)
		_knock()

func on_guarded_second() -> void:
	on_guarded(0.0)
