# Soma's Puppet Master soul: a thrown puppet that swaps places with the owner (soulset record index 4; dispatcher 0x82488ae8 case 4 -> ctor
# 0x825354c8, vtable 0x821ef850, sprite p_ub03; docs/attacks/soul/puppet-master.md "Read from the exe", fix list PM-1..5).
# States (+0x1b4, update 0x82535ae0): 0 flight, 1 landed (room check, ask the owner), 2 wait for the owner (0.25 s), 3 swap (0.5 s, streak
# between the two points), 4 fall from the owner's old spot, 5 vanish (anim 1), 6 wait for the anim end, 7 removed.
# ATK 0 (soulset row o22 = 0) and no attack box has been read: hit_rects() is empty (rule 9: not breakable, no HP, no hurt box).
# INFERRED (named in the doc): the cell test for "3" (flag bits), the wall probe points, the owner height term (vt+0x290: 0 here, feet to feet),
# the streak look, the third part (a copy of the owner's frame, not drawn).
class_name SomaSoulPuppet extends Node2D

const DIR := "res://assets/fx/skill/ub/ub03"
const SPAWN_OFFSET := Vector2(10.0, -8.0)    # 0x82103b00 / 0x821f8980, x mirrored by the facing
const LAUNCH := Vector2(100.0, -100.0)       # 0x821c4464 / 0x821d8780
const GRAVITY := 588.01                      # 60 x 9.8
const VY_MAX := 300.0                        # 0x821d9470
const REPLY_WAIT := 0.25                     # 0x82103a2c
const SWAP_TIME := 0.5                       # 0x82103838 (owner) / the same on the puppet's streak
const CEIL_BOUNCE := 0.8
const WALL_BOUNCE := 0.7
const SE_SPAWN := 0xb4
const SE_SWAP := 3

var state := 0
var vel := Vector2.ZERO
var dead := false
var power := 0.0
var facing := 1
var stage_hit: StageHit = null
var owner_player: Player = null
var on_se: Callable = Callable()
var _t := 0.0
var _first := true
var _swap_from := Vector2.ZERO      # the puppet's point when the owner answered (+0x180)
var _swap_to := Vector2.ZERO        # the owner's old point (+0x188)
var spr: AnimatedSprite2D = null

func setup_soul(_level: int, p_facing: int, dmg: float) -> void:
	facing = -1 if p_facing < 0 else 1
	power = dmg
	vel = Vector2(LAUNCH.x * facing, LAUNCH.y)

func place(cast_point: Vector2) -> void:
	position = cast_point + Vector2(SPAWN_OFFSET.x * facing, SPAWN_OFFSET.y)

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25065.536 (0x82535830)
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	spr = StepSprite.new()
	spr.sprite_frames = OpdLoader.load_object(DIR, true)
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	spr.frame_changed.connect(_place_spr)
	add_child(spr)
	spr.play("a000")
	_place_spr()

func _place_spr() -> void:
	if spr != null and spr.sprite_frames != null:
		var offs: Dictionary = spr.sprite_frames.get_meta("offsets")
		SpriteFlip.place(spr, offs[spr.animation][spr.frame], facing < 0)

func hit_rects() -> Array:
	return []

func remove() -> void:
	state = 7

func _solid(p: Vector2) -> bool:
	return stage_hit != null and stage_hit.solid(int(floor(p.x)), int(floor(p.y)))

# 0x82537248: a floor offset at the point snaps y onto it (false); true unless the point is solid.
func _free_at_point() -> bool:
	if stage_hit == null:
		return true
	var fo := stage_hit.floor_ofs(int(floor(position.x)), int(floor(position.y)), false, true)
	if fo < 0:
		position.y += fo
		return false
	return not _solid(position)

# 0x82536f50 room check: probes (x + {-8, 0, 8}, y), (x + {-8, 0, 8}, y - 32) and (x -+ 8, y + {0, -16, -32}).
func _room() -> bool:
	for dx in [-8.0, 0.0, 8.0]:
		if _solid(position + Vector2(dx, 0.0)) or _solid(position + Vector2(dx, -32.0)):
			return false
	for dx in [-8.0, 8.0]:
		for dy in [0.0, -16.0, -32.0]:
			if _solid(position + Vector2(dx, dy)):
				return false
	return true

# 0x82536490: 0 nothing, 1 landed, 2 removed (buried / stuck), 3 vanish. Cell meanings of 3 INFERRED (doc). Air probes: puppet-master.md "Air probes of the contact test" (SO-P5-8).
func _contact() -> int:
	if stage_hit == null:
		return 0
	var x := int(floor(position.x))
	var y := int(floor(position.y))
	var fo := stage_hit.floor_ofs(x, y, false, true)
	if fo <= -32 or stage_hit.solid(x, y):
		return 2
	if fo < 0 and _landing_candidate(x, y):   # y snaps up onto the floor (falling; rising only when the cell is not a one-way)
		position.y += fo
		y = int(floor(position.y))
		for dx in [-8, 8]:
			var f2 := stage_hit.floor_ofs(x + dx, y, false, true)
			if f2 < 0:
				position.y += f2
				y = int(floor(position.y))
		for dx in [-8, 0, 8]:
			var t := stage_hit.tile_px(x + dx, y)
			if (t & 4) != 0 and (t & 8) == 0 and (t & 0xc0) == 0 and ((t >> 4) & 3) <= 1:
				return 3
		return 1
	# 1. ceiling probes at y - 32, only while rising
	for o: int in [-8, 0, 8]:
		if vel.y > 0.0:
			break
		var px := int(floor(position.x)) + o
		var py := int(floor(position.y)) - 32
		var r := stage_hit.ceil_ofs(px, py, true)
		if r < 0 or r >= 32:
			return 2
		var hit_ceiling := true
		if vel.x != 0.0:
			var r2 := stage_hit.edge_r(px, py, true) if vel.x >= 0.0 else stage_hit.edge_l(px, py, true)
			if not (r2 == 0 or stage_hit.ceil_ofs(px + r2, py, true) != 0 or absi(r) <= absi(r2)):
				hit_ceiling = false   # a corner pushes sideways
				position.x += r2
				vel.x = WALL_BOUNCE * absf(vel.x) * (1.0 if r2 > 0 else -1.0)
		if hit_ceiling:
			position.y += r
			if r != 0:
				vel.y = absf(vel.y) * CEIL_BOUNCE
				vel.x *= WALL_BOUNCE
	# 2. left wall (x - 8, y + {0, -16, -32}), 3. right wall (x + 8, same)
	for d: int in [0, -16, -32]:
		var r := stage_hit.edge_l(int(floor(position.x)) - 8, int(floor(position.y)) + d, true)
		if r < 0 or r >= 32:
			return 2
		position.x += r
		if r != 0:
			vel.x = WALL_BOUNCE * absf(vel.x)
	for d: int in [0, -16, -32]:
		var r := stage_hit.edge_r(int(floor(position.x)) + 8, int(floor(position.y)) + d, true)
		if r <= -32 or r > 0:
			return 2
		position.x += r
		if r != 0:
			vel.x = -WALL_BOUNCE * absf(vel.x)
	return 0

# Landing candidate rule: falling always; rising only when the cell is solid / slope and not a one-way (puppet-master.md).
func _landing_candidate(x: int, y: int) -> bool:
	if vel.y > 0.0:
		return true
	if vel.y == 0.0:
		return false
	var t := stage_hit.tile_px(x, y)
	if (t & 1) == 0 and (t & 0xc0) == 0:
		return false
	return not StageHit.is_oneway(t) and not ((t & 8) != 0 and (t & 1) == 0)

## SO-P7-9: the host gate 0x82449450(player, 1, 0, 1) (puppet-master.md "can act"): refuses when the player is dead, in the hurt / blocked family (the DLL busy byte: `hurt_t`, `stone`), its body is
## hidden by a weapon art or drawn offset (DLL +0x2c / +0x2d: `body_hidden`, `draw_offset`), a swap runs, it is grabbed (`held_by`) or possessed (`possessed_by`), or its state is above 0x1d
## (other than 0x21): a weapon art (0x25) and the RB holds (0x26 / 0x27) = `skill.busy()` / `rooted()` (the art wrapper, SomaGuardSkill, SomaPuppetSwap). Weapon swings and soul casts
## (0x17..0x19), slides, back-dashes, jumps, falls, landings, dive kicks and looking up are no skill: they answer.
func _owner_can_act(p: Player) -> bool:
	if p == null or not is_instance_valid(p) or p.dead:
		return false
	if p.hurt_t > 0.0 or p.stone or p.held_by != null or p.possessed_by != null:
		return false
	if p.body_hidden or p.draw_offset != Vector2.ZERO:
		return false
	if p.skill != null and (p.skill.busy() or p.skill.rooted()):
		return false
	return true

# The owner's answer (0x82461588 -> 0x82453538): only when it can act and no swap runs. Returns its old point, or null.
func _owner_answer() -> Variant:
	var p := owner_player
	if not _owner_can_act(p):
		return null
	var from: Vector2 = p.position
	var sk := SomaPuppetSwap.new()
	sk.start(p, position + Vector2(0.0, 1.0), SWAP_TIME)   # SO-P5-11: target y = puppet y - body-rect y1 (-1) = y + 1 (0x82461588)
	p.add_child(sk)
	p.skill = sk
	return from

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	if _first:
		_first = false
		for dx in [-8.0, 0.0, 8.0]:
			for dy in [0.0, -16.0, -32.0]:
				if stage_hit != null and (_solid(position + Vector2(dx, dy)) or stage_hit.floor_ofs(int(position.x + dx), int(position.y + dy), false, true) < 0):
					state = 7
					vel = Vector2.ZERO
					break
		if state != 7:
			_se(SE_SPAWN, position)
	match state:
		0:
			if vel.y < VY_MAX:
				vel.y += GRAVITY * dt
			position += vel * dt
			var c := _contact()
			if c == 1:
				_landed()
			elif c == 2:
				state = 7
			elif c == 3:
				_vanish()
		2:
			_t += dt
			if _t > REPLY_WAIT:
				_vanish()
		3:
			_t += dt
			if _t >= SWAP_TIME:
				_clear_copies()
				if spr != null:
					spr.speed_scale = 1.0
				position = _swap_to   # the puppet moves to the owner's old point
				vel = Vector2.ZERO
				if _free_at_point():
					state = 4
				else:
					_vanish()
			_update_copies()
		4:
			if _free_at_point():
				if vel.y < VY_MAX:
					vel.y += GRAVITY * dt
				position += vel * dt
			else:
				vel = Vector2.ZERO
				_vanish()
		5:
			state = 6
		6:
			if spr == null or not spr.is_playing():
				state = 7
	if state == 7:
		dead = true
		queue_free()

func _landed() -> void:
	vel = Vector2.ZERO
	if not _room():
		_vanish()
		return
	var a: Variant = _owner_answer()
	if spr != null:
		spr.speed_scale = 0.0
	if a == null:
		state = 2
		_t = 0.0
		return
	_swap_from = position
	_swap_to = a
	_t = 0.0
	state = 3
	_start_copies()
	_se(SE_SWAP, position)

func _vanish() -> void:
	vel = Vector2.ZERO
	state = 5
	if spr != null:
		spr.speed_scale = 1.0
		spr.play("a001")

func _se(id: int, p: Vector2) -> void:
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		Player.attack_se(self, id, p)

# SO-B2-9 (a): the swap draw. During the 0.5 s a copy of the puppet sprite travels puppet -> owner (point A) and a copy of Soma's current frame owner -> puppet (point B),
# both modulate (0xa4, 0xa4, 0xff, 0x80) / 255, scaled along the travel axis so each side grows by w = 32 (0.5 - t) px (|dx| > 2|dy|: width + 2w; |dy| > 2|dx|: height + 2w;
# else width + w). The two points cross over with u = 2t (vt+0x24). The real puppet stays hidden meanwhile (the copies replace it).
const TINT := Color8(0xa4, 0xa4, 0xff, 0x80)
var _copy_a: Sprite2D = null
var _copy_b: Sprite2D = null

func _make_copy(src: AnimatedSprite2D) -> Sprite2D:
	if src == null or src.sprite_frames == null:
		return null
	var s := Sprite2D.new()
	s.centered = src.centered
	s.set_meta("base", src.position)
	s.texture = src.sprite_frames.get_frame_texture(src.animation, src.frame)
	s.offset = src.offset
	s.flip_h = src.flip_h
	s.material = src.material
	s.modulate = TINT
	s.top_level = true
	s.z_index = DrawOrder.EFFECT_ORTHO
	add_child(s)
	return s

func _start_copies() -> void:
	_copy_a = _make_copy(spr)
	_copy_b = _make_copy(owner_player.spr if owner_player != null and is_instance_valid(owner_player) else null)
	if spr != null:
		spr.modulate.a = 0.0

func _clear_copies() -> void:
	for c in [_copy_a, _copy_b]:
		if c != null and is_instance_valid(c):
			c.queue_free()
	_copy_a = null
	_copy_b = null
	if spr != null:
		spr.modulate.a = 1.0

static func stretch(size: Vector2, travel: Vector2, w: float) -> Vector2:
	var dx := absf(travel.x)
	var dy := absf(travel.y)
	var sx := 1.0
	var sy := 1.0
	if dx > 2.0 * dy:
		sx = (size.x + 2.0 * w) / size.x
	elif dy > 2.0 * dx:
		sy = (size.y + 2.0 * w) / size.y
	else:
		sx = (size.x + w) / size.x
	return Vector2(sx, sy)

func _place_copy(c: Sprite2D, point: Vector2, travel: Vector2, w: float) -> void:
	if c == null or c.texture == null:
		return
	var size := c.texture.get_size()
	var sc := stretch(size, travel, w)
	c.scale = sc
	var centre := c.offset + (Vector2.ZERO if c.centered else size * 0.5)
	c.global_position = point + Vector2(c.get_meta("base", Vector2.ZERO)) + centre * (Vector2.ONE - sc)

func _update_copies() -> void:
	var u := clampf(2.0 * _t / SWAP_TIME, 0.0, 1.0)
	var w := maxf(32.0 * (SWAP_TIME - _t), 0.0)
	var a := _swap_from.lerp(_swap_to, u)
	var b := _swap_to.lerp(_swap_from, u)
	_place_copy(_copy_a, a, _swap_to - _swap_from, w)
	_place_copy(_copy_b, b, _swap_from - _swap_to, w)
