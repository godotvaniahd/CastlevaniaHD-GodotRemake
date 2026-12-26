# Skeleton bone shot, class 0x8249dc40 (vtable 0x821ea5f0, sprite p_ub01.opd frame 0x11 + type). Traced values: docs/ENEMY_AI.md "Bone shot".
# Boxes: quad regions (0x821e1948) turned with the sprite (vt+0x78 0x8249ea50); deflection / break: slot +0x30 0x8249e568 (struck());
# bounce probe is the host's is_solid(Vector2) -> bool (point in solid) and wall_hit(Vector2) -> bool (horizontal normal); sounds not hooked.
class_name EnemyBone extends Node2D
const GRAV_BASE := 9.8          # 0x824822b8: vy += 9.8 * T      (T = seconds since launch, += dt first)
const GRAV_DERIVED := 10.0      # 0x8249dfd0: vy += (10 + 5*type) * T
const LIFETIME := 10.0          # s, then removed
const BOUNCE_K := 0.3           # bounce 1 and 2: vel * -0.3 (x: sign by wall)
const BOUNCE_REST := 0.33       # bounce 3+: vel * 0.33 / count (x wall sign, y reversed); AL-P3-3
const FADE_PER_FRAME := 2.0     # alpha 255 -> 0 after the first bounce
var vel := Vector2.ZERO
var atk := 0.0                  # = owner enemy +0xa8 (CONFIRMED 0x82533878)
## The bone retains its blunt element when deflected.
var flags: int = 0x40000049
var type := 0                   # 0..2 (frames 0x11..0x13); skeleton always 0
var spin := 0.0                 # rotation speed, rad/s (INFERRED unit); set in _ready when 0
var angle := 0.0
var facing := 1                 # spin sign: negated for left throws (+0x170, facing flag 2)
var spr: Sprite2D = null
const SPR_DIR := "res://assets/fx/skill/ub/ub01"
var alpha := 255.0
var age := 0.0
var t_fall := 0.0               # +0x108
var bounces := 0                # +0x178
var harmful := true             # +0xc0; cleared after the first bounce
var dead := false
var is_solid: Callable = Callable()
var wall_hit: Callable = Callable()
var room_of: Callable = Callable()      # room id at a pixel (0x823c3150)
var overlay_at: Callable = Callable()   # the overlay byte at a pixel (0x823c2230)
var room0 := -999                       # +0x174: launch room, set at the throw step (0x8249dfd0)
const AHEAD := 40.0                     # 0x821f8910
# frame 0x11 boxes (OPD, relative to the sprite centre): two 4x4 at the bone ends
const BOXES := [Rect2(-6, -2, 4, 4), Rect2(2, -2, 4, 4)]

func _ready() -> void:
	if spin == 0.0:
		spin = randf_range(3.0, 12.0)   # frand(3,12) at launch (0x8249e1a0)
	spin *= -1.0 if facing < 0 else 1.0
	SePlayer.play_cue("SE_EN_SKELTON_NAGE", position)   # thrown: bone class 0x8249e214
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
	var f = data.frames[0x11 + type]
	spr = Sprite2D.new()
	spr.texture = load(SPR_DIR + "/" + f.png)
	spr.material = OpdLoader.make_material(SPR_DIR)
	spr.flip_h = facing > 0   # flip 2 thrown right; the bigger bones lie beside their pivot
	var c := Vector2(float(f.ox) - float(f.get("px", 0)) + float(f.w) * 0.5, float(f.oy) - float(f.get("py", 0)) + float(f.h) * 0.5)
	spr.offset = Vector2(-c.x if spr.flip_h else c.x, c.y)
	add_child(spr)
	z_index = 5

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	if dead:
		return
	if room0 == -999 and room_of.is_valid():
		room0 = int(room_of.call(position))
	age += dt
	t_fall += dt
	vel.y += (GRAV_BASE + GRAV_DERIVED + 5.0 * type) * t_fall
	position += vel * dt
	angle += spin * dt
	if spr:
		spr.rotation = angle
		spr.modulate.a = alpha / 255.0
	if age > LIFETIME:
		_remove()
		return
	if bounces > 0:
		harmful = false
		alpha -= FADE_PER_FRAME * dt * 60.0
		if alpha <= 0.0:
			_remove()
			return
	if deflected:
		_hit_enemies(dt)
	if _tile_contact():
		ShotTileHit.once(self, position)
		if _bounce_gate():
			_bounce()

## The base contact 0x82482ac0 with the forward room trace (init 0x8249dd88: +0x15e = 1).
func _tile_contact() -> bool:
	return ShotTileHit.touch(is_solid, position) != 0 and ShotTileHit.trace(is_solid, position, vel, room0)

## AL-I-13 (0x8249e228): a tile contact bounces only when the room 40 px ahead is not the launch room, or the point has an overlay byte (no room map: always).
func _bounce_gate() -> bool:
	if not room_of.is_valid():
		return true
	return int(room_of.call(position + vel.normalized() * AHEAD)) != room0 or (overlay_at.is_valid() and overlay_at.call(position))

func _bounce(guard := false) -> void:
	bounces += 1
	var n := bounces
	# AL-P3-3 (0x8249e228 bounce step, 0x8249f028 guard step): SE only for a normal bounce with n < 3
	if not guard and n < 3:
		SePlayer.enemy_play_cue(self, "SE_EN_SOCCERBOY_BOUND", position)   # bone bounce 0x8249e474
	spin /= n
	var wall: bool = (not guard) and wall_hit.is_valid() and wall_hit.call(position)
	var nv := Vector2.ZERO
	if guard:   # the guard step has no wall-side sign: both axes scaled
		nv = vel * (-0.3 if n < 3 else -BOUNCE_REST / n)
	elif n < 3:
		nv = Vector2(vel.x * BOUNCE_K * (-1.0 if wall else 1.0), vel.y * -BOUNCE_K)
	else:
		nv = Vector2(vel.x * (-1.0 if wall else 1.0) * BOUNCE_REST / n, vel.y * -BOUNCE_REST / n)
	vel = nv
	if vel.y < 0.0:
		t_fall = 0.0
	if absf(vel.x) <= 1e-5 or absf(vel.y) <= 1e-5:
		_remove()

# Player attack touches the bone: vt+0x30 0x8249e568 (2026-11-14, ya_skl.md "Shots"): runs for a hit whose own region has flag bit 3 and whose attacker region
# has an attack type (flags & 7); every player weapon / spell / shot region qualifies. Direction d = unit(bone centre - attacker centre) (0x823c7010); when the
# attacking region has its own vector v (+0x20: a swing (held x or facing, 0), a shot its velocity) d = (d + v) x 0.5. Enemy-side bone (flags 0x40000000):
# vy <= 16 px/s (rising or at the top) -> deflected: +0x08 = 8, knock speed +0x18 = 200, velocity = unit(d) x 400, flags (f | 0x80420000) ^ 0x40000008
# (= 0x80420041: a player-side region), owner = the attacker's owner (+0xa4), power +0x110 x 2, re-hit +0x114 = 0.25 s; it keeps flying with gravity and
# hits enemies until its first bounce. Faster falling -> breaks: effect object 0x8222d4d0 type 0 (p_com00 ani_fire00) at the bone, hidden, state 2 (removed).
# A player-side bone struck again breaks only in Survival (play mode +0xfb8 == 2, PvP), else nothing happens.
const DEFLECT_VY := 16.0        # 0x821bdd38
const DEFLECT_SPEED := 400.0    # 0x821f8ea0
const DEFLECT_KNOCK := 200.0    # +0x18 = 200
const DEFLECT_REHIT := 0.25     # +0x114 = 0x82103a2c
static var survival := false    # play mode 2 (COOP.md); Survival is not built yet, so a struck player-side bone never breaks
var deflected := false
var hit_from := Vector2.INF     # HitCheck.mark_attack: the attacker region centre of the coming hit
var hit_knock := 0.0
var hit_vec := Vector2.ZERO     # the attacking region's own +0x20 vector
var targets: Callable = Callable()   # -> Array of enemies (StageObjects.all_enemies) for a deflected bone
var power := 0.0                # +0x110 once deflected (2 x the owner ATK)
var rehit := {}                 # enemy -> seconds left (re-hit time +0x114)
func struck() -> void:
	if dead:
		return
	if flags & 0x40000000 == 0:
		if flags & 0x80000000 and survival:
			_burst()
		return
	if vel.y <= DEFLECT_VY:
		var d := position - hit_from if hit_from != Vector2.INF else Vector2.ZERO
		d = d.normalized()
		if hit_vec != Vector2.ZERO:
			d = (d + hit_vec) * 0.5
		flags = (flags | 0x80420000) ^ 0x40000008
		deflected = true
		vel = d.normalized() * DEFLECT_SPEED
		power = atk * 2.0
	else:
		_burst()
	hit_from = Vector2.INF
	hit_vec = Vector2.ZERO

func _burst() -> void:
	if is_inside_tree():
		FxSprite.spark(get_parent(), 0, position)   # 0x8222d4d0 type 0
	_remove()

# Spells / shots reach breakable shots through take_player_hit (CharacterSpells.hit_bones): the same callback.
func take_player_hit(_pw: float, _fl: int, _from: Vector2, _kick := false) -> void:
	struck()

func hurt_rect() -> Rect2:
	return rect()

# Deflected: a player-side region (flags 0x80420041, power 2 x ATK, re-hit 0.25 s, knock 200, region vector = velocity) while still harmful.
func _hit_enemies(dt: float) -> void:
	for e in rehit.keys():
		rehit[e] -= dt
		if rehit[e] <= 0.0 or not is_instance_valid(e):
			rehit.erase(e)
	if not harmful or not targets.is_valid():
		return
	var qs := shapes()
	for e in targets.call():
		if not is_instance_valid(e) or rehit.has(e) or e.removed or not e.visible or e.hp <= 0.0:
			continue
		var hurt: Array = e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()
		var bi := -1
		for i in hurt.size():
			for q in qs:
				if HitCheck.overlap(q, hurt[i]):
					bi = i
					break
			if bi >= 0:
				break
		if bi < 0:
			continue
		HitCheck.mark_part(e, bi)
		HitCheck.mark_attack(e, position, DEFLECT_KNOCK, vel)
		e.receive_hit(power, flags)
		rehit[e] = DEFLECT_REHIT

func _remove() -> void:
	dead = true
	visible = false
	queue_free()

# vt+0x78 0x8249ea50: every OPD box of the part's frame as a quad region (corners turned by the drawn angle about the part position, region vector
# = the velocity +0x44); hit test 0x823c4410 = HitQuad.
func shapes() -> Array:
	var out := []
	for b in BOXES:
		var r: Rect2 = b
		var pts := PackedVector2Array()
		for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			pts.append(position + (c as Vector2).rotated(angle))
		out.append(HitQuad.new(pts))
	return out

func rect() -> Rect2:   # bounds of the two quads
	var qs := shapes()
	return (qs[0] as HitQuad).bounds().merge((qs[1] as HitQuad).bounds())

func hit_rects() -> Array:   # enemy-side hit regions the players test (HitCheck accepts HitQuad); none once deflected (player side)
	if harmful and not dead and not deflected:
		return shapes()
	return []

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED vt+0x7c 0x8249f028 (bounce step)): the shot touched Alucard's guard region.
func on_guarded() -> void:
	if not dead:
		_bounce(true)

## SH-G6 (shield.md "One frame, two calls", CONFIRMED): vt+0x7c 0x8249f028 has no gate and the hit byte stays on, so the guard query and the shot's own query both run the
## step in one frame: n = 1 then n = 2, v x -0.3 twice = v x 0.09 (the original direction).
const guard_keeps_hit := true
func on_guarded_second() -> void:
	if not dead:
		_bounce(true)
