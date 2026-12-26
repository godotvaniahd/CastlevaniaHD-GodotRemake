# Cave Troll tongue (docs/enemies/cyupa.md "Tongue"): skill object class 0x824ac220 (0x330 B, vtable 0x821eada8, soul skill 0x1c),
# drawn from p_cyupa frame 0x22 (16 x 16) stretched along its direction while it grows, as a waving ribbon while it pulls back (0x824acab8). The owner moves it every frame (mouth point).
# Update 0x824ac4e8 (CONFIRMED): sub 0 SE 0x5f SE_EN_CHUPA_SITA_NOBASU, step = max x 0.1; sub 1 grows len += step, step x 0.95 (the 0.95
# multiplier agrees on PS3 and Xbox) until len >= max; then step = life x max x 0.04, sub 2 shrinks until len <= 0.01, removed. Length unit = 16 px.
# Hit registration vt+0x78 0x824ace50 only in sub 1: a quad 2 px thick along the tongue (unit sin / cos offsets), power = owner ATK
# (0x82533878 enemy owner). Same interface as the other enemy shots (harmful, dead, atk, flags, hit_rects(), hits_rect()).
class_name EnemyCaveTrollTongue extends EnemyProjectile
const SEG := 16.0               # 0x821bdd38
const SE_STRETCH := 0x5f

var dir := Vector2.RIGHT        # unit direction (+0x178)
var max_len := 5.0              # ctor arg: 5 (lash), 9 (spin attack)
var life := 1.5                 # +0x1d8, set by the owner after the ctor
var length := 0.0               # +0x1e4
var step := 0.0                 # +0x180
var sub := 0                    # +0x32c
## The Cave Troll retains the soul row's piercing element. Gergoth overrides it on spawn.
var flags: int = 0x40000082
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 28)
var spr := Sprite2D.new()
var wave := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # +0x19c..: the wave clock of each knot, started one after the other
var wave_t := 0.0               # +0x194: time since the pull back began
const KNOTS := [0.2, 1.0 / 3.0, 0.5, 2.0 / 3.0, 5.0 / 6.0, 1.0]   # 0x821c8768
# Soma's Cave Troll soul (SO-E4, docs/attacks/soul/cave-troll.md): the same class from the cast point along (s, 0), max length = the slot kind (B 2 .. Down+B 5, 16 px per
# unit), following Soma while out, hits only while growing; the hold cast's end (or a cut) removes it at once (release()).
const SOUL_SPR := "res://assets/enemies/cyupa"
var power := 0.0                # the soul host's hit power
var follow := Callable()        # soul mode: the cast point

func _init() -> void:
	harmful = false   # until its own code switches it on

static func make_soul(facing: int, dmg: float, cast_point: Vector2, slot_kind: int) -> EnemyCaveTrollTongue:
	var tg := EnemyCaveTrollTongue.new()
	tg.position = cast_point
	tg.dir = Vector2(-1.0 if facing < 0 else 1.0, 0.0)
	tg.max_len = float(slot_kind)
	tg.life = 1.5
	tg.atk = dmg
	tg.power = dmg
	tg.flags = 0x80000082
	tg.build_soul_look()
	return tg

## The soul's sprite (frame 0x22 of p_cyupa, flipped with the facing). Also what a replayed copy builds (net/replay_shots.gd: the sprite does not cross the net).
func build_soul_look() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SOUL_SPR + "/object.json"))
	if data != null:
		setup(SOUL_SPR, data.frames[0x22], OpdLoader.make_material(SOUL_SPR))

func release() -> void:         # the hold cast ended / was cut
	cancel()

func overlaps(rects: Array) -> bool:
	for r in rects:
		if hits_rect(r):
			return true
	return false

func setup(dir_png: String, frame: Dictionary, material: Material) -> void:
	if frame.get("png") != null:
		spr.texture = load(dir_png + "/" + frame.png)
	spr.material = material
	self.material = material     # the ribbon is drawn by this node itself
	spr.centered = false
	spr.offset = Vector2(frame.get("ox", 0), frame.get("oy", -8))
	add_child(spr)
	z_index = DrawOrder.ENEMY + 1

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if follow.is_valid():
		position = follow.call()
	var k := dt * 60.0          # the update steps per frame, not per second
	match sub:
		0:
			SePlayer.enemy_play(self, SE_STRETCH, position)
			step = max_len * 0.1
			harmful = true
			sub = 1
		1:
			if length >= max_len:
				length = max_len
				step = life * max_len * 0.04
				harmful = false
				sub = 2
			else:
				length += step * k
				step *= pow(0.95, k)
		2:
			if length <= 0.01:
				cancel()
				return
			length = maxf(length - step * k, 0.0)
			for i in 6:
				if float(i + 1) <= wave_t * life * 27.0:
					wave[i] += dt
			wave_t += dt
	spr.rotation = dir.angle()
	spr.scale = Vector2(length, 1.0)
	spr.position = Vector2(-_side(), _side())   # part offset vt+0x38
	spr.visible = sub < 2
	if sub == 2:
		queue_redraw()

func _side() -> float:          # +0x1c4
	return -1.0 if dir.x < 0.0 else 1.0

## The centre line of the pull back (0x824acab8), along x from the mouth: six knots that wave one after the other, joined by three quadratic curves of ten steps each.
func ribbon_points() -> PackedVector2Array:
	var p := PackedVector2Array([Vector2.ZERO])
	for i in 6:
		p.append(Vector2(KNOTS[i] * length * SEG, -KNOTS[i] * _side() * sin(wave[i] * 18.0) * length * 6.4))
	var out := PackedVector2Array()
	for c in 3:
		for j in 10:
			var t := j * 0.1
			out.append(p[c * 2] * (1.0 - t) * (1.0 - t) + p[c * 2 + 1] * 2.0 * t * (1.0 - t) + p[c * 2 + 2] * t * t)
	out.append(p[6])
	return out

## The ribbon mesh in the tongue's own frame: half width 16 (the picture's height), then x / max length x length and y halved, as the exe rewrites the vertices.
func strip() -> Array:
	var s: Array = RibbonStrip.sides(ribbon_points(), SEG)
	var k := Transform2D(0.0, Vector2(length / max_len, 0.5), 0.0, Vector2.ZERO)
	var u := PackedVector2Array()
	for i in 30:
		var a := Vector2(i, i + 1) / 30.0
		u.append(Vector2.ONE - a if _side() > 0.0 else a)
	return [k * (s[0] as PackedVector2Array), k * (s[1] as PackedVector2Array), u]

func _draw() -> void:
	if sub != 2 or dead or spr.texture == null:
		return
	draw_set_transform(Vector2.ZERO, dir.angle())
	RibbonStrip.draw(self, strip(), spr.texture)

func cancel() -> void:   # owner died / removed (+0x32c = 3)
	harmful = false
	dead = true
	visible = false
	queue_free()

func tip() -> Vector2:
	return position + dir * SEG * length

# Bounding square of the quad (player_damage asks hits_rect for the exact test).
func hit_rects() -> Array:
	if not harmful or dead:
		return []
	var a := position
	var b := tip()
	return [Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE, (b - a).abs() + Vector2(2, 2))]

# Segment (1 px each side) against a rect: sampled every 2 px along the tongue.
func hits_rect(r: Rect2) -> bool:
	if not harmful or dead:
		return false
	var n := int(ceil(SEG * length / 2.0))
	var g := r.grow(1.0)
	for i in n + 1:
		if g.has_point(position + dir * minf(2.0 * i, SEG * length)):
			return true
	return false
