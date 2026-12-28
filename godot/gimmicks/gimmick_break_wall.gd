# attackBreakWall (class 14, ctor 0x8237b500, vtable 0x821e58a0), docs/gimmicks/attackBreakWall.md.
# Position: x and y snapped down to 16 px (Init 0x8237b750); picture data/gimmick/bwall/bwall<p0>_<p1>, drawn at the snapped position with its texture
# size (draw 0x8237c278); rect = p3..p6 (offset from the position) when given, else the picture box: cells, hit box and wall point use the rect.
# Solid while standing: every 16 px cell of the rect is written into the stage collision grid as tile type 3 (request +0x1ac = 1) and as type 0
# at the break (request 2), listing 0x8237ba94..0x8237bac4, so players, enemies and shots all collide with it (no mover). Player attacks:
# 3 hits (+0x19c), each new hit starts a cool-down = the hitting region's re-hit time (+0x1a0; 0.5 s when it has none; power 0 counts); hits
# make dust + SE 0xfd; the 3rd breaks it: grid debris, 0x209 to children, SE 0x102, item p2 = BASE[hi] + lo (table 0x821d4878) at the wall
# centre, cells cleared. Draw layer p7 (0 -> 0, 1 -> 2 BG, else 5 FRONT; default FRONT) / depth p8 (Init 0x8237b750). Hooked into
# StageObjects.candles (same take_hit / hurt_rect interface).
# Item: on the break (state 3) the item is spawned at the wall centre by the pickup spawner 0x82377e78(x, y, id, 0) = a normal Pickup (5 s life).
# Reveal (+0x1b0, 0x8237ba10): set while the local player has a soul of class 0x0b (Peeping Eye) in equip word 13, 12, 6 or 7 (table 0x821d7a30); the
# draw 0x8237ced0 then keeps 3 pulsing markers at the wall point (+0x104 / +0x108), staggered by -0.4 s (0x821dfbd0) on a 1.2 s cycle (0x821c0710):
# k = clamp(t / 1.2), v = sin(2 pi k + pi / 4), colour alpha = 192 + 48 v, second alpha 64 + 48 v, size 14 + 2 v (0x821c0324, 0x82103bec,
# 0x821d6c94, 0x821d8f38 = 2, 0x821da734); the markers copy the wall's (layer, depth) + 100 / + 200. The wall point = position + rect centre (Init,
# CONFIRMED); the markers are drawn as filled discs (fix 10).
# Grid debris + markers read 2026-11-16 (docs/gimmicks/attackBreakWall.md "Grid debris emitter RE"); marker discs = yellow centre / white rim gradient, debris puff = p_com00 anim 0x21 (batch 5, fix 10-11).
class_name GimmickBreakWall extends StageMover
signal broke(wall, item_id)
signal toggled(on)                  # 0x209 to the children
const DIR := "res://assets/gimmicks/bwall"
var hits := 3                       # +0x19c
var cool := 0.0                     # +0x1a0
var next_rehit := 0.0               # the hitting region's re-hit time (hit record +0x1c), set by the attack right before take_hit; 0 = none
var broken := false
var item_id := 0
var size := Vector2(64, 64)         # rect size (p3..p6, else the picture size)
var rect_off := Vector2.ZERO        # rect offset (p3, p4) from the snapped position
var pic_size := Vector2(64, 64)     # picture box size = texture size (dust, draw)
var spr: Sprite2D = null
var hit_grid: StageHit = null       # the stage collision grid the cells are written into
var layer := 5                      # +0x1b4 (Init p7: 0 -> 0, 1 -> 2, else 5; default 5 FRONT)
var depth := -1.0                   # +0x1b8 (p8, f32; < 0 = the runtime default [0x82921980])
var z := 0                          # Godot z of the wall picture (DrawOrder)
var debris: Node2D = null              # the Debris emitter node of the break (tests)
var debris_n := 0                   # grid debris pieces of the break (tests)
const SE_HIT := 0xfd
const SE_BREAK := 0x102
const DEFAULT_COOL := 0.5           # state 2: re-hit time <= 0 -> 0.5 s
const CELL_SOLID := 3               # tile type written for request 1 (0x823c21a8)
const CELL_EMPTY := 0               # request 2
const DEFAULT_PUSH := Vector2(0, 1)    # the emitter's default direction for a zero push vector (y down; build 0x82379c78, read 2026-11-16)
const DEBRIS_GRAVITY := 250.0          # emitter +0x40
const DEBRIS_SPREAD := PI / 6.0        # +0x2c: the direction is rotated by frand(-30, 30) deg
const DEBRIS_SPEED := Vector2(80.0, 200.0)   # +0x30 / +0x34
const DEBRIS_SPIN := Vector2(TAU, 3.0 * PI)  # +0x38 / +0x3c rad/s
const DEBRIS_FADE_START := 3.0         # +0x44
const DEBRIS_FADE_LEN := 0.5           # +0x48
const DEBRIS_MAX := 5.0                # +0x4c
# Dust on a hit that does not break the wall (0x8237cc78 -> 2 x 0x82372ef0(0.2, 0.8, .., 4) -> 0x82372d80, CONFIRMED 2026-10-24; was read as a
# "shake"): 8 puffs, each a p_com00 particle (class 0x8222dd18) with anim 0x21 (ani_smoke02), colour 0xcccccc, life rand(0.5, 1.5) s fading out,
# scale rand(0.5, 0.8) growing by rand(0.2, 1.0), rising at rand(2, 16) px/s (0x82103838, 0x821c67c8, 0x821c497c, 0x82103d38, 0x821d8f38,
# 0x821bdd38). Placement (fix 12, read 2026-12-05): 4 puffs on each diagonal of the picture box (snapped position, texture size, not the rect),
# A1 = (0.2 w, 0.2 h) -> B1 = (0.8 w, 0.8 h) and A2 = (0.2 w, 0.8 h) -> B2 = (0.8 w, 0.2 h); see puff_line().
const DUST_ANIM := 0x21
const DUST_COUNT := 8
const COM := "res://assets/fx/common/com00"
static var _com: SpriteFrames
static var _com_mat: ShaderMaterial
static var reveal_check: Callable = Callable()   # -> bool: local player has a class 0x0b soul equipped (main.gd sets it)
const REVEAL_PERIOD := 1.2
const REVEAL_STAGGER := -0.4
const REVEAL_SIZE_AMP := 2.0        # 0x821d8f38
var revealed := false              # +0x1b0
var reveal_t := 0.0
var _so: Node = null
var _markers: Node2D = null

# The three reveal markers (draw 0x8237ced0), a child above the wall picture (depth + 100 / + 200 in the wall's layer).
class Markers extends Node2D:
	var wall: GimmickBreakWall
	func _draw() -> void:
		if wall == null or not wall.revealed:
			return
		var c := wall.rect_off + wall.size * 0.5   # the wall point +0x104 / +0x108
		for i in 3:
			var t := fposmod(wall.reveal_t + GimmickBreakWall.REVEAL_STAGGER * i, GimmickBreakWall.REVEAL_PERIOD)
			var m := GimmickBreakWall.marker(t)
			var cc := Color(1, 1, 0, m[0])   # fix 10: centre vertex 0xffff00 + alpha (192 + 48 v), rim vertices 0xffffff + alpha (64 + 48 v): a fan disc, no RGBA parse needed
			var rc := Color(1, 1, 1, m[2])
			for k in 24:
				var a0 := TAU * float(k) / 24.0
				var a1 := TAU * float(k + 1) / 24.0
				draw_primitive(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * m[1], c + Vector2(cos(a1), sin(a1)) * m[1]]), PackedColorArray([cc, rc, rc]), PackedVector2Array())

# Godot z for the exe's (layer, depth) pair of this class: layer 5 FRONT, layer 2 the BG band (behind the regular candles' depth 20589.8), layer 0 static BG.
static func z_for(lay: int, dep: float) -> int:
	if lay >= 5:
		return DrawOrder.FRONT
	if lay == 2:
		return DrawOrder.BG_OBJECT - 1 if dep < 20589.824 else DrawOrder.BG_OBJECT
	return DrawOrder.STATIC_BG

static func add_to(so: Node, o: Dictionary) -> GimmickBreakWall:
	var p: Array = o.params
	var b := GimmickBreakWall.new()
	b.position = Vector2((int(o.x) >> 4) << 4, (int(o.y) >> 4) << 4)   # fix 13: Init snaps x like y
	var tex := "%s/bwall%02d_%02d.png" % [DIR, int(p[0]), int(p[1])]
	if ResourceLoader.exists(tex):
		b.spr = Sprite2D.new()
		b.spr.centered = false
		b.spr.texture = load(tex)
		b.add_child(b.spr)
		b.size = b.spr.texture.get_size()
		b.pic_size = b.size
	if p.size() >= 7 and int(p[3]) < int(p[5]) and int(p[4]) < int(p[6]):   # rect only when x0 < x1 and y0 < y1 (Init 0x8237b750)
		b.rect_off = Vector2(int(p[3]), int(p[4]))   # fix 14: the picture stays at the position, only the rect moves
		b.size = Vector2(int(p[5]) - int(p[3]), int(p[6]) - int(p[4]))
	if p.size() >= 8:   # p7 = draw layer: 0 -> 0, 1 -> 2 (BG), else 5 (FRONT)
		b.layer = 0 if int(p[7]) == 0 else (2 if int(p[7]) == 1 else 5)
	if p.size() >= 9:   # p8 = draw depth (f32)
		b.depth = float(p[8])
	b.z = z_for(b.layer, b.depth)
	var v := int(p[2]) if p.size() > 2 else 0
	if v != 0:
		b.item_id = GimmickChest.BASE[(v >> 16) & 0xffff] + (v & 0xffff)
	b.solid = false   # the wall is tile cells, not a mover
	b._so = so
	b.hit_grid = so.hit
	if b.spr != null:
		b.spr.z_index = b.z
		b.spr.z_as_relative = false   # an absolute layer (the host's own z is not added)
	b._markers = Markers.new()
	b._markers.wall = b
	b._markers.z_index = b.z + 1
	b._markers.z_as_relative = false   # an absolute layer (the host's own z is not added)
	b.add_child(b._markers)
	so.add_child(b)
	b._write_cells(CELL_SOLID)
	so.movers.append(b)
	so.candles.append(b)
	return b

# Request +0x1ac: every 16 px cell of the rect gets the tile type (0x823c21a8), solid while standing, empty after the break.
func _write_cells(t: int) -> void:
	if hit_grid == null:
		return
	var r := rect()
	var y := r.position.y
	while y < r.end.y:
		var x := r.position.x
		while x < r.end.x:
			hit_grid.set_type(int(x) >> 4, int(y) >> 4, t)
			x += 16.0
		y += 16.0
	hit_grid.invalidate_movers()

func rect() -> Rect2:
	return Rect2(position + rect_off, size)

func picture_box() -> Rect2:
	return Rect2(position, pic_size)

# Puff line 0x82372ef0 (n puffs from a to b): puff i at a + d (i s + rand(-0.2, 0.2) s) + nrm rand(-0.8, 0.8) s, d = unit(b - a), nrm = its normal,
# s = |b - a| / (n - 1). Used twice by the hit dust 0x8237cc78 (the two picture diagonals).
static func puff_line(a: Vector2, b: Vector2, n: int) -> Array:
	var out := []
	var s := a.distance_to(b) / float(maxi(n - 1, 1))
	var d := (b - a).normalized() if a != b else Vector2.RIGHT
	var nrm := Vector2(-d.y, d.x)
	for i in n:
		out.append(a + d * (float(i) * s + randf_range(-0.2, 0.2) * s) + nrm * (randf_range(-0.8, 0.8) * s))
	return out

func hurt_rect() -> Rect2:
	return rect()

func active() -> bool:
	return not broken

func take_hit(damage: float, by: Node2D = null) -> bool:   # state 2 (Update 0x8237bc68); damage is not tested: a power-0 hit counts
	if broken or cool > 0.0:
		return false
	hits -= 1
	cool = next_rehit if next_rehit > 0.0 else DEFAULT_COOL
	next_rehit = 0.0
	var c := rect().get_center()
	if hits > 0:
		SePlayer.play(SE_HIT, c)   # SE_GM_KUZUREYUKA_START 0xfd
		dust()
		return true
	broken = true
	SePlayer.play(SE_BREAK, c)     # SE_GM_KABE_KOWARERU 0x102
	var push := GimmickCell.noted_push(self, c)   # +0x1a4: the attack's own vector, else wall centre - attack box centre
	if push == Vector2.ZERO and by != null and is_instance_valid(by) and by.global_position != Vector2.ZERO:
		var d := c - by.global_position
		if d.length() > 0.001:
			push = d.normalized()
	_debris(push)
	_write_cells(CELL_EMPTY)
	visible = false
	toggled.emit(true)
	broke.emit(self, item_id)
	_spawn_item()
	return true

# Grid debris (emitter 0x82379c78 / step 0x8237a8f8 / draw 0x8237abc0, read 2026-11-16): a (cols + 1) x (rows + 1) vertex grid, inner vertices jittered by
# frand(-0.4, 0.4) x the cell size; one piece per cell, centre = the mean of its 4 vertices, velocity = the push direction (default (0, +1)) rotated by
# frand(-30, 30) deg x frand(80, 200), spin frand(2 pi, 3 pi); gravity 250; alpha 1 until 3.0 s then linear over 0.5 s; hard stop 5 s; a piece dies (with a puff) when the tile at its next
# position has (tile & 3) != 0 (0x823c31d8).
class WallDebris extends Node2D:
	var tex: Texture2D
	var hit: StageHit
	var pieces: Array = []   # {c, vel, ang, spin, poly (local), alpha, alive}
	var t := 0.0
	var origin := Vector2.ZERO
	var puffs := 0

	func step(dt: float) -> void:
		t += dt
		var any := false
		for p in pieces:
			if not p.alive:
				continue
			p.ang = fposmod(p.ang + p.spin * dt, TAU)
			var nxt: Vector2 = p.c + p.vel * dt
			if hit != null and (hit.tile_px(int(floor(nxt.x)), int(floor(nxt.y))) & 3) != 0:
				p.alive = false
				puffs += 1
				if get_parent() != null:
					var sm := FxSprite.smoke(get_parent(), p.c, 0.5, 0.5, 1.5, 4.0, 0xff)   # callback 0x8237cb40 (fix 11): anim 0x21, tween 0.5 s mode 5, colour 0xccccccff, rise 4, layer 5
					if sm != null:
						sm.modulate = Color(0.8, 0.8, 0.8, sm.alpha)
						sm.z_index = DrawOrder.FRONT
				continue
			p.c = nxt
			p.vel.y += GimmickBreakWall.DEBRIS_GRAVITY * dt
			if t >= GimmickBreakWall.DEBRIS_FADE_START:
				p.alpha = 1.0 - (t - GimmickBreakWall.DEBRIS_FADE_START) / GimmickBreakWall.DEBRIS_FADE_LEN
				if p.alpha <= 0.0:
					p.alive = false
					continue
			any = true
		queue_redraw()
		if not any or t >= GimmickBreakWall.DEBRIS_MAX:
			queue_free()

	func _physics_process(dt: float) -> void:
		step(minf(dt, Player.DT_MAX))

	func _draw() -> void:
		for p in pieces:
			if not p.alive:
				continue
			var pts := PackedVector2Array()
			for v in p.poly:
				pts.append((v as Vector2).rotated(p.ang) + p.c)
			# Jittered corners can cross. Skip only fragments the canvas cannot triangulate.
			if Geometry2D.triangulate_polygon(pts).is_empty():
				continue
			var col: Color = Color(1, 1, 1, clampf(p.alpha, 0.0, 1.0))
			draw_polygon(pts, PackedColorArray([col, col, col, col]), p.uv, tex)

func _debris(push: Vector2) -> Array:
	var out := []
	if _so == null or not is_instance_valid(_so) or spr == null or spr.texture == null:
		return out
	var cols := ((int(size.x) + 15) >> 4) + 1
	var rows := ((int(size.y) + 15) >> 4) + 1
	var cw := size.x / cols
	var ch := size.y / rows
	var verts := []
	for j in rows + 1:
		var row := []
		for i in cols + 1:
			var v := Vector2(i * cw, j * ch)
			if i > 0 and i < cols and j > 0 and j < rows:
				v += Vector2(randf_range(-0.4, 0.4) * cw, randf_range(-0.4, 0.4) * ch)
			row.append(v)
		verts.append(row)
	var d := WallDebris.new()
	d.tex = spr.texture
	d.hit = hit_grid
	d.z_index = DrawOrder.DEBRIS if layer >= 5 else z
	var dir := push.normalized() if push != Vector2.ZERO else DEFAULT_PUSH
	var tsz := Vector2(spr.texture.get_size())
	for j in rows:
		for i in cols:
			var q := PackedVector2Array([verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]])
			var mid := (q[0] + q[1] + q[2] + q[3]) * 0.25
			var rel := PackedVector2Array()
			var uv := PackedVector2Array()
			for v in q:
				rel.append(v - mid)
				uv.append((v + rect_off) / tsz)   # draw_polygon uvs are normalised; the picture sits at the position, the rect at + rect_off
			d.pieces.append({"c": position + rect_off + mid, "vel": dir.rotated(randf_range(-DEBRIS_SPREAD, DEBRIS_SPREAD)) * randf_range(DEBRIS_SPEED.x, DEBRIS_SPEED.y),
				"ang": 0.0, "spin": randf_range(DEBRIS_SPIN.x, DEBRIS_SPIN.y), "poly": rel, "uv": uv, "alpha": 1.0, "alive": true})
			out.append(d.pieces[-1])
	_so.add_child(d)
	debris_n = out.size()
	debris = d
	return out

func dust() -> Array:
	var out := []
	if _so == null or not is_instance_valid(_so) or not FileAccess.file_exists(COM + "/object.json"):
		return out
	if _com == null:
		_com = OpdLoader.load_object(COM)
		_com_mat = OpdLoader.make_material(COM)
	var pb := picture_box()
	var o := pb.position
	var w := pb.size
	var spots: Array = puff_line(o + w * Vector2(0.2, 0.2), o + w * Vector2(0.8, 0.8), DUST_COUNT / 2) \
		+ puff_line(o + w * Vector2(0.2, 0.8), o + w * Vector2(0.8, 0.2), DUST_COUNT / 2)
	var n := "a%03d" % DUST_ANIM
	for i in DUST_COUNT:
		var s := StepSprite.new()
		s.sprite_frames = _com
		s.material = _com_mat
		s.centered = false
		s.play(n)
		s.offset = _com.get_meta("offsets")[n][0]
		s.frame_changed.connect(func(): s.offset = _com.get_meta("offsets")[n][s.frame])
		s.self_modulate = Color8(0xcc, 0xcc, 0xcc)
		s.position = spots[i]
		s.z_index = DrawOrder.FRONT
		var life := randf_range(0.5, 1.5)
		var s0 := randf_range(0.5, 0.8)
		var s1 := s0 + randf_range(0.2, 1.0)
		s.scale = Vector2.ONE * s0
		_so.add_child(s)
		var tw := s.create_tween()
		tw.set_parallel()
		tw.tween_property(s, "modulate:a", 0.0, life)
		tw.tween_property(s, "scale", Vector2.ONE * s1, life)
		tw.tween_property(s, "position:y", s.position.y - randf_range(2.0, 16.0) * life, life)
		tw.chain().tween_callback(s.queue_free)
		out.append(s)
	return out

func _spawn_item() -> void:   # 0x82377e78(centre x, centre y, item, 0)
	if item_id <= 0 or _so == null or not is_instance_valid(_so):
		return
	var pk := Pickup.new()
	pk.id = item_id
	pk.flags = 0
	pk.position = rect().get_center()
	if "players" in _so:
		pk.players = _so.players
	if "hit" in _so:
		pk.hit = _so.hit
	_so.add_child(pk)
	if "pickups" in _so:
		_so.pickups.append(pk)

func step(dt: float) -> void:
	cool = maxf(0.0, cool - dt)
	var r := not broken and reveal_check.is_valid() and bool(reveal_check.call())
	var turned := r != revealed
	if turned:
		revealed = r
		reveal_t = 0.0
	if revealed:
		reveal_t = fmod(reveal_t + dt, REVEAL_PERIOD)
	if _markers != null and (revealed or turned):
		_markers.queue_redraw()

static func marker(t: float) -> Array:   # [centre alpha 0..1, size px, rim alpha] of one marker at its own time t (0x8237d008)
	var k := clampf(t / REVEAL_PERIOD, 0.0, 1.0)
	var v := sin(TAU * k + PI / 4.0)
	return [(192.0 + 48.0 * v) / 255.0, 14.0 + REVEAL_SIZE_AMP * v, (64.0 + 48.0 * v) / 255.0]   # [centre alpha, size, rim alpha]
