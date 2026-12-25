# DLL shot (type 0xb, id 3) = `dllshotPSgaibonshot` (Lord_of_Flies/dll/shot, base 0x84d80000; docs/enemies/DLL_PSgaibon.md "Shots", docs/DLC_ENEMIES.md "Shot (0xb, 3)"),
# fired by DLL_PSgaibon in bursts (spec word 8 = enraged, flags 0x4000010a normal / 0x40000102 enraged). Decompile re/dllshotPSgaibonshot_decompiled.c, annotated
# _scratch/dllshot/w/gaibon.c. Sprite list 0 = data/enemy/DLL_PSgaibon/p_gyaibo.opd (the Gaibon's own OPD). Vtable 0x84d81d60: Init vt+0x10 0x84d91b78, Update vt+0x24
# 0x84d91e28, tile contact vt+0x38 0x84d920e8, player contact / vt+0x44 / player attack (vt+0x40 / 0x44 / 0x48) all 0x84d920a0.
#   Init: dir = -1 when the spec facing flag is set, else +1; v = (dir x 60, 80) (UNK 0x84d81cec / cf0: it falls forward); palette row = rand(0, 5); part scale 0.2; part alpha 1.
#     normal: part 0 = gyaibo anim 9 "fireball" (4 frames, 3 ticks, looped), life 3 s, rotated -50 deg x dir (UNK 0x84db10a0 = -0.8726646, game angle counter-clockwise: the
#       art points along the fall), box on the frame (16 x 8).
#     enraged (spec word 8 != 0): anim 10 "fire" (6 frames, 12 x 12 box), life 2 s, rotation random(-pi, pi), scale 0.2 growing, palette cycling.
#     both: flip 2 (mirrored) when dir >= 0 (the art faces left), layer 5, colour white, hit box on, SE 0x70 at the shot point.
#   Update (the host moves the shot by v dt): clock += dt; clock > life -> hit box off, state 1. Enraged only: scale += 1.4985 dt (UNK 0x84db10a4); every 0.1 s the palette row
#     = (row + 1) % 5; remaining = life - clock < 1.75 s -> alpha = remaining x 0.5714286 (= remaining / 1.75), hit box off once alpha < 0.1.
#     State 1: if alpha > 0.1 one effect record {type 1} at the shot point (the class's fire puff, anim 6 + rand(0..3)) and SE 0x37; removed in the same update.
#   Contacts: tile (vt+0x38) bursts only a NORMAL shot (an enraged shot flies through terrain); player contact and player attack (vt+0x40 / 0x44 / 0x48) burst either (hit box
#     off, state 1).
# Rule 9 (CLAUDE.md): normal shot BREAKABLE (spec flags 0x4000010a bit 3 set), enraged shot NOT (0x40000102 bit 3 clear): the attack slot is bound for both, the host's hit-box
#   flag gates which one it is called for. vt+0x1b0 (+0x20a) set for a normal shot = the shell's tile-hit effect byte (DLC_ENEMIES.md "Tile-hit effect byte").
class_name DllShotPsGaibon extends DllShotBase
const DIR := "res://assets/enemies_dlc/01/dll_psgaibon/gyaibo"
const ANIM_NORMAL := "a009"
const ANIM_ENRAGED := "a010"
const SPEED := Vector2(60.0, 80.0)   # UNK 0x84d81cec / cf0
const LIFE_NORMAL := 3.0             # UNK 0x84d81cfc
const LIFE_ENRAGED := 2.0            # UNK 0x84d81d00
const ANGLE_NORMAL := 0.8726646      # UNK 0x84db10a0
const SCALE_START := 0.2             # UNK 0x84d81cf4
const SCALE_RATE := 1.4985           # UNK 0x84db10a4
const FADE_BELOW := 1.75             # UNK 0x84d81d04
const FADE_K := 0.5714286            # UNK 0x84d81d28 (1 / 1.75)
const PAL_STEP := 0.1                # UNK 0x84d81cf8
const PAL_ROWS := 5
const SE_FIRE := 0x70
const SE_BURST := 0x37

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000010a
var enraged := false
var dir := 1.0
var state := 0
var clock := 0.0                     # +0x320
var life := LIFE_NORMAL              # +0x324
var alpha := 1.0                     # +0x330
var scl := 1.0                       # part scale: only the enraged fire starts at 0.2 (Init 0x84d91b78 calls vt+0x264 in the enraged branch)
var pal := 0                         # +0x31c
var pal_t := 0.0                     # +0x334
var puffs := 0
var is_solid: Callable = Callable()
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var piv: Node2D = null
var _sf: SpriteFrames
var _anim := ANIM_NORMAL
var _played_se := false

static func make(at: Vector2, face_left: bool, p_enraged: bool, p_atk: float, p_rng: RandomNumberGenerator, p_flags := 0x4000010a) -> DllShotPsGaibon:
	var s := DllShotPsGaibon.new()
	s.position = at
	s.atk = p_atk
	s.flags = p_flags
	s.rng = p_rng
	s.enraged = p_enraged
	s.dir = -1.0 if face_left else 1.0
	s.vel = Vector2(s.dir * SPEED.x, SPEED.y)
	s.pal = p_rng.randi_range(0, PAL_ROWS - 1)   # vt+0x4cc(0, 5)
	s.life = LIFE_ENRAGED if p_enraged else LIFE_NORMAL
	s.scl = SCALE_START if p_enraged else 1.0
	s._anim = ANIM_ENRAGED if p_enraged else ANIM_NORMAL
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
	piv = Node2D.new()
	add_child(piv)
	_sf = OpdLoader.load_object(DIR)
	_sf.set_animation_loop(_anim, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	piv.add_child(spr)
	# rotation (game angle counter-clockwise -> Godot negative): normal -50 deg x dir, enraged random(-pi, pi)
	var ang := -ANGLE_NORMAL * dir if not enraged else rng.randf_range(-PI, PI)
	piv.rotation = -ang
	piv.scale = Vector2.ONE * scl
	_set_pal()
	spr.frame_changed.connect(_place)
	spr.play(_anim)
	_place()

func _set_pal() -> void:
	var m := spr.material as ShaderMaterial
	if m != null:
		m.set_shader_parameter("palette_offset", pal)

func _place() -> void:   # part 0: OPD offset of the frame, flip 2 when dir >= 0
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir >= 0.0, 0.0)

# The host's frame-box walk 0x824844b8: the boxes of the shown frame, mirrored with the part, never turned; the enraged fire sets vt+0x178(1) = scaled with the part (0x823d3700),
# the normal one keeps the plain rect (0x823d34e0) (DLC_ENEMIES.md "Frame-box mode of a DLL shot").
func box_local() -> Rect2:
	_build()
	var bs := HitCheck.frame_boxes(_sf, _anim, spr.frame)
	if bs.is_empty():   # frame 41 of the fireball has no box: nothing is registered for its 3 ticks
		return Rect2()
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir >= 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return Rect2(b.position * scl, b.size * scl) if enraged else b

func hit_rects() -> Array:
	if dead or not harmful or state != 0:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)] if b.has_area() else []

# Rule 9: only the normal shot (flags 0x4000010a bit 3) is breakable; the enraged one (0x40000102) has no hurt box.
func hurt_rect() -> Rect2:
	if enraged:
		return Rect2()
	return box_rect() if box_local().has_area() else Rect2()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if not enraged:
		_contact()
	return 0.0

func on_player_hit() -> void:   # vt+0x40: either kind
	_contact()

func _contact() -> void:        # 0x84d920a0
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
		clock += dt
		if clock > life:
			_contact()
		elif enraged:
			scl += SCALE_RATE * dt
			piv.scale = Vector2.ONE * scl
			pal_t += dt
			if pal_t >= PAL_STEP:
				pal_t = 0.0
				pal = (pal + 1) % PAL_ROWS
				_set_pal()
			var rem := life - clock
			if rem < FADE_BELOW:
				alpha = rem * FADE_K
				spr.modulate.a = clampf(alpha, 0.0, 1.0)
				if alpha < PAL_STEP:
					harmful = false   # hit box off (the shot goes on to the end of its life)
	if state == 1:
		_burst()
		return
	if not enraged and _shell_tile_hit(position):   # AT-P3-3: one point test at the final position (no sweep)
		_contact()   # tile contact vt+0x38: normal shot only (host shell 0x82490b28)
		return

func _burst() -> void:   # Update state 1: one type 1 record (if alpha > 0.1) + SE 0x37, removed
	if alpha > PAL_STEP:
		var par := get_parent()
		if par != null:
			DllPuff.record(par, 1, 1, position, 0, z_index)   # record {type 1, kind 1, blend 1}, its layer = the part's
		puffs = 1
		SePlayer.enemy_play(self, SE_BURST, position)
	dead = true
	queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x84d920a0): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
