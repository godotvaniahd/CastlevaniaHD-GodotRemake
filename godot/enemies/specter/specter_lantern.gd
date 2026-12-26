# Specter lantern ("spec00" child object, ctor 0x824f4460, vtable 0x821ed200, 0x1a4 bytes; base weapon object 0x82534a18 with row 0x1a,
# which is also case 0x1a of the weapon factory 0x82488ae8; docs/enemies/spec00.md "Shots"). Slots: +0x60 0x824f4680 (first update),
# +0x14 0x824f4a00 (pre-update), +0x68 0x824f4b28 (update, run by the base mover 0x824823a0 after pos += v dt), +0x6c / +0x90 0x824f4f10
# (break: a solid tile at the object point, 0x82482ac0), +0x5c 0x8249c260 (+0x16d = released; called only by the owner's death entry
# through 0x82487e28), +0x58 0x8249c270 (+0x16c -> removed next update; the owner's destructor 0x82487e90).
# With an enemy owner (owner +8 bit 2 set by the enemy ctor 0x8223fbb0, bit 1 = player clear) the first update makes it HELD: mode 0,
# +0x184 = 1, draw offset (0, 9) (part vt+0xa0), no spin flag, and +0xc0 = 0: its frame boxes are never registered (vt+0x78 runs only
# with +0xc0), so it neither hurts nor can be hit (rule 9: NOT breakable by attacks; it breaks only on the floor after its release).
# Sprite: p_spec00.opd frame 6 (the lantern, 12 x 18; sprite vt+0x2c(.., 6) from 0x82483918 in slot +0x08 0x824f4638).
# Held: pos = the owner anchor + (0, 9), colour alpha = the owner's pulse (+0x188), swing angle += pi/2 dt, rotation = pi/2 x sin x 0.5.
# Released (mode 1): falls straight (vx 0), vy += 588 dt below 300; the first solid tile breaks it: SE 0xb0 SE_EN_SPECTOR_LAMP, 5..7
# shards (0x824f5300) and one fire (0x824f4fd0), then it is removed. Every update a glow point is added to its glow trail (0x824f5830)
# once the 0.02 s timer is exceeded.
class_name SpecterLantern extends Node2D

const FRAME := 6                          # p_spec00 frame 6 (vt+0x2c param)
const DRAW_OFF := Vector2(0, 9)           # part vt+0xa0(0, 9) and +9 on y each held update (0x821bd820)
const SWING_RATE := PI / 2.0              # 0x82900164
const SWING_K := 0.5                      # 0x82103838: rotation = pi/2 x sin(angle) x 0.5
const GRAVITY := 588.0114135742188        # -0x821df910
const VY_CAP := 300.0                     # 0x821d9470
const GLOW_STEP := 0.02                   # 0x821c2cb4
const GLOW_ARM := 9.0                     # 0x821bd820: glow point x = pos.x - 9 cos(pi/2 + rotation)
const SE_BREAK := 0xb0                    # SE_EN_SPECTOR_LAMP (0x82599310(0xb0, pos))
const SE_FIRE := 0xab                     # SE_EN_FIRE_OUT (fire init 0x824f51d8)
const FALL_GUARD := 10.0                  # Godot only: a released lantern that never meets a solid tile is removed after 10 s (INFERRED)

var anchor := Vector2.ZERO                # +0x18c / +0x190 (written by the owner while it lives)
var alpha_byte := 0                       # +0x188
var held := true                          # +0x184
var mode := 0                             # +0x194: 0 held, 1 released / falling, 2 broken
var released := false                     # +0x16d
var vel := Vector2.ZERO                   # +0x44 / +0x48
var swing := 0.0                          # +0x17c
var face_left := false                    # +0x178
var glow_t := 0.0                         # +0x19c
var burst_pending := false                # +0x1a1
var dead := false                         # +0x17
var fall_t := 0.0
var is_solid: Callable = Callable()
var hit: StageHit = null                  # the stage: tile contact by the shot mover's own rule (one-way floors count), else is_solid (tests)
var sf: SpriteFrames
var mat: Material
var spr := Sprite2D.new()
var glow: SpecterGlow = null              # +0x198 handle
# Thrown branch (player owner, first update 0x824f4680; Soma's Specter soul, SO-E2, docs/attacks/soul/specter.md): cast point + (16 s, -12), v (120 s, -100), mode 1, spin pi rad/s,
# no box (it hurts nothing); on a tile: SE 0xb0, shards and a fire WITH hit boxes; 10 s without a tile -> gone, no fire.
const SOUL_OFFSET := Vector2(16.0, -12.0)   # y 0x821f8a00
const SOUL_V := Vector2(120.0, -100.0)
const SOUL_SPIN := PI
const SOUL_DIR := "res://assets/enemies/spec00"
var thrown := false
var power := 0.0                          # the fire's power (soul damage)
var draw_off := DRAW_OFF
var on_fire: Callable = Callable()        # soul host: registers the fire as a player shot

static func make_soul(facing: int, dmg: float, cast_point: Vector2) -> SpecterLantern:
	var sfr := OpdLoader.load_object(SOUL_DIR)
	var s := make(cast_point, facing < 0, sfr, OpdLoader.make_material(SOUL_DIR))
	var d := -1.0 if facing < 0 else 1.0
	s.thrown = true
	s.held = false
	s.draw_off = Vector2.ZERO
	s._set_frame()
	s.position = cast_point + Vector2(SOUL_OFFSET.x * d, SOUL_OFFSET.y)
	s.vel = Vector2(SOUL_V.x * d, SOUL_V.y)
	s.mode = 1
	s.power = dmg
	return s

func hit_rects() -> Array:                 # +0xc0 = 0 for every owner: the flying lantern has no box
	return []

# `at` = the owner's Init point (+0xf3b8); `left` = the owner faces left (+0x178).
static func make(at: Vector2, left: bool, frames: SpriteFrames, material: Material) -> SpecterLantern:
	var s := SpecterLantern.new()
	s.face_left = left
	s.position = at
	s.anchor = at
	s.z_index = DrawOrder.FRONT + 1   # layer 5 (0x82485f88(this, 5)), depth +131.07 over the owner's body: drawn on top of it
	s._attach_look(frames, material)
	# first update 0x824f4680 (enemy owner): held, mode 0, pos.y += 9, no spin; the glow trail
	s.position.y += DRAW_OFF.y
	return s

func _attach_look(frames: SpriteFrames, mt: Material) -> void:   # the sprite and the glow trail (z_index set before)
	sf = frames
	mat = mt
	spr.material = mt
	spr.centered = false
	add_child(spr)
	_set_frame()
	glow = SpecterGlow.new()
	glow.z_index = z_index

## What a replayed copy of the thrown lantern builds (net/replay_shots.gd: frames, material and the glow trail do not cross the net; z_index, draw offset and the
## flight state do).
func build_replay_look() -> void:
	_attach_look(OpdLoader.load_object(SOUL_DIR), OpdLoader.make_material(SOUL_DIR))

func _set_frame() -> void:
	if sf == null:
		return
	var path: String = sf.get_meta("dir", "res://assets/enemies/spec00") + "/frames/%03d.png" % FRAME
	if not ResourceLoader.exists(path):
		path = "res://assets/enemies/spec00/frames/%03d.png" % FRAME
	spr.texture = load(path) as Texture2D
	var f = sf.get_meta("frames")[FRAME] if sf.has_meta("frames") else {}
	# draw 0x823d5008: x = +0x74 - pivot x + part x, y = part y - pivot y + 0x76 (frame 6: (6 - 12 + 0, 2 - 11 + 9) = (-6, 0))
	var ox := float(f.get("ox", 6)) - float(f.get("px", 12)) + draw_off.x
	var oy := float(f.get("oy", 2)) - float(f.get("py", 11)) + draw_off.y
	spr.position = Vector2(ox, oy)

func _ready() -> void:
	if glow != null and glow.get_parent() == null and get_parent() != null:
		get_parent().add_child.call_deferred(glow)

func release() -> void:   # vt+0x5c 0x8249c260
	released = true

func remove_now() -> void:   # vt+0x58 0x8249c270: +0x16c -> dead on the next update; the destructor 0x824f45b0 finishes the glow
	_die()

func _die() -> void:
	if dead:
		return
	dead = true
	visible = false
	if glow != null and is_instance_valid(glow):
		glow.finish()
	queue_free()

func _exit_tree() -> void:
	if glow != null and is_instance_valid(glow):
		glow.finish()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	# pre-update 0x824f4a00
	if burst_pending:
		burst_pending = false
		_burst()
	if held and mode == 0:
		position = anchor
		modulate.a = float(alpha_byte) / 255.0
	# mover 0x824823a0: pos += v dt, then the update
	position += vel * dt
	match mode:
		0:
			swing += SWING_RATE * dt
			rotation = -SWING_RATE * sin(swing) * SWING_K   # the angle is counter-clockwise: the glow point stays under the lantern
			if released:
				mode = 1
		1:
			if thrown:
				rotation -= SOUL_SPIN * (-1.0 if face_left else 1.0) * dt   # 0x824f4b28: angle += pi dt, -= when thrown left; counter-clockwise
			if vel.y < VY_CAP:
				vel.y += GRAVITY * dt
			fall_t += dt
			if fall_t > FALL_GUARD:
				_die()
				return
		2:
			_die()
			return
	if held and mode == 0:
		position.y += DRAW_OFF.y
	glow_t += dt
	if glow_t > GLOW_STEP:
		glow_t = 0.0
		if glow != null and is_instance_valid(glow):
			var rot := SWING_RATE * sin(swing) * SWING_K
			glow.add_point(Vector2(position.x - GLOW_ARM * cos(SWING_RATE + rot), position.y))
	# terrain probe at the object point -> vt+0x6c 0x824f4f10 (not while held in mode 0)
	if (not held or mode != 0) and _touches_tile():
		_break()

func _touches_tile() -> bool:   # 0x82482ac0
	if hit != null:
		return hit.shot_contact(int(position.x), int(position.y))
	return is_solid.is_valid() and is_solid.call(position)

func _break() -> void:   # 0x824f4f10
	if mode == 2:
		return
	mode = 2
	vel = Vector2.ZERO
	visible = false
	burst_pending = true

# 0x824f4e00: SE 0xb0 at the point, rand[3, 6) + 2 shards, one fire object (owner = the Specter: an enemy, so the fire has no boxes).
func _burst() -> void:
	var par := get_parent()
	if par == null:
		return
	SePlayer.enemy_play(self, SE_BREAK, position)
	var n := (randi() % 3 + 3) + 2
	for i in n:
		par.add_child(SpecterShard.make(position))
	if sf != null:
		var fire := SpecterFire.make(position, sf, mat)
		if thrown:
			fire.power = power
			fire.armed = true
		if thrown and on_fire.is_valid():
			on_fire.call(fire)   # the host adds it (and tags the soul row's flags)
		else:
			par.add_child(fire)
