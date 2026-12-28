# Dracula form 1 body (class name `x1dr00`, ctor 0x82271fa8, vtable 0x821e21a0; docs/enemies/x1dr00.md, RE pass 2 2026-11-09 Opus). Built 2026-11-10 (Sonnet).
# Think 0x82273088 (CTR jump table): 0 wait 0x822738a8, 1 hidden 0x82273998, 2 warp in 0x82273c48, 3 warp out 0x82274568, 4 Hellfire 0x82274ee8, 5 Dark Inferno 0x82275060,
# 6 fire pillars 0x822752c8, 7 death / morph 0x822756d8, 8 intro 0x822759c0. P (the position) is the HEAD pivot; the feet are ~74 px below. Frames are baked pivot-relative
# (DraculaFx.frames1), the art faces left (flip 0), mirrored about P when facing right.
# Hurt: only the head box (box 0, 0x40000009); the other boxes are contact only; none while alpha < 255. The shots live in dracula_hellfire / _pillar / _dark_inferno.
# INFERRED stand-ins (docs/enemies/x1dr00.md "Known gaps"): online packs (the fireball power = ATK is CONFIRMED, 0x82481d60). The warp masks (dchd_mask cut-out) and the morph (Bezier grid, snapshots, compounding glow fade) follow RE pass 5.
class_name DraculaForm1 extends EnemyBase

signal boss_fight_started

enum {S_WAIT, S_HIDDEN, S_WARP_IN, S_WARP_OUT, S_HELL, S_DARK, S_PILLAR, S_DEATH, S_INTRO}

const SE_DARK := 0x161
const SE_GLASS := 0x163
const SE_HENSIN := 0x164
const SE_WARP := 0x167
const TALK_T := 3.58
const GLASS_AT := 3.0
const ARRIVE_DX := 192.0
const WARP_DX := [-216.0, -108.0, 0.0, 108.0, 216.0]
const DAM_VOICE := ["VX_DRA_DAM1", "VX_DRA_DAM2", "VX_DRA_DAM3", "VX_DRA_DAM4", "VX_DRA_DAM5", "VX_DRA_DAM7"]

var players: Array = []
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()

var sub := 0
var t := 0.0
var pick := 0
var alpha := 255.0
var c1 := 0.0
var c2 := 0.0
var counter := 0
var pt := 99.0                 # +0xf430 pillar timer (zeroed only when a pillar controller spawns)
var voice_t := 0.0
var anim_t := 0.0
var busy := false
var pillar_type := 0
var stored_pts: Array = []     # +0xf434 .., count +0xf464
var warp_pts: Array = []
var latch_hell := false
var latch_dark := false
var latch_pillar := false
var pillar_type_next := 0
var pillar_stored: Array = []
var handover := false
var morph_on := false
var morph_k := 0.0
var glow_clock := 0.0
var glow_alpha := 0.0
var glow_base := 0.0
var started_fight := false
var intro_done := false
var fx: DraculaFx = null
# wine glass: part 0 = the glass, 1..8 shards
var glass_on := false
var glass_part: DeathPart = null
var shard_parts: Array = []
var shard_v: Array = []
var shard_s: Array = []
var shard_active: Array = []
var gpos := Vector2.ZERO
var gvel := Vector2.ZERO
var grot := 0.0
var gscale := 1.0
var shards_on := false
var m_grid: DraculaMorphGrid = null   # frame part [0] (x1dr00 frame 92) as the moved vertex grid (RE pass 5)
var m_new: DeathPart = null    # frame part [2] (x1dr01 frame 89)
var m_glow: DeathPart = null

func _init() -> void:
	art_dir = -1
	boss = true

func _pivot_x() -> float:
	return 0.0

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	sf = DraculaFx.frames1()
	spr.sprite_frames = sf
	spr.material = DraculaFx.mat1()
	spr.animation_finished.connect(_cycle)
	spr.animation_looped.connect(_cycle)
	fx = DraculaFx.new()
	add_child(fx)
	glass_part = _part(sf, DraculaFx.mat1(), 1.0, 3)
	for i in 8:
		shard_parts.append(_part(sf, DraculaFx.mat1(), 1.0, 3))
		shard_v.append(Vector2.ZERO)
		shard_s.append(1.0)
		shard_active.append(false)
	m_new = _part(DraculaFx.frames2(), DraculaFx.mat2(), 0.0, 3)
	m_new.show_frame(89)
	m_glow = _part(DraculaFx.frames2(), DraculaFx.mat2(), 0.0, 4)
	m_glow.show_frame(89)
	m_glow.material = DraculaFx.const_material(DraculaFx.mat2())   # constcolor + additive
	glass_part.show_frame(88)

func _part(frames: SpriteFrames, mat: Material, a: float, z: int) -> DeathPart:
	var p := DeathPart.make(frames, mat, a, z)
	add_child(p)
	return p

func _cycle() -> void:
	busy = false

func _se(id: int) -> void:
	SePlayer.play(id, position)

func _voice(cue: String) -> void:
	SePlayer.play_cue(cue, position)

func _plist() -> Array:
	var out := []
	for p in (players if not players.is_empty() else ([target] if target != null else [])):
		if is_instance_valid(p):
			out.append(p)
	return out

func _tpt() -> Vector2:
	if target != null and is_instance_valid(target):
		return _pt_of(target)
	return position

func _room(p: Vector2) -> int:
	return int(room_at.call(p)) if room_at.is_valid() else 0

func _snap(off: float) -> void:   # 0x8224ecc8: the 256 px placement ray (one-way floors count), x truncated to an int, y = floor - off; a miss keeps the position
	if hit == null:
		return
	var p: Variant = BodyProbe.exe_place_hit(hit, position, 256.0)
	if p != null:
		position = Vector2(p.x, p.y - off)

func _anim(n: int, loop := false, force := false) -> void:
	var an := "a%03d" % n
	if not force and spr.animation == an and spr.is_playing():
		return
	sf.set_animation_loop(an, loop)
	spr.speed_scale = 1.0
	busy = true
	spr.play(an)
	_place_sprite()

func _is_alpha_full() -> bool:
	return alpha >= 255.0

func _set_alpha(a: float) -> void:
	alpha = clampf(a, 0.0, 255.0)
	spr.modulate.a = alpha / 255.0

func _init_state() -> void:   # 0x82272820
	spr.visible = true
	_anim(12, false, true)
	state = S_INTRO
	sub = 0
	_snap(60.0)
	_set_alpha(255.0)
	art_dir = -1
	_place_sprite()

func activate() -> void:   # vt+0x54: the controller starts the fight (1.0 s after it wakes)
	active = true

func _to(s: int) -> void:
	state = s
	sub = 0
	t = 0.0

# 0x822759c0 / 0x82278960: a player in Dracula's room within 192 px
func _arrival() -> Node2D:
	var r := _room(position)
	for p in _plist():
		var tp := _pt_of(p)
		if room_at.is_valid() and _room(tp - Vector2(0, 16)) != r:
			continue
		if absf(tp.x - position.x) < ARRIVE_DX:
			return p
	return null

func _alucard(p: Node2D) -> bool:
	return "def" in p and p.def != null and int(p.def.char_id) == 2

func _roll() -> int:   # attack pick: r % 10 < 3 Hellfire, < 6 Dark Inferno, else pillars (30 / 30 / 40 %)
	var r := rng.randi() % 10
	return S_HELL if r < 3 else (S_DARK if r < 6 else S_PILLAR)

func _fade(dt: float, up: bool) -> void:   # alpha +- int(10 c1) per update (frame rate dependent as in the exe), forced at c2 > 1.0
	c1 += dt
	c2 += dt
	_set_alpha(alpha + (10.0 * c1 * dt * 60.0) * (1.0 if up else -1.0))
	if c2 > 1.0:
		_set_alpha(255.0 if up else 0.0)
	if fx.shown:
		if fx.update(c1, c2, dt):
			c1 = 0.0

func _think(dt: float) -> void:
	match state:
		S_INTRO: _s_intro(dt)
		S_HIDDEN: _s_hidden(dt)
		S_WARP_IN: _s_warp_in(dt)
		S_WARP_OUT: _s_warp_out(dt)
		S_HELL: _s_hell(dt)
		S_DARK: _s_dark(dt)
		S_PILLAR: _s_pillar(dt)
		S_WAIT:
			_anim(13, true)
			t += dt
			if t > 1.0:
				_to(S_WARP_OUT)
		S_DEATH: _s_death(dt)
	_glass_update(dt)
	_aux()
	_morph_update(dt)

# ---- S8 intro
func _s_intro(dt: float) -> void:
	match sub:
		0:
			_anim(12, false, true)
			sub = 1
		1:
			spr.pause()
			var p := _arrival()
			if p != null:
				target = p
				SePlayer.play_cue("VX_DRA_EVENT2" if _alucard(p) else "VX_DRA_EVENT1")   # 0x82599468: no point, full level everywhere
				boss_fight_started.emit()
				started_fight = true
				voice_t = TALK_T
				sub = 2
		2, 3:
			voice_t -= dt
			if voice_t < 0.0:
				_anim(12, false, true)
				anim_t = 0.0
				sub = 4
		4:
			anim_t += dt
			if anim_t > GLASS_AT:
				_throw_glass()
				sub = 5
		5:
			if not busy:
				fx.start(position + Vector2(0, 8))
				_se(SE_WARP)
				_voice("VX_DRA_WARAI2")
				c1 = 0.0
				c2 = 0.0
				sub = 6
		6:
			_set_alpha(255.0)
			sub = 7
		7:
			_fade(dt, false)
			if c2 > 1.0:
				spr.visible = false
				sub = 8
		8:
			fx.fade(dt)
			if fx.done():
				sub = 9
		9:
			_snap(73.0)
			warp_pts.clear()
			for dx in WARP_DX:
				warp_pts.append(position + Vector2(dx, 0))
			fx.stop()
			intro_done = true
			_to(S_HIDDEN)

# ---- S1 hidden
func _s_hidden(dt: float) -> void:
	if sub == 0:
		pick = _roll()
		if not warp_pts.is_empty():
			position = warp_pts[rng.randi() % warp_pts.size()]
		t = 0.0
		sub = 1
	else:
		t += dt
		if t > 1.0:
			_to(S_WARP_IN)

# ---- S2 warp in
func _s_warp_in(dt: float) -> void:
	match sub:
		0:
			_anim(13, true)
			_set_alpha(0.0)
			spr.visible = true
			facing = 1 if _tpt().x - position.x > 0.0 else -1
			fx.start(position + Vector2(0, 74))
			_se(SE_WARP)
			c1 = 0.0
			c2 = 0.0
			sub = 1
		1:
			_fade(dt, true)
			if c2 > 1.0:
				sub = 2
		2:
			fx.fade(dt)
			if fx.done():
				fx.stop()
				if pick == 0:
					pick = _roll()
				_to(pick)

# ---- S3 warp out
func _s_warp_out(dt: float) -> void:
	match sub:
		0:
			_anim(13, true)
			fx.start(position + Vector2(0, 74))
			_se(SE_WARP)
			_voice("VX_DRA_WARAI1")
			c1 = 0.0
			c2 = 0.0
			_set_alpha(255.0)
			sub = 1
		1:
			_fade(dt, false)
			if c2 > 1.0:
				spr.visible = false
				sub = 2
		2:
			fx.fade(dt)
			if fx.done():
				fx.stop()
				_to(S_HIDDEN)

# ---- S4 Hellfire
func _s_hell(dt: float) -> void:
	match sub:
		0:
			_anim(0, false, true)
			sub = 1
		1:
			if not busy:
				latch_hell = true
				t = 0.0
				sub = 2
		2:
			t += dt
			if t > 0.5:
				sub = 3
		3:
			_anim(1, false, true)
			sub = 4
		4:
			if not busy:
				_to(S_WARP_OUT)

# ---- S5 Dark Inferno
func _s_dark(dt: float) -> void:
	match sub:
		0:
			_anim(2, false, true)
			sub = 1
		1:
			if not busy:
				latch_dark = true
				counter = 1
				t = 0.0
				if hp <= max_hp * 0.5:
					latch_pillar = true
					pillar_type_next = 2
					pillar_stored = []
					pt = 0.0
				sub = 2
		2:
			t += dt
			pt += dt
			if t > 0.75:
				t = 0.0
				latch_dark = true
				counter += 1
				if counter >= (6 if hard else 4):
					sub = 3
		3:
			pt += dt
			if pt > 3.0:
				_anim(3, false, true)
				counter = 0
				sub = 4
		4:
			if not busy:
				_to(S_WARP_OUT)

# ---- S6 fire pillars
func _s_pillar(dt: float) -> void:
	match sub:
		0:
			_anim(2, false, true)
			pillar_type = 1 if rng.randi() % 10 < 5 else 0
			stored_pts = [_tpt()]
			t = 0.0
			if here(_plist()).size() >= 2:   # with 2+ players: where every player of his room stands
				stored_pts = here(_plist()).filter(func(p): return _room(player_room_point(p)) == _room(position)).map(func(p): return p.position)
			sub = 1
		1:
			t += dt
			if not busy and (t >= 1.0 or here(_plist()).size() < 2):   # +0xf3dc: with 2+ players at least 1 s after the start
				latch_pillar = true
				pillar_type_next = pillar_type
				pillar_stored = stored_pts
				pt = 0.0
				_voice("VX_DRA_ATK4")
				sub = 2
		2:
			pt += dt
			if pt > 3.0:
				_anim(3, false, true)
				sub = 3
		3:
			if not busy:
				_to(S_WAIT)

# ---- aux update 0x82272a10: the latches spawn the shots
func _d() -> float:
	return 1.0 if facing > 0 else -1.0

func _spawn(n: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)

func _aux() -> void:
	var d := _d()
	if latch_hell:
		latch_hell = false
		var h := DraculaHellfire.new()
		h.boss = self
		h.base = position + Vector2(-16.0 * d, 32.0)
		h.kind = 2 if facing > 0 else 0
		h.count = rng.randi_range(3, 5)
		h.atk = atk
		CharlotteBound.tag(h, self)   # BS-C2: the spawner carries the caster, its fireballs copy it (Hellfire 1879)
		h.spawn_shot = spawn_shot
		h.room_at = room_at
		_spawn(h)
	if latch_dark:
		latch_dark = false
		var s := DraculaDarkInferno.new()
		s.boss = self
		var y := 24.0 if counter % 2 == 1 else 48.0
		s.setup_spell(facing, atk * 1.25, position + Vector2(-d, y))
		s.atk = atk * 1.25
		CharlotteBound.tag(s, self)   # BS-C2: Dark Inferno 1880
		s.is_solid = is_solid
		s.room_of = room_at
		_spawn(s)
	if latch_pillar:
		latch_pillar = false
		var c := DraculaPillarCtl.new()
		c.boss = self
		c.base = position + Vector2(32.0 * d, 0.0)
		c.s = d
		c.type = pillar_type_next
		c.stored = pillar_stored
		c.atk = atk * 1.25
		c.is_solid = is_solid
		c.room_at = room_at
		c.spawn_shot = spawn_shot
		pt = 0.0
		_spawn(c)

# ---- S7 death / transformation
func _s_death(dt: float) -> void:
	match sub:
		0:
			_anim(4, false, true)
			SePlayer.play_cue("VX_DRA_CHANGE1")   # 0x82599468
			voice_t = 2.57
			t = 0.0
			sub = 1
		1:
			voice_t -= dt
			t += dt
			if voice_t <= 0.0 and t > 0.5:
				sub = 2
		2:
			if not busy:
				spr.visible = false
				_prepare_morph()
				glow_base = 0.0
				morph_on = true
				morph_k = 0.0
				glow_clock = 0.0
				handover = false
				_se(SE_HENSIN)
				SePlayer.play_cue("VX_DRA_CHANGE5")   # 0x82599468
				sub = 3
		3:
			morph_k = minf(morph_k + 0.5 * dt, 1.0)
			if morph_k >= 1.0:
				sub = 5

func _on_hit_alive() -> void:   # 0x82273708
	if rng.randi() % 10 < 5:
		var r := rng.randi() % 10
		if r < DAM_VOICE.size():
			_voice(DAM_VOICE[r])

func _on_death() -> void:   # 0x82273810
	if state != S_DEATH:
		state = S_DEATH
		sub = 0
		t = 0.0
	fx.stop()

# ---- morph (0x82276f68): the Bezier vertex grid of part [0] + snapshots (DraculaMorphGrid), part [2] additive, constcolor glow, compounding handover fade (RE pass 5)
func _prepare_morph() -> void:
	if m_grid != null:
		m_grid.queue_free()
	m_grid = DraculaMorphGrid.new()
	add_child(m_grid)
	m_grid.setup(sf, 92, DraculaFx.frames2(), 89, facing != art_dir, false, DraculaFx.mat1_add())
	m_new.visible = true
	m_new.mirror = facing != art_dir
	m_new.alpha = 0.0
	m_new.material = DraculaFx.mat2_add()
	m_glow.visible = false

## Rebuild even on a late first packet. Only the host advances the glow clock.
func net_morph(shown: bool, on: bool, k: float, glow: float) -> void:
	morph_on = on
	if not shown:
		if m_grid != null and m_grid.active:
			m_grid.clear()
		m_new.visible = false
		m_glow.visible = false
		return
	if not m_new.visible or m_grid == null:
		_prepare_morph()
	morph_k = k
	glow_alpha = glow
	handover = false
	m_glow.visible = k > 0.75 and glow > 0.0
	_morph_update(0.0)

func _morph_update(dt: float) -> void:
	if not morph_on or handover:
		return
	var k := morph_k
	if k < 1.0:
		m_grid.update(k, float(facing))
		var s := 0.75 + 0.25 * k * k
		m_new.alpha = k * k
		m_new.scale = Vector2.ONE * s
		m_new.extra = Vector2(0.0, (1.0 - s) * 50.0 + 3.0)
		if k > 0.75:
			m_glow.visible = true
			m_glow.scale = Vector2.ONE * (4.0 - 12.0 * (k - 0.75))
			glow_alpha = float(int(32.0 if k <= 0.9 else (k - 0.9) * 96.0 + 32.0))   # the short +0xf428
			m_glow.alpha = glow_alpha / 255.0
			m_glow.extra = Vector2(0.0, 3.0)
	else:
		if m_grid != null:
			m_grid.clear()
		m_new.material = DraculaFx.mat2()
		m_new.alpha = 1.0
		m_new.scale = Vector2.ONE
		m_new.extra = Vector2(0.0, 3.0)
		if not puppet:
			glow_clock += dt
			glow_alpha = float(int((2.0 - glow_clock) * 0.5 * glow_alpha))   # compounding, truncated (~23 updates from 40)
		m_glow.scale = Vector2.ONE
		m_glow.extra = Vector2(0.0, 3.0)
		m_glow.alpha = maxf(glow_alpha, 0.0) / 255.0
		if glow_alpha <= 0.0:
			handover = true
			m_glow.visible = false
	m_new.place()
	m_glow.place()


func finish_handover() -> void:   # form 1 hidden (+0x15 = 0) and deactivated (vt+0x44(0)): the controller starts form 2
	m_new.visible = false
	if m_grid != null:
		m_grid.clear()
	m_glow.visible = false
	visible = false
	active = false
	removed = true

# ---- wine glass 0x82278bf8 / 0x82278da8 / 0x822791e0 / 0x822793f0
func _throw_glass() -> void:
	glass_on = true
	gpos = position + Vector2(12.0, -18.0)
	gvel = Vector2(100.0, -100.0)
	grot = 0.0
	gscale = 1.0
	glass_part.show_frame(88)
	glass_part.visible = true
	glass_part.mirror = false

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and bool(is_solid.call(p))

func _glass_update(dt: float) -> void:
	if glass_on:
		gpos += gvel * dt
		grot -= PI / 2.0 * dt
		gvel.y = minf(gvel.y + 500.0 * dt, 480.0)
		gscale = minf(gscale + dt, 1.5)
		if _solid(gpos + Vector2(0, 4)):
			glass_on = false
			gscale = 1.0
			glass_part.show_frame(91)
			grot = 0.0
			_se(SE_GLASS)
			shards_on = true
			for i in 8:
				var r := rng.randf_range(-5.0, 5.0)
				var v := rng.randf_range(50.0, 100.0)
				var s := 1.0 if r > 1.0 else (-1.0 if r < -1.0 else 0.0)
				var p: DeathPart = shard_parts[i]
				p.show_frame(91)
				p.visible = true
				p.mirror = false
				p.set_meta("pos", gpos + Vector2(r, r))
				shard_v[i] = Vector2(s * v, -v)
				shard_s[i] = 1.0
				shard_active[i] = true
	if shards_on:
		var any := false
		for i in 8:
			if not shard_active[i]:
				continue
			var p: DeathPart = shard_parts[i]
			var pos: Vector2 = p.get_meta("pos")
			pos += shard_v[i] * dt
			shard_v[i].y = minf(shard_v[i].y + 500.0 * dt, 480.0)
			if shard_v[i].x > 1.0:
				shard_s[i] = clampf(shard_s[i] + dt, 0.5, 1.5)
			elif shard_v[i].x < -1.0:
				shard_s[i] = clampf(shard_s[i] - dt, 0.5, 1.5)
			if shard_v[i].y > 0.0 and _solid(pos + Vector2(0, 1)):
				shard_active[i] = false
			p.set_meta("pos", pos)
			any = true
		if not any and not glass_on:
			pass
	_place_glass()

func _place_glass() -> void:
	if glass_part.visible:
		glass_part.extra = gpos - position
		glass_part.rotation = grot
		glass_part.scale = Vector2.ONE * gscale
		glass_part.place()
	for i in 8:
		var p: DeathPart = shard_parts[i]
		if p.visible and p.has_meta("pos"):
			p.extra = (p.get_meta("pos") as Vector2) - position
			p.scale = Vector2.ONE * shard_s[i]
			p.place()

# ---- boxes (0x82273288): box 0 hurt + contact, boxes 1+ contact only, none while alpha < 255
func _shown() -> bool:
	return spr.visible and _is_alpha_full() and not morph_on

func hurt_boxes() -> Array:
	if not _shown():
		return []
	return boxes().slice(0, 1)

func contact_boxes() -> Array:
	if not _shown():
		return []
	return boxes()

func hittable() -> bool:
	return state != S_DEATH or hp > 0.0

# a controller-owned form is removed with its owner
func _exit_tree() -> void:
	removed = true

# EnemyAimPoint (AIM-4): P = the head pivot (frame 0 box 0 mid-y is 0).
func aim_point() -> Vector2:
	return position
