# Disc Armor disc ("disk00" child object, ctor 0x824ae210, vtable 0x821eaef8, 0x1ec bytes; base weapon-object ctor 0x82534a18, category 0 = enemy attack
# row 0x1d, damage = owner ATK 0x82533878; docs/enemies/disk00.md "Shots", CONFIRMED from the decompile unless tagged). Sprite = p_disk00 frame 23 (48 x 48,
# box (-19, -20, 40, 40) = hurt + contact), spinning; a thin line (the exe's 4-vertex strip 0x824b05e0, white) joins it to the throw anchor.
# Made by the armor at the hand: position P = (x +-15, y - 32), anchor A = (x +-17, y - 54), outbound goal X = (P.x +-110, P.y - 40) (+- = +1 right, -1 when the
# armor faces left). Base update 0x824823a0 per frame: pos += vel x dt; the state update vt+0x68 0x824ae808; then the terrain test (re-read 2026-11-15):
# P = pos + (+0x34, +0x38), t = tile(P); t == 0: contact only when the floor probe 0x823c2d80 or the right-edge probe 0x823c2720 at P (range 0) is non-zero
# (= a room box / mover there); t != 0: no contact on a water tile (0x823c2340) without bits 3; the contact check 0x82482ac0 (+0x15e = 0: no sweep) passes
# it on only when t has slope bits (0xc0) or no half-cell bits (0x30) (+0x160 = 0); then vt+0x6c 0x824af628 ignores tile types 1 (one-way) and 8.
# Tick vt+0x14 0x824ae7a8: life += dt, > 20 s removed; the owner's release (+0x16d via vt+0x5c 0x8249c260, called by the armour's 0x82487e28 at its death
# entry, the catch, while stoned and in its destructor) sends mode 0 / 1 to mode 3 and deletes a mode 2 disc.
# Mode 0 (the throw, 0x824aed88): sub 0 fly to X at 400 px/s (spin 6 pi) until |pos.x - X.x| <= 48 -> sub 1 ease out (phase += 2 pi dt, vel = v0 cos(phase), spin
# += pi/2 dt) to phase pi/2 -> sub 2 drops straight down (vel (0, 200), +588 px/s^2); contact flag + vy > 0: floor probe (x, y + 16) lifts it, vy x -0.7,
# bounce n; n == 3 -> sub 4, else sub 3: sits frand(0, 0.5) + 1 s (grind SE 0xc6 every 0.15 s, spark emitter) and hops with the bounce speed; sub 4 sits
# the same, then sub 5 flies to the anchor (400 px/s, vx x (1 + dt) per update) until |pos.x - A.x| <= 8 -> mode 2 (at the anchor, `returned` +0x194 = 1).
# Whirr SE 0xc7 every 0.2 s outside subs 3 / 4. Mode 3 (knocked: 0x824b0028 / 0x824af748): vel = unit(+-1, -0.5) x min-rule speed, gravity 588, bounces
# (vy x -0.5, vx x 0.7, walls vx x -0.7), settles after 3 contacts or |vy| < 5, vx x -0.7 per update to < 5, then fades 1 s and stays invisible until the
# 20 s life ends.
# Rule 9: NOT breakable (CONFIRMED 2026-11-15): its region message slot vt+0x28 0x82484788 -> vt+0x2c 0x82534b38 / vt+0x30 0x82534be0 -> vt+0x90 / vt+0x94
# are the empty stub 0x825f4170, it has no HP slot; +0x16d is only the owner's release. Its box is registered (hurts the player) while +0xc0 is set, so a
# knocked disc hurts until it settles. Chain 0x824b05e0: a quad (prim 0xd) from the anchor to the disc, local corners (0, +-0.3) and (length, +-0.3)
# turned by atan2(disc - anchor) (+0x1d8, +0x1dc = length), white opaque vertices, normal alpha, shader dchd_notex: a 0.6 px white band.
# Mode 3 roll spin (listing 0x824af814..0x824af930): vx x dt x 2 pi / 125.664 x 59.94 / 1. INFERRED: room boxes in the t == 0 terrain branch = StageHit.mover_solid.
class_name DiscArmorDisc extends Node2D

const TEX := "res://assets/enemies/disk00/frames/023.png"
const BOX := Rect2(-19, -20, 40, 40)
const SPR_OFFSET := Vector2(-25, -24)
const START_X := 15.0                  # 0x821c4528
const START_Y := 32.0                  # 0x821f8ec0
const ANCHOR_X := 17.0                 # 0x821bd490
const ANCHOR_Y := 54.0                 # 0x821f9720
const OUT_X := 110.0                   # 0x821f2ad0
const OUT_UP := 40.0                   # 0x821d8f34
const SPEED_OUT := 400.0               # 0x821f8ea0
const SPIN_START := 18.84955596923828  # 6 pi (0x828ff4a4)
const SPIN_ACCEL := 1.5707963705062866 # 0x8292a428 = pi / 2 (static init 0x82833168)
const ARRIVE := 48.0                   # 0x821f89e0
const PHASE_RATE := 6.2831854820251465 # 0x821df6c0
const PHASE_END := 1.5707963705062866  # 0x828ff474
const DROP_VY := 200.0                 # 0x821d7aa4
const GRAVITY := 588.0114135742188     # 0x821df910
const BOUNCE_K := -0.7                 # 0x821f8bf0
const HOP_BOUNCES := 3
const HOLD_BASE := 1.0
const HOLD_VAR := 0.5
const GRIND_PERIOD := 0.15             # 0x821c448c
const WHIR_PERIOD := 0.2               # 0x82103d38
const CATCH_X := 8.0                   # 0x821f8980
const LIFE := 20.0                     # 0x820f8cdc
const FLOOR_PROBE := 16.0              # 0x821bdd38
const SE_WHIR := 199
const SE_GRIND := 198
const SE_KNOCK := 0xa3
const KNOCK_DIR_Y := -0.5              # 0x821d89e8
const KNOCK_CAP := 400.0               # 0x821eb7e0
const KNOCK_MUL := 2.0                 # 0x821d8f38
const KNOCK_G := 588.0114135742188
const KNOCK_BOUNCE_Y := -0.5           # 0x821f8a20
const KNOCK_BOUNCE_X := 0.7            # 0x821f8be0
const KNOCK_WALL := -0.7               # 0x821f8bf0 lane 0
const KNOCK_SLOPE_X := -0.7
const KNOCK_SLOPE_Y := 1.3             # 0x821f8b10
const KNOCK_SETTLE_VY := 5.0           # 0x821d8700
const KNOCK_REST := -0.7               # 0x821dfb50
const KNOCK_ROLL_R := 20.0             # 0x821f8e20 = 2 pi x 20 (125.664)
const TARGET_RATE := 59.94             # 0x8291cc3c (boot 0x822212e4) / table 0x821f4974[0x8291cc40 = 5] = 1: roll spin = vx / 20 x dt x 59.94
const FADE_TIME := 1.0
const ROLL_OFF := 16.0
const CHAIN_HALF := 0.3                # 0x821c1240 / 0x821d5934: chain quad half width

var atk := 0.0
var flags := 0x40000009
var harmful := true                    # +0xc0
var dead := false                      # +0x17 (removed)
var gone := false
var hit_flag := false                  # +0x16d
var returned := false                  # +0x194
var face_left := false                 # +0x180
var mode := 0                          # +0x1e0
var sub := 0                           # +0x1e4
var vel := Vector2.ZERO                # +0x44
var v0 := Vector2.ZERO                 # +0x18c
var angle := 0.0                       # +0x1ac
var spin := SPIN_START                 # +0x1b0
var phase := 0.0                       # +0x188
var anchor := Vector2.ZERO             # +0x1c4
var goal := Vector2.ZERO               # +0x1cc
var probe := Vector2.ZERO              # +0x34 / +0x38
var contact := false                   # +0x1b8
var bounces := 0                       # +0x198
var saved_vy := 0.0                    # +0x1b4
var t_whir := WHIR_PERIOD              # +0x170
var t_grind := GRIND_PERIOD            # +0x174
var t_hold := 0.0                      # +0x178
var life := 0.0                        # +0x17c
var alpha := 1.0
var sparks_left := 0
var spark_t := 0.0
var hit: StageHit = null
var is_solid: Callable = Callable()
var on_se: Callable = Callable()       # on_se(id, pos)
var rng := RandomNumberGenerator.new()
var sprite := Sprite2D.new()
var holder := Node2D.new()

# `at` = the armor's object point; `left` = the armor faces left (the sprite flip is 0).
static func make(at: Vector2, left: bool, p_atk: float, tex_dir: String, mat: Material) -> DiscArmorDisc:
	var d := DiscArmorDisc.new()
	var s := -1.0 if left else 1.0
	d.face_left = left
	d.atk = p_atk
	d.position = at + Vector2(s * START_X, -START_Y)
	d.anchor = at + Vector2(s * ANCHOR_X, -ANCHOR_Y)
	d.goal = Vector2(d.position.x + s * OUT_X, d.position.y - OUT_UP)
	d.z_index = DrawOrder.SHOT   # base ctor 0x82481d60: depth 24934 for an enemy shot, in front of the players
	d.rng.randomize()
	var tex := load(tex_dir + "/frames/023.png") as Texture2D
	d.sprite.texture = tex
	d.sprite.material = mat
	d.sprite.centered = false
	d.sprite.offset = SPR_OFFSET
	d.holder.add_child(d.sprite)
	d.holder.scale.x = 1.0 if left else -1.0   # flip 2 (mirrored) unless it was thrown left
	d.add_child(d.holder)
	d._enter_mode(0)
	return d

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.enemy_play(self, id, position)

# ---- terrain probes (0x823c31d8, 0x823c2d80, 0x823c29c8, 0x823c2720, 0x823c2468)
func _tile(x: int, y: int) -> int:
	if hit != null:
		return hit.tile_px(x, y)
	return 3 if is_solid.is_valid() and is_solid.call(Vector2(x, y)) else 0

func _floor_ofs(x: int, y: int) -> int:
	if hit != null:
		return hit.floor_ofs(x, y, false, true)
	var n := 0
	while is_solid.is_valid() and is_solid.call(Vector2(x, y - n)) and n < 16:
		n += 1
	return -n

func _ceil_ofs(x: int, y: int) -> int:
	if hit != null:
		return hit.ceil_ofs(x, y, true)
	var n := 0
	while is_solid.is_valid() and is_solid.call(Vector2(x, y + n)) and n < 16:
		n += 1
	return n

func _edge_l(x: int, y: int) -> int:
	if hit != null:
		return hit.edge_l(x, y, true)
	return 16 - (x & 15) if is_solid.is_valid() and is_solid.call(Vector2(x, y)) else 0

func _edge_r(x: int, y: int) -> int:
	if hit != null:
		return hit.edge_r(x, y, true)
	return -1 - (x & 15) if is_solid.is_valid() and is_solid.call(Vector2(x, y)) else 0

# ---- 0x824b0028 mode set
func _enter_mode(m: int) -> void:
	mode = m
	sparks_left = 0
	contact = false
	probe = Vector2.ZERO
	match m:
		0:
			sub = 0
			var d := goal - position
			var u := d.normalized() if d.length() > 0.0 else Vector2.ZERO
			phase = 0.0
			spin = SPIN_START
			vel = u * SPEED_OUT
			v0 = vel
			probe.y = FLOOR_PROBE
		2:
			position = anchor
			returned = true
			vel = Vector2.ZERO
		3:
			bounces = 0
			sub = 9
			spin = -SPIN_START
			probe.x = (1.0 if vel.x > 0.0 else -1.0) * FLOOR_PROBE
			probe.y = (1.0 if vel.y > 0.0 else -1.0) * FLOOR_PROBE
			var len := vel.length()
			var u := Vector2(-1.0 if face_left else 1.0, KNOCK_DIR_Y).normalized()
			var m2 := len
			if len * KNOCK_MUL > KNOCK_CAP:
				m2 = KNOCK_CAP
			vel = u * m2

# The owner's release 0x82487e28 -> vt+0x5c 0x8249c260: +0x16d = 1; the next tick turns mode 0 / 1 into mode 3 and removes a mode 2 disc.
func release() -> void:
	if not dead:
		hit_flag = true

# Box registered (0x824823a0 tail) while +0xac != -1 and +0xc0: hurts the player; no hurt_rect / take_player_hit (not breakable, rule 9).
func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

func free_now() -> void:   # the owner's 0x82487e28 / its destructor
	dead = true
	gone = true
	harmful = false
	visible = false
	queue_free()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_tick(dt)
	if dead:
		return
	position += vel * dt   # base update 0x824823a0: the move comes first
	_update(dt)
	_terrain()
	_emit_sparks(dt)
	holder.rotation = -angle * (-1.0 if face_left else 1.0)   # 0x824ae808: angle x (left ? -1 : 1), counter-clockwise
	modulate.a = alpha
	queue_redraw()

# vt+0x14 0x824ae7a8
func _tick(dt: float) -> void:
	life += dt
	if life > LIFE:
		free_now()
		return
	if not hit_flag:
		return
	if mode == 2:
		free_now()
	elif mode < 3:
		_enter_mode(3)

# vt+0x68 0x824ae808
func _update(dt: float) -> void:
	angle += spin * dt
	match mode:
		0: _mode0(dt)
		3: _mode3(dt)
		4: free_now()

func _mode0(dt: float) -> void:
	if sub != 3 and sub != 4:
		t_whir -= dt
		if t_whir < 0.0:
			_se(SE_WHIR)
			t_whir = WHIR_PERIOD
	match sub:
		0:
			if absf(position.x - goal.x) <= ARRIVE:
				sub = 1
		1:
			phase += dt * PHASE_RATE
			spin += dt * SPIN_ACCEL
			if phase <= PHASE_END:
				vel = v0 * cos(phase)
			else:
				phase = PHASE_END
				sub = 2
				vel = Vector2(0.0, DROP_VY)
		2:
			vel.y += GRAVITY * dt
			if not contact or vel.y <= 0.0:
				contact = false
			else:
				position.y += float(_floor_ofs(int(position.x), int(position.y + FLOOR_PROBE)))
				vel.y *= BOUNCE_K
				bounces += 1
				if bounces == HOP_BOUNCES:
					sub = 4
				else:
					saved_vy = vel.y   # +0x1b4: the hop speed, restored when the sit ends
					sub = 3
				vel = Vector2.ZERO     # +0x44 / +0x48 = (0, 0) after the bounce speed was stored
				t_hold = rng.randf_range(0.0, 0.5) + HOLD_BASE
				_start_sparks()
				contact = false
				t_grind = GRIND_PERIOD
		3:
			_grind(dt)
			spin += dt * SPIN_ACCEL
			if t_hold < 0.0:
				sub = 2
				vel.y = saved_vy
				sparks_left = 0
				position += vel * dt
		4:
			_grind(dt)
			spin += dt * SPIN_ACCEL
			if t_hold < 0.0:
				sub = 5
				var d := anchor - position
				var u := d.normalized() if d.length() > 0.0 else Vector2.ZERO
				vel = u * SPEED_OUT
				sparks_left = 0
		5:
			vel.x *= dt + 1.0
			if anchor.x - CATCH_X <= position.x and position.x <= anchor.x + CATCH_X:
				_enter_mode(2)

func _grind(dt: float) -> void:
	t_grind -= dt
	if t_grind < 0.0:
		_se(SE_GRIND)
		t_grind = GRIND_PERIOD
	t_hold -= dt

func _mode3(dt: float) -> void:
	match sub:
		9:
			vel.y += KNOCK_G * dt
			probe.x = (1.0 if vel.x > 0.0 else -1.0) * FLOOR_PROBE
			probe.y = FLOOR_PROBE if vel.y > 0.0 else -FLOOR_PROBE
			if contact:
				if vel.y <= 0.0:
					var o := _ceil_ofs(int(position.x), int(position.y + probe.y))
					if o > 0:
						position.y += float(o)
				else:
					var o := _floor_ofs(int(position.x), int(position.y + probe.y))
					if o < 0:
						position.y += float(o)
				vel.y *= KNOCK_BOUNCE_Y
				vel.x *= KNOCK_BOUNCE_X
			if vel.x <= 0.0:
				if _edge_l(int(position.x + probe.x), int(position.y)) > 0:
					vel.x *= KNOCK_WALL
			else:
				if _edge_r(int(position.x + probe.x), int(position.y)) < 0:
					vel.x *= KNOCK_WALL
			if contact:
				bounces += 1
				if bounces == 3 or absf(vel.y) < KNOCK_SETTLE_VY:
					vel.y = 0.0
					sub = 10
			contact = false
			spin = vel.x / KNOCK_ROLL_R * dt * TARGET_RATE
		10:
			if vel.x <= 0.0 and vel.x >= -0.5:
				vel.x -= vel.x * dt
			else:
				vel.x *= KNOCK_REST
			if absf(vel.x) < KNOCK_SETTLE_VY:
				spin = 0.0
				t_hold = FADE_TIME
				sub = 11
				harmful = false   # +0xc0 = 0
				vel = Vector2.ZERO
			else:
				spin = vel.x / KNOCK_ROLL_R * dt * TARGET_RATE
		11:
			t_hold -= dt
			alpha = clampf(t_hold, 0.0, 1.0)
			if t_hold < 0.0:
				alpha = 0.0
				sub = 12
				visible = false

# Base update terrain test 0x824823a0 (+0xb4 = 0) -> contact check 0x82482ac0 -> vt+0x6c 0x824af628.
func _terrain() -> void:
	var px := int(position.x + probe.x)
	var py := int(position.y + probe.y)
	var t := _tile(px, py) & 0xff
	if t == 0:
		if _floor_ofs(px, py) == 0 and _edge_r(px, py) == 0 and not (hit != null and hit.mover_solid(px, py)):
			return
	elif hit != null and hit.is_water(px, py) and (t & 3) == 0:
		return
	if (t & 0xc0) == 0 and (t & 0x30) != 0:   # 0x82482ac0: half-cell bits without slope bits pass (+0x160 = 0)
		return
	_tile_contact(t)

func _tile_contact(t: int) -> void:   # vt+0x6c 0x824af628
	if t == 8 or t == 1:
		return
	if mode == 0:
		contact = true
	elif mode == 3:
		if (t & 0xc0) != 0:
			vel.x *= KNOCK_SLOPE_X
			vel.y *= KNOCK_SLOPE_Y
		contact = true
		if sub == 9:
			_se(SE_KNOCK)

func _start_sparks() -> void:
	sparks_left = DiscArmorSpark.COUNT
	spark_t = DiscArmorSpark.STEP   # the ribbon timer starts at its interval: the first emission is at once

func _emit_sparks(dt: float) -> void:
	if sparks_left <= 0:
		return
	spark_t += dt
	var par := get_parent()
	while spark_t >= DiscArmorSpark.STEP and sparks_left > 0:
		spark_t -= DiscArmorSpark.STEP
		sparks_left -= 1
		DiscArmorSpark.spawn(par, position + Vector2(0.0, FLOOR_PROBE), Vector2(-1.0 if face_left else 1.0, -0.5), rng)

func _draw() -> void:   # chain 0x824b05e0 (mode < 3): quad anchor -> disc, 0.6 px wide, white
	if mode < 3 and not dead:
		var a := anchor - position
		var d := -a
		if d.length() <= 0.0:
			return
		var n := d.normalized().orthogonal() * CHAIN_HALF
		draw_colored_polygon(PackedVector2Array([a - n, a + n, n, -n]), Color.WHITE)
