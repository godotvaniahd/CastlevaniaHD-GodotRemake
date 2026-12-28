## Charlotte's Ice Fang (learningset local 12, global 1873). Rebuilt 2026-11-18 from the exe read (docs/attacks/spell/ice-fang.md "Exe read", IF-1..IF-6;
## object 0x82503558, init 0x82503880, update 0x82503b08, tile 0x82506080, region 0x825058b8, draw 0x825049b0, sprite set ram03):
## flight down-forward at 200 px/s from cast + (30 d, -5); a floor / wall probe at pos + (10 n.x - 10, 10 n.y) stops it (tile types 1 and 8 do not); the frame after,
## pos.y += 5 and spikes grow for 37 frames (count by level, directions d_i = (-cos th_i, sin th_i), th_i = 160 i / (count - 1) - 170 deg, growth ratio 1.2 / 1.4),
## then the spikes break into 4 pieces each and fall / fade for 3.0 s. Box: 10 x 10 in flight; per spike a triangle (base +-10 s_i, tip 60 s_i) in the growth frames only.
## Everything is drawn additive. Cull: only the shared 60 s shot age. Flight smoke = the spike puffs without speed (0x825055e8), palette row 5.
class_name CharlotteIceFang extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/ram/ram03"
const OFFSET := Vector2(30.0, -5.0)
const SPEED := 200.0
const COUNTS := [4, 4, 4, 7, 5, 7, 6, 7, 7]    # by type = level - 1
const SEA_DEMON_COUNT := 5
const GROW_FRAMES := 37
const SHATTER := 3.0
const MAX_AGE := 60.0
const FLIGHT_BOX := Vector2(10.0, 10.0)
const BASE_HALF := 10.0
const TIP_LEN := 60.0
const ALPHA := 178.0
const SE_LAUNCH := 0x50
const SE_SPIKE := 0x45
const SE_BREAK := 0x43
const NO_STOP_TYPES := [1, 8]

var state := 0              # 0 fly, 1 stop frame, 2 growth, 3 shatter, 4 guard fade (exe state 7, IF-G1)
const GUARD_FADE := 1000.0   # alpha 255 - 1000 t (exe 0x82506100 state 7), freed at 0
var guard_t := 0.0
var heading := Vector2.ONE.normalized()
var vel := Vector2.ZERO
var t := 0.0
var frames := 0
var count := 4
var type := 0
var is_solid := Callable()
var tile_type := Callable()
var shot: Dictionary = {}
var spikes: Array = []      # {th, d, s, r, frame, spr, glint, fade, v, vdir}
var pieces: Array = []
var shatter_t := 0.0

static func spike_count(type_: int, sea_demon := false) -> int:
	if sea_demon:
		return SEA_DEMON_COUNT
	return COUNTS[clampi(type_, 0, COUNTS.size() - 1)]

## Spike angle in degrees (IF-2).
static func theta_deg(i: int, n: int) -> float:
	return float(i) * 160.0 / float(n - 1) - 170.0

static func spike_dir(i: int, n: int) -> Vector2:
	var th := deg_to_rad(theta_deg(i, n))
	return Vector2(-cos(th), sin(th))

static func make(facing: int, dmg: float, cast_point: Vector2, type_ := 0) -> CharlotteIceFang:
	var f := CharlotteIceFang.new()
	f.dir = -1 if facing < 0 else 1
	f.power = dmg
	f.type = type_
	f.count = spike_count(type_)
	f.heading = Vector2(f.dir, 1.0).normalized()
	f.vel = f.heading * SPEED
	f.position = cast_point + Vector2(OFFSET.x * f.dir, OFFSET.y)
	f.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	return f

func _add_mat(spr: Sprite2D, shift := false) -> ShaderMaterial:
	var m := OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
	if m != null:
		m.set_shader_parameter("shift_all", shift)
		spr.material = m
	return m

func _ready() -> void:
	shot = make_part(SPR, 1)
	_add_mat(shot.spr)
	Player.attack_se(self, SE_LAUNCH, position)

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	if state == 0:
		return [Rect2(position - FLIGHT_BOX * 0.5, FLIGHT_BOX)]
	if state != 2:
		return []
	var out := []
	for sp in spikes:
		out.append(_tri(sp, sp.shown).bounds())
	return out

## Triangle of one spike at shown scale s (IF-3): base pos +- (sin th, cos th) x 10 s, tip pos + d x 60 s.
func _tri(sp: Dictionary, s: float) -> HitQuad:
	var th: float = sp.th
	var b := Vector2(sin(th), cos(th)) * BASE_HALF * s
	return HitQuad.new(PackedVector2Array([position + b, position - b, position + sp.d * TIP_LEN * s]))

## The exact shape against the hurt boxes the host hands over (rects): the triangles; the last spike hit gives the knock vector.
func overlaps(rs: Array) -> bool:
	if state == 0:
		for r in rs:
			if HitCheck.overlap(Rect2(position - FLIGHT_BOX * 0.5, FLIGHT_BOX), r):
				return true
		return false
	if state != 2:
		return false
	for sp in spikes:
		var q := _tri(sp, sp.shown)
		for r in rs:
			if HitCheck.overlap(q, r):
				vel = sp.d
				return true
	return false

func on_hit(_e: Node2D) -> void:
	pass   # pierces

## IF-G1 (0x82506100, CONFIRMED): an enemy guard region (flag 0x10) touched in flight (exe state 2 = Godot state 0) ends it: state 7 = velocity 0, timer 0,
## alpha 255 - 1000 t, freed at 0; no spikes, no SE. CharacterSpells calls this slot for guard hits (the +0x90 route); the enemy copy on the player's shield too.
func _on_solid() -> void:
	if state != 0 or dead:
		return
	state = 4
	vel = Vector2.ZERO
	guard_t = 0.0
	harmful = false

func _contact() -> bool:
	var p := position + Vector2(10.0 * heading.x - 10.0, 10.0 * heading.y)
	if tile_type.is_valid():
		var ty: int = tile_type.call(p)
		return ty != 0 and not ty in NO_STOP_TYPES
	return is_solid.is_valid() and is_solid.call(p)

func _make_spikes() -> void:
	for i in count:
		var th := deg_to_rad(theta_deg(i, count))
		var d := Vector2(-cos(th), sin(th))
		var fr := 0 if randi_range(0, 1) == 0 else 2
		var p := make_part(SPR, 0, false)
		var spr: Sprite2D = p.spr
		p.steps = []   # static frame
		var f = p.frames[fr]
		spr.texture = OpdLoader.held(SPR + "/" + f.png)
		spr.offset = Vector2(-(float(f.ox) + float(f.w)), f.oy)   # flipped about the pivot
		spr.flip_h = true
		spr.rotation = -th
		spr.scale = Vector2.ONE * 0.1
		spr.modulate.a = ALPHA / 255.0
		spr.z_index = count - i
		var m := _add_mat(spr, true)
		var gl := make_part(SPR, 1)
		var gs: Sprite2D = gl.spr
		_add_mat(gs)
		gs.flip_h = true
		gs.rotation = -th
		gs.z_index = count + 1
		spikes.append({"th": th, "d": d, "s": 0.1, "shown": 0.1, "r": 1.2 if randi_range(0, 1) == 0 else 1.4, "frame": fr, "spr": spr,
			"mat": m, "glint": gl, "fade": 0.0, "v": 16.0, "vdir": 0.5, "first": true})
		Player.attack_se(self, SE_SPIKE, position)

func _dust(at: Vector2, vel_: Vector2) -> void:
	if get_parent() == null:
		return
	var sm := FxSprite.front(FxSprite.smoke(get_parent(), at, randf_range(0.5, 1.0), randf_range(0.1, 0.3), randf_range(0.7, 1.0), 0.0, 38, Color.WHITE, 5))   # layer 5, palette row 5 (0x82497800)
	if sm != null:
		sm.vel = vel_

func step(dt: float) -> void:
	age += dt
	if age >= MAX_AGE:
		dead = true
		return
	match state:
		4:
			guard_t += dt
			var a := (255.0 - GUARD_FADE * guard_t) / 255.0
			shot.spr.modulate.a = clampf(a, 0.0, 1.0)
			if a <= 0.0:
				dead = true
		0:
			tick_part(shot, dt)
			position += vel * dt
			_dust(position + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0)), Vector2.ZERO)
			if _contact():
				vel = Vector2.ZERO
				state = 1
		1:
			position.y += 5.0
			shot.spr.visible = false
			_make_spikes()
			state = 2
			frames = 0
		2:
			frames += 1
			for sp in spikes:
				sp.shown = sp.s
				sp.spr.scale = Vector2.ONE * sp.s
				if sp.s < 1.0:
					sp.s *= sp.r
				else:
					sp.s = 1.0
				# palette ping-pong 16..31, step 0 the first frame
				if sp.first:
					sp.first = false
				else:
					if sp.v <= 16.0:
						sp.vdir = 0.5
					elif sp.v >= 31.0:
						sp.vdir = -0.5
					sp.v += sp.vdir
				if sp.mat != null:
					sp.mat.set_shader_parameter("palette_offset", int(sp.v))
				var gl: Dictionary = sp.glint
				gl.spr.position = sp.d * sp.shown * TIP_LEN
				tick_part(gl, dt)
				sp.fade = minf(sp.fade + randf_range(4.0, 8.0), ALPHA)
				var ga: float = ALPHA - sp.fade
				gl.spr.visible = ga >= 1.0
				gl.spr.modulate.a = maxf(ga, 0.0) / 255.0
				if frames % 2 == 0:
					var q: Vector2 = position + Vector2(-cos(sp.th) * randf_range(0.0, 60.0) * sp.shown, sin(sp.th) * randf_range(0.0, 60.0) * sp.shown)
					var a := deg_to_rad(randf_range(30.0, 150.0))
					_dust(q, Vector2(cos(a), sin(a)) * randf_range(30.0, 50.0))
			if frames >= GROW_FRAMES:
				_shatter()
		3:
			shatter_t += dt
			for pc in pieces:
				_piece_step(pc)
			if shatter_t >= SHATTER:
				dead = true

func _shatter() -> void:
	state = 3
	harmful = false
	Player.attack_se(self, SE_BREAK, position)
	for sp in spikes:
		sp.spr.visible = false
		sp.glint.spr.visible = false
		var fr: int = sp.frame + 1
		var f = sp.glint.frames[fr]   # frames json is shared by the part dicts
		var tex: Texture2D = OpdLoader.held(SPR + "/" + f.png)
		for part in f.parts:
			var rx: float = part[0]
			var ry: float = part[1]
			var rw: float = part[2]
			var rh: float = part[3]
			var s := Sprite2D.new()
			s.texture = tex
			s.region_enabled = true
			s.region_rect = Rect2(rx, ry, rw, rh)
			s.flip_h = true
			s.rotation = -sp.th
			var local := Vector2(-(float(f.ox) + rx + rw * 0.5), float(f.oy) + ry + rh * 0.5)
			s.position = local.rotated(-sp.th)
			s.modulate.a = ALPHA / 255.0
			var m := OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
			if m != null:
				m.set_shader_parameter("shift_all", true)
				m.set_shader_parameter("palette_offset", 0)
				s.material = m
			add_child(s)
			pieces.append({"spr": s, "spin": randf_range(-PI / 32.0, PI / 32.0), "v": randf_range(0.5, 1.0), "landed": false, "n": 0, "fade": 0.0})

func _piece_step(pc: Dictionary) -> void:
	var s: Sprite2D = pc.spr
	pc.n += 1
	if not pc.landed:
		s.rotation -= pc.spin
		s.position.y += pc.v
		pc.v *= 1.05
		if is_solid.is_valid() and is_solid.call(position + s.position):
			pc.landed = true
	if pc.landed or pc.n > 30:
		pc.fade = minf(pc.fade + randf_range(8.0, 16.0), ALPHA)
		s.modulate.a = (ALPHA - pc.fade) / 255.0
