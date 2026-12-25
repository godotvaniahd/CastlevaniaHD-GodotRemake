# DLL shot (type 0xb, id 1) = `dllshotPSfishhshot` (The_One_Who_is_Many/dll/shot, base 0x83b00000; docs/enemies/DLL_PSfishh.md "Shots", docs/DLC_ENEMIES.md "Shot (0xb, 1)"),
# fired by DLL_PSfishh (spec {pos (x + dir x 24, y + 2), facing flag, power, flags 0x4000010a}). Decompile re/dllshotPSfishhshot_decompiled.c, annotated _scratch/dllshot/w/fishh.c.
# Sprite list 0 = data/enemy/DLL_PSfishh/p_fmhb.opd (the fish's own OPD): part 0 = anim 4 (frames 22..25, 2 ticks each, looped, flip 2 = mirrored about the shot point when
# dir >= 0: the art faces left), one box (61, 20, 15, 8) of the frame. Vtable 0x83b01d58: Init vt+0x10 0x83b11b98, Update vt+0x24 0x83b11cf8, and ONE handler 0x83b11ef0 in the
# four contact slots vt+0x38 (tile) / vt+0x40 (player contact) / vt+0x44 / vt+0x48 (player attack): hit box off, state 1.
#   Init: dir = -1 when the spec facing flag is set, else +1; v = (dir x 150, 0) (UNK 0x83b01cfc); part 0 anim 4 (vt+0x2cc(4, 1, 0)), layer 5, hit box on, SE 0x70 at the
#     shot point (vt+0x404(0x70)).
#   Update: a life clock counts dt; > 300 s (UNK 0x83b01d18) -> hit box off, state 1. State 1 (any contact or the 300 s): one effect record {type 1} at the shot point (the
#     class's p_com00 fire puff, anim 6 + rand(0..3)), then 3 records {type 5, colour 0xe0e0ff80, scales 0.5 / 0.7, 10} at the point + (frand(-4, 4), frand(-4, 4)), SE 0x37,
#     removed (vt+0x158) in the same update. The host moves the shot by v dt (mode 0, as DllShotFireball).
# Rule 9 (CLAUDE.md): BREAKABLE. Evidence: spec flags 0x4000010a have bit 3 (8) set, and the DLL binds its burst handler to vt+0x48 (the player-attack slot, the same slot the
# breakable Fuma fragments use) as well as the tile / contact slots.
# The burst records = {type 1, kind 0, blend 1} (DllPuff.record) and three of type 5 = the smoke ctor 0x8222dd18; tile contact = one point test after the move (0x824823a0 -> 0x82490b28).
class_name DllShotPsFishh extends DllShotBase
const DIR := "res://assets/enemies_dlc/04/dll_psfishh/fmhb"
const ANIM := "a004"          # fmhb anim 4
const SPEED := 150.0          # UNK 0x83b01cfc
const LIFE := 300.0           # UNK 0x83b01d18
const SE_FIRE := 0x70         # Init
const SE_BURST := 0x37        # burst
const JITTER := 4.0           # frand(-4, 4) of the three type 5 records

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000010a       # spec word 10: bit 3 = breakable by the player's attacks
var dir := 1.0
var state := 0                # +0x318: 0 flying, 1 burst
var life := 0.0
var is_solid: Callable = Callable()
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var puffs := 0                # effect records pushed by the burst (1 + 3)
var _sf: SpriteFrames
var _played_se := false

static func make(at: Vector2, face_left: bool, p_atk: float, p_rng: RandomNumberGenerator, p_flags := 0x4000010a) -> DllShotPsFishh:
	var s := DllShotPsFishh.new()
	s.position = at
	s.atk = p_atk
	s.flags = p_flags
	s.rng = p_rng
	s.dir = -1.0 if face_left else 1.0
	s.vel = Vector2(s.dir * SPEED, 0.0)
	return s

func _ready() -> void:
	_build()
	if not _played_se:
		_played_se = true
		SePlayer.play(SE_FIRE, position)

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	_sf = OpdLoader.load_object(DIR, true)   # per-frame pivot (67, 24) subtracted from offsets and boxes, as the fish itself
	_sf.set_animation_loop(ANIM, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(ANIM)
	_place()

func _place() -> void:   # part 0: OPD offset of the frame, flip 2 when dir >= 0
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir >= 0.0, 0.0)

func box_local() -> Rect2:   # the OPD box of the part 0 frame, mirrored with the sprite
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, 0)
	if bs.is_empty():
		return Rect2(-4, -4, 8, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir >= 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return b

func hit_rects() -> Array:
	if dead or not harmful or state != 0:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable. The DLL's player-attack slot (vt+0x48) is the same handler as the contact slots: hit box off, burst on the next update.
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_contact()
	return 0.0

func on_player_hit() -> void:   # vt+0x40
	_contact()

func _contact() -> void:        # 0x83b11ef0
	if state == 0:
		harmful = false
		state = 1

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v), then the DLL update, then one tile test
	if state == 0:
		life += dt
		if life > LIFE:
			_contact()
	if state == 1:
		_burst()
		return
	if _shell_tile_hit(position):   # AT-P3-3: one point test at the final position (no sweep)
		_contact()   # tile contact (vt+0x38) (host shell 0x82490b28)
		return

func _burst() -> void:   # Update state 1: 1 type 1 record at the point + 3 type 5 records jittered by +-4, SE 0x37, removed
	var par := get_parent()
	if par != null:
		DllPuff.record(par, 1, 0, position, 0, z_index)   # record {type 1, kind 0, blend 1}, its layer = the part's
		for i in 3:
			var p := position + Vector2(rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER))
			# type 5 = the smoke 0x8222dd18: life 1.0 s ([20]), scale 0.5 -> 0.7 ([18] / [19]), colour 0xe0e0ff80, rise 10 px/s ([21])
			var sm := FxSprite.smoke(par, p, 1.0, 0.5, 0.7, 10.0, 0x80, Color8(0xe0, 0xe0, 0xff))
			if sm != null:
				sm.z_index = z_index
	puffs = 4
	SePlayer.enemy_play(self, SE_BURST, position)
	dead = true
	queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x83b11ef0): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
