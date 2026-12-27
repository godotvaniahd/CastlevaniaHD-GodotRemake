## A co-op skeleton dies: it falls apart into six bones (player effect event 7, vtable 0x821e9588; PS3 PLAYER::EFFECT::Skeleton). Read 2026-12-24, CONFIRMED from the exe:
## - Trigger: the death Enter (dllSoma 0x830a93b0) in skeleton form: no hop, no voice, down at once, event 7 with the horizontal speed of the hit type.
## - Init 0x8246a428: part i of frame 0x1f (`skl_dead`) turns about its cell centre (0x823d5918). vx = frand(30, 120) x side, the skull (part 4) 0; vy = frand(-180, -60),
##   the skull frand(-180, -120); spin = frand(0.2, 0.4) a update for all; side = 1 when the hit speed is above 0, else -1.
## - Update 0x8246a698: move by v dt. In the open t += dt, vy += 9.8 t, turn by the spin (each once per update). On a tile: out of it by the floor / ceiling probe,
##   vx x 0.3 (x the side test 0x8246ad60), vy x -0.3, t = 0 when it now rises; the skull plays SE 0xa9. Alpha 255 - 2 an update; the skull stays opaque (draw 0x8246aff0).
##   Below 0 the effect ends with one 0x8222d4d0 spark at the skull.
## The body itself is not drawn while the player is down (0x824476b8). Every console runs its own bones: only the side is sent (NetSession.motion_of).
class_name SkeletonBones extends Node2D

const FRAME := 0x1f
const COUNT := 6
const SKULL := 4
const SE_SKULL := 0xa9
const EPS := 1e-5          # 0x8210378c
const GRAVITY := 9.8       # 0x821c9b20
const KEEP_X := 0.3        # 0x821c1240
const KEEP_Y := -0.3       # 0x821d5934

var hit: StageHit = null
var bones: Array = []      # {pos, off, vel, t, spr}
var spin := 0.0
var angle := 0.0
var alpha := 255.0
var skull_hits := 0        # (tests)

## `side` = the sign of the hit's horizontal speed (0 counts as left).
static func spawn(p: Player, side: int) -> SkeletonBones:
	var level := p.get_parent()
	if level == null:
		return null
	var b := SkeletonBones.new()
	b.set_meta(NetVisuals.LOCAL, true)
	b.hit = p.hit
	b.z_index = p.z_index
	var box: Rect2 = p.def.body_box if p.def != null else Player.BODY_BOX
	b._build(p.position + Vector2(0.0, box.end.y - SkeletonForm.SKL_OFFSET_Y), p.mirrored(), 1.0 if side > 0 else -1.0)
	level.add_child(b)
	return b

func _build(at: Vector2, mirrored: bool, side: float) -> void:
	var f: Dictionary = OpdLoader.load_object(SkeletonForm.SKL_DIR, true, Vector2.ZERO).get_meta("frames")[FRAME]   # ox, oy from the pivot
	var mat := OpdLoader.make_material(SkeletonForm.SKL_DIR)
	for i in COUNT:
		var cell: Array = f.parts[i]
		var off := Vector2(int(float(f.ox) + float(cell[0]) + float(cell[2]) * 0.5), int(float(f.oy) + float(cell[1]) + float(cell[3]) * 0.5))
		if mirrored:
			off.x = -off.x
		var s := Sprite2D.new()
		var cell_png := "%s/frames/%03d_p%d.png" % [SkeletonForm.SKL_DIR, FRAME, i]   # opd2godot --part-pngs 31
		if ResourceLoader.exists(cell_png):
			s.texture = load(cell_png)
		else:   # assets baked before 2026-12-24: cut from the whole frame, with bits of the neighbours
			s.texture = load("%s/frames/%03d.png" % [SkeletonForm.SKL_DIR, FRAME])
			s.region_enabled = true
			s.region_rect = Rect2(cell[0], cell[1], cell[2], cell[3])
		s.material = mat
		s.flip_h = mirrored
		add_child(s)
		var vel := Vector2(0.0, randf_range(-180.0, -120.0)) if i == SKULL else Vector2(randf_range(30.0, 120.0) * side, randf_range(-180.0, -60.0))
		bones.append({"pos": at, "off": off, "vel": vel, "t": 0.0, "spr": s})
	spin = randf_range(0.2, 0.4) * side   # exe -(...) with y up
	_show()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:
	var k := dt * 60.0   # the per-update terms
	alpha -= 2.0 * k
	if alpha < 0.0:
		FxSprite.spark_back(get_parent(), 0, bones[SKULL].pos + bones[SKULL].off)
		queue_free()
		return
	for i in COUNT:
		var b: Dictionary = bones[i]
		b.pos += b.vel * dt
		var pt: Vector2 = b.pos + b.off
		if hit == null or hit.tile_px(int(pt.x), int(pt.y)) == 0:
			b.t += dt
			b.turn = float(b.get("turn", 0.0)) + spin * k
			b.vel.y += GRAVITY * float(b.t) * k
			continue
		var side := side_test(hit, b.vel, pt)
		var out := 0
		if absf(b.vel.y * dt) > EPS:
			out = hit.ceil_ofs(int(pt.x), int(pt.y), true) if b.vel.y <= 0.0 else hit.floor_ofs(int(pt.x), int(pt.y), false, true)
		b.vel = Vector2(b.vel.x * side * KEEP_X, b.vel.y * KEEP_Y)
		if b.vel.y < 0.0:
			b.t = 0.0
		b.pos.y = pt.y + out - b.off.y
		if i == SKULL:
			skull_hits += 1
			SePlayer.play(SE_SKULL, b.pos)
	_show()

## 0x8246ad60: -1 = a wall (turn back), 1 = a floor or ceiling. A side push inside a run of solid tiles is no wall.
static func side_test(h: StageHit, vel: Vector2, pt: Vector2) -> float:
	var x := int(pt.x)
	var y := int(pt.y)
	var dx := 0
	var dy := 0
	if absf(vel.x) > EPS:
		dx = absi(h.edge_l(x, y, true) if vel.x <= 0.0 else h.edge_r(x, y, true))
	if absf(vel.y) > EPS:
		dy = absi(h.ceil_ofs(x, y, true) if vel.y <= 0.0 else h.floor_ofs(x, y, false, true))
	if dx > 0 and not h.tile_px(x - 16, y) in [0, 8] and not h.tile_px(x + 16, y) in [0, 8]:
		return 1.0
	return -1.0 if dx <= dy else 1.0

func _show() -> void:
	for i in COUNT:
		var b: Dictionary = bones[i]
		b.spr.position = Vector2(int(b.pos.x), int(b.pos.y)) + b.off
		b.spr.rotation = float(b.get("turn", 0.0))
		b.spr.modulate.a = 1.0 if i == SKULL else clampf(alpha / 255.0, 0.0, 1.0)
