# Player DLL effect event 0xc: the dust puff emitter (host effect vtable 0x821e9484, emitter 0x8222ee08(interval, alpha, owner, kind, count, fade_on_state_change),
# vtable 0x821e0ba8, update 0x8222f208, draw 0x8222f450 -> 0x8222f678). Values: docs/EFFECTS.md "Player DLL effect events" (CONFIRMED unless tagged).
# Each puff = p_com00 anim 0x38 `m_smoke0` (frames 414..423, 35 ticks, life L = the anim length). Users: Spin Kick / Danger Knee touch-down (kind 0, 2 puffs,
# 0.03 s), Sliding Kick landing (kind 5), Forward Roll (kind 1), Sonic Strike (kind 2).
# Godot: a top-level child of the owner player (freed with it); `stop()` = the owner's state changed: every puff goes to its fade phase, no more are made.
# INFERRED: the puff's anim time starts at frand(0, L) (the exe's +0x6c is read as a start offset) and the anim holds its last frame past L.
class_name PlayerDust extends Node2D

const ANIM := 0x38
## Kind overrides (0x8222ee08): kind -> [count, interval]; kinds 0 keeps the given values.
const KINDS := {1: [4, 0.04], 2: [4, 0.03], 3: [2, 0.0], 4: [2, 0.0], 5: [2, 0.0], 6: [3, 0.03]}

var owner_player: Player = null
var kind := 0
var count := 5
var interval := 0.04
var alpha0 := 0.7
var stopped := false
var made := 0
var timer := 0.0
var puffs: Array = []   # {x, y, o, yo, vx, vy, scale, alpha, flip (0 / 2), t, start}
var life := 0.0         # L: the anim length in seconds
# Positional emitter (exe ctor 0x8222f020, Rock landing dust): fixed point, no owner, spawn direction, own scale range.
var positional := false
var point := Vector2.ZERO
var dir_x := 0.0
var scale_lo := 0.8
var scale_hi := 1.0

## Make the emitter on `who`: `data` = {kind, count, interval, alpha} like the exe's data block (count 0 -> 5).
static func spawn(who: Player, p_kind: int, p_count := 5, p_interval := 0.04, p_alpha := 0.7) -> PlayerDust:
	if who == null or not Dust._load():
		return null
	var d := PlayerDust.new()
	d.owner_player = who
	d.kind = p_kind if p_kind >= 1 and p_kind <= 6 else 0
	d.count = p_count if p_count > 0 else 5
	d.interval = p_interval
	d.alpha0 = p_alpha
	if KINDS.has(d.kind):
		d.count = int(KINDS[d.kind][0])
		d.interval = float(KINDS[d.kind][1])
	d.top_level = true
	d.z_index = DrawOrder.ENEMY_BACK   # the puff sprites keep depth 0 on layer 3 (0x8222f5a0..0x8222f5d4, draw 0x8222f75c): behind every character
	d.material = Dust._mat
	d.life = d._anim_seconds()
	who.add_child(d)
	return d

## Positional emitter (0x8222f020): `p_kind` 5 = 2 puffs, else 1; interval 0 (one puff per frame), alpha 0.7, no owner-state fade, scale frand(lo, hi);
## `p_dir_x` < 0 flips a kind-0 puff. Added under `parent` (freed with it), frees itself after the last puff.
static func spawn_at(parent: Node, p_point: Vector2, p_kind: int, p_dir_x: float, p_scale_lo := 1.2, p_scale_hi := 1.5) -> PlayerDust:
	if parent == null or not Dust._load():
		return null
	var d := PlayerDust.new()
	d.positional = true
	d.point = p_point
	d.dir_x = p_dir_x
	d.kind = p_kind
	d.count = 2 if p_kind == 5 else 1
	d.interval = 0.0
	d.alpha0 = 0.7
	d.scale_lo = p_scale_lo
	d.scale_hi = p_scale_hi
	d.top_level = true
	d.z_index = DrawOrder.ENEMY_BACK   # the puff sprites keep depth 0 on layer 3 (0x8222f5a0..0x8222f5d4, draw 0x8222f75c): behind every character
	d.material = Dust._mat
	d.life = d._anim_seconds()
	parent.add_child(d)
	return d

func _anim_seconds() -> float:
	var n := "a%03d" % ANIM
	var t := 0.0
	for i in Dust._sf.get_frame_count(n):
		t += Dust._sf.get_frame_duration(n, i)
	return t / 60.0

## The owner's state changed: no more puffs, the live ones fade at once (fade flag).
func stop() -> void:
	stopped = true
	for p in puffs:
		p.t = maxf(float(p.t), 0.6 * life)

func _feet() -> Vector2:   # owner body-rect bottom centre (0x82448998)
	var r := owner_player.body_rect()
	return Vector2(r.get_center().x, r.end.y)

func _physics_process(dt: float) -> void:
	if not positional and (owner_player == null or not is_instance_valid(owner_player)):
		queue_free()
		return
	if not stopped:
		timer += dt
		if timer >= interval and made < count:
			timer = 0.0
			_emit(made)
			made += 1
	for p in puffs:
		_step_puff(p, dt)
	puffs = puffs.filter(func(p): return float(p.t) < life and float(p.alpha) > 0.0)
	if (stopped or made >= count) and puffs.is_empty():
		queue_free()
		return
	queue_redraw()

func _emit(k: int) -> void:
	var f2 := dir_x < 0.0 if positional else owner_player.facing < 0
	var o := randf_range(1.0, 3.0)
	var flip := 2 if f2 else 0
	var vx := randf_range(2.0, 4.0)
	if randf_range(0.0, 1.0) >= 0.5:
		o = -o
	if kind == 5:   # a pair spreading both ways (Sliding Kick landing)
		if k % 2 == 0:
			o = -2.0 * randf_range(1.0, 3.0)
			flip = 0
		else:
			o = 2.0 * randf_range(1.0, 3.0)
			flip = 2
		vx = 4.0 * randf_range(2.0, 4.0)
	var at := point if positional else _feet()
	puffs.append({"x": at.x, "y": at.y, "o": o, "yo": randf_range(-0.2, 0.0), "vx": vx, "vy": randf_range(-8.0, -4.0),
		"scale": randf_range(scale_lo, scale_hi), "alpha": alpha0, "a0": alpha0, "flip": flip, "t": 0.0, "start": randf_range(0.0, life)})

func _step_puff(p: Dictionary, dt: float) -> void:   # 0x8222faf0
	p.t = float(p.t) + dt
	var s := -1.0 if int(p.flip) == 0 else 1.0
	p.x = float(p.x) + s * float(p.vx) * dt / life
	p.vx = float(p.vx) - float(p.vx) * dt
	p.y = float(p.y) + float(p.vy) * dt / life
	p.vy = float(p.vy) - float(p.vy) * dt
	if float(p.t) >= 0.6 * life:
		p.alpha = float(p.alpha) - float(p.a0) * dt / (0.4 * life)

func _draw() -> void:
	var n := "a%03d" % ANIM
	var offs: Array = Dust._sf.get_meta("offsets")[n]
	var nf: int = Dust._sf.get_frame_count(n)
	for p in puffs:
		var at: float = float(p.start) + float(p.t)
		var acc := 0.0
		var fi := nf - 1
		for i in nf:
			acc += Dust._sf.get_frame_duration(n, i) / 60.0
			if at < acc:
				fi = i
				break
		var tex: Texture2D = Dust._sf.get_frame_texture(n, fi)
		var off: Vector2 = offs[fi]
		var sc := float(p.scale)
		var pos := Vector2(int(float(p.x) + float(p.o)), int(float(p.y) + float(p.yo)) + int((1.0 - sc) * tex.get_height() * 0.5))
		var col := Color(1, 1, 1, clampf(float(p.alpha), 0.0, 1.0))
		var w := tex.get_width() * sc
		if int(p.flip) == 2:
			draw_texture_rect(tex, Rect2(pos + Vector2(-(off.x * sc) - w, off.y * sc), Vector2(w, tex.get_height() * sc)), false, col)
		else:
			draw_texture_rect(tex, Rect2(pos + off * sc, Vector2(w, tex.get_height() * sc)), false, col)
