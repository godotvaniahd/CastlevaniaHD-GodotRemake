# Soma's Brauner soul (RB toggle, soulset local 5, class 14; SO-B2-3, docs/attacks/soul/brauner.md): a painter that follows Soma's body centre and leaves ink blobs.
# Stroke (RB on, |centre - last| > 14 px): SE 0x138, 1 or 2 droplets at `last`, a blob at `last` in ring slot `index` (a live blob keeps its slot), index = (index + 1) % 60.
# Blob: p_es06 frame 3, random angle, scale 0 -> 1 at +0.1 per physics frame, after 3 s (or dissolve) SE 0x139 + shrink -0.1 per frame, then gone. One 16 x 16 region per
# blob while RB is on and the blob is not hit / gone; each frame at most ONE blob (first in slot order touching an enemy) pops (SE 0x139, shrink, no region).
# RB off (release / MP out / Soma gone): no regions; dissolve 40 blobs/s from the oldest; the painter goes when every slot is gone.
# Droplets: p_Brau00 frame 0x7a + randi(0, 3), speed 40..80, heading.y += 0.098 per frame, alpha 255 - frand(400, 800) x age.
# Rule 9: the blob regions are HITTABLE (flag 8 of 0x8000300a): `blob_rects()` lists them for enemy attacks that react to breakable targets; the player's own
# attacks never pop them (they are Soma's own). No HP.
# Same interface as the other guardian objects (SomaGuardian drives it): step(dt), release(), dead, power, hit_rects().
class_name SomaSoulBrauner extends Node2D
const BLOB_DIR := "res://assets/fx/skill/es/es06"
const BLOB_FRAME := 3
const DROP_DIR := "res://assets/enemies/brau00"
const DROP_FRAME := 0x7a
const SLOTS := 60
const STROKE_DIST := 14.0
const BLOB_SIZE := 16.0
const LIFE := 3.0
const SCALE_STEP := 0.1
const DISSOLVE_RATE := 40.0
const SE_STROKE := 0x138
const SE_POP := 0x139
const FLAGS := 0x8000300a
const POWER_LOCAL := 5

var power := 0.0
var dead := false
var released := false
var index := 0
var last := Vector2.ZERO
var started := false
var owner_point := Callable()
var owner_gone := Callable()
var targets := Callable()
var enemy_shots := Callable()   # () -> stage.bones (BR-B1 / BR-B2: enemy shots pop a blob and get their player-body reaction)
var blobs: Array = []          # SLOTS entries: null or {pos, rot, scale, age, state (0 live, 1 shrinking), spr}
var drops: Array = []
var strokes := 0
var popped_this_frame: Dictionary = {}
var _diss := 0.0
var _gone_rects: Array = []
var rng := RandomNumberGenerator.new()

func setup_painter(dmg: float) -> void:
	power = dmg
	blobs.resize(SLOTS)
	rng.randomize()
	set_meta("hit_flags", FLAGS)
	set_meta("knock_speed", 0.0)

func release() -> void:
	released = true

func _ready() -> void:
	z_index = DrawOrder.ENEMY_FIRE
	if owner_point.is_valid():
		var c = owner_point.call()
		if c != null:
			last = c
	started = true

func live_count() -> int:
	var n := 0
	for b in blobs:
		if b != null:
			n += 1
	return n

func _stroke(c: Vector2) -> void:
	strokes += 1
	Player.attack_se(self, SE_STROKE, c)
	var dir := (last - c).normalized()
	var frame := DROP_FRAME + rng.randi_range(0, 3)   # one picture for the whole stroke (0x8249d548)
	for i in rng.randi_range(1, 2):
		_droplet(dir, frame)
	if blobs[index] == null:
		var b := {"pos": last, "rot": -rng.randf_range(0.0, PI), "scale": 0.0, "age": 0.0, "state": 0, "spr": null}
		var spr := SomaSoulFx.frame_sprite(BLOB_DIR, BLOB_FRAME)
		if spr != null:
			spr.position = last
			spr.rotation = b.rot
			spr.scale = Vector2.ZERO
			spr.z_index = index % 1   # one band: the slot depth step is 0.65536 (below one z)
			add_child(spr)
		b.spr = spr
		blobs[index] = b
	index = (index + 1) % SLOTS
	last = c

func _droplet(dir: Vector2, frame: int) -> void:
	var n := Vector2(-dir.y, dir.x)
	var heading := Vector2.from_angle(dir.angle() + rng.randf_range(-0.6, 0.6))
	var d := {"pos": last + n * rng.randf_range(-3.0, 3.0), "heading": heading, "speed": rng.randf_range(40.0, 80.0),
		"fade": rng.randf_range(400.0, 800.0), "age": 0.0, "spr": null}
	var spr := SomaSoulFx.frame_sprite(DROP_DIR, frame)
	if spr != null:
		spr.position = d.pos
		spr.z_index = 2
		add_child(spr)
	d.spr = spr
	drops.append(d)

func blob_rect(b: Dictionary) -> Rect2:
	return Rect2(b.pos - Vector2(BLOB_SIZE, BLOB_SIZE) * 0.5, Vector2(BLOB_SIZE, BLOB_SIZE))

func blob_rects() -> Array:   # the hittable regions (flag 8)
	var out: Array = []
	if released or dead:
		return out
	for b in blobs:
		if b != null:
			out.append(blob_rect(b))
	return out

func hit_rects() -> Array:
	var out := blob_rects()
	out.append_array(_gone_rects)
	return out

## The pair a blob's own query finds (brauner.md "Who pops a blob", BR-B1): route 1 = an enemy-side region with an attack bit (flags & 7): a live enemy's contact shape
## (default flags 0x40000009, ATK 0 still counts) or an enemy shot of `enemy_shots` (stage.bones: enemy side, attacking, harmful, not dead; neutral gimmick entries stay out);
## route 2 = an enemy hurt shape. Enemies first, then bones (registration order). Returns the shot (BR-B2 reaction), true for an enemy, null for nothing.
func _pair(r: Rect2) -> Variant:
	for e in (targets.call() if targets.is_valid() else []):
		if not is_instance_valid(e) or e.removed or not e.visible or e.hp <= 0.0 or (e.has_method("hittable") and not e.hittable()):
			continue
		var cf: int = e.contact_flags() if e.has_method("contact_flags") else 0x40000009
		var cs: Array = e.contact_shapes() if e.has_method("contact_shapes") else (e.contact_boxes() if e.has_method("contact_boxes") else [])
		if cf & 7 != 0 and HitCheck.any(cs, r):
			return true
		if HitCheck.first_hurt([r], e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()) >= 0:
			return true
	for b in (enemy_shots.call() if enemy_shots.is_valid() else []):
		if not is_instance_valid(b) or not b.get("harmful") or b.get("dead"):
			continue
		var fl: int = int(b.flags) if "flags" in b else 0
		if (fl & 0xc0000000) != 0x40000000 or (fl & 7) == 0:
			continue
		if HitCheck.first(b.hit_rects(), r) != null:
			return b
	return null

func _contact(r: Rect2) -> bool:
	return _pair(r) != null

func _shrink_start(b: Dictionary) -> void:
	b.state = 1
	Player.attack_se(self, SE_POP, last)

## BR-B3 (route 2, enemy shots query mask 3): a breakable enemy shot (take_player_hit + hurt_rect) over a live blob is struck by the blob power (its own re-hit gate)
## and the blob pops; at most one blob pops per frame (the pop of step() counts).
func strike_shots(shots: Array) -> void:
	if released or dead or not _gone_rects.is_empty():
		return
	for i in SLOTS:
		var b = blobs[i]
		if b == null or b.state != 0:
			continue
		var br := blob_rect(b)
		for sh in shots:
			if not is_instance_valid(sh) or not sh.has_method("take_player_hit") or ("dead" in sh and sh.dead):
				continue
			if HitCheck.overlap(sh.hurt_rect(), br):
				sh.take_player_hit(power, FLAGS, b.pos)
				_gone_rects.append(br)
				_shrink_start(b)
				return

## CC-SO-5 (0x8249d400, message 2): the paint blob that broke a candle pops like one that met an enemy (first live blob in slot order over the candle); nothing else.
func on_candle(c: Node2D) -> void:
	if released or dead:
		return
	var rs: Array = HitCheck.rects_of(c)
	for i in SLOTS:
		var b = blobs[i]
		if b != null and b.state == 0 and HitCheck.any_of([blob_rect(b)], rs):
			_gone_rects.append(blob_rect(b))
			_shrink_start(b)
			return

func step(dt: float) -> void:
	if dead:
		return
	var f := dt * 60.0
	_gone_rects = []
	if not released and owner_gone.is_valid() and owner_gone.call():
		released = true
	if not released and owner_point.is_valid():
		var c = owner_point.call()
		if c != null and (c as Vector2).distance_to(last) > STROKE_DIST:
			_stroke(c)
	# the pop: at most one blob per frame, the first in slot order that touches an enemy
	if not released:
		for i in SLOTS:
			var b = blobs[i]
			if b != null and b.state == 0:
				var pr = _pair(blob_rect(b))
				if pr == null:
					continue
				if pr is Node and is_instance_valid(pr) and pr.has_method("on_player_hit"):
					pr.on_player_hit()   # BR-B2: the shot reacts as to a player body (base slot vt+0x80 / DLL vt+0x44), no damage
				_gone_rects.append(blob_rect(b))   # the contact frame still hits
				_shrink_start(b)
				break
	if released:
		_diss += dt
		var want := int(_diss * DISSOLVE_RATE)
		var k := 0
		while want > 0 and k < SLOTS:
			var b = blobs[(index + k) % SLOTS]
			k += 1
			if b != null and b.state == 0:
				_shrink_start(b)
				want -= 1
		_diss -= float(int(_diss * DISSOLVE_RATE)) / DISSOLVE_RATE
	for i in SLOTS:
		var b = blobs[i]
		if b == null:
			continue
		if b.state == 0:
			b.age += dt
			b.scale = minf(b.scale + SCALE_STEP * f, 1.0)
			if b.age >= LIFE:
				_shrink_start(b)
		else:
			b.scale -= SCALE_STEP * f
		if b.scale <= 0.0 and b.state == 1:
			if b.spr != null:
				b.spr.queue_free()
			blobs[i] = null
		elif b.spr != null:
			b.spr.scale = Vector2.ONE * maxf(b.scale, 0.0)
	for d in drops:
		d.age += dt
		d.heading.y += 0.098 * f
		d.pos += d.heading * d.speed * dt
		var a: float = 255.0 - d.fade * d.age
		if d.spr != null:
			d.spr.position = d.pos
			d.spr.modulate.a = maxf(a, 0.0) / 255.0
		if a <= 0.0:
			d.age = -1.0
			if d.spr != null:
				d.spr.queue_free()
	drops = drops.filter(func(d): return d.age >= 0.0)
	if released and live_count() == 0:
		dead = true
		queue_free()

func _exit_tree() -> void:
	pass
