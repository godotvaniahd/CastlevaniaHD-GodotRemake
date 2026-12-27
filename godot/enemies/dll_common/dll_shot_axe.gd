# The Origins armor's thrown axe = dllshotFCaxe (docs/enemies/DLL_FCaxe.md; registry key (type 0, id 0x3d) from the shot DLL descriptor 0x839919c0). DLL code (base 0x83980000,
# decompile re/dllshotFCaxe_decompiled.c, annotated _scratch/dllshot/shotFCaxe.c): Init 0x83991ad0, Update 0x83991e38, owner-dead check vt+0x20 0x83991e08, hit slots
# vt+0x38 / +0x40 / +0x48 0x83992090. Sprites = the OWNER's OPD (FCarmor anim 2 "axe", frame 5, box (-5, -6, 9, 9)); part 1 = FCcommon anim 2 (pop flame).
#   state 0: v = (dir 80, 0) for 1.6 s; 1: vx -= dir x 533.33 dt for 0.3 s (80 -> -80); 2: v = (-dir 80, 0) until it is back at the owner:
#   (x - owner.x) dir < 0, owner.y - 28 < y < owner.y, and the owner not dead -> state 5 (removed); 3: v = 0, part 0 hidden, flame (part 1) -> 4 waits for the anim end -> 5 removed.
#   life += dt: > 10 s and state < 3 -> state 3. A hit (vt+0x38 / +0x40 / +0x48: flag +0x328 = 1, once; velocity 0; hit box off) -> state 3 at the next Update.
# Spec (FCaxe 0x88091b80): position (x, y - 5 or y - 23), velocity 0, flags 0x4000002a (bit 3: breakable), power = the owner's vt+0x260, life 5. State 6 (gravity arc, vy -330)
# belongs to the player-owned axe (host vt+0x57c): not built.
# Hit slots (read 2026-11-15, host shell 0x821ea188, DLC_ENEMIES.md "Shot hit slots"): vt+0x38 = tile contact (shell vt+0x6c 0x82490b28), vt+0x48 = hit by a player
# attack (shell 0x82484918 message 1 -> vt+0x84), vt+0x40 = a flag-0x10 region (either side), vt+0x44 = its own attack hit a body (player contact) = the stub 0x83999f78:
# the axe pops on tiles, player attacks and 0x10 regions and flies on through the player it hurts. The owner point (+0x48 / +0x4c) = the owner's position
# (shell 0x8248faf8, CONFIRMED 2026-11-13).
class_name DllShotAxe extends DllShotBase
const DIR := "res://assets/enemies_dlc/02/dll_fcarmor/fcarmor"
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const POP_ANIM := "a002"      # FCcommon anim 2 (fire small), once on part 1
const SPEED := 80.0           # UNK 0x83981d10
const OUT_T := 1.6            # UNK 0x83981d40
const DECEL_T := 0.3          # UNK 0x83981d18
const DECEL := 533.3333       # UNK 0x83981d3c
const LIFE := 10.0            # DAT 0x83981ce4
const CATCH_DY := 28.0        # UNK 0x83981d38 (-28)
const BOX := Rect2(-5, -6, 9, 9)   # frame 5 box 0
# Player owner (init 0x83991ad0, SO-D1): state 6, v = (60 dir, -330) (table 0x83981cf4), vy += 640 dt (0x83981d0c, no cap); pops on a tile / after 10 s; pierces what it hurts.
const PLAYER_STATE := 6
const PLAYER_V := Vector2(60.0, -330.0)
const PLAYER_V_CHILD := [Vector2(60.0, -330.0), Vector2(100.0, -310.0), Vector2(140.0, -290.0)]   # table 0x83981cf4 by child index (SO-B2-D1b)
const PLAYER_GRAVITY := 640.0

var vel := Vector2.ZERO
var atk := 0.0
var power := 0.0              # player mode (Soma's R. Axe-Man soul): the hit power the soul host reads
var flags := 0x4000002a
var dir := 1.0                # +0x324: +1 when the spec facing flag is 0
var state := 0                # +0x318
var t_phase := 0.0            # +0x31c
var life := 0.0               # +0x320
var hit_flag := false         # +0x328
var hit_once := false         # +0x329
var owner_node: Node2D = null # the spawner (position = +0x48 / +0x4c, INFERRED)
var owner_dead: Callable = Callable()   # the owner's byte +0x44e8 (spec word 7 pointer), set in the owner's death state
var is_solid: Callable = Callable()   # unit tests without a stage (hit == null)
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false
var _owner_gone := false      # +0x32a

static func make(at: Vector2, p_left: bool, p_atk: float, p_owner: Node2D, p_dead: Callable, rng: RandomNumberGenerator) -> DllShotAxe:
	var a := DllShotAxe.new()
	a.position = at
	a.dir = -1.0 if p_left else 1.0
	a.atk = p_atk
	a.owner_node = p_owner
	a.owner_dead = p_dead
	a._fx_mirror = rng.randi_range(0, 999) < 500
	return a

## Soma's R. Axe-Man soul (SO-B2-D1b): the host pushes `extra_axes(level)` more axes (child 1 / 2) besides the main one (child 0); power = soul damage, flags 0x80020022.
static func extra_axes(level: int) -> int:   # rank = level - 1 at the DLL init: > 3 -> 1 (rank 4..7), 2 (rank 8)
	return 0 if level - 1 <= 3 else (1 if level - 1 < 8 else 2)

static func make_player(at: Vector2, facing: int, dmg: float, child := 0) -> DllShotAxe:
	var a := DllShotAxe.new()
	a.position = at
	a.dir = -1.0 if facing < 0 else 1.0
	a.atk = dmg
	a.power = dmg
	a.flags = 0x80020022
	a.state = PLAYER_STATE
	var v: Vector2 = PLAYER_V_CHILD[clampi(child, 0, 2)]
	a.vel = Vector2(v.x * a.dir, v.y)
	return a

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	_sf = OpdLoader.load_object(DIR)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	_sf.set_animation_loop("a002", true)
	add_child(spr)
	spr.play("a002")
	_place()

func _flip_h() -> bool:   # part 0 +0x30 = 2 when dir <= 0
	return dir <= 0.0

func _place() -> void:
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	var tex := _sf.get_frame_texture(spr.animation, spr.frame)
	var w := float(tex.get_width()) if tex else 0.0
	spr.flip_h = _flip_h()
	spr.position = Vector2(-(o.x + w) if _flip_h() else o.x, o.y)

func box_local() -> Rect2:
	var x := BOX.position.x
	if _flip_h():
		x = -(x + BOX.size.x)
	return Rect2(x, BOX.position.y, BOX.size.x, BOX.size.y)

func hit_rects() -> Array:
	if dead or not harmful or (state >= 3 and state != PLAYER_STATE):
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable (hit flags 0x4000002a have bit 3). The hit slots set the flag -> state 3 (pop).
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_hit()
	return 0.0

func _hit() -> void:   # 0x83992090: once; flag +0x328, velocity 0, hit box off
	if hit_once:
		return
	hit_once = true
	hit_flag = true
	vel = Vector2.ZERO
	harmful = false

func _pop() -> void:   # state 3: part 0 hidden, part 1 (the flame) shown, then state 4
	_build()
	vel = Vector2.ZERO
	spr.visible = false
	harmful = false
	fx = DllPuff.new()   # co-op: a DllPuff child (enemy-script node) streams to clients as a world sprite (NetVisuals _world_root_ok)
	var fsf := OpdLoader.load_object(COMMON_DIR)
	fsf.set_animation_loop(POP_ANIM, false)
	fx.sprite_frames = fsf
	fx.material = OpdLoader.make_material(COMMON_DIR)
	fx.centered = false
	fx.z_index = 1
	add_child(fx)
	fx.frame_changed.connect(_place_fx)
	fx.animation_finished.connect(func() -> void: _fx_done = true)
	fx.play(POP_ANIM)
	_place_fx()
	state = 4

func _owner_pos() -> Vector2:
	return owner_node.position if owner_node != null and is_instance_valid(owner_node) else position

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	if state >= 4 and state != PLAYER_STATE:
		if _fx_done:
			dead = true
			queue_free()
		return
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 moves by the previous update's v first, the DLL update follows, then one tile test
	# vt+0x20 0x83991e08: the owner's flag byte set -> +0x32a
	if not _owner_gone and ((owner_dead.is_valid() and owner_dead.call()) or (owner_node != null and not is_instance_valid(owner_node))):
		_owner_gone = true
	if not hit_flag:
		pass
	else:
		hit_flag = false
		state = 3
	life += dt
	if life > LIFE and (state < 3 or state == PLAYER_STATE):
		state = 3
	match state:
		0:
			vel = Vector2(dir * SPEED, 0.0)
			t_phase += dt
			if t_phase > OUT_T:
				state = 1
				t_phase = 0.0
		1:
			t_phase += dt
			vel.x -= dir * dt * DECEL
			if t_phase > DECEL_T:
				state = 2
				t_phase = 0.0
		2:
			vel.x = -dir * SPEED
			if not _owner_gone:
				var o := _owner_pos()
				if (position.x - o.x) * dir < 0.0 and position.y - o.y < 0.0 and position.y - o.y > -CATCH_DY:
					state = 5
		3:
			vel = Vector2.ZERO
			_pop()
			return
		PLAYER_STATE:
			vel.y += PLAYER_GRAVITY * dt
			vel = shell_cap(vel)
	if state == 5:   # vt+0x158: removed
		dead = true
		queue_free()
		return
	if (state < 3 or state == PLAYER_STATE) and _shell_tile_hit(position + vel * dt):   # tile offset +0x6c = v dt (0x8399205c): one step ahead; base update tile test -> DLL vt+0x38 = 0x83992090
		_hit()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)
