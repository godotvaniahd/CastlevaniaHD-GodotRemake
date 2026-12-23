# Dracula form 3 S9 Hard: the Thor's Hammer OBJECT 0x82568508 (0x19c bytes, vtable 0x821f1c08; the Mjollnir weapon-skill hammer, weapon skill row 10 / weaponskillset id 124;
# docs/enemies/DRA3.md "RE pass 5 / 6" + "Godot fix list (pass 6)" item 2; made by DraculaThor on its first update at its point + (0, 24) + (5 x dir, 0)).
# - draws nothing itself (the sprite part is hidden); a FLASH DISC (radius 48, centre RGBA (0xbb, 0xbb, 0xff, a), rim (0, 0, 0xff, 0), layer 5, normal alpha) + SE 0x7f at the first update;
# - state 0 (0.7 s): every 0.04 s (clock -= 0.04, looped) FOUR sparks, one per quadrant (k = the counter 0..3 cycling): a = |frand(-2 pi, 2 pi)| x 0.25 + k pi/2, r = frand(16, 64),
#   E = pos + r (cos a, sin a); each spark = a lightning arc (ThunderDemonArc from E to pos: step 21.333, side jitter 10, drift 0, not rebuilt, frames fixed, glow / core y scale r / 64 and
#   1.5 r / 64, life 0.01 s + fade 0.04 s, additive) and a hit record whose THREE boxes (k = 1..3 between pos + (k - 1) d / 4 and pos + (k + 1) d / 4, d = E - pos) are live for the one update they
#   are made in; flash alpha = int(t / 0.7 x 221);
# - state 1 (0.25 s): flash alpha = int((1 - min(1, 4 t)) x 255), no hits; at 0.25 s the object is dead (lives 0.95 s).
# Power = the Thor union's p' x 1.2 (int); re-hit 0.0667 s = the victim's list entry (PlayerDamage.rehit_list; matters after a blocked hit, the hurt state freezes it); flags 0x40000402 (enemy | 2 | element 0x400, NO bit 3: NOT breakable, rule 9).
class_name DraculaThorHammer extends Node2D

const SE_SPAWN := 0x7f
const RADIUS := 48.0
const STATE0_TIME := 0.7
const STATE1_TIME := 0.25
const SPARK_STEP := 0.04
const POWER_MULT := 1.2
const REHIT := 0.0667   # 0x82533c60 (4, 10): o26 4 / 59.94
const FLAGS := 0x40000402

var boss: Node = null
var atk := 0.0               # int(union p' x 1.2): set with set_union_power
var flags := FLAGS
var rehit := REHIT
var player_rehit := REHIT    # the victim's re-hit list entry (filter 0x8224e4e8, key = this attacker; counts down only while the player is not invincible; PlayerDamage)
var harmful := false
var dead := false
var state := 0
var t := 0.0
var clock := 0.0             # +0x178
var quad := 0                # +0x17c
var first := true
var boxes: Array = []        # the boxes of the current update (a record lives 0.01 s: one update)
var sparks_made := 0
var flash_a := 0
var spawn_shot: Callable = Callable()
var rng := RandomNumberGenerator.new()

func set_union_power(p: float) -> void:   # the union overwrites the object's power the update after its creation: p' x 1.2
	atk = float(int(p * POWER_MULT))

func hit_rects() -> Array:
	return boxes

func _owner_gone() -> bool:
	return boss == null or not is_instance_valid(boss) or boss.get("removed") == true

func _spawn(n: Node) -> void:
	if boss is Player:
		n.set_meta(NetVisuals.LOCAL, true)
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO
	rng.randomize()

static func spark_end(pos: Vector2, k: int, rnd: float, r: float) -> Vector2:   # E = pos + r (cos a, sin a), a = |rnd| / 4 + k pi/2
	var a := absf(rnd) * 0.25 + float(k) * PI / 2.0
	return pos + Vector2(cos(a), sin(a)) * r

static func spark_boxes(pos: Vector2, e: Vector2) -> Array:   # three boxes: c = pos + k step, each from c - step to c + step
	var step := (e - pos) / 4.0
	var out := []
	for k in range(1, 4):
		var c := pos + step * float(k)
		var a := c - step
		var b := c + step
		var mn := Vector2(minf(a.x, b.x), minf(a.y, b.y))
		var mx := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
		out.append(Rect2(mn, mx - mn))
	return out

func _make_spark() -> void:
	var k := quad
	quad = (quad + 1) % 4
	var r := rng.randf_range(16.0, 64.0)
	var e := spark_end(position, k, rng.randf_range(-TAU, TAU), r)
	var arc := ThunderDemonArc.make(e, position, rng)
	arc.seg = 21.333
	arc.drift = 0.0
	arc.rebuild = false
	arc.repick = false
	arc.life = 0.01
	arc.fade = 0.04
	arc.y78 = r / 64.0          # +0x78 / +0x7c: core y lerps r / 64 -> 1.5 r / 64 over the fade, glow y = 2 r / 64 + 0.5 r / 64 f
	arc.y7c = 1.5 * r / 64.0
	arc._rebuild()
	arc._angles()
	arc.position = position
	_spawn(arc)
	boxes.append_array(spark_boxes(position, e))
	sparks_made += 1

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	if _owner_gone():
		dead = true
		harmful = false
		boxes = []
		queue_free()
		return
	boxes = []
	harmful = false
	if first:
		first = false
		SePlayer.enemy_play(self, SE_SPAWN, position)
		flash_a = 0
		queue_redraw()
		return
	if state == 0:
		clock += dt
		while clock > SPARK_STEP:
			clock -= SPARK_STEP
			for i in 4:
				_make_spark()
		flash_a = int(minf(t / STATE0_TIME, 1.0) * 221.0)
		harmful = not boxes.is_empty()
		t += dt
		if t >= STATE0_TIME:
			t = 0.0
			state = 1
	else:
		flash_a = int((1.0 - minf(1.0, 4.0 * t)) * 255.0)
		t += dt
		if t >= STATE1_TIME:
			dead = true
			queue_free()
			return
	queue_redraw()

func _draw() -> void:   # the flash disc: centre (0xbb, 0xbb, 0xff, a), rim (0, 0, 0xff, 0)
	if first or flash_a <= 0:
		return
	var n := 32   # fan of 0x82235a20: n = max(4, int(2 pi x max(32, r / 4) / 2 pi)) = 32 (0x822359a8)
	var cc := Color8(0xbb, 0xbb, 0xff, flash_a)
	var rc := Color8(0, 0, 0xff, 0)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(cos(a0), sin(a0)) * RADIUS, Vector2(cos(a1), sin(a1)) * RADIUS]), PackedColorArray([cc, rc, rc]), PackedVector2Array())
