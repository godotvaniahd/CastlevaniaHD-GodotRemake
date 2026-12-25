# DLL shot (type 0xb, id 2) = `dllshotPSberriganshot` (Lord_of_Flies/dll/shot, base 0x84b80000; docs/enemies/DLL_PSberrigan.md "Shots", docs/DLC_ENEMIES.md "Shot (0xb, 2)"),
# thrown by DLL_PSberrigan (spec {pos (x + dir x 72, y - 7), facing flag, power ATK x 1.2, flags 0x4000010a, int word 14 = 5 = the draw layer, not a life}). Decompile re/dllshotPSberriganshot_decompiled.c.
# Sprite list 0 = data/enemy/DLL_PSberrigan/p_beriga.opd (the knight's own OPD): part 0 = vt+0x2cc(0xf, 1, 0) = anim 0xf (the spear picture, looped), flip 2 (mirrored) when dir >= 0
# (the art faces left), layer 5, one box of the frame. Vtable 0x84b81d38: Init vt+0x10 0x84b91b88, Update vt+0x24 0x84b91d08, ONE handler 0x84b91e40 in the contact slots vt+0x38
# (tile) / vt+0x40 (player contact) / vt+0x44 / vt+0x48 (player attack): vt+0x19c(0) (hit box off), state 1.
#   Init: dir = -1 when the spec facing flag is set, else +1; v = (dir x 400, 0) (UNK 0x84b81cec), hit box on (vt+0x19c(1)), SE 0x70 at the shot point.
#   Update: a life clock counts dt; > 300 s (UNK 0x84b81d08) -> hit box off, state 1. State 1 (any contact or the 300 s): ONE effect record {type 1} at the shot point (the class's
#     p_com00 fire puff, anim 6 + rand(0..3), as the knight's death bursts), SE 0x37, removed (vt+0x158) in the same update. The host moves the shot by v dt (mode 0).
# Rule 9 (CLAUDE.md): BREAKABLE. Evidence: spec flags 0x4000010a have bit 3 (8) set, and the DLL binds its burst handler to vt+0x48 (the player-attack slot, the slot the breakable Fuma
# fragments use) as well as the tile / contact slots. A broken spear bursts like a contact (one puff, SE 0x37).
# The burst record = {type 1, kind 1, blend 1} (DllPuff.record); tile contact = one point test after the move (0x824823a0 -> 0x82490b28); the end
# (no host life: the 300 s clock, a contact or a tile ends it; PS3-dll-ryukotsu-1); power -> contact damage `atk`.
class_name DllShotPsBerrigan extends DllShotBase
const DIR := "res://assets/enemies_dlc/01/dll_psberrigan/beriga"
const ANIM := "a015"          # beriga anim 0xf (the spear)
const SPEED := 400.0          # UNK 0x84b81cec
const LIFE := 300.0           # UNK 0x84b81d08
const SE_FIRE := 0x70         # Init
const SE_BURST := 0x37        # state 1

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000010a       # spec word 10: bit 3 = breakable by the player's attacks
var dir := 1.0
var state := 0                # +0x318: 0 flying, 1 burst
var life := 0.0
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var puffs := 0                # effect records pushed by the burst (1)
var _sf: SpriteFrames
var _played_se := false

# spec: {pos, flags, power, face_left}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotPsBerrigan:
	var s := DllShotPsBerrigan.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x4000010a))
	s.rng = p_rng if p_rng != null else RandomNumberGenerator.new()
	s.dir = -1.0 if bool(spec.get("face_left", false)) else 1.0
	s.vel = Vector2(s.dir * SPEED, 0.0)
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotPsBerrigan:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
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
	_sf = OpdLoader.load_object(DIR, true)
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
	var bs := HitCheck.frame_boxes(_sf, spr.animation, spr.frame)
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

func _contact() -> void:        # 0x84b91e40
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

func _burst() -> void:   # Update state 1 (0x84b91d08): one type 1 record at the point, SE 0x37, removed
	var par := get_parent()
	if par != null:
		DllPuff.record(par, 1, 1, position, 0, z_index)   # record {type 1, kind 1, blend 1}, its layer = the part's
	puffs = 1
	SePlayer.enemy_play(self, SE_BURST, position)
	_remove()


## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x84b91e40): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
