## Cast object of the no-swing weapon rows 0x43 (Throwing Sickle) and 0x45 (Chakram): one straight-flying projectile (300 px/s) that ends on its
## first contact with a target or a wall. Facts and addresses: ATTACK_AND_CANDLES.md 3b and "Code notes: WeaponThrown".
class_name WeaponThrown extends Node2D
const ROWS := [0x43, 0x45]
const SPR_DIR := "res://assets/fx/weapon/wp/wp65"
const SPEED := 300.0
const MAX_LIFE := 60.0
const SPIN := 25.132741928100586
const SPAWN_DX := 5.0
const SPAWN_DY := -8.0
const SPAWN_DY_LOW := -3.0
const HIT_SE := 0x2a
const CAST_SE := 411      # weaponset rec+0x2e of rows 0x43 and 0x45 (SE_SW_KNIFE)

var row := 0x43
var dir := 1
var t := 0.0
var state := 0            # +0x17c: 0 flying, 1 stopped (removed on the next update)
var dead := false
var probe_dx := 2.0       # +0x34 x: terrain probe ahead of the position
var half := 6.0           # hit box half size
var rot := 0.0            # sprite rotation (Sickle spin)
var is_solid: Callable = Callable()   # StageHit.point
var done: Dictionary = {}             # candles / bones hit (stop at the first anyway)
var pivot: Node2D = null
var spr: Sprite2D = null
var chakram_tex: Array = []   # Chakram anim 1: frames 3, 4, 5
var anim_ticks := 0.0

static func place(cast: Vector2, p_dir: int, low: bool) -> Vector2:
	return Vector2(cast.x + SPAWN_DX * float(p_dir), cast.y + (SPAWN_DY_LOW if low else SPAWN_DY))

func setup(p_row: int, p_dir: int) -> void:
	row = p_row
	dir = -1 if p_dir < 0 else 1
	half = 3.0 if row == 0x45 else 6.0
	probe_dx = float(dir) * (1.0 if row == 0x45 else 2.0)

func _ready() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
	var fr = data.frames[3 if row == 0x45 else 2]
	pivot = Node2D.new()
	spr = Sprite2D.new()
	spr.material = OpdLoader.make_material(SPR_DIR)
	spr.texture = load(SPR_DIR + "/" + fr.png)
	spr.centered = true
	spr.flip_h = dir < 0
	spr.position = Vector2((float(fr.ox) + float(fr.w) * 0.5) * dir, float(fr.oy) + float(fr.h) * 0.5)
	if row == 0x45:
		for i in [3, 4, 5]:
			chakram_tex.append(load(SPR_DIR + "/" + data.frames[i].png))
	pivot.add_child(spr)
	add_child(pivot)
	z_index = DrawOrder.WEAPON

# One update: base move (0x824823a0), class update (0x82580e20 / 0x8258c470), terrain check.
func step(dt: float) -> void:
	if dead:
		return
	if state == 0:
		position.x += float(dir) * SPEED * dt
	t += dt
	if t > MAX_LIFE:
		state = 1
	if state == 1:
		dead = true
		queue_free()
		return
	if row == 0x45 and spr != null and not chakram_tex.is_empty():
		anim_ticks += dt * OpdLoader.TICK_RATE
		spr.texture = chakram_tex[int(fposmod(anim_ticks, 8.0) / 3.0)]
	if row == 0x43:
		rot += float(dir) * SPIN * dt   # 0x8258c470: angle -= side x 8 pi dt, counter-clockwise: Godot +
		if pivot != null:
			pivot.rotation = rot
	if ShotTileHit.touch(is_solid, position + Vector2(probe_dx, 0.0)) != 0:
		ShotTileHit.once(self, position + Vector2(probe_dx, 0.0))
		stop()

# vt+0x6c (tile) / vt+0x90 (guard region, 0x8258edb0): stop, hide, spark + sound (only the first time). vt+0x94 (enemy body, candle, breakable shot,
# 0x82580eb0): the same stop without spark or sound (`spark` false).
func stop(spark := true) -> void:
	if state != 0 or dead:
		return
	state = 1
	if pivot != null:
		pivot.visible = false
	if spark:
		AttackFx.hit_spark(get_parent(), global_position + Vector2(probe_dx, 0.0), 0)
		SePlayer.play(HIT_SE, global_position)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func hit_rects() -> Array:
	if dead or state != 0:
		return []
	return [Rect2(position.x - half, position.y - half, half * 2.0, half * 2.0)]

# Hook of SomaAttack.request: spawn at the cast. `atk` = the SomaAttack.
static func fire(atk: Node) -> void:
	var pl: Node2D = atk.player
	var d := 1
	if "facing" in pl:
		d = pl.facing
	var cast: Vector2 = atk._cast_point()
	var low: bool = "crouching" in pl and pl.crouching
	var o := WeaponThrown.new()
	o.setup(atk.weapon_row, d)
	o.position = place(cast, o.dir, low)
	if atk.stage != null and atk.stage.hit != null:
		o.is_solid = atk.stage.hit.point
	o.set_meta("snap", {"kind": atk.kind, "power": atk.power(), "flags": atk.flags, "rehit_time": atk.rehit_time})
	atk.thrown.append(o)
	var w: Node = pl.get_parent() if pl.get_parent() != null else atk
	w.add_child(o)
	SePlayer.play(CAST_SE, o.position)
	AttackReplay.record_cast(atk, ReplayKinds.Cast.THROWN, o, [o.row, o.dir, o.position])

# Hook of SomaAttack._physics_process: hit tests of the live projectiles; the first contact stops the object.
static func hits(atk: Node) -> void:
	atk.thrown = atk.thrown.filter(func(o): return is_instance_valid(o) and not o.dead)
	for o in atk.thrown:
		var snap: Dictionary = o.get_meta("snap", {})
		var lst: Dictionary = atk.rehit_of(snap.get("kind", atk.kind))
		var before := lst.duplicate()
		var n0: int = o.done.size()
		var guard := WeaponFirearm._guard_contact(atk, o.hit_rects())
		atk._apply_boxes(o.hit_rects(), o.done, snap)
		var hit: bool = o.done.size() > n0
		for k in lst:
			if lst[k] > before.get(k, 0.0):
				hit = true
		if hit:
			o.stop(guard)
