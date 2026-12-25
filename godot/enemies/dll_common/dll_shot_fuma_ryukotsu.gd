# DLL shot (type 0xb, id 4) = `dllshotFumaRyukotsushot` (The_Legend_of_Fuma/dll/shot, base 0x85400000; docs/DLC_ENEMIES.md "Shot (0xb, 4)", docs/enemies/DLL_Ryukotsu.md "Shots").
# Decompile re/dllshotFumaRyukotsushot_decompiled.c. Sprite lists (strings 0x85401d6c): 0 = data/enemy/DLL_ryukotsu/p_ryukotsu.opd, 1 = data/enemy/DLL_fumacom/p_fumacom.opd.
# Vtable 0x85401dc0: Init vt+0x10 0x85411ac8, Update vt+0x24 0x85412038, tile contact vt+0x38 0x85412310, player contact vt+0x40 0x854122a0 (jumps to vt+0x48), vt+0x44 0x854122b0,
# player attack vt+0x48 0x85412230, form 3..5 mover 0x85412370. Spec word 8 (vt+0x160 -> +0x284) = the mode word: byte 0 = form (0..5, > 5 removes the shot), byte 1 = angle
# (half-degrees) for forms 3..5, byte 2 = bounce limit, byte 3 != 0 = a sound at the start (0x70, form 2: 0xb4).
#   Form 0 / 1: fumacom anim 8 (looped), v = (dir x 150, 0) (UNK 0x85401d04), life 5 s (UNK 0x85401d10). Form 0 also pushes ONE companion record {0xb, 4, word 1, flags 0x40000042} at
#     (x - dir x 4, y). Form 2: ryukotsu anim 0 (second part vector), v = (dir x 150, 0), life 5 s; ends removed at once on a hit. Forms 3 / 4 / 5: fumacom anim 9 / fumacom anim 6 /
#     ryukotsu anim 0; v = 150 (form 5: 75) x (cos, sin)(byte 1 x 0.0349066 rad); life 10 s (UNK 0x85401d2c); probes at +-8 (form 5: +-4) on four sides: a contact against the
#     motion of that axis reverses it and counts a bounce; limit <= bounces -> v = 0, hit box off, pop; the first bounce switches anim 9 -> 8 and 6 -> 1 (fumacom); forms 3 / 4 cycle
#     the palette row 9..15 while no bounce happened (row 0 after).
#   Pop (state 1): v = 0, part anim 5 of the current list once, then SE 0x37 and removed (forms 0 / 1 / 3 / 4 / 5; form 2 removed with no pop).
#   Hit slots: tile (0x38): forms 0 / 1 / 2 pop (3..5 use their probes); player contact = player attack (0x40 -> 0x48): form 2 never, forms 3 / 4 only after a bounce, forms 0 / 1 / 5 pop;
#   slot 0x44: forms 0 / 1 / 5 pop.
# Rule 9 (CLAUDE.md): BREAKABLE where the DLL's attack slot pops it: forms 0, 1, 5 and forms 3 / 4 after their first bounce (spec flags 0x4000010a / 0x4000100a / 0x4000900a / 0x400040aa
# have bit 3); form 2 (flags 0x400040aa) and the form 0 companion (flags 0x40000042, bit 3 clear) are NOT breakable.
# INFERRED (host unread): the pop anim list (current list, anim 5), the part vector of form 2 drawn like vector A, sin / cos assignment of the two helpers, the frame box = box 0 of the shown
# frame, y up = negative, damage = the record power. The spec's int word 14 (5) is the DRAW LAYER (host 0x82485f88 stores it at shell +0x154 and hands it to every part), NOT a lifetime:
# the shot lives by its own clock (5 s forms 0 / 1 / 2, 10 s forms 3 / 4 / 5), a hit or a bounce limit (PS3-dll-ryukotsu-1).
class_name DllShotFumaRyukotsu extends DllShotBase
const DIRS := [
	"res://assets/enemies_dlc/03/dll_ryukotsu/ryukotsu",
	"res://assets/enemies_dlc/03/dll_fumacom/fumacom",
]
const SPEED := 150.0          # UNK 0x85401d04
const SPEED_5 := 75.0         # UNK 0x85401d58
const LIFE_FAST := 5.0        # UNK 0x85401d10
const LIFE_BOUNCE := 10.0     # UNK 0x85401d2c
const ANGLE_K := 0.03490658   # UNK 0x85401d5c (pi / 90)
const PAL := [9, 10, 11, 12, 13, 14, 15]   # table 0x85401d1c
const SE_START := 0x70
const SE_START_2 := 0xb4
const SE_POP := 0x37
const COMPANION_OFS := 4.0    # UNK 0x85401d60

var form := 0
var angle_byte := 0
var bounce_max := 0
var snd := 0
var bounces := 0
var state := 0                # +0x318: 0 flying, 1 pop
var clock := 0.0
var life := 5.0
var dir := 1.0
var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000010a
var pal_idx := 0
var probe := 8.0
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var companions := 0
var _list := 1
var _anim := 8
var _sf: SpriteFrames = null
var _fx_done := false
var _popping := false
var _contact := [false, false, false, false]   # +0x234 bottom, +0x238 top, +0x23c left, +0x240 right

# spec: {pos, mode, flags, power, face_left}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotFumaRyukotsu:
	var s := DllShotFumaRyukotsu.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x4000010a))
	s.rng = p_rng
	s.dir = -1.0 if bool(spec.get("face_left", false)) else 1.0
	s._init_word(int(spec.get("mode", 0)))
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotFumaRyukotsu:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	if "hit" in e:
		s.hit = e.hit
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	return s

func _init_word(word: int) -> void:   # Init 0x85411ac8
	form = word & 0xff
	angle_byte = (word >> 8) & 0xff
	bounce_max = (word >> 16) & 0xff
	snd = (word >> 24) & 0xff
	if form > 5:
		dead = true
		return
	var speed := SPEED
	life = LIFE_FAST
	match form:
		0, 1:
			_list = 1; _anim = 8
		2:
			_list = 0; _anim = 0
		3:
			_list = 1; _anim = 9; life = LIFE_BOUNCE
		4:
			_list = 1; _anim = 6; life = LIFE_BOUNCE
		5:
			_list = 0; _anim = 0; life = LIFE_BOUNCE; speed = SPEED_5
	if form >= 3:
		var a := float(angle_byte) * ANGLE_K
		vel = Vector2(cos(a), sin(a)) * speed
		probe = 4.0 if form == 5 else 8.0
	else:
		vel = Vector2(dir * speed, 0.0)

func _ready() -> void:
	_build()

func _companion() -> void:   # form 0: one record {0xb, 4, word 1, flags 0x40000042} at (x - dir x 4, y)
	companions += 1
	var c := DllShotFumaRyukotsu.make({"pos": position + Vector2(-dir * COMPANION_OFS, 0.0), "mode": 1, "flags": 0x40000042, "power": atk, "face_left": dir < 0.0}, rng)
	c.is_solid = is_solid
	c.hit = hit
	c.spawn_shot = spawn_shot
	if spawn_shot.is_valid():
		spawn_shot.call(c)
	elif get_parent() != null:
		get_parent().add_child(c)

func _make_sprite(list: int, anim: int, loop: bool) -> AnimatedSprite2D:
	var d: String = DIRS[list]
	var sf := OpdLoader.load_object(d)
	var a := "a%03d" % anim
	sf.set_animation_loop(a, loop)
	var s := StepSprite.new()
	s.sprite_frames = sf
	s.material = OpdLoader.make_material(d)
	s.centered = false
	return s

func _build() -> void:
	if spr != null or dead:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	spr = _make_sprite(_list, _anim, true)
	_sf = spr.sprite_frames
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.animation_finished.connect(func() -> void: _fx_done = true)
	spr.play("a%03d" % _anim)
	_place()
	if form == 0:
		_companion()
	if snd != 0:
		SePlayer.enemy_play(self, SE_START_2 if form == 2 else SE_START, position)

func _set_anim(anim: int, loop: bool) -> void:   # vt+0x280: part anim in the current list
	_anim = anim
	_sf.set_animation_loop("a%03d" % anim, loop)
	spr.play("a%03d" % anim)
	_place()

func _place() -> void:   # flip 2 (mirrored about the shot point) when dir >= 0 (the art faces left)
	if spr == null or _sf == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir >= 0.0, 0.0)

func box_local() -> Rect2:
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

func breakable() -> bool:   # slot 0x48: form 2 never, forms 3 / 4 only after a bounce
	if form == 2 or (flags & 8) == 0:
		return false
	return not (form == 3 or form == 4) or bounces != 0

func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:   # vt+0x48 0x85412230
	if breakable():
		_pop_now()
	return 0.0

func on_player_hit() -> void:   # player contact vt+0x44 `0x854122b0` (AL-P2-3): forms 0 / 1 / 5 pop, forms 2 / 3 / 4 fly on
	if form < 2 or form > 4:
		_pop_now()

func _pop_now() -> void:   # vt+0x19c(0), state 1
	if state == 0:
		harmful = false
		state = 1

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	if dead:
		queue_free()
		return
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v); the probes read the moved position, then the DLL update (incl. the bounce mover), then one tile test
	_probe_contacts()
	_update(dt)
	if dead:
		return
	if form < 3 and vel != Vector2.ZERO and _shell_tile_hit(position):
		_pop_now()   # tile slot 0x38 for forms 0 / 1 / 2

func _update(dt: float) -> void:   # 0x85412038
	if state != 1:
		clock += dt
		if clock > life:
			_pop_now()
	if form >= 3 and form <= 4:
		pal_idx = (pal_idx + 1) % 7 if bounces == 0 else -1
		if spr != null and spr.material is ShaderMaterial:
			(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", int(PAL[pal_idx]) if pal_idx >= 0 else 0)
	if form < 2:
		if state == 1:
			vel = Vector2.ZERO
			if not _popping:
				_popping = true
				_fx_done = false
				_set_anim(5, false)
			elif _fx_done:
				_end_pop()
	elif form == 2:
		if state == 1:
			_remove()   # removed at once, no pop (0x85412204)
	else:
		if _mover():
			_end_pop()

func _mover() -> bool:   # 0x85412370: true when the pop is over
	if state == 1:
		vel = Vector2.ZERO
		if not _popping:
			_popping = true
			_fx_done = false
			_set_anim(5, false)
			return false
		return _fx_done
	var flip := false
	var v := vel
	if _contact[2] and v.x < 0.0:
		v.x = -v.x
		flip = true
	elif _contact[3] and v.x > 0.0:
		v.x = -v.x
		flip = true
	if _contact[1] and v.y < 0.0:
		v.y = -v.y
		flip = true
	elif _contact[0] and v.y > 0.0:
		v.y = -v.y
		flip = true
	if not flip:
		return false
	if bounce_max <= bounces:
		vel = Vector2.ZERO
		_pop_now()
		return false
	if bounces == 0:
		if _anim == 9:
			_set_anim(8, true)
		elif _anim == 6:
			_set_anim(1, true)
	bounces += 1
	vel = v
	return false

func _end_pop() -> void:
	SePlayer.enemy_play(self, SE_POP, position)
	_remove()

func _probe_contacts() -> void:   # centre + four edge probes (vt+0xfc .. 0x114)
	if form < 3:
		return
	if hit != null:
		_contact[0] = hit.floor_ofs(int(position.x), int(position.y + probe), false, true) != 0
		_contact[1] = hit.ceil_ofs(int(position.x), int(position.y - probe), true) != 0
		_contact[2] = hit.edge_l(int(position.x - probe), int(position.y), true) != 0
		_contact[3] = hit.edge_r(int(position.x + probe), int(position.y), true) != 0
		return
	if not is_solid.is_valid():
		_contact.fill(false)
		return
	_contact[0] = bool(is_solid.call(position + Vector2(0.0, probe)))
	_contact[1] = bool(is_solid.call(position + Vector2(0.0, -probe)))
	_contact[2] = bool(is_solid.call(position + Vector2(-probe, 0.0)))
	_contact[3] = bool(is_solid.call(position + Vector2(probe, 0.0)))

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x854122a0): the shot touched Alucard's guard region.
func on_guarded() -> void:   # guard slot vt+0x40 -> vt+0x48 `0x85412230`: the breakable() rule
	if breakable():
		_pop_now()
