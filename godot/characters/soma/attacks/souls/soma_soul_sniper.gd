# Soma's Amalaric Sniper soul: one archer of the summon class 0x82577348 variant 3 (dispatcher 0x82488ae8 case 9; docs/SOULS.md).
# CONFIRMED (code, 2026-10-23): count = 1 / 2 / 3 archers for type (level - 1) < 4 / 4..7 / 8 (0x82577520, +0x179); archer class vtable
# 0x821f2a40, sprite data/opd/skill/ub/p_ub00.opd (anim 0 = archer frames 1..12, frame 0 = arrow). Archer i = 1..n, k = i - 1, s = facing sign:
#  state 0 (0x82579240): hidden at x = cast.x + s*(-56 - 15k), y = cast.y - 50 - 20i; waits until t >= 0.1 * i;
#  state 1 (0x825793f0): per frame inv *= 1.12 (from 8), p += 1/inv_old; y = cast.y - 50 - (20k - 75) * p; scale (p, 1 + 0.5(1 - p)), alpha p;
#  state 2: anim plays; tick > 39 SE 0x5a once, tick > 80 arrow once (0x82578e58), tick >= 104 -> state 3;
#  state 3: alpha -= 5 per frame from 255, then removed. The archer has no attack box (p_ub00 frames 1..12 have none).
# Arrow: class 0x82497a20 (the enemy Sniper's arrow), pos = archer + (30s, -32), dir (s, 0) -> 600 px/s (fly state, first frame still),
# player-owner sprite p_ub00 frame 0, box 10x10 centred 15 px ahead (0x824988c8); damage 0x82533878(0, 9, Soma, type) = soul damage;
# on its first hit (vt+0x80 -> +0x84 -> vt+0x90 0x82498c50) it is knocked away harmless: v = (-sign(vx)*120, -160), vy -> 300 at 588/s^2,
# fades and is removed after 0.6 s (0x821c5144). Gaps: sprite scale/alpha drawn as modulate (INFERRED), arrow sprite heading INFERRED.
class_name SomaSoulSniper extends Node2D
const SPR_DIR := "res://assets/fx/skill/ub/ub00"
const STAGGER := 0.1          # 0x821037d8
const INV0 := 8.0             # 0x821c0328
const INV_K := 1.12           # 0x821dd6bc
const TICK_SE := 39           # 0x27
const TICK_FIRE := 80         # 0x50
const TICK_END := 104         # 0x68

static func count_for(type: int) -> int:   # +0x179
	if type < 4:
		return 1
	return 2 if type < 8 else 3

var idx := 1
var s := 1.0
var cast := Vector2.ZERO
var level := 1
var power := 0.0
var state := 0
var wait := 0.0
var inv := INV0
var prog := 0.0
var tick := 0.0
var fired := false
var se_done := false
var fade := 0.0
var dead := false
var on_shot: Callable = Callable()
var frames: Array = []        # anim 0 steps {frame, dur}
var spr: Sprite2D = null
var last_arrow: Node2D = null

func setup_soul(p_level: int, p_facing: int, dmg: float) -> void:
	level = p_level
	s = -1.0 if p_facing < 0 else 1.0
	power = dmg

func place(i: int, origin: Vector2) -> void:
	idx = i
	cast = origin
	var k := maxi(i - 1, 0)
	position = Vector2(cast.x + s * (-56.0 - 15.0 * k), cast.y - 50.0 - 20.0 * i)

func _ready() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
	if data != null:
		frames = data.anims[0].steps
	spr = ShotSprite.make(SPR_DIR, 1)
	ShotSprite.place(spr, SPR_DIR, 1, s < 0)   # the archer stands on his point (art -64 .. 0)
	spr.visible = false
	add_child(spr)
	z_index = DrawOrder.FRONT   # layer 5 (0x82578d78)

func _frame_at(t: float) -> int:
	var acc := 0.0
	for st in frames:
		acc += float(st.dur)
		if t < acc:
			return int(st.frame)
	return int(frames[-1].frame) if not frames.is_empty() else 1

func step(dt: float) -> void:
	if dead:
		return
	match state:
		0:
			wait += dt
			if wait >= STAGGER * idx:
				state = 1
		1:
			var old := inv
			inv *= INV_K
			prog = minf(prog + 1.0 / old, 1.0)
			position.y = cast.y - 50.0 - (20.0 * maxi(idx - 1, 0) - 75.0) * prog
			if spr:
				spr.visible = true
				spr.scale = Vector2(prog, 1.0 + 0.5 * (1.0 - prog))
				spr.modulate.a = prog
			if prog >= 1.0:
				state = 2
		2:
			tick += dt * OpdLoader.TICK_RATE
			# 82579010 compares the integer tick from the part getter.
			if floori(tick) > TICK_SE and not se_done:
				se_done = true
				Player.attack_se(self, 0x5a, position)   # SE_EN_AMALA_BOW
			if floori(tick) > TICK_FIRE and not fired:
				fired = true
				_fire()
			if spr and not frames.is_empty():
				_set_frame(_frame_at(tick))
			if tick >= TICK_END:
				state = 3
		3:
			fade += 5.0
			if spr:
				spr.modulate.a = maxf(0.0, (255.0 - fade) / 255.0)
			if fade >= 255.0:
				dead = true
				queue_free()

func _set_frame(f: int) -> void:
	ShotSprite.place(spr, SPR_DIR, f, s < 0)

func _fire() -> void:
	var a := Arrow.new()
	a.position = position + Vector2(30.0 * s, -32.0)
	a.dir = Vector2(s, 0)
	a.power = power
	last_arrow = a
	if on_shot.is_valid():
		on_shot.call(a)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func hit_rects() -> Array:
	return []

func remove() -> void:
	pass

# Soul arrow (0x82497a20 with a player owner).
class Arrow extends Node2D:
	const SPEED := 600.0
	const LIFETIME := 10.0
	const KNOCK_LIFE := 0.6
	var dir := Vector2.RIGHT
	var vel := Vector2.ZERO
	var power := 0.0
	var harmful := true
	var dead := false
	var age := 0.0
	var knocked := false
	var knock_t := 0.0
	var first := true
	var stage_hit: StageHit = null   # PC-O4: set by CharacterSpells._add_shot
	var launch_room := -1            # PC-O4: the room under the spawn point on the first update
	var spr: Sprite2D = null
	var dtrail: SoulTrail = null   # SO-G9b: frame 0 trail, colour 0x0000ff80, (0.5, 1.0, 0.1), moved in flight, deleted at the first hit, freed with the arrow
	func _ready() -> void:
		spr = ShotSprite.make(SomaSoulSniper.SPR_DIR, 0)
		ShotSprite.place(spr, SomaSoulSniper.SPR_DIR, 0, dir.x < 0)   # the art lies behind the point (-35 .. 5)
		add_child(spr)
		z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000 (0x82497d68)
		dtrail = SoulTrail.make(self, spr, 0.5, 1.0, 0.1, Color8(0, 0, 255, 0x80))
	func step(dt: float) -> void:
		if dead:
			return
		age += dt
		if launch_room < 0 and stage_hit != null:
			launch_room = stage_hit.room_px(position)
		if knocked:
			knock_t += dt
			if vel.y < 300.0:
				vel.y += 588.0 * dt
			position += vel * dt
			if spr:
				spr.rotation -= (1.0 if vel.x < 0.0 else -1.0) * 15.708 * dt   # 0x82497f68 state 4, as the enemy arrow
				spr.modulate.a = maxf(0.0, 1.0 - knock_t / KNOCK_LIFE)
			if knock_t > KNOCK_LIFE:
				dead = true
				queue_free()
			return
		if first:
			first = false   # base shot +0x44 starts zero: no move on the first fly frame
		else:
			position += dir * SPEED * dt
			if _tile_knock():
				return
		if dtrail != null:
			dtrail.move(spr)
			dtrail.tick(dt)
		if age > LIFETIME:
			dead = true
			queue_free()
	## PC-O4 (amalaric-sniper.md "Tile contact"): tile byte 2 or 3 at the arrow + the forward room trace -> knocked away (on_hit(null)).
	func _tile_knock() -> bool:
		if stage_hit == null:
			return false
		var t := stage_hit.tile_px(int(floor(position.x)), int(floor(position.y)))
		if (t == 2 or t == 3) and ShotTilePrecheck.passes(stage_hit, position, dir * SPEED, launch_room):
			ShotTileHit.once(self, position)
			on_hit(null)
			return true
		return false
	func _physics_process(dt: float) -> void:
		step(minf(dt, Player.DT_MAX))
	func hit_rects() -> Array:
		if not harmful or dead:
			return []
		return [Rect2(position + dir * 15.0 - Vector2(5, 5), Vector2(10, 10))]
	func on_hit(_e) -> void:   # vt+0x90: knocked away, harmless
		harmful = false
		knocked = true
		vel = Vector2(120.0 if dir.x < 0 else -120.0, -160.0)
		if dtrail != null:
			dtrail.free()   # 0x822329c8: deleted at once
			dtrail = null
	func remove() -> void:
		pass
