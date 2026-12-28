## Charlotte's DLC learning spells (locals 23 R. Fireball, 24 R. Summon Skeleton, 25 R. Deathscythe; docs/attacks/spell/r-fireball.md "Host path for Charlotte's cast").
## DLC-5 host sync correction (2026-11-21, DLC_ENEMIES.md "Shell <-> DLL sync phases", CONFIRMED): the shell pushes its own values into the DLL before the DLL Init, so
## (a) the DLL rank = spell level - 1 at the Init (every count table scales with the level) and (b) the DLL children carry the learningset_dlc ROW values (flags,
## power, re-hit): they HURT ENEMIES like the cast object. The older "rank 0 / registry flags / partner-only" readings (DLC-1 count, DLC-2b, DLC-3b, DLC-4) are gone.
## The DLL objects are the enemy-side DllShotFireball / DllShotBone, wrapped here in the player-shot contract (hit_rects / power / dead / on_hit) of CharlotteSpellObj;
## one CharlotteDlcShot per cast owns all the children of the cast (their re-hit list key is the cast's, as for every multi-shot Charlotte spell).
## - R. Fireball: 1 + [0, 1, 1, 1, 2, 2, 2, 2, 4][rank] fireballs at the owner point + (25 d, -4): the main one at (150 d, 0), extras at unit (d, -0.15) / (d, 0.15) /
##   (d, -0.3) / (d, 0.3) x 150; 3 s; each ends on its first contact (enemy / breakable shot / tile / guard); flags 0x80000102 knock 200, row power, re-hit 1 f.
## - R. Summon Skeleton: the skeleton at the cast point + (30 d, 20) (no box, no gravity, p_FCskl anim 0), one thrown bone (DllShotBone) per 0.1 s from its point +
##   (0, -16) at (vx_k d, -330), vx_k = 30 / 50 / 80 / 110 / 140, count [1, 2, 2, 3, 3, 4, 4, 4, 5][rank]; 1.0 s after the last throw the skeleton is gone (the bones fly
##   on). Bones: flags 0x80000042 knock 150, row power 10 .. 80, re-hit 18 f, pierce enemies, pop on tile / guard.
## - R. Deathscythe: emitter at the cast point + (15 d, 0), (5 + rank) attack-role scythes one per 0.1 s, each at the emitter + u x frand(8, 24), u = (d cos a, sin a),
##   a = frand(-36, 36) deg, heading u (1 s flicker, then 96 px/s, life 4 s); flags 0x80000022 knock 100, row power 9 .. 27, re-hit 1 f; a scythe ends (FCcommon anim 2
##   pop) on a tile / guard / contact. The box counts only while the part is shown (flicker frames hidden: INFERRED from the box walk of a hidden part).
## Co-op partners are never hurt (flags 0x80000000 = player-owned: the player damage gate ignores them outside Survival; Survival is not built here).
class_name CharlotteDlcShot extends CharlotteSpellObj

const FIREBALL_OFFSET := Vector2(25.0, -4.0)
const FIREBALL_EXTRA := [0, 1, 1, 1, 2, 2, 2, 2, 4]   # table 0x83a01d00 by rank (extras on top of the main fireball)
const FIREBALL_YS := [-0.15, 0.15, -0.3, 0.3]          # extra directions (dir, y)
const SKELETON_OFFSET := Vector2(30.0, 20.0)
const THROW_DELAY := 0.1          # 0x83a81d00
const BONE_FROM := Vector2(0.0, -16.0)   # 0x83a81d7c
const BONE_VX := [30.0, 50.0, 80.0, 110.0, 140.0]   # vx_k table 0x83a81d08
const BONE_VY := -330.0
const BONE_COUNT := [1, 2, 2, 3, 3, 4, 4, 4, 5]     # table 0x83a81d30 by rank
const AFTER_THROW := 1.0
const EMITTER_X := 15.0          # 0x84501cfc
const SPAWN_DIST := Vector2(8.0, 24.0)   # 0x84501d34 / 0x84501d38
const SCYTHE_BASE := 5            # table 0x84501d0c = 5 .. 13 by rank
const SCYTHE_INTERVAL := 0.1
const SCYTHE_SPEED := 96.0
const SCYTHE_FAN_DEG := 36.0
const SCYTHE_WARN := 1.0
const SCYTHE_LIFE := 4.0
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const SCYTHE_DIR := "res://assets/enemies_dlc/02/dll_fcdeath/fcdeath"
const SCYTHE_BOX := Rect2(-4, -5, 8, 8)   # frame box 0 of fcdeath anim 1 (CONFIRMED, r-deathscythe.md "Exe read 2026-11-21")

var skeleton := false
var scythe := false               # R. Deathscythe emitter
var rank := 0                     # spell level - 1
var fireballs: Array = []         # R. Fireball: the DllShotFireball children
var bones: Array = []             # R. Summon Skeleton: the thrown DllShotBone children
var scythes: Array = []           # {node: Node2D, v: Vector2, t: float}
var emitted := 0
var emit_t := 0.0
var _scythe_sf: SpriteFrames = null
var body: DllShotBone = null      # DLC-5: the drawn skeleton (index 0)
var body_gone := false
var pops: Array = []              # DLC-6: FCcommon pop effects in progress
var _common_sf: SpriteFrames = null
var _common_mat: Material = null
var is_solid := Callable()
var stage_hit: StageHit = null
var t := 0.0
var thrown := 0
var rng := RandomNumberGenerator.new()
var spec_pos := Vector2.ZERO
var on_shot := Callable()         # SO-G14: hands the companion shot (the children other than index 0) to the host
var kids: Kids = null
const SHARED_KEY := 2             # slot kind 0 + 2: every child but index 0 shares one re-hit entry per caster (0x8248faf8 -> 0x82487ef8(.., 0, 0))

static func fireball_count(rk: int) -> int:
	return 1 + int(FIREBALL_EXTRA[clampi(rk, 0, FIREBALL_EXTRA.size() - 1)])

static func bone_count(rk: int) -> int:
	return int(BONE_COUNT[clampi(rk, 0, BONE_COUNT.size() - 1)])

static func scythe_count(rk: int) -> int:
	return SCYTHE_BASE + clampi(rk, 0, 8)

static func make_fireball(facing: int, dmg: float, at: Vector2, rk := 0, hand_over := Callable()) -> CharlotteDlcShot:
	var s := CharlotteDlcShot.new()
	s.on_shot = hand_over
	s.dir = -1 if facing < 0 else 1
	s.power = dmg
	s.rank = rk
	s.rng.randomize()
	var start := at + Vector2(FIREBALL_OFFSET.x * s.dir, FIREBALL_OFFSET.y)
	for k in fireball_count(rk):
		var v := Vector2.ZERO if k == 0 else Vector2(float(s.dir), float(FIREBALL_YS[k - 1]))   # spec 0 -> (150 d, 0)
		var f := DllShotFireball.make(start, v, facing < 0, dmg, s.rng, 0x80000102)
		s.fireballs.append(f)
		s.add_child(f)
	return s

static func make_skeleton(facing: int, dmg: float, at: Vector2, rk := 0, hand_over := Callable()) -> CharlotteDlcShot:
	var s := CharlotteDlcShot.new()
	s.on_shot = hand_over
	s.skeleton = true
	s.dir = -1 if facing < 0 else 1
	s.power = dmg
	s.rank = rk
	s.rng.randomize()
	s.spec_pos = at + Vector2(SKELETON_OFFSET.x * s.dir, SKELETON_OFFSET.y)
	return s

static func make_deathscythe(facing: int, dmg: float, at: Vector2, rk := 0, hand_over := Callable()) -> CharlotteDlcShot:
	var s := CharlotteDlcShot.new()
	s.on_shot = hand_over
	s.scythe = true
	s.power = dmg
	s.dir = -1 if facing < 0 else 1
	s.rank = rk
	s.rng.randomize()
	s.spec_pos = at + Vector2(EMITTER_X * s.dir, 0.0)   # DLC-6: the emitter
	return s

func _link(shot: DllShotBase) -> void:
	shot.set("is_solid", is_solid)
	shot.hit = stage_hit

## The live regions of the children: [[rect, child], ...] (child = DllShotFireball / DllShotBone / scythe dictionary). `group`: 0 = the index-0 child only (keeps the cast's
## re-hit key), 1 = the other children (one shared key per caster, SO-G14), -1 = all.
func _child_rects(group := -1) -> Array:
	var out: Array = []
	if dead:
		return out
	for i in fireballs.size():
		var f = fireballs[i]
		if is_instance_valid(f) and not f.dead and f.harmful and _in_group(i, group):
			for r in f.hit_rects():
				out.append([r, f])
	for i in bones.size():
		var b = bones[i]
		if is_instance_valid(b) and not b.dead and b.harmful and _in_group(i, group):
			for r in b.hit_rects():
				out.append([r, b])
	for c in scythes:
		var n: Node2D = c.node
		if is_instance_valid(n) and n.visible and _in_group(int(c.get("idx", 1)), group):
			out.append([Rect2(n.global_position + SCYTHE_BOX.position, SCYTHE_BOX.size), c])
	return out

static func _in_group(idx: int, group: int) -> bool:
	return group < 0 or (group == 0) == (idx == 0)

func hit_rects() -> Array:
	return _child_rects(0 if on_shot.is_valid() else -1).map(func(p: Array) -> Rect2: return p[0])

## SO-G14: the companion shot of the children other than index 0 (own re-hit entry: the caster's shared key). It exists only while the host gave a hand-over callable.
class Kids extends CharlotteSpellObj:
	var parent_shot: CharlotteDlcShot = null
	func _physics_process(_dt: float) -> void:
		if parent_shot == null or not is_instance_valid(parent_shot) or parent_shot.dead:
			dead = true
			queue_free()
	func hit_rects() -> Array:
		if dead or parent_shot == null or not is_instance_valid(parent_shot):
			return []
		return parent_shot._child_rects(1).map(func(p: Array) -> Rect2: return p[0])
	func on_hit(e: Node2D) -> void:
		if parent_shot != null and is_instance_valid(parent_shot):
			parent_shot._on_hit_group(e, 1)
	func _on_solid() -> void:
		if parent_shot != null and is_instance_valid(parent_shot):
			parent_shot._on_solid_group(1, (get_meta("guard_shape") if has_meta("guard_shape") else null))

func _make_kids() -> void:
	kids = Kids.new()
	kids.parent_shot = self
	kids.power = power
	kids.dir = dir
	for m in ["hit_flags", "knock_speed", "rehit_time"]:
		if has_meta(m):
			kids.set_meta(m, get_meta(m))
	kids.set_meta("rehit_key", SHARED_KEY)
	kids.set_meta("rehit_fixed", true)
	on_shot.call(kids)

## Does the target `e` (an enemy or a breakable shot) touch the region `r`? Unknown shapes count as touching.
static func _touches(e: Object, r: Rect2) -> bool:
	var boxes: Array = []
	if e.has_method("hurt_shapes"):
		boxes = e.hurt_shapes()
	elif e.has_method("hurt_boxes"):
		boxes = e.hurt_boxes()
	elif e.has_method("hurt_rects"):   # CC-CH-3: a candle (hurt_rects, no take_player_hit): only the child over it ends
		boxes = e.hurt_rects()
	elif e.has_method("hurt_rect"):
		boxes = [e.hurt_rect()]
	else:
		return true
	for hb in boxes:
		if HitCheck.any([r], hb.bounds() if hb is HitQuad else hb):
			return true
	return false

func _end_child(child: Variant) -> void:
	if child is Dictionary:
		if scythes.has(child):
			_pop_scythe(child)
	elif is_instance_valid(child):
		child.on_player_hit()   # DllShotFireball / DllShotBone pop

## Fireball and scythe end on their first contact; the bone pierces enemies and breakable shots (only a tile / guard pops it).
func on_hit(e: Node2D) -> void:
	_on_hit_group(e, 0 if on_shot.is_valid() else -1)

func _on_hit_group(e: Node2D, group: int) -> void:
	if skeleton:
		return
	for p in _child_rects(group):
		if e == null or not is_instance_valid(e) or _touches(e, p[0]):
			_end_child(p[1])

## Guard region (shared fix 2, SO-G14): only the child that touches the guard shape ends (the hit walk passes it in the meta "guard_shape"; without it every live child of the group ends).
func _on_solid() -> void:
	_on_solid_group(0 if on_shot.is_valid() else -1, (get_meta("guard_shape") if has_meta("guard_shape") else null))

func _on_solid_group(group: int, shape: Variant) -> void:
	for p in _child_rects(group):
		if shape == null or HitCheck.any([p[0]], shape.bounds() if shape is HitQuad else shape):
			_end_child(p[1])

func _step_scythe(dt: float) -> void:
	emit_t += dt
	var total := scythe_count(rank)
	while emitted < total and emit_t >= SCYTHE_INTERVAL * float(emitted):
		_emit_scythe()
		emitted += 1
	var alive := false
	for q in pops.duplicate():
		if not is_instance_valid(q):
			pops.erase(q)
	for c in scythes.duplicate():
		var n: Node2D = c.node
		c.t += dt
		if c.t >= SCYTHE_LIFE:
			n.queue_free()
			scythes.erase(c)
			continue
		if ShotTileHit.touch(is_solid, n.position) != 0:
			_pop_scythe(c)
			continue
		alive = true
		var flick: bool = c.t < SCYTHE_WARN
		if flick:
			n.visible = not n.visible   # flickers every update
		else:
			n.visible = true
			n.position += c.v * dt
	if emitted >= total and not alive and pops.is_empty():
		dead = true

func _emit_scythe() -> void:
	if _scythe_sf == null:
		_scythe_sf = OpdLoader.load_object(SCYTHE_DIR)
	var ang := deg_to_rad(rng.randf_range(-SCYTHE_FAN_DEG, SCYTHE_FAN_DEG))
	var u := Vector2(float(dir) * cos(ang), sin(ang))   # spec vector direction = the heading
	var v := u * SCYTHE_SPEED
	var holder := Node2D.new()
	holder.position = spec_pos + u * rng.randf_range(SPAWN_DIST.x, SPAWN_DIST.y)
	var spr := StepSprite.new()
	spr.sprite_frames = _scythe_sf
	spr.material = OpdLoader.make_material(SCYTHE_DIR)
	spr.centered = false
	_scythe_sf.set_animation_loop("a001", true)
	spr.play("a001")
	SpriteFlip.place(spr, _scythe_sf.get_meta("offsets")["a001"][0], rng.randi_range(0, 999) < 500, 0.0)   # random part flip
	holder.add_child(spr)
	holder.z_index = DrawOrder.FRONT   # layer 5 (shot DLL)
	add_child(holder)
	scythes.append({"node": holder, "v": v, "t": 0.0, "idx": emitted})

## DLC-6: the scythe ends: the FCcommon anim 2 pop at its point (a tile / guard / contact, `0x845121d8`).
func _pop_scythe(c: Dictionary) -> void:
	var n: Node2D = c.node
	if _common_sf == null:
		_common_sf = OpdLoader.load_object(COMMON_DIR)
		_common_mat = OpdLoader.make_material(COMMON_DIR)
	var fx := AttackFx.fx_sprite_from(self, _common_sf, _common_mat, 2, n.position)
	if fx != null:
		fx.z_index = DrawOrder.FRONT   # layer 5 (shot DLL)
		pops.append(fx)
	n.queue_free()
	scythes.erase(c)

func _throw_bone() -> void:
	var vx: float = BONE_VX[mini(thrown, BONE_VX.size() - 1)]
	var b := DllShotBone.make(spec_pos + BONE_FROM, Vector2(vx * dir, BONE_VY), dir < 0, power, rng)
	_link(b)
	bones.append(b)
	add_child(b)
	thrown += 1
	t = 0.0

func step(dt: float) -> void:
	age += dt
	t += dt
	if kids == null and on_shot.is_valid():
		_make_kids()
	if scythe:
		_step_scythe(dt)
		return
	for f in fireballs:
		if is_instance_valid(f):
			_link(f)
	if skeleton:
		if body == null and not body_gone:   # DLC-5: the skeleton itself, drawn from the start (0.1 s + 1.0 s after the last throw)
			body = DllShotBone.make_skeleton(spec_pos, dir < 0, rng)
			add_child(body)
		if thrown < bone_count(rank) and t >= THROW_DELAY:
			_throw_bone()
		if thrown >= bone_count(rank) and t >= AFTER_THROW and not body_gone:
			body_gone = true   # the skeleton is gone; its bones fly on until they pop
			if is_instance_valid(body):
				body.queue_free()
		var live := false
		for b in bones:
			live = live or (is_instance_valid(b) and not b.dead)
		if body_gone and not live:
			dead = true
		harmful = live
		return
	var any := false
	for f in fireballs:
		any = any or (is_instance_valid(f) and not f.dead)
	if not any:
		dead = true
	harmful = any
