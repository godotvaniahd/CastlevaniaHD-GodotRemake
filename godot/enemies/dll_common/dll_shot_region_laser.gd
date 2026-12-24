# DLL shot (type 0, id 6) = `dllshotRegionLaser` (base 0x83900000, Init 0x83911b48, pre-update vt+0x20 0x83911e20, Update vt+0x24 0x83911e70, spawn vt+0x14 0x83911e00;
# docs/enemies/DLL_Region.md "RE pass 3" + "Godot fix list (pass 3)" item 4, rebuilt 2026-11-13). Spec words: 7 = pointer to the boss struct `+0x44f0` (tip points, aims,
# done bytes, stop byte), 8 = satellite index k, flags 0x40000802, power ATK x 1.25. Spawn: SE 0x127. Every frame the beam origin O = the shot base point +0x48 (the shell
# pre-update 0x8248faf8 writes the OWNER's live position +0x58 there through DLL vt+0x88; the shot's own point without an owner) + the boss's CURRENT tip offset of
# satellite k, the direction = its current aim (it swings with the wobble and the spin, and follows the boss's bob).
# Three additive p_region parts: muzzle (frames 92..95, one step per 0.03 s, at O), bar (frame 100, part offset (0, 3), scale (W, L / 6): covers O .. O + L d), head (frames
# 101 -> 102 -> 103 -> 102 ..., every 0.03 s, part offset (0, L + 3), scale (W, min(L, 1))). Godot rotation of all three = aim - 90 deg (the frame's local +y runs along the beam).
# State 0 charge (muzzle steps; at 95 on a step -> state 1), state 1: L += 1560 dt, W += 3.2 dt, W >= 1 -> state 2 (0.3125 s), state 2: L += 260 dt, W -= 7 dt (scale x of all three parts),
# W <= 0 -> state 3 + the done byte; state 3 removes it on the next update. Terrain: each update a ray O .. O + (L + 28) d is posted, the result is read on the NEXT update: blocked ->
# L = hit distance - 28 and no growth that update; blocked: SE 0xab every 0.2 s, 5 p_com00 anim 7 puffs (palette shift 5) at the ray hit point +-24. No removal on wall contact.
# Damage (states 1 and 2): a quad region (vt+0x43c) O +- 10 W1 n .. O + (L + 36) d -+ 10 W1 n (W1 = 1 in state 1, W in state 2) as a HitQuad; the stop byte (the boss dead flag)
# removes it at once.
# Rule 9: BREAKABLE NO (spec flags 0x40000802 bit 3 clear, no hurt box): no hurt_rect.
class_name DllShotRegionLaser extends DllShotBase
const DIR := "res://assets/enemies_dlc/04/dll_region/region"
const COM_DIR := "res://assets/fx/common/com00"
const FAST := 1560.0
const GROW := 260.0
const W_RISE := 3.2
const W_FALL := 7.0
const STEP_T := 0.03
const MUZZLE_FIRST := 92
const MUZZLE_LAST := 95
const BAR_FRAME := 100
const HEAD_FRAMES := [101, 102, 103, 102]
const RAY_EXTRA := 28.0
const QUAD_EXTRA := 36.0
const HALF_W := 10.0

var atk := 0.0
var power: float:   # the player host (CharacterSpells) reads `power`
	get:
		return atk
	set(v):
		atk = v
var flags := 0x40000802
var sat := 0
var phase := 0                 # +0x31c: 0 charge, 1 shoot, 2 fade, 3 removed next update
var length := 0.0              # L
var width := 0.0               # +0x328
var w1 := 1.0                  # part 1 scale x
var t := 0.0                   # +0x318
var step_t := 0.0
var muzzle_f := MUZZLE_FIRST
var head_i := 0
var head_t := 0.0
var blocked := false           # +0x334
var _ray_blocked := false      # the last posted ray's result (+0xec / +0xe4), read on the next update
var _ray_dist := 0.0
var _ray_pt := Vector2.ZERO
var se_t := 0.0                # +0x3d4 (0.2 s)
var spawn_pt := Vector2.ZERO   # the shot's own point (shell +0x2c): the base point while no owner resolves
var origin := Vector2.ZERO     # O
var aim := Vector2.DOWN
var angle := PI * 0.5
var stage_hit = null
var owner_ref: WeakRef = null
var player_origin := Callable()   # Legion (SO-B2-10): player mode, no boss struct: () -> the beam origin (Soma's body middle + offset), null = Soma gone
var player_dir := 1.0             # fixed horizontal direction for the beam's life
var muzzle: Sprite2D = null
var bar: Sprite2D = null
var head: Sprite2D = null
var _json = null
var _mat: ShaderMaterial = null
var _foff: Dictionary = {}

# spec: {pos (the boss position at the spawn), power, flags, sat}
static func make(spec: Dictionary) -> DllShotRegionLaser:
	var s := DllShotRegionLaser.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.spawn_pt = s.position
	s.origin = s.position
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x40000802))
	s.sat = int(spec.get("sat", 0))
	return s

# Legion (docs/attacks/soul/legion.md): the player branch. Origin each frame from `origin_fn`, axis (dir, 0), no stop byte; SE 0x127 at spawn.
static func make_player(power: float, flags: int, dir: int, origin_fn: Callable, hit_: StageHit) -> DllShotRegionLaser:
	var s := make({"pos": origin_fn.call(), "power": power, "flags": flags})
	s.player_origin = origin_fn
	s.player_dir = -1.0 if dir < 0 else 1.0
	s.aim = Vector2(s.player_dir, 0.0)
	s.angle = 0.0 if dir >= 0 else PI
	s.stage_hit = hit_
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotRegionLaser:
	var s := make(rec)
	if "hit" in e:
		s.stage_hit = e.hit
	s.owner_ref = weakref(e)
	s._follow(e)
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	if e.has_method("se_at"):
		e.se_at(0x127, s.spawn_pt)   # vt+0x14: SE 0x127 at the shot point
	return s

func _ready() -> void:
	_build()

func _part(frame: int) -> Sprite2D:
	if _json == null:
		_json = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
		_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
	var s := Sprite2D.new()
	s.centered = false
	s.material = _mat
	add_child(s)
	_set_frame(s, frame, Vector2.ZERO)
	return s

func _set_frame(s: Sprite2D, frame: int, part_off: Vector2) -> void:
	var fr: Dictionary = _json.frames[frame]
	if s.get_meta("frame", -1) != frame:
		s.texture = load(DIR + "/" + fr.png)
		s.set_meta("frame", frame)
	s.offset = Vector2(fr.ox, fr.oy) + part_off   # the part offset is applied before the scale

func _build() -> void:
	if muzzle != null:
		return
	position = Vector2.ZERO
	# depth = the tip piece depth + 65.536 (parts + 3 / 2 / 1 x 65.536): in front of the tentacles, muzzle frontmost
	z_index = 5 + 8 + 1
	muzzle = _part(MUZZLE_FIRST)
	muzzle.z_index = 2
	bar = _part(BAR_FRAME)
	bar.z_index = 1
	bar.visible = false
	head = _part(HEAD_FRAMES[0])
	head.z_index = 0
	head.visible = false

func _follow(e: Node2D) -> void:   # pre-update: O = +0x48 (the owner's live position) + the boss's current tip offset, the aim = the boss's current aim
	if e.has_method("tip_offset"):
		origin = e.position + e.tip_offset(sat)
		aim = e.tip_dir(sat)
		angle = aim.angle()

func beam_end() -> Vector2:
	return origin + aim * length

# the damage quad (states 1 and 2, vt+0x43c): corners O + 10 W1 n, O - 10 W1 n, O + (L + 36) d - 10 W1 n, O + (L + 36) d + 10 W1 n, n = (-sin a, cos a)
func hit_rects() -> Array:
	if dead or not harmful or (phase != 1 and phase != 2):
		return []
	var hw := HALF_W * w1
	if hw <= 0.0:
		return []
	var n := Vector2(-aim.y, aim.x) * hw
	var e := origin + aim * (maxf(length, 0.0) + QUAD_EXTRA)
	return [HitQuad.new(PackedVector2Array([origin + n, origin - n, e - n, e + n]))]

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	var o = owner_ref.get_ref() if owner_ref != null else null
	if player_origin.is_valid():
		var po = player_origin.call()
		if po == null:
			_remove()   # the owner left the world
			return
		origin = po
		t += dt
	if owner_ref != null and (o == null or ("removed" in o and o.removed)):
		_remove()   # no boss: nothing to report to
		return
	if o != null:
		t += dt
		if o.has_method("laser_stop") and o.laser_stop():   # the stop byte = the boss dead flag: removed at once
			_remove()
			return
		_follow(o)
	if phase == 3:
		_end()
		return
	# the previous update's ray result
	blocked = false
	if _ray_blocked:
		blocked = true
		length = _ray_dist - RAY_EXTRA
	match phase:
		0:
			step_t += dt
			if step_t >= STEP_T:
				step_t -= STEP_T
				if muzzle_f >= MUZZLE_LAST:
					phase = 1
					width = 0.0
					bar.visible = true
					head.visible = true
				else:
					muzzle_f += 1
		1:
			if not blocked:
				length += FAST * dt
			width += W_RISE * dt
			if width >= 1.0:
				width = 1.0
				phase = 2
		2:
			if not blocked:
				length += GROW * dt
			width -= W_FALL * dt
			w1 = maxf(width, 0.0)
			if width <= 0.0:
				phase = 3
				_done_byte(o)
	if phase == 1 or phase == 2:
		head_t += dt
		if head_t >= STEP_T:
			head_t -= STEP_T
			head_i = (head_i + 1) % 4
		if blocked:
			_blocked_fx(dt, o)
		_post_ray()
	_draw_parts()

func _post_ray() -> void:   # vt+0x3d4: a ray O .. O + (L + 28) d; the host answers on the next update
	_ray_blocked = false
	if stage_hit == null:
		return
	var a := origin
	var b := origin + aim * (maxf(length, 0.0) + RAY_EXTRA)
	var p: Vector2 = stage_hit.ray_cast(a, b, 3, true)
	if p != Vector2.INF:
		_ray_blocked = true
		_ray_dist = (p - a).length()
		_ray_pt = p

func _blocked_fx(dt: float, o) -> void:
	if player_origin.is_valid():   # no owner object: the same SE / puffs through the global helpers
		se_t -= dt
		if se_t <= 0.0:
			se_t = 0.2
			SePlayer.enemy_play(self, 0xab, origin)
		for i in 5:
			var e := FxSprite.spawn(get_parent(), 7, _ray_pt + Vector2(randf_range(-24.0, 24.0), randf_range(-24.0, 24.0)))
			if e != null and e.material is ShaderMaterial:
				e.material = e.material.duplicate()
				(e.material as ShaderMaterial).set_shader_parameter("palette_offset", 5)
				(e.material as ShaderMaterial).set_shader_parameter("shift_all", true)
		return   # SE 0xab every 0.2 s, 5 puffs (p_com00 anim 7, palette shift 5) at the ray hit point +-24 per update
	se_t -= dt
	if se_t <= 0.0:
		se_t = 0.2
		if o != null and o.has_method("se_at"):
			o.se_at(0xab, origin)
	if o != null and o.has_method("puff"):
		for i in 5:
			o.puff(_ray_pt + Vector2(randf_range(-24.0, 24.0), randf_range(-24.0, 24.0)), 5)

func _draw_parts() -> void:
	var rot := angle - PI * 0.5
	var wv := width if phase == 2 else 1.0   # the scale x: default 1 in state 1, W in state 2
	if phase == 0:
		wv = 1.0
	muzzle.position = origin
	muzzle.rotation = rot
	muzzle.scale = Vector2(wv, 1.0)
	_set_frame(muzzle, muzzle_f, Vector2.ZERO)
	var L := maxf(length, 0.0)
	bar.position = origin
	bar.rotation = rot
	bar.scale = Vector2(wv, L / 6.0)
	_set_frame(bar, BAR_FRAME, Vector2(0.0, 3.0))
	head.position = origin
	head.rotation = rot
	head.scale = Vector2(wv, minf(L, 1.0))
	_set_frame(head, HEAD_FRAMES[head_i], Vector2(0.0, L + 3.0))

func _done_byte(o) -> void:   # the laser writes the done byte of its satellite (+0x4550 + k) through the owner pointer word
	if o != null and o.has_method("laser_finished"):
		o.laser_finished(sat)

func _end() -> void:
	dead = true
	harmful = false
	queue_free()
