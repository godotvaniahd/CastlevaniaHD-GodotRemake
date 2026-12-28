# DLL_FcGuillotine (Extra Stage "Origins" guillotine blade trap), docs/enemies/DLL_FcGuillotine.md. DLL `Origins/dll/enemy/DLL_FcGuillotine.dll` (base 0x88c80000, PE
# _scratch/dllpe/DLL_FcGuillotine.pe, annotated _scratch/dllann/FcGuillotine.c): factory 0x88c913f0 (name "DLL_FcGuillotine"), vtable 0x88c81d30: set.dat param 0x88c91548 (vt+0x10),
# Load 0x88c915c0 (vt+0x8), Init 0x88c916e8 (vt+0xc), Update 0x88c91768 (vt+0x1c, a leaf function the decompile lacks: read from the listing). No damaged / death handler (vt+0x7c / 0x80 =
# the stub 0x88c91350). Own OPD (dll_fcgilo): anims 4 / 2 / 0 = blade down (5 / 7 / 8 frames, 3 ticks each), 5 / 3 / 1 = blade up (4 / 6 / 8 frames, 12..15 ticks each); the frame
# box is the 8 px blade edge at the bottom of each frame. The Update only swaps the two anims when the host reports the anim end: state 0 (down) -> up anim -> state 1 -> down anim.
class_name EnemyDllFcGuillotine extends EnemyDllBase
const S_DOWN := 0
const S_UP := 1
const DOWN_ANIM := [4, 2, 0]    # Load / state 1 end: by variant (+0x44c4)
const UP_ANIM := [5, 3, 1]      # state 0 end
const POWER := 25.0             # Load: vt+0x230(25), Hard 50 (UNK 0x88c81cd4 / 0x88c81cd8): a percent attack (flags bit 0x10000), as DLL_FuHbsr
const POWER_HARD := 50.0
const FLAGS_BODY := 0x300a1     # Load: vt+0x220(0x300a1) = hurt (bit 0) + elements 0x20 / 0x80 + percent (0x10000) + 0x20000
const DEPTH_BASE := 5000.0      # Init: depth = ushort(+0x43fe) x 0.001 x 2 + DAT 0x88cb1080 (5000)

var variant := 0                # +0x44c4: param & 0xf (0 -> 0, 1 -> 1, 2 -> 2, others 0)
var speed := 1.0                # +0x44c8: ((param >> 4) & 0xff) x 0.1, or 1.0 when 0; the part anim speed (+0x10)
var anim_name := ""
var anim_t := 0.0               # part +0x54 anim time in ticks (60 / s) x speed
var anim_len := 0.0             # ticks of the current anim
var ended := false              # part +0x28: written by the host when the anim has reached its end
var power := POWER

func _init() -> void:
	part_layer = 3; part_depth = 5000.0   # Init 0x88c916e8: depth u16 +0x43fe x 0.002 + 5000 (0x88cb1080), layer default 3
	dying_state = 9
	wake_from = -1

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	var v := param & 0xf
	variant = v if v < 3 else 0                      # 0x88c91548
	var s := (param >> 4) & 0xff
	speed = 1.0 if s == 0 else float(s) * 0.1
	super.setup(dir_path, enemy_json, p_target, is_hard)
	_load_state()

func _load_state() -> void:   # Load 0x88c915c0 (the param is set before: spawner, wrapper +0x4c)
	power = POWER_HARD if hard else POWER
	atk = power
	flags = FLAGS_BODY
	set_gravity(false)

func _init_state() -> void:   # Init 0x88c916e8: part not looped, shown, anim speed = +0x44c8, no flip (the part is never mirrored)
	facing = art_dir
	state = S_DOWN
	_play(DOWN_ANIM[variant])   # Load: vt+0x388(4 / 2 / 0, 0, 0)

func _play(a: int) -> void:   # part record: anim id, time 0, ended flag cleared
	anim_name = "a%03d" % a
	sf.set_animation_loop(anim_name, false)
	spr.play(anim_name)
	spr.speed_scale = speed
	anim_t = 0.0
	anim_len = OpdLoader.clock_end_ticks(sf, anim_name)
	ended = false
	_show_frame()

func _show_frame() -> void:   # the frame at the own anim clock (the sprite node does not advance when the physics are stepped by hand)
	var t := minf(anim_t, anim_len - 0.0001)
	var acc := 0.0
	var idx := 0
	for i in sf.get_frame_count(anim_name):
		acc += sf.get_frame_duration(anim_name, i)
		if t < acc:
			idx = i
			break
		idx = i
	spr.set_frame_and_progress(idx, 0.0)
	_place_sprite()

func contact_flags() -> int:
	return FLAGS_BODY

func _run(dt: float) -> void:   # Update 0x88c91768
	if not ended:
		anim_t += dt * 60.0 * speed
		if anim_t >= anim_len:
			ended = true   # the host writes part +0x28 at the anim end (the last frame stays shown until the Update swaps the anim)
		_show_frame()
	if not ended:
		return
	if state == S_DOWN:        # state 0: the down anim has ended -> the up anim
		_play(UP_ANIM[variant])
		state = S_UP
	elif state == S_UP:        # state 1: the up anim has ended -> the down anim
		_play(DOWN_ANIM[variant])
		state = S_DOWN

func _dying() -> void:   # the DLL has no death handler (vt+0x80 is the default stub): INFERRED removed at once, nothing drawn (as DLL_FuHbsr)
	spr.visible = false
	done = true
	removed = true

func _reset() -> void:
	super._reset()
	_play(DOWN_ANIM[variant])
