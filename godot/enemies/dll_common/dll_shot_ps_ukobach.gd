# DLL shot (type 0, id 0x37) = `dllshotPSukobachfire` (The_One_Who_is_Many/dll/shot, base 0x83c00000; docs/enemies/DLL_PSukobach.md "Shots", docs/DLC_ENEMIES.md "Shot (0, 0x37)"),
# dropped by DLL_PSukobach once a second while the player is in its room (spec {pos = the object point, facing flag, power x 1.2, flags 0x4000010a}). Decompile
# re/dllshotPSukobachfire_decompiled.c, annotated _scratch/dllshot/w/ukobach.c. One shot DLL for two owners: the player soul version (owner flag vt+0x57c: sprite list 1 =
# data/shot/UB08/p_ub08.opd, life 5 s, start offset (21 dir, -15)) is not built here; the ENEMY version below uses list 0 = the Ukobach's own OPD `p_ukback`.
# Vtable 0x83c01d68: Init vt+0x10 0x83c11ad0, Update vt+0x24 0x83c11c50, tile contact vt+0x38 / player contact vt+0x40 / player attack vt+0x48 = 0x83c11da8, vt+0x44 = 0x83c11df8
# (the same burst, enemy owner only).
#   Init: dir by the spec facing flag (unused by the art: no flip); v = (0, 0): a STATIONARY flame; part 0 = ukback anim 3 "A_UKBK3" (frames 19..28, 2 ticks each, looped, 16 x 32 art,
#     box (35, 48, 9, 12) about the frame pivot (39, 54)), layer 5, part alpha 0 (fades in), hit box on, SE 0x107 at the point; life 10 s (UNK 0x83c01cf8).
#   Update: clock += dt; clock > 10 s and state != 2 -> hit box off, state 1. Fade-in: t += dt to 0.2 s, alpha = int(1275 t) & 0xff (0 -> 255 over 0.2 s). State 1 (shrink): scale -=
#     0.1 PER UPDATE (UNK 0x83c01d14; the part scale starts 1.0), <= 0 -> scale 0, state 2; state 2: removed (vt+0x158).
#   Contacts (tile, player contact, player attack, vt+0x44): state != 2 -> hit box off, state 1 (the flame shrinks away).
# Rule 9 (CLAUDE.md): BREAKABLE. Spec flags 0x4000010a have bit 3 (8) set and the DLL binds the shrink handler to the player-attack slot vt+0x48 (CONFIRMED). The flame also goes out
#   when it touches the player (vt+0x40) or a tile (vt+0x38).
# The spec's "life 5" is NOT a lifetime (host 0x82485f88 passes the int to every hit region's vt+0xb0): the flame lives its own 10 s. The hit box is on
#   only at scale 1 (state 0), so the host's plain box mode needs no scaling; tile contact = one point test after the move (0x824823a0 -> 0x82490b28).
class_name DllShotPsUkobach extends DllShotBase
const DIR := "res://assets/enemies_dlc/04/dll_psukobach/ukback"
const ANIM := "a003"
const LIFE := 10.0                # UNK 0x83c01cf8
const FADE_IN := 0.2              # UNK 0x83c01ce4
const SHRINK := 0.1               # UNK 0x83c01d14, per update
const SE_FIRE := 0x107

var atk := 0.0
var player_owner := false         # +0x330 = vt+0x57c (AL-P2-3): a player-owned copy does nothing on a player contact
var flags := 0x4000010a
var player_rehit := 0.0   # launch record +0x2c, 0x88781d00
var dir := 1.0
var state := 0                    # +0x318: 0 burning, 1 shrinking, 2 gone
var clock := 0.0                  # +0x31c
var fade := 0.0                   # +0x32c
var scl := 1.0                    # +0x328
var is_solid: Callable = Callable()
var spr: AnimatedSprite2D = null
var piv: Node2D = null
var _sf: SpriteFrames
var _played_se := false

static func make(at: Vector2, face_left: bool, p_atk: float, p_flags := 0x4000010a) -> DllShotPsUkobach:
	var s := DllShotPsUkobach.new()
	s.position = at
	s.atk = p_atk
	s.flags = p_flags
	s.dir = -1.0 if face_left else 1.0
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
	_sf = OpdLoader.load_object(DIR, true)   # per-frame pivot (39, 54) subtracted from offsets and boxes, as the Ukobach itself
	_sf.set_animation_loop(ANIM, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	piv.add_child(spr)
	spr.modulate.a = 0.0   # the fade-in starts at alpha 0
	spr.frame_changed.connect(_place)
	spr.play(ANIM)
	_place()

func _place() -> void:   # part 0: OPD offset of the frame (no flip)
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], false, 0.0)

func box_local() -> Rect2:   # the OPD box of the part 0 frame, scaled with the part
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, spr.frame)
	if bs.is_empty():
		return Rect2(-4, -4, 8, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	return Rect2(b.position * scl, b.size * scl)

func hit_rects() -> Array:
	if dead or not harmful or state != 0:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable. The player-attack slot (vt+0x48) is the shrink handler 0x83c11da8.
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_contact()
	return 0.0

func on_player_hit() -> void:   # vt+0x44 `0x83c11df8` = the vt+0x40 body guarded by the owner flag +0x330 == 0 (AL-P2-3)
	if player_owner:
		return
	_contact()

func _contact() -> void:        # 0x83c11da8 / 0x83c11df8
	if state != 2 and state != 1:
		harmful = false
		state = 1

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	clock += dt
	if clock > LIFE and state != 2:
		_contact()
	if fade < FADE_IN:   # alpha = int(1275 t) & 0xff: 0 -> 255 over 0.2 s
		fade = minf(fade + dt, FADE_IN)
		spr.modulate.a = clampf(fade / FADE_IN, 0.0, 1.0)
	if state == 1:
		scl -= SHRINK
		if scl <= 0.0:
			scl = 0.0
			state = 2
		piv.scale = Vector2.ONE * scl
	elif state == 2:
		dead = true
		queue_free()
		return
	elif is_solid.is_valid() and is_solid.call(position):
		_contact()   # tile contact (vt+0x38): the shot point inside a solid tile (INFERRED)

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x83c11da8): the shot touched Alucard's guard region.
func on_guarded() -> void:
	_contact()
