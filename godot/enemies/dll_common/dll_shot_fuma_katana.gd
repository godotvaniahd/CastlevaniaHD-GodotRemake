# DLL shot (type 0, id 0x58) = `dllshotSoulFumaKyokotsu` (The_Legend_of_Fuma/dll/shot, base 0x85280000; docs/enemies/DLL_FuKyokotsu.md "Shots", docs/DLC_ENEMIES.md
# "Shot (0, 0x58)"): the katanas and the ceiling rain of DLL_FuKyokotsu (spec flags 0x400010a2). Decompile re/dllshotSoulFumaKyokotsu_decompiled.c (the mode functions are
# damaged by the jump-table pruning: read from the listing, _scratch/dllshot/w/kyo_m1.asm), annotated _scratch/dllshot/w/kyokotsu.c. Sprite list 0 = DLL_kyokotsu/p_kyokotsu.opd
# (the Kyokotsu's own OPD: anim 2 "katana kaiten" = the spinning katana, frames 3..10, 2 ticks each, box 32 x 32; anim 1 "katana" = the straight blade, frame 2, 48 x 16 art,
# box (-23, -2, 28, 4)); list 1 = DLL_fumacom (unused here). Vtable 0x85281de0: Init vt+0x10 0x85291bd0, post-init vt+0x14 0x85291d88 (hit flags word), host sync vt+0x20 0x85291dc8,
# Update vt+0x24 0x85291e40 (dispatch by the mode word +0x284: 0 = the player's Fuma soul 0x85291e78 (not built here: the player soul), 1 = katana 0x852923e8, 2 = rain 0x85292828,
# else removed), tile contact vt+0x38 0x85292ac0; vt+0x40 / 0x44 / 0x48 (player contact / attack) are the DLL's empty stub 0x8529aa08.
# MODE 1 (katana; the spec carries a pointer to the owner's 0x1c-byte slot record, word [0xce] = +0x338; no pointer = removed at Init). Init: dir by the spec facing flag, state 0, hit
#   box off, part 0 = anim 2 looped, hidden, flip 2 when dir >= 0, layer 5, v = 0. Every update: palette row 0, ready byte 0, hit flags word re-set, tile offset 0. States (+0x318):
#   0 setup: timer 0, anim 2, anim time = index x 0.05 s, palette counter = index -> 1.   1 materialise: hit box off, position = owner position + slot anchor (+0x33c / +0x340), the
#   part blinks (visible toggles every update) for 2.0 s, then timer 0, visible, state 2.   2 armed: ready byte = 1 (the owner's scheduler waits for it), hit box ON, palette row
#   cycles 9..15 every update (table 0x85281d10), hit flags | 0x10, position follows owner + anchor, the slot's go word == 1 -> timer 0, ready 0, state 3.   3 wind-up: 0.6 s
#   (UNK 0x85281d6c), then anim 1 (the straight blade) restarted, dir = slot side (< 0 -> -1, flip 0, else +1, flip 2), v = (dir x 150, 0), state 4.   4 slash: tile offset +0x6c = dir x
#   14 (0x85281cf8; the wall is asked 14 px ahead, the speed stays 150); tile contact (vt+0x38, state 4 only) -> hit off, v = 0, burst flag.   Burst flag -> 7: hit off, one effect record {sprite list 1, anim 5, layer 5} at the
#   point, hidden, slot active byte 0, -> 8; 8: removed.   6 orphan (slot byte +8 = the owner is dying, set while state < 6): hit off, blinks 2.0 s, then hidden, active 0, 8.
#   Host sync every update (vt+0x20): slot active (+9) <- this active byte, slot ready (+0x15) <- the ready byte, ready 0 -> slot go word cleared, then the whole slot record is
#   copied into the shot (+0x33c: anchor, +0x344 dying, +0x348 go, +0x34c side, +0x350 index); not once the owner is dying.
# MODE 2 (rain drop, no slot): 0 -> 1; 1: timer: < 0.8 s the part blinks, 0.8..1.6 s visible, at 1.6 s hit box ON, anim 1 (the blade) turned by +-90 deg (+pi/2 when the flip is 0, -pi/2
#   otherwise: the blade points down), v = (0, 150), state 4 (falls; tile contact bursts it); 7 / 8 as the katana.
# Rule 9 (CLAUDE.md): NOT breakable. Spec flags 0x400010a2 have bit 3 clear and the player-attack slot vt+0x48 is the empty stub (CONFIRMED). The katana passes through the player
#   (no contact slot): its hit box damages through the normal player-damage path.
# The spec's "life 5" is NOT a lifetime (host 0x82485f88 hands the int to every hit region's vt+0xb0): the shot lives by its own states (a 30 s cap on the flight is an engineering
#   safety that never triggers in a room). INFERRED (host unread): the spec facing for the spin flip (the DLL reads shell +0x54 in state 2); the burst record (vt+0x4ac, 0x85292828
#   / 0x852923e8) = sprite list 1 (DLL_fumacom) anim 5, layer 5 (0x824956d0); the slot sync runs once at construction too (so the index is known at state 0); position integration pos += v dt, v += a dt.
class_name DllShotFumaKatana extends DllShotBase
const DIR := "res://assets/enemies_dlc/03/dll_kyokotsu/kyokotsu"
const BURST_DIR := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
const ANIM_SPIN := "a002"
const ANIM_BLADE := "a001"
const SPEED := 150.0              # UNK 0x85281cf4
const TILE_AHEAD := 14.0          # tile offset +0x6c while it slashes (0x85281cf8)
const BLINK := 2.0                # UNK 0x85281cfc
const WINDUP := 0.6               # UNK 0x85281d6c
const RAIN_BLINK := 0.8           # UNK 0x85281d00
const RAIN_FALL := 1.6            # UNK 0x85281d04
const PAL := [9, 10, 11, 12, 13, 14, 15]   # table 0x85281d10
const SAFETY := 30.0              # engineering cap on the flight (no tile ever hit); NOT a game rule: the spec word 5 is a hit-region int (0x82485f88), not a lifetime

var mode := 1
var slot: Variant = null          # the owner's slot record (Dictionary) for mode 1
var flags := 0x400010a2
var atk := 0.0
var dir := 1.0
var state := 0
var timer := 0.0
var vel := Vector2.ZERO
var tile_x := 0.0
func _init() -> void:
	harmful = false   # hit box off until the shot arms
var visible_part := false
var ready_byte := false
var active_byte := true           # +0x345
var burst_flag := false           # +0x324
var tile_done := false            # +0x325
var pal_i := 0
var age := 0.0
var puffs := 0
var is_solid: Callable = Callable()
var owner_pos: Callable = Callable()
var owner_dir: Callable = Callable()   # shell +0x54: the owner sprite's mirror (0 = looks left)
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var piv: Node2D = null
var _sf: SpriteFrames
var _anim := ANIM_SPIN
var _angle := 0.0                 # part +0x50, game convention (counter-clockwise)
var _last_owner := Vector2.ZERO
# local copy of the slot record (+0x33c..)
var _anchor := Vector2.ZERO
var _dying := false
var _go := false
var _side := 0.0
var _idx := 0

# rec: {pos, mode, flags, power, face_left, slot}; `slot` is the owner's slot Dictionary (mode 1)
static func make(rec: Dictionary, p_rng: RandomNumberGenerator) -> DllShotFumaKatana:
	var s := DllShotFumaKatana.new()
	s.position = rec.pos
	s.mode = int(rec.mode)
	s.flags = int(rec.flags)
	s.atk = float(rec.power)
	s.dir = -1.0 if rec.face_left else 1.0
	s.rng = p_rng
	if s.mode == 1:
		s.slot = rec.get("slot_ref", null)
		if s.slot == null:
			s.dead = true   # Init: no slot pointer -> removed
		else:
			s._sync()
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotFumaKatana:
	var r := rec.duplicate()
	if int(rec.get("slot", -1)) >= 0 and "slots" in e:
		r["slot_ref"] = e.slots[int(rec.slot)]
	var s := make(r, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	var w: WeakRef = weakref(e)   # not e itself: the shot outlives him, and a freed node in a lambda is an engine error at every call
	s.owner_pos = func() -> Vector2: return w.get_ref().position if w.get_ref() != null else Vector2.INF
	s.owner_dir = func() -> float: return w.get_ref().dir if w.get_ref() != null and "dir" in w.get_ref() else 0.0
	if s.dead:
		return s
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	return s

func _owner() -> Vector2:
	if owner_pos.is_valid():
		var p: Vector2 = owner_pos.call()
		if p != Vector2.INF:
			_last_owner = p
	return _last_owner

func _ready() -> void:
	if dead:
		queue_free()
		return
	_build()

func _build() -> void:
	if spr != null or dead:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	piv = Node2D.new()
	add_child(piv)
	_sf = OpdLoader.load_object(DIR)
	_sf.set_animation_loop(ANIM_SPIN, true)
	_sf.set_animation_loop(ANIM_BLADE, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	piv.add_child(spr)
	spr.frame_changed.connect(_place)
	spr.visible = false
	_set_anim(ANIM_SPIN)

func _set_anim(a: String, t := 0.0) -> void:
	_anim = a
	spr.play(a)
	var n := _sf.get_frame_count(a)
	if t > 0.0 and n > 0:   # part anim time (seconds) -> frame (2 ticks per frame)
		spr.frame = int(t * 60.0 / 2.0) % n
	_place()

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir >= 0.0, 0.0)

func box_local() -> Rect2:
	_build()
	var bs := HitCheck.frame_boxes(_sf, _anim, spr.frame)
	if bs.is_empty():
		return Rect2(-4, -4, 8, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir >= 0.0:
		b.position.x = -(b.position.x + b.size.x)
	var t := piv.transform
	var pts := [t * b.position, t * (b.position + Vector2(b.size.x, 0)), t * (b.position + b.size), t * (b.position + Vector2(0, b.size.y))]
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

func on_player_hit() -> void:   # vt+0x40 is the empty stub: the katana passes through the player
	pass

# --- the host sync (vt+0x20 0x85291dc8): write active / ready into the slot, clear go when not ready, copy the record back; not once the owner is dying
func _sync() -> void:
	if mode != 1 or slot == null or _dying:
		return
	slot.active = active_byte
	slot.ready = ready_byte
	if not ready_byte:
		slot.go = false
	_anchor = Vector2(float(slot.ax), float(slot.ay))
	_dying = bool(slot.dying)
	_go = bool(slot.go)
	_side = float(slot.side)
	_idx = int(slot.idx)

func _set_visible(v: bool) -> void:
	visible_part = v
	if spr != null:
		spr.visible = v

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v); the update's anchor writes win
	if mode == 1:
		_update_katana(dt)
	elif mode == 2:
		_update_rain(dt)
	else:
		dead = true
		queue_free()
		return
	if dead:
		return
	if state == 4:
		age += dt
		if age > SAFETY:
			_finish()
			return
		if _shell_tile_hit(position + Vector2(tile_x, 0.0)) and not tile_done:   # vt+0x38 (state 4 only)
			tile_done = true
			burst_flag = true
			harmful = false
			vel = Vector2.ZERO
	_sync()

func _gate() -> bool:   # 0x85292a58: the burst flag sends state 7
	if burst_flag:
		burst_flag = false
		state = 7
	return true

func _update_katana(dt: float) -> void:   # 0x852923e8
	_gate()
	tile_x = 0.0
	ready_byte = false
	if _dying and state < 6:
		timer = 0.0
		state = 6
	match state:
		0:
			timer = 0.0
			_set_anim(ANIM_SPIN, float(_idx) * 0.05)
			pal_i = _idx
			state = 1
		1:
			harmful = false
			position = _owner() + _anchor
			if timer < BLINK:
				timer += dt
				_set_visible(not visible_part)
			else:
				timer = 0.0
				_set_visible(true)
				state = 2
		2:
			ready_byte = true
			harmful = true
			var od: float = owner_dir.call() if owner_dir.is_valid() else 0.0
			if od != 0.0 and (od > 0.0) != (dir > 0.0):   # 0x8529257c: turns with its owner until the order
				dir = 1.0 if od > 0.0 else -1.0
				_place()
			pal_i = (pal_i + 1) % PAL.size()
			(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", int(PAL[pal_i]))
			position = _owner() + _anchor
			if _go:
				timer = 0.0
				ready_byte = false
				state = 3
		3:
			timer += dt
			if timer > WINDUP:
				timer = 0.0
				_set_anim(ANIM_BLADE)
				dir = -1.0 if _side < 0.0 else 1.0
				_place()
				vel = Vector2(dir * SPEED, 0.0)
				state = 4
		4:
			tile_x = dir * TILE_AHEAD   # 0x85292704
		6:
			harmful = false
			if timer < BLINK:
				timer += dt
				_set_visible(not visible_part)
			else:
				timer = 0.0
				_set_visible(false)
				state = 8
				active_byte = false
		7:
			_burst()
		8:
			_finish()

func _update_rain(dt: float) -> void:   # 0x85292828
	_gate()
	match state:
		0:
			state = 1
			timer = 0.0
		1:
			if timer >= RAIN_BLINK:
				if timer >= RAIN_FALL:
					harmful = true
					_set_visible(true)
					timer = 0.0
					_set_anim(ANIM_BLADE)
					_angle = -PI / 2.0 if dir >= 0.0 else PI / 2.0   # part flip != 0 (dir >= 0): -pi/2, else +pi/2 (counter-clockwise)
					piv.rotation = -_angle
					vel = Vector2(0.0, SPEED)
					state = 4
				else:
					timer += dt
					_set_visible(true)
			else:
				timer += dt
				_set_visible(not visible_part)
		7:
			_burst()
		8:
			_finish()

func _burst() -> void:   # state 7: hit box off, one effect record at the point, hidden, slot active 0
	harmful = false
	var par := get_parent()
	if par != null and rng != null:
		DllPuff.spawn(par, BURST_DIR, "a005", position, z_index)
	puffs += 1
	_set_visible(false)
	active_byte = false
	state = 8
	_sync()

func _finish() -> void:   # removal (vt+0x158)
	harmful = false
	active_byte = false
	_sync()
	dead = true
	queue_free()
